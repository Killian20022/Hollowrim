# Audit contradictoire — performance et mémoire (§15)

Relecteur indépendant, lecture seule, 2026-12-03. Branche `audit/avant_carte_1203` (HEAD 7a4caace), diff relu `6fe6c391..9d994dc5`.
Aucun Godot lancé (session de 8 h en cours). Tout ce qui suit vient de la lecture du code, des rapports et des fichiers de mesure.
Les sémantiques du moteur que j'avance sans avoir relu la source C++ 4.7.2 sont marquées « probable ».

Périmètre : lots R, G, J, D et L, validité des mesures, diagnostic « 60 FPS sur config modeste ».

**P0 : aucun.** Je n'ai trouvé aucune régression de gameplay, aucun plantage et aucune perte de données introduits par ces cinq lots.
Le problème principal est ailleurs : plusieurs chiffres repris dans le JOURNAL et la feuille de route ne tiennent pas.

---

## P1 — chiffres faux ou non prouvés qui orientent la suite

### P1-1. « Jolt ~14 ms par pas à 200 draugrs » : non prouvé, la métrique est fausse
- Source : LOT_R.md §3.1 (« TIME_PHYSICS_PROCESS (max d'un pas…) − scripts par pas ≈ 14 ms (48,2 − 33,9) »), repris dans JOURNAL.md:39.
- `sonde_echelle.gd:351` lit `Performance.TIME_PHYSICS_PROCESS` à chaque image. Ce moniteur vaut le **maximum d'un pas sur la dernière
  seconde** (main.cpp : `physics_process_max`, remis à zéro une fois par seconde ; certitude : probable). Le calcul soustrait donc une
  moyenne par pas (`scripts_physics` cumulés ÷ 8) à un maximum par seconde. L'écart de 14 ms est au moins en partie la dispersion entre
  les pas, pas le temps passé dans Jolt.
- Preuve que la colonne est inutilisable : `technical_audit/mesures_lotR/rows.json` donne `moteur` = **−223 ms** (apres_p200) et
  **−54 ms** (apres_p45), un temps moteur négatif (certain). Autre signe de forte dispersion : à 20 draugrs, `tph` = 16,7 ms
  (maximum d'un pas) contre 15,4 / 3,28 = 4,7 ms en moyenne par pas.
- `move_and_slide` est appelé DEPUIS les scripts : ses requêtes Jolt tombent dans « scripts physique » (sondes de priorité ±100000,
  `sonde_echelle.gd:51-64, 130-139`). La part « Jolt » est donc mal découpée dans les deux sens (certain).
- Verdict : le coût propre de Jolt n'est mesuré nulle part. `phys_actifs` et `phys_paires` valent 0 dans TOUS les JSON
  (`mesures/lot_G/*.json`, `propres/echelle_d200.json`, `mesures_lotR/rows.json`) : avec Jolt, ces moniteurs ne sont pas renseignés
  (certain pour la valeur ; la cause est probable).
- Protocole : chronométrer à part le pas du serveur physique, avec un profileur natif (Tracy, ou Superluminal sous Windows) sur l'exe
  release. À défaut : comparer `--fixed-fps 60` avec 200 draugrs immobiles, collision activée puis désactivée, ≥ 5 répétitions, médiane
  et écart interquartile.

### P1-2. « move_and_slide en foule : 35-40 % à 200 » : la cause « foule » est contredite par les données
- LOT_R.md §3.1 : « 41-70 µs par appel d'un draugr dans la mêlée (0 hors foule à N=0) ». Or `rows.json` donne `mas` = **null** à N=0 :
  la micro-mesure n'a pas tourné, faute de draugr extra. Le « 0 hors foule » n'est pas une mesure (certain).
- Valeurs relevées : 41-53 µs à N=5 (5 draugrs répartis entre 8 et 28 m : pas une foule), 61,8 / 69,6 µs à N=20, 55-68 µs à N=45,
  41,0 / 69,5 µs à N=200. **Le coût par appel ne croît pas avec la densité** (69,6 µs à 20 = 69,5 µs à 200). C'est le coût propre d'un
  `move_and_slide` sur cette machine chargée, dans l'éditeur debug, pas un effet des collisions entre draugrs (certain pour les chiffres,
  probable pour l'interprétation).
- De plus, la mesure enchaîne 200 appels à vitesse nulle sur le même corps (`sonde_echelle.gd:262-273`) : on mesure la dépénétration
  et l'accroche au sol d'un corps immobile, pas un déplacement réel.
- L'ordre de grandeur « 200 × 60 µs ≈ 12 ms par pas » reste plausible SI les 200 draugrs appellent `move_and_slide` à chaque pas.
  Mais la piste « calque commun 1, collisions draugr↔draugr » n'est pas établie. Elle ne doit pas guider la feuille de route sans mesure.
- Protocole : sur l'exe ou un éditeur au calme, mesurer l'appel avec 1 draugr isolé, puis 20 draugrs serrés à 1 m, puis 20 espacés à
  10 m, vitesse non nulle (marche réelle), 1000 appels par cas, 5 répétitions.

### P1-3. Le diagnostic « 60 FPS » se trompe de goulot pour le jeu actuel
- Mesures exe, config joueur (D_banc_reference.md, complément) : témoin 12 h **48,3 FPS** (1 % bas 11,5) ; place 12 h **30,4 FPS**
  (1 % bas 2,1, p99 107 ms, 151 images > 33 ms, GPU 14,4 ms) ; place 21 h 27,3 FPS ; pluie à la place 27,0 FPS. Tout cela avec
  **5 draugrs de surface**.
- Le jeu d'aujourd'hui rate donc 60 FPS sans aucune foule. Les lots R et G ne changent presque rien à ces lieux : monde de ~240 m, gel
  au-delà de 120 m, 5 draugrs. Aucun lot ne mesure de gain sur ces bancs (certain : aucun banc exe après correction dans le corpus).
- Ce qui pèse à la place : `thread_model=1` (project.godot:69), donc rendu et scripts sur le même fil. Budget en série d'environ
  scripts 8,0 + physique 2,3 + rendu CPU 5,1 ms, plus un GPU de 14,4-15,8 ms dont ~60 % d'ombres (C-13 : 649 **projeteurs d'ombre**,
  644 k triangles ; ce sont des casters, pas 649 lumières). Le 1 % bas à ~2 FPS vient de saccades : compilations de pipelines (53-60
  par mesure, biais D-05), fonds en construction, et 1 815 images > 33 ms sur `route_300s`. **Aucun lot ne traite les saccades.**
- La « config modeste » n'est définie nulle part. Toutes les mesures GPU viennent d'une seule machine, l'Iris Xe de développement,
  partagée et bruitée.
- Verdict : le diagnostic « plafond de 8 pas, move_and_slide, Jolt » décrit la montée en charge future (bataille de 45+ draugrs). Il
  n'explique pas l'écart actuel à 60 FPS, qui tient à trois choses : GPU et ombres, budget du fil principal en série, saccades.

### P1-4. « −9 à −16 % de physique par pas » (lot R) : valeur non opposable, seul le sens est sûr
- Une seule passe (LOT_R.md §3), machine avec 4 à 10 autres Godot (`rows.json` champ `autres` : 4-10), sans `--fixed-fps` : la physique
  rattrape le temps réel jusqu'à 8 pas par image. La charge de la machine nourrit donc la spirale : plus d'autres processus, des images
  plus longues, plus de pas, plus de coût. Le bruit est amplifié de façon non linéaire.
- Le bruit mesuré par les auteurs eux-mêmes à 0 et 5 draugrs, là où le code changé tourne à peine, est de ±25-40 % en FPS : plus que
  l'effet annoncé.
- À N=20, le chiffre le plus fort (−16 %) divise une **médiane** de cumul par image par une **moyenne** de pas par image (3,80 avant,
  3,28 après). Ce n'est pas un coût médian par pas : ce −16 % est un artefact possible (certain pour la méthode).
- « Le coût d'un rayon de vue ne dépend plus du nombre d'ennemis : 26-45 µs quel que soit N » : faux tel qu'écrit. `rows.json` donne
  après correction 26,3 → 33,0 → 36,2 → 44,7 µs pour 18 → 38 → 63 → 219 ennemis, soit +70 %. La pente est plus faible, mais elle existe
  (copie `append_array` et conversion de `exclude` en ensemble, toutes deux O(N)). Les auteurs le reconnaissent au §2.
- Ce qui est sûr par lecture de code : la boucle GDScript O(N) par rayon a disparu (`exclusions_groupes.gd:53-80`), et le cache sert
  (2 reconstructions pour 11 194 appels). Le gain a le bon signe ; son ampleur n'est pas établie.
- Protocole : `--fixed-fps 60` (1 pas par image, plus de spirale), machine sans autre Godot, A/B entrelacés, ≥ 5 répétitions par palier,
  médiane du temps de scripts physique PAR PAS (sonde remise à zéro à chaque pas, pas à chaque image), écart interquartile publié.
  Puis une passe de contrôle en temps réel sur l'exe.

### P1-5. Lot G : « pente < 2 % » est sous la résolution de la mesure ; « 62,8 → 11,4 ms » vaut seulement comme rapport
- Le scénario rend le résultat inévitable : les N extras sont TOUS posés à ≥ 150 m (`--extra-dist-min=150 --extra-etendue=115`), donc
  tous gelés par construction (`extras_geles_fin` 200/200). Une pente nulle dit seulement que le gel gèle. Aucun palier ne place de
  draugrs entre 93 et 120 m (actifs mais invisibles) ou dans une distribution réaliste d'un monde de 1 km².
- Résolution : en r1 « avec gel », `scripts_physics_med` vaut 2,03 / 2,45 / 1,71 / 2,60 / 1,58 ms pour 0 / 5 / 20 / 45 / 200
  (`mesures/lot_G/d*_avec_r1.json`), soit un bruit de ±0,4-0,5 ms entre paliers. Sur 200 draugrs, la pente n'est donc résolue qu'à
  ±0,002 ms par draugr, **5 à 10 % de la pente d'avant** (0,022-0,041). « < 2 % » n'est pas démontré ; « < ~10 % » l'est à peine.
  Le critère de la feuille de route (< 10 %) est atteint de justesse, pas avec marge.
- « 62,8 → 11,4 ms (r1) » : r1 tournait avec 7 à 10 Godot étrangers, en éditeur headless `--fixed-fps 60`, sans aucun rendu. r2 donne
  34,7 → 6,5 ms. Le **rapport** (×5,4-5,5) est reproductible entre les deux répétitions ; les valeurs absolues ne le sont pas (×1,8
  entre r1 et r2). Ce n'est pas un temps d'image de jeu.
- Coût de la passe elle-même : non mesuré. « 0 et 5 draugrs dans le bruit » ne prouve rien, puisque la passe n'y fait presque rien, et
  « passe minutée < 1 s » (test_gel_distance) n'est pas un critère de perf. Estimation par lecture de `gel_distance.gd:45-59` : pour
  chaque draugr, `values()` (copie), `is_instance_valid`, `has_meta` ×2, `has_method`, `get` ×2, `distance_joueurs`, `_gelable`
  (4 appels), soit environ 10 appels Variant. Cela donne de l'ordre de 0,3-1 ms en GDScript debug pour 200-400 draugrs, concentrés sur
  UNE image toutes les 15. C'est une petite saccade périodique (probable).
  Protocole : `Time.get_ticks_usec()` autour de `passe()`, 200 et 1000 draugrs inscrits, p50 et p99 sur 2 min.

---

## P2 — risques réels ou trous du diagnostic

### P2-1. Plafond de 8 pas : c'est le défaut du moteur, et son seuil dépend de la machine, pas du jeu
- `project.godot` ne fixe ni `physics/common/max_physics_steps_per_frame` ni `physics_ticks_per_second` : on a donc 60 Hz et 8 pas
  (valeurs par défaut de Godot ; certain qu'elles ne sont pas surchargées). Pas d'interpolation physique non plus.
- « Atteint dès ~45 draugrs » est propre à une machine chargée : dans `rows.json`, 3,3-3,8 pas par image dès **20** draugrs. Sur un PC
  modeste avec rendu, toute image > 16,7 ms, quelle qu'en soit la cause (GPU, saccade), déclenche le rattrapage. C'est justement le cas
  à la place aujourd'hui (30 FPS, donc ~2 pas par image).
- Levier absent de la feuille de route : borner `max_physics_steps_per_frame` (2 ou 3), activer l'interpolation physique 3D, ou faire
  tourner l'IA des ennemis loin du joueur à pas réduit (le principe « étalé » des villageois, appliqué aux draugrs actifs).

### P2-2. Lot R : le coût O(N_monde) par rayon reste, et le gel du lot G ne le réduit pas
- `ajouter()` copie toute la liste (`exclusions_groupes.gd:84`), puis le moteur convertit `exclude` en ensemble à chaque requête. Les
  draugrs gelés et les morts encore dans l'arbre restent dans « ennemis » (en-tête l.15, LOT_G « Risques »). À 1 km², chaque flèche et
  chaque pas de sort copiera des centaines de RID, quelle que soit la population active (certain par lecture).
- Les rayons hors lot restent en O(monde) à chaque pas : `evitement_acteur.gd:22-44` (7 groupes reconstruits, une liste par pas) et
  `camera_tp.gd:59-66`. S'y ajoutent `AnimLod` (tous les PNJ inscrits à chaque image) et `vie.gd`, `hud.gd`, `musique.gd`, qui balaient
  « ennemis » périodiquement (D §2.2). Aucun n'est touché.

### P2-3. Lot R : exactitude du cache, que j'ai vérifiée sans trouver de trou, avec une hypothèse fragile
- Mort : le draugr reste dans le groupe tant qu'il est dans l'arbre (calque 0), comme avant. `queue_free` déclenche `node_removed`,
  donc un vidage, alors que le nœud est encore membre (les groupes sont quittés après l'émission, probable). Reparentage : retrait puis
  ajout, deux vidages. PNJ devenu hostile : `pnj_combat.gd:131-138` appelle `invalider()`. `add_to_group` dans `_ready` : rattrapé par
  le contrôle du nombre de membres (l.60-66). Gel : aucun changement de groupe, donc pas d'effet, ce qui est correct. Rayon qui touche
  un mort : impossible, son calque est 0. Rayon qui traverse un ennemi vivant : seulement si la liste est périmée.
- Hypothèse fragile : une liste périmée n'apparaît que si un nœud QUITTE un groupe suivi pendant qu'un autre y ENTRE, sans changement
  d'arbre et sans `invalider()`. Aujourd'hui seul `pnj_combat` le fait (grep `remove_from_group` sur « ennemis » et « cibles_combat » :
  `pnj_combat.gd:134,136` seulement). Une autre bascule de groupe à l'exécution passe ailleurs : `cache_persos.gd:324` (`_restituer`,
  `add_to_group(g)` d'un groupe quelconque). Elle n'est couverte que par le nombre de membres. La règle « appeler invalider() » n'est
  écrite que dans un commentaire : rien ne l'impose (pas d'assert, pas de test de garde comme celui du lot J sur `journal.append(`).
  Certitude : probable que c'est sûr aujourd'hui, risque de régression future.
- `_sur_noeud` est appelé en GDScript pour CHAQUE ajout ou retrait de nœud de l'arbre : ~36 k appels au chargement (18 k nœuds), et à
  chaque morceau chargé ou déchargé une fois le streaming en place. Ce coût n'a pas été mesuré (LOT_R §5 le reconnaît). Probablement
  1-3 ms par millier de nœuds en debug. Mesure à faire au premier lot de streaming.

### P2-4. Lot D : le test « dans le cadre » porte sur la BOURSE, mais c'est le RAGDOLL qui est libéré
- `butin.gd:256-262` teste `b.global_position` (la bourse, posée au point de la mort). `retirer_depouille` libère `b.corps_lie`, le
  draugr ou ragdoll lui-même (`butin.gd:314-316`, `draugr.gd:1646`). Un ragdoll qui a glissé sur une pente, été projeté par un sort de
  l'esprit ou une explosion (`degats_projection`), ou plus généralement qui s'est éloigné de plus de ~1,2 m de sa bourse (marge des
  4 points, `butin.gd:287`) peut être dans le champ alors que sa bourse ne l'est pas. Il disparaît alors sous les yeux du joueur,
  après 10 s (âge max) ou 180 s (loin). Certitude : probable ; je n'ai pas vérifié si un ragdoll mort peut encore être poussé loin.
  Protocole : test qui tue un draugr sur une pente forte ou le projette, puis vérifie que le ragdoll n'est jamais retiré tant que l'un
  de ses os est dans le cadre.
- Coût de l'entretien : 1 passage par seconde, 2 parcours du groupe, 5 `is_position_in_frustum` par dépouille et `garantie()`
  (`Inventaire.est_quete` par objet). Avec ≤ 40 dépouilles c'est négligeable (certain par lecture), mais rien n'a été mesuré. Le
  tri `sort_custom` avec lambda n'a lieu qu'au-delà de 30 dépouilles.

### P2-5. Lot D : « FPS : pas de comparaison possible » est honnête ; le critère ennemis50 reste en échec
- LOT_D §4 : `ennemis50` ÉCHOUE après correction (+9,6 % de nœuds au 2e nettoyage), et c'est attribué à la règle « jamais dans le
  cadre / < 180 s ». C'est plausible, mais rien ne le démontre : il manque une passe où le joueur se retourne puis attend 180 s, pour
  voir le nombre de nœuds redescendre. À faire, sinon la borne mémoire n'est prouvée que sur le scénario d'accumulation.

---

## P3 — mineur, ou ce qui tient

### P3-1. Lot G : la frontière 110 / 120 m est bien invisible (certain par lecture)
- `camera.far = 90` (`joueur.gd:182`, `camera_tp.gd:37`), brouillard plein au plus à `FIN_MAX` = 75 m (`cycle.gd:59`,
  `fin_brume` ≤ 60 × 1,25), caméra au plus ~2,6 m derrière la tête : rien au-delà de ~93 m de la distance au joueur. La carte a son
  propre monde (`onglet_carte.gd:165`, far 2000 m sans effet sur les draugrs). Les ombres (62 m) et la neige ne voient pas plus loin.
- Corps gelé, collision gardée : un `CharacterBody3D` immobile est un corps cinématique sans paires actives, donc un coût Jolt de
  broadphase ~nul. La seule conséquence réelle : il reste un obstacle invisible au-delà de 120 m, que personne ne peut voir. Une flèche
  tirée à l'aveugle le dégèle (`recevoir_coup`), ce qui est voulu.
- Réveil en rafale : tous les draugrs d'un camp passent sous 110 m dans la même passe et sont dégelés dans la même image. Ils sont
  calmes (garde ou sommeil), donc peu coûteux ; c'est le même coût qu'avant le lot.
- Coop, hôte sous terre : `passe()` sort tôt (`gel_distance.gd:39`), donc un invité resté dehors ne dégèle rien. Ce n'est pas une
  régression : `_geler_exterieur` gelait déjà tout le dehors. Mais le problème est réel en coop (à vérifier à 2 instances).
- Téléportation : ≤ 0,25 s d'invisibilité, documentée.

### P3-2. Lot J : la purge ne peut pas retirer un matériau encore utilisé (certain par lecture)
- Un `WeakRef` ne meurt que quand plus aucune référence forte n'existe : un matériau posé sur un maillage, un nœud ou dans
  `Palette._cache` reste vivant. Aucun matériau n'est tenu seulement par son RID (grep des API `RenderingServer.*material*` : rien).
  `cycle._exclure_neige` lit `rang()` avant `materiaux_depuis()` (`cycle.gd:312-314`) : une inscription faite entre les deux est vue
  deux fois, sans effet, et jamais manquée.
- Coût : purge O(N) sous verrou, amortie (×2, seuil 4096), négligeable. Reste un appel rare mais O(registre) :
  `materiaux_depuis()` complet dans `cache_persos._etat` (`cache_persos.gd:252`) et `regler_ps1` (`palette.gd:286`). Il fait un
  `get_ref()` GDScript par entrée, morts compris jusqu'à la purge suivante (jusqu'à ~8 k), là où l'ancien `slice` tournait en C++.
  Probablement 1-3 ms par appel en debug, seulement à l'écriture du cache de persos et à la bascule PS1.
- Course théorique : `WeakRef.get_ref()` sur le fil principal pendant qu'un fil de construction libère le dernier `Ref` du même
  matériau. `init_ref` échoue proprement, mais l'objet peut être en cours de destruction au moment de la lecture. Fenêtre minuscule.
  Certitude : à vérifier ; probablement sans effet en pratique.
- `Bornes.noter` (`bornes.gd:11-14`) fait `pop_front` sur un `Array`, en O(maxi) avec recopie de Variants. Au plafond de 1000
  (`LanceurSorts.journal`, une entrée par coup de rayon continu), cela fait environ 10-20 µs par ajout. C'est négligeable ; un anneau
  indexé serait en O(1).

### P3-3. Lot L : coût nul en jeu normal (certain)
- `construit()` lit un booléen statique, une vingtaine de fois dans `_ready` seulement. L'empreinte du monde complet est identique
  octet pour octet (md5 `7fdff0c7…`, LOT_L §3). Les gardes `!= null` ajoutées dans les chemins par image sont négligeables.
- À noter côté mesure : les 13 tests passés en monde léger ne doivent plus servir de repère de temps ni de mémoire, puisqu'ils ne
  bâtissent plus le monde complet.
- Bug de test seulement : `_geler_exterieur` construit `[tertre, tertre.crypte, …]` (`monde.gd:1300`) sans garde. En
  `--monde=leger --construire=grotte` sans `tertre`, entrer sous terre plantera (« Invalid access … on null »). Aucun effet en jeu
  normal.

---

## Validité des chiffres annoncés

| Chiffre | Source | Verdict | Pourquoi |
|---|---|---|---|
| « physique −9 à −16 % par pas » (R) | LOT_R §3, JOURNAL:39 | **Non opposable** (seul le signe est sûr) | 1 passe, 4-10 Godot étrangers, spirale non figée, médiane ÷ moyenne à N=20, bruit ±25-40 % > effet |
| « ligne de vue 259 → 45 µs, ne dépend plus de N » (R) | rows.json | Rapport plausible, **« indépendant de N » faux** | +70 % de 18 à 219 ennemis après correction |
| « Jolt ~14 ms par pas à 200 » (R) | LOT_R §3.1, JOURNAL:39 | **Faux tel que calculé** | maximum par seconde − moyenne par pas ; `moteur` négatif dans rows.json |
| « move_and_slide en foule 35-40 % » (R) | LOT_R §3.1 | **Cause non établie** | coût identique à 20 et 200, pas de référence à N=0 (`mas` null) |
| « plafond de 8 pas dès ~45 draugrs » | LOT_R §3.1 | Vrai sur CETTE machine chargée | défaut moteur ; 3,3-3,8 pas dès 20 draugrs dans les mêmes données |
| « pente < 2 % » (G) | LOT_G | **Sous la résolution** ; « < 10 % » de justesse | bruit ±0,4-0,5 ms entre paliers ; scénario tout gelé par construction |
| « 62,8 → 11,4 ms » (G) | lot_G/d200_*_r1.json | **Rapport ×5,4 reproductible** ; absolu sans valeur | r2 = 34,7 → 6,5 ; headless, sans rendu, 7-10 Godot étrangers |
| « coût du système de gel négligeable » (G) | LOT_G | **Non mesuré** | 0 et 5 draugrs ne l'exercent pas ; « < 1 s » n'est pas un critère |
| « 7,9 FPS à +200 », pente « pire que linéaire » (D) | D_cpu_echelle §3 | Indicatif | 1 passage par palier, éditeur ; la convexité s'explique par le rattrapage des pas, que D signale lui-même |
| « −52 % sur les 13 tests » (L) | JOURNAL:45 | Plausible, hors perf de jeu | temps de test, machine partagée |
| RAM pic 4,34 Go, VRAM ~1 Go | D_banc_reference | Fiable comme ordre de grandeur | mesure du processus Windows, Iris Xe à mémoire partagée (non séparée) |

### Ce qu'il faut pour rendre ces chiffres opposables
1. **Config joueur** : l'exe release (le GDScript debug de l'éditeur fausse les rapports scripts / moteur), une fenêtre réelle, vsync
   coupé, résolution et qualité fixées et notées, au moins 2 machines dont une « modeste » DÉFINIE (CPU, GPU, RAM), en plus de l'Iris Xe.
2. **Un mode banc intégré à l'exe**, puisqu'il refuse `--script` (rc=124). Un argument utilisateur (`--banc=…`) lu par le jeu
   lui-même, qui écrit le même JSON que la sonde.
3. **Une machine au calme** : aucun autre Godot (`autres` = 0 obligatoire, sinon la passe est rejetée), même alimentation et même
   profil d'énergie, cache chaud, mesure après `monde.pret` ET les fonds.
4. **Répétitions** : ≥ 5 par configuration, A/B entrelacés, médiane, écart interquartile et p99 publiés. Un effet n'est retenu que
   s'il dépasse 2 × l'écart interquartile.
5. **Métriques** : temps PAR PAS (sonde remise à zéro à chaque pas), pas par image, `--fixed-fps 60` pour isoler le CPU, puis une
   passe en temps réel pour le ressenti. Ne plus soustraire `TIME_PHYSICS_PROCESS` (maximum par seconde) à une médiane.
6. **Scénarios** : en plus des paliers, une distribution réaliste (draugrs entre 0 et 300 m, dont la bande 90-120 m), une bataille de
   20 / 45 draugrs en combat, et la place du village en fenêtre (le vrai cas qui échoue aujourd'hui).

---

## Ce qui manque encore pour 60 FPS sur une config modeste (diagnostic révisé)

Dans l'ordre d'impact probable :
1. **GPU, ombres** : 14-16 ms à la place sur Iris Xe, dont ~60 % d'ombres (C-13). Ce poste seul consomme presque tout le budget de
   16,7 ms. Aucun lot n'y a touché.
2. **Fil principal en série** (`thread_model=1`) : scripts + physique + rendu CPU ≈ 15 ms à la place. Le choix est volontaire (plantages
   Intel) ; il faut donc réduire chaque terme : `_draw` du HUD ~1,8 ms, mains, squelettes ~4 ms au feu, audio généré échantillon par
   échantillon en GDScript (D-09, jamais chiffré).
3. **Saccades** (1 % bas ~2 FPS en config joueur) : compilations de pipelines, fonds construits après l'arrivée, 1 815 images > 33 ms
   en 300 s. C'est hors de tous les lots.
4. **Rattrapage de la physique** : 8 pas par défaut, sans interpolation ; à borner avant toute bataille.
5. **Foule** (move_and_slide, Jolt) : à mesurer correctement (P1-1, P1-2) avant de décider du calque « acteurs » ou d'une IA à pas réduit.
6. **Montée en charge du monde** : listes O(N_monde) gelés compris (P2-2), streaming (D-02, RAM 4,3 Go pour 240 m).

Le diagnostic des lots tient pour le point 4 et, en ordre de grandeur, pour le point 6. Il ne tient pas pour attribuer le coût de la
foule (points 5 et P1-1/P1-2), et il passe à côté des points 1 à 3, qui expliquent à eux seuls l'écart actuel à 60 FPS.
