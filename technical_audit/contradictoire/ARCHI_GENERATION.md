# Audit contradictoire — architecture, génération, streaming (consigne §15)

Relecteur indépendant, 2026-12-03 (nuit). Lecture seule sur `audit/avant_carte_1203` @ 7a4caace (code = 9d994dc5). Aucun Godot lancé.
Objet : vérifier les constats qui fondent le verdict « agrandissement », juger la feuille de route (BUGS_AND_RISKS.md §« Bloquants »)
au regard de la décision utilisateur du 2026-12-03 14:30 (JOURNAL.md:40 : **monde continu 1 km², extensible, peut-être infini**).
Degrés : **certain** (lu dans le code), **probable** (déduit du code, non exécuté), **hypothèse** (à mesurer).

---

## 0. Verdict du relecteur en 6 points

1. Les constats d'architecture tiennent presque tous (monolithe, RNG 1234, ids d'ordre, 240 m en dur, joueur unique, pas de déchargement). **certain**.
2. Mais la feuille de route est restée celle d'un « 1 km² simulé puis 5 km² ». Elle n'a **pas été réécrite** après la décision « continu puis infini ».
   JOURNAL.md:40 annonce « origine flottante, graines par chunk », mais BUGS_AND_RISKS.md:179-207 n'en contient rien. **certain**
3. Trois manques structurants : la **cuvette** fermée du relief, l'**absence totale de système de biomes**, l'**absence totale de navigation**.
   À cela s'ajoute un facteur favorable que personne n'exploite : le **rayon visible de 90 m**. **certain**
4. L'étape 3 (déchargement complet du monde, 2-4 j, risque élevé) est mal placée : elle n'est **pas** un prérequis du streaming par morceaux.
   Le vrai goulot est ailleurs : faire entrer et sortir à la volée des **lieux** lourds (village 3 s + PNJ 8,6 s de construction). **probable**
5. Deux lots de la journée posent de **nouveaux obstacles** au découpage. Le lot D fixe l'invariant « ennemi libéré = mort sauvegardé ».
   Le lot G ajoute un 3ᵉ mécanisme de gel indexé sur l'hôte sous terre. Le lot L est un bon outil de test, mais **pas** une première pierre du découpage spatial. **certain**
6. Estimation honnête pour un **moteur** prêt pour le continu 1 km² : **≈ 28-47 jours-agent**, contre 19-31 annoncés.
   Il faut y ajouter +6-12 j pour l'infini. Le **contenu** (relief à l'échelle, lieux, quêtes) n'est compté nulle part.

---

## 1. Vérification des constats fondateurs

### 1.1 Monde monolithique — CONFIRMÉ
- `monde.gd:109-320` : `_ready` unique, ~40 étapes séquentielles avec `await _souffle()`, de `rng.seed = 1234` (:121) à `pret = true`. **certain**
- Terrain : `monde.gd:685-760`. La grille complète 121² est calculée par `hauteur()` (:689-698), puis découpée en 16 morceaux.
  Chaque morceau a sa collision `create_trimesh_shape()` (:752-754), toutes rangées sous UN seul `StaticBody3D` (:722-724). **certain**
- Ce qui est **exagéré** : « 1 km² = ×17 en RAM » (HR-026, BUGS_AND_RISKS.md:77) est une extrapolation surfacique d'un total de 4,3 Go.
  Or la RAM n'a jamais été ventilée entre « fixe » (persos, textures 2048², pools magie, shaders) et « par surface ».
  Un sol forestier seul à 1 km² coûte peu : 26 000 transforms de MultiMesh ≈ 1,6 Mo ; terrain à 2 m ≈ 250 k sommets.
  Ce qui explose, ce sont les **lieux** (village, PNJ, donjons) et le **nombre de nœuds**. **hypothèse** (à mesurer : RAM du monde léger `--monde=leger` contre complet = la part « lieux »)

### 1.2 RNG global 1234 consommé dans l'ordre — CONFIRMÉ, et c'est pire qu'écrit
- `monde.gd:121` `rng.seed = 1234`, puis consommé par les textures (:136-140), Vegetation, Rochers, CercleRunique, dans l'ordre de `_ready` (:156-176). **certain**
- `vegetation.gd:56-57, 95-96` : échantillonnage par rejet sur ±116 / ±112 m, donc un nombre de tirages variable. **certain**
- Ce que l'audit dit trop peu : le lot L **grave** ce couplage dans un nom.
  Le sous-système `foret` regroupe sapins + rochers + sous-bois + sol v2 + cercle « parce qu'ils consomment le RNG global dans cet ordre »
  (monde_leger.gd:15-16, LOT_L.md:34). Le monde léger consomme le RNG autrement (LOT_L.md §7), et l'empreinte md5 de référence
  inclut l'état final du RNG (LOT_L.md §3). Cette empreinte **cassera par construction** à l'étape « graines par cellule ».
  Il faut prévoir des empreintes **par système** pour garder la preuve d'identité des systèmes non touchés. **certain**
- Outil déjà là et sous-utilisé : `ZoneBiome.alea_pos(x, z, sel)` (zone_biome.gd:41-47), un hachage de position sans RNG. Il est entier,
  stable, et bon jusqu'à des coordonnées très grandes (roundi(x×64), 64 bits). `ButinTables` hache déjà `graine_monde:id` (E §2.1). **certain**

### 1.3 Ids dépendant de l'ordre — CONFIRMÉ, partiellement « corrigé » d'une façon qui ne règle pas le fond
- Le lot D a remplacé `draugrs.size()` par un compteur monotone `_n_idents` (monde.gd:88, :1397-1400). Il évite la réattribution d'un id,
  mais **reste un rang d'ordre de création** (monde.gd:1343, :1363). Avec des lieux chargés dans un ordre variable selon le trajet du joueur,
  les ids divergeront entre sessions et entre machines. **certain**
- Seuls les boss et les bêtes ont des ids de données (monde.gd:1343 `options["boss"]`, BETES :1438+ avec `ident`).
  Les 5 draugrs de surface (`DRAUGRS_SURFACE` monde.gd:1414-1420) et tout `creer_ennemi` sans `ident` (:1363) sont d'ordre. **certain**
- Objets vivants : `"%s:%s:%d" % [lieu, genre, k]` (objets_vivants.gd:540). Le rang dans le lieu est acceptable si l'ordre des données du lieu est figé.
  Il est fragile à chaque ajout de décor. **certain**

### 1.4 Bornes 240 m en dur — CONFIRMÉ, liste incomplète, et un constat surévalué
Confirmé :
- `monde.gd:11-13` (TAILLE 240, CASES 120, MORCEAU 30) ;
- `joueur.gd:22, 592-593` (LIMITE 108 + clamp) ;
- `ps1.gdshader:29` (`carte_rect` −120, 1/240), `:390, :425` (`relief_hauteurs` 121², clamp 120), `:432` (`(p+120)*0.5`), `:576` ;
- `couche_neige.gd:27-28` (refuse si n ≠ 121) ;
- `sol.gd:10-13` (960², ORIGINE −120) ;
- `zone_biome.gd:5-8` (zone témoin −58..4 × −64..4).

Tout ceci est **certain**.

Manquent à la liste HR-025 :
- **`carte_monde.gd:42` `demi := 120.0`** : la carte du menu est une maquette 3D du monde **entier** rendue en SubViewport,
  `camera.far = 2000` (onglet_carte.gd:163-178). À l'infini, il faut une carte en tuiles issue des morceaux. **certain**
- **`tertre.gd:1009`** : « sous terre » est décidé par l'altitude du joueur (`y < PROFONDEUR*0.5` et `> GrotteAcces.SEUIL_Y`).
  C'est une hypothèse sur l'étendue verticale du relief : une vallée profonde ou une montagne la cassera. **certain** (le code) ; risque **probable**.
- **`monde.gd:504`** : la **cuvette** `smoothstep(70, 118, |p|) * 24` dans `_hauteur_brute`. Ce n'est pas une borne qu'on renomme :
  c'est un **relief fermé par conception** (vallée entourée de collines), complété par un arrière-plan illusoire de 150 à 2 500 m
  (arriere_plan.gd:36-37, `custom_aabb` géante :162, `extra_cull_margin` 16384 :169).
  Un monde continu exige un **nouveau relief macro** (régions, vallées, cols), plus le recentrage ou le remplacement de l'arrière-plan.
  C'est une décision de **conception et de DA**, absente de la feuille de route. L'étape 7 (« relief pur ») ne rend le relief que *pur*, pas *extensible*. **certain**
- **Pas de système de biomes** : « le biome », c'est UN rectangle de 62 × 68 m (`ZoneBiome.masque`, zone_biome.gd:27-33), avec `--biome=ancien|nouveau`.
  La consigne §8 demande les « transitions de biomes ». La feuille de route n'en parle pas. La météo a déjà des zones de climat
  (`meteo.gd:6, 64` `climat_en(x, z)`) : c'est un embryon réutilisable. **certain**
- Rayons de jeu liés à `camera.far = 90` : `joueur.gd:182`, `camera_tp.gd:37`, `gel_distance.gd:16-17` (120/110), Replicateur 90 m (`replicateur.gd:7`).
  Ce n'est pas une borne du monde, mais un couplage implicite à documenter. **certain**

Surévalué :
- **HR-033 « empreintes 32 texels/m → 32 000² = 1 Go à 1 km² » (BUGS_AND_RISKS.md:84, C §…) est faux pour les empreintes dynamiques.**
  `EffetsSol` est **déjà** une fenêtre **torique de 20 m centrée sur le joueur** (effets_sol.gd:9-10, `N := 320` à 16 texels/m :16-17,
  adressage modulo ps1.gdshader:394-397). La carte « 1/32 m » de sol.gd:60-64 n'est qu'une texture de décor **précalculée** sur la seule zone témoin
  (`TRACES_ORIGINE = ZoneBiome.X0/Z0`). À l'échelle, il suffit de la limiter aux lieux. Aucun 1 Go n'est en jeu. **certain**
- La carte de sol 960² (64 Mo à 1 km²) reste un vrai problème, avec un coût de calcul de 665-978 ms pour 240 m (docs/PERF_2026-10-26.md:18).
  Par morceau de 80 m, cela donne ≈ 75-110 ms de GDScript à faire en fil, ou par tranches. **probable**

### 1.5 Hypothèse d'un joueur unique — CONFIRMÉE, et RENFORCÉE par la journée
- `monde.gd:1227-1246` `_sous_terre(dedans)` : soleil, arrière-plan, neige, cycle, environnement global et `_geler_exterieur` basculés pour TOUS
  quand le joueur local (hôte) passe. **certain**
- `combat/elements.gd:33` `static var joueur` ; injection `d.joueur = joueur` à chaque création d'ennemi (monde.gd:1341, :1360). **certain**
- Météo : `meteo.gd:55, 122, 63` (« climat mélangé au joueur »). Elle est locale à chaque client, ce qui est acceptable visuellement,
  mais l'état n'est ni autoritaire ni persisté (HR-113). **certain**
- **Nouveau (lot G)** : `gel_distance.gd:38` interrompt toute la passe si `monde._sous_terre_actif`, ce qui ajoute un 3ᵉ mécanisme qui dépend
  de l'état de l'**hôte**. Les distances, elles, sont bien multi-joueurs (`ReseauMondeVivant.distance_joueurs`, reseau_monde_vivant.gd:75-83). **certain**

### 1.6 Absence de déchargement — CONFIRMÉE
- Retour au titre = nouveau processus (`jeu.gd:342-356`), sortie par `OS.kill` (`jeu.gd:365-376`). **certain**
- `monde._exit_tree` (monde.gd:1601-1613) vide 4 caches (Palette, TexturesBati, Humain, Sons). **certain**
- On compte **889 `static var`** (contre 859 au moment de l'audit) : **+31 ajoutées par les lots de la journée**, 1 retirée
  (`git diff 6fe6c391..9d994dc5 -- scripts | grep '^+static var'`). Ce sont des dettes de plus pour le lot X. **certain**
- **Ce que l'audit n'a pas vu** : tout le code suppose qu'**un objet absent est un ennemi mort**. Voir §3.1.

### 1.7 Constats absents de l'audit
| # | Constat | Preuve | Certitude |
|---|---|---|---|
| M1 | **Aucune navigation** : 0 `NavigationAgent3D/Region3D/Server3D`, 0 `AStar*` dans scripts/ | `grep -rn` = 0 | certain |
| M2 | **Rayon visible = 90 m** (far + brouillard 75 m). Un streaming à 5×5 morceaux de 40 m, ou 3×3 de 80 m, autour de chaque joueur suffit. LOD et imposteurs lointains sont **secondaires** ; seul l'horizon (arrière-plan) l'est vraiment. | joueur.gd:182, camera_tp.gd:37, instanciation.gd « lod_portee 250 m » au-delà du far | certain |
| M3 | Les **fils de construction sont sérialisés en headless** (FilVerrou, fil_verrou.gd:1-20) : **aucun test de la suite ni la session de 8 h n'exerce le chemin réel en fil** du streaming | fil_verrou.gd:24 `_actif := headless` | certain |
| M4 | **Mode « chargement sûr »** (`FilVerrou.sans_fil`, fil_verrou.gd:28) : en repli après plantage, tout se construit sur le fil principal. Le streaming doit donc marcher **sans aucun fil**, par tranches budgétées. Sinon le repli Intel rend le jeu injouable. | docs/COMPAT_GPU.md §10.2 | certain |
| M5 | Les **10 minidumps** de plantage sont tous dans des fils du `WorkerThreadPool` qui créent maillages et matériaux. Le streaming en fil est exactement la zone de risque historique. | docs/COMPAT_GPU.md §3 | certain (dumps) ; cause non prouvée |
| M6 | **Spirale physique** : plafond de 8 pas par image atteint dès ~45 draugrs, Jolt à ~14 ms par pas à 200 (lot R). Un pic de chargement de morceau peut la déclencher. | JOURNAL.md (13:53) | probable |
| M7 | Le **village se construit en 3 s et les villageois en 8,6 s** (à froid) ; le tertre et la crypte en 7,4 s. À 6,5 m/s de course, un lieu ne peut pas entrer « à la volée » derrière 90 m de brouillard sans précalcul ou tranches. Le critère « aucun pic > 100 ms » de l'étape 10 est irréaliste sans refonte de ces générateurs. | LOT_L.md §1 ; joueur.gd:18 | certain (mesures) ; conséquence probable |
| M8 | **Précision float** : pas un sujet avant ~4-8 km. Les shaders calculent des UV monde (`ps1.gdshader:514-531`, `uv_monde`, tuiles à 16 texels/m) ; à 10 km, `p*16 = 160 000` donne un `fract` à ~1/64, soit un sol qui « nage ». Le réseau quantifie au 1/64 m en float32 (replicateur.gd:14, :200), ce qui est exact jusqu'à 262 km. | code | certain (calcul) |

---

## 2. Jugement de la feuille de route (BUGS_AND_RISKS.md:179-207)

### 2.1 Ce qui est juste
- Gel par distance et registres tôt (étapes 1-2) : faits, mesurés (LOT_G), gain réel sur le CPU. **certain**
- Source unique de l'étendue, graines par cellule, ids stables, relief pur : bons et indispensables. L'ordre relatif 4 → 5 → 6 → 7 est correct.
- Test d'empreinte et de déterminisme sur 2 processus : indispensable.

### 2.2 Ce qui est faux ou mal ordonné
1. **Étape 3 sur le chemin critique.** Le déchargement complet du monde (HR-013 : retour au titre sans relance) et le déchargement d'un **morceau** sont deux problèmes distincts.
   Les caches statiques partagés (matériaux, maillages) **doivent** survivre au déchargement d'un morceau. Ce qui est requis, c'est :
   « un morceau ou un lieu bâti, libéré et rebâti 100 fois sans fuite de nœuds, de RID ni de connexions ». Cela se teste isolément.
   → Sortir l'étape 3 du chemin critique (parallèle, utile, mais non bloquante) et la remplacer par un **test de rotation des morceaux** dans l'étape morceaux. **probable**
2. **Étape 9 « producteurs par zone » de TOUTES les ~40 étapes** : mauvais grain.
   Le code a déjà deux couches naturelles :
   - (a) un **sol continu** (terrain, collision, végétation, rochers, sous-bois, sol, détails) ;
   - (b) des **lieux autonomes** (village, tertre+crypte, grotte, cercle, camp), chacun un générateur qui bâtit des nœuds à une position.

   Les 9 sous-systèmes du lot L (monde_leger.gd:28) en sont la carte. Il faut streamer (a) en morceaux et traiter (b) comme des **unités entières**
   chargées par proximité, avec leur persistance. Le surcoût de « tout transformer en données → instanciation » est évité.
   Le dé-monolithage reste intact, par lieu. **probable**
3. **Étape 10 à 6-10 j** : sous-estimée, parce qu'elle mélange la couche sol (faisable), les lieux lourds (M7), le fallback sans fil (M4) et l'impossibilité de tester le chemin en fil en headless (M3). **probable**
4. **Étape 11 (coop) à 2-3 j** : sous-estimée.
   Avec des joueurs séparés, l'hôte autoritaire doit charger collision et lieux autour de **chacun** des 4 joueurs (IA, physique) : jusqu'à ×4 de charge hôte.
   Il faut aussi passer l'instantané `Rejoindre` (monde entier, reseau/rejoindre.gd:1-40) et les évènements diffusés à tous (HR-039) à une granularité par lieu,
   et remplacer `_sous_terre` global par un état d'environnement par joueur.
   Réaliste : 4-6 j. **probable**
5. **Absents** : relief macro qui remplace la cuvette, biomes, horizon (arrière-plan re-centré ou généré), carte du monde en tuiles, navigation
   (même minimale : graphe de routes entre lieux), unification des **5 mécanismes d'activation**, et origine flottante pour l'infini.
   Les 5 mécanismes d'activation sont SalleActive, `_geler_exterieur`, GelDistance, LOD villageois et gardes (22/90 m), faune (90 m). **certain**

### 2.3 Pièges Godot 4.7 du streaming (à inscrire dans le brief de l'étape morceaux)
- **`thread_model=1`** (project.godot:69) : les appels serveur depuis un fil passent par un verrou. Ils sont sûrs mais **en contention** avec le fil principal.
  Ne pas compter sur un gain de parallélisme pour la création de maillages ; paralléliser le **calcul pur** (hauteurs, placements, carte de sol en `PackedArray`),
  et créer RID, maillages et corps sur le fil principal, par tranches de ≤ 2-4 ms par image. Cette discipline sert aussi au mode chargement sûr (M4). **probable**
- **`ResourceLoader.load_threaded_request`** (déjà 9 usages) :
  - interroger `load_threaded_get_status` et ne jamais appeler `load_threaded_get` avant LOADED (sinon blocage du fil principal) ;
  - un seul demandeur par chemin (le cache partagé l'exige) ;
  - éviter `use_sub_threads=true` pour des ressources qui se référencent (`ecran_chargement.gd:204` l'utilise aujourd'hui).

  **hypothèse** (comportements connus du moteur, non reproduits ici)
- **Jolt** (project.godot:66) :
  - ajouter ou retirer des corps **hors** des rappels physiques ; le message « Disabling a CollisionObject during a physics callback »
    existe déjà (LOT_G, test_garde_mort_repulsion) ;
  - préférer **`HeightMapShape3D`** par morceau au trimesh (monde.gd:753) : moins cher à construire, et pas de reconstruction de BVH ;
  - regrouper les ajouts par image ;
  - surveiller le plafond de 8 pas (M6).

  **probable**
- **MultiMesh par cellule** : `Instanciation.repartir` regroupe déjà par cellule de 20 m (instanciation.gd:8, :37-40). C'est la meilleure brique existante ;
  il faut l'adosser à la grille de morceaux, au lieu d'un `repartir` global sur des transforms de tout le monde. **certain**
- **`SceneTree.node_added` / `node_removed`** branchés globalement par le lot R (exclusions_groupes.gd:40-52) : à chaque morceau chargé (milliers de nœuds),
  un rappel par nœud se déclenche, et chaque entrée ou sortie d'ennemi jette **tous** les caches. Le coût reste borné mais non nul (≈ µs par nœud). **probable**
- **Compilation de pipelines** à la première apparition d'un matériau : le préchauffage actuel vise des vues absolues (PrechauffeRendu, VUES_PRECHAUFFE).
  Avec le streaming, il faut préchauffer **par type de lieu ou de biome** au premier chargement, sinon des saccades apparaissent au franchissement. **probable**
- **Tests** : le chemin réel en fil n'est testable qu'avec un vrai rendu (fenêtre hors écran, godot_slot.sh). Il faut une variante non headless de chaque test de streaming. **certain** (M3)

---

## 3. Les corrections de la journée créent-elles de nouveaux obstacles ?

### 3.1 Lot D — OUI, obstacle sérieux : « libéré = mort »
- `monde.gd:1380-1386` `_sur_sortie_ennemi` : tout ennemi `queue_free` qui sort de l'arbre devient `morts_purges[id] = true`.
- `:1389-1393` `_purger_registre` : toute instance invalide est comptée morte.
- `:1749-1756` `exporter_monde` : toute instance invalide ou purgée est écrite dans `draugrs_morts`.
- tertre.gd:1027 et grotte_jeu.gd:734 doivent déjà **défaire** cette règle pour les gardiens qui réapparaissent.

Un gestionnaire de morceaux ou de lieux qui libère des ennemis **vivants** les tuerait donc dans la sauvegarde. Il faut remplacer l'invariant
par un **ensemble explicite de morts** (écrit sur le signal `mort`), et non déduit de l'absence. **certain** (logique) ; facile à corriger (≈ ½ j) si c'est fait **avant** le gestionnaire.

### 3.2 Lot G — obstacle léger
- C'est un 3ᵉ mécanisme de gel, avec des règles de préséance croisées avec `_geler_exterieur` (gel_distance.gd:38, monde.gd:1282-1306).
  Il est indexé sur un registre global `monde.draugrs` et la méta `exterieur`.
- Il ne libère rien : les nœuds restent (+44 nœuds par draugr, LOT_G).

C'est une bonne mesure transitoire, mais elle devra être **absorbée** par l'activation par morceau et par joueur, et non empilée. **certain**

### 3.3 Lot R — neutre à légèrement négatif
- Cache statique global avec rappel sur chaque nœud de l'arbre (§2.3).
- Il conserve des listes d'exclusion linéaires en nombre d'ennemis **résidents**, au lieu d'un calque « acteurs » (refusé, exclusions_groupes.gd:5-7).
  C'est acceptable si les morceaux bornent les résidents. **certain**

### 3.4 Lot J — neutre
`Bornes` (bornes.gd) est un utilitaire sans état. **certain**

### 3.5 Lots C et S — neutres pour le découpage
- `ReseauLieux._juges` est vidé (reseau_lieux.gd:92).
- La sauvegarde reste un JSON plat unique ; la persistance par morceau devra en changer le schéma (version 3 + Migration), sans obstacle nouveau. **probable**

### 3.6 Lot L — bon outil, mauvaise « première pierre »
Pour :
- 22 gardes `MONDE_LEGER.construit(...)` dans `_ready`, et des gardes `!= null` (LOT_L.md §2). Le monde **tolère l'absence** de systèmes,
  ce qui est une propriété utile au streaming ;
- l'outil `outils/empreinte_monde.gd` est l'actif le plus précieux de la journée pour prouver l'identité pendant le découpage.

Contre :
- le découpage est **par système**, pas **par espace** ;
- le « socle » toujours bâti contient le terrain **entier** et sa collision ;
- le bloc `foret` fige le couplage au RNG (§1.2) ;
- l'empreinte globale cassera à l'étape des graines.

Le monde léger réduit le coût des tests (−52 %), mais ne rapproche pas du streaming. Le présenter comme « première pierre du futur découpage en zones »
(LOT_L.md:21) est **exagéré**. **certain**

### 3.7 Bilan statique
+31 `static var` (§1.6), sans `reinitialiser()` central. Ce n'est pas bloquant pour des morceaux, mais cela alourdit le lot X. **certain**

---

## 4. Feuille de route corrigée (continu 1 km², puis infini)

Principe : **deux couches**.
- (A) Un **sol continu** streamé en morceaux autour de **chaque** joueur. Rayon de 90 m visible + marge, soit un anneau de 5×5 morceaux de 40 m (ou 3×3 de 80 m).
- (B) Des **lieux** comme unités entières, chargées ou dormantes par proximité, chacune avec sa persistance.

Tout calcul pur en fil ; toute création de RID ou de corps sur le fil principal par tranches budgétées ; **fonctionnement obligatoire sans fil** (repli Intel).

| # | Étape | Dépend | Risque | Validation | Estimation |
|---|---|---|---|---|---|
| 0 | Socle S/F/C/T/V/M (en cours) + empreintes **par système** (forêt, rochers, ennemis, PNJ, lieux) | — | faible | empreinte de référence par système | 0,5-1 j |
| 1 | **Contrat de coordonnées** : `Monde.etendue` sans borne (clé de morceau `Vector2i` + local), littéraux 240/120/121/108/116 retirés (GDScript + 4 shaders, uniforms globaux), LIMITE du joueur retirée, « sous terre » par volume de lieu et non par y | 0 | faible | captures identiques ; grep = 0 | 1,5-2,5 j |
| 2 | **Invariants d'état** : morts explicites (corrige §3.1), ids de données pour tout ennemi ou objet persistant (`lieu:id`), assert sans id hors test, alias dans Migration | 0 | moyen | aller-retour de sauvegarde sur 3 processus ; anciennes sauvegardes v1/v2 | 1,5-2,5 j |
| 3 | **Relief pur et extensible** : `HauteurMonde` statique, thread-safe, aplanissements par index spatial des lieux ; **décision DA** : relief macro qui remplace la cuvette (monde.gd:504) | 1 | moyen (DA) | grille de 1 m identique dans la zone actuelle ; appel depuis un fil ; planches validées | 2-4 j |
| 4 | **Graines par (système, morceau)** via `alea_pos` / `hash([graine, sys, cx, cz])`, N candidats fixes par cellule (fin du rejet), test de déterminisme sur 2 processus et en ordre inverse | 1, 3 | moyen (forêt différente : décision) | empreintes par système identiques entre processus et ordres | 2-3 j |
| 5 | **Couche sol streamée** : terrain + `HeightMapShape3D` + `Instanciation` par morceau, carte de sol en tuiles calculées en fil (fallback par tranches), `relief_hauteurs` et CoucheNeige par morceau, `sol_traces` limitées aux lieux ; ordonnanceur ms par image ; anneau autour de chaque joueur | 1, 3, 4 | élevé | scène de test 1 km² synthétique : marche de 2 km, RAM et nœuds plats, 200 rotations de morceaux sans fuite (RID, ObjectDB, connexions), pic < 33 ms, **en headless ET en vrai rendu, avec et sans fils** | 7-11 j |
| 6 | **Lieux comme unités** : village, tertre+crypte, grotte, camps chargés ou libérés par proximité, état dormant calculé depuis l'heure (modèle Vie / emploi du temps), persistance par lieu, préchauffage par type de lieu ; village et PNJ **précalculés en cache** ou en tranches | 2, 5 | **élevé** (M7, M5) | entrer, sortir et revenir ×50 dans un lieu : état identique, pas de fuite, aucun pic > 50 ms au franchissement en vrai rendu | 6-10 j |
| 7 | **Activation unifiée par joueurs** : une seule autorité remplace SalleActive, `_geler_exterieur`, GelDistance, LOD Vie et gardes, faune ; fin de l'environnement global « sous terre » (état par joueur local) ; `Elements.joueur` → joueur le plus proche | 5, 6 | moyen | T18 (invité en surface non gelé) ; test_gel_distance adapté | 2-4 j |
| 8 | **Coop par pertinence** : l'hôte charge sol et lieux autour des 4 joueurs, instantané et évènements par lieu, Replicateur par morceau | 6, 7 | moyen-élevé | 2 instances séparées de 600 m : CPU hôte et octets/s mesurés ; aucune marionnette figée visible | 4-6 j |
| 9 | **Horizon et carte** : arrière-plan re-centré par paliers ou silhouette issue du relief macro ; carte du menu en tuiles | 3, 5 | moyen (DA) | planches ; carte juste à 1 km² | 2-3 j |
| 10 | **Biomes et navigation minimale** : biomes par fonction (altitude, bruit, climat de la météo), transitions ; graphe de routes entre lieux pour les PNJ voyageurs (pas de navmesh global) | 3, 6 | moyen | transitions sans couture ; PNJ qui relient 2 lieux | 3-5 j |
| ∥ | Déchargement complet du monde (HR-013, retour au titre sans relance) | lot X | élevé | T20 ×3 | 2-4 j (**hors chemin critique**) |
| ∞ | **Infini** : origine flottante (rebase de la racine du monde, offset dans les uniforms monde des shaders, positions réseau et sauvegarde en morceau + local), sauvegarde clairsemée, purge des morceaux jamais modifiés | 1-8 | moyen | marche à 20 km : sol sans « nage », sauvegarde bornée par les morceaux modifiés | 6-12 j (à faire avant de dépasser ~4 km) |

**Chemin critique** : 1 → 3 → 4 → 5 → 6 → 8. Les étapes 2, 7, 9 et 10 viennent en parallèle partiel.

**Total moteur pour le continu 1 km²** (étapes 0-10) : **≈ 28-47 jours-agent**, plus 2-3 semaines de validations utilisateur (DA du relief, forêt redistribuée, lieux).
**Infini** : +6-12 j. **Non compté** : le contenu de 1 km² (lieux, quêtes, PNJ, routes), qui sera sans doute plus long que le moteur.

Différences de chiffrage avec BUGS_AND_RISKS (19-31 j pour les étapes 3 → 10) :
- étape 3 retirée du chemin critique : −2 à −4 j ;
- ajouts : relief macro et biomes, horizon et carte, invariants de mort, double banc headless + rendu + sans fil, coop réaliste, activation unifiée : +11 à +20 j.

---

## 5. Limites de cette relecture
- Rien n'a été exécuté : toutes les conséquences « probable » sont à confirmer.
- Non vérifié ligne à ligne : arriere_plan.gd, sol.gd `_calculer`, village.gd, crypte_*.
- Mesure manquante clé : la ventilation de la RAM entre monde léger et monde complet. Elle tranchera la part « lieux » et la part « surface » de la RAM (§1.1).
- Comportements moteur Godot 4.7 (load_threaded, Jolt) cités de mémoire : à vérifier sur la documentation de la version exacte avant le brief de l'étape 5.
