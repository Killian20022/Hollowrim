# D — Performance CPU et passage à l'échelle (agent D, 2026-12-03)

Branche `audit/avant_carte_1203` (6fe6c391), lecture seule du jeu. Mesures : `technical_audit/mesures/`, outils neufs :
`technical_audit/outils/sonde_echelle.gd` (sonde CPU/mémoire/multiplication de contenu), `lancer_sondes.sh`, `resume_banc.py`.
Banc de référence détaillé : `D_banc_reference.md`. Machine : WSL 7 Go / Windows, 8 fils, Iris Xe partagé (GPU et temps
d'image bruités ; un seul Godot à la fois pendant les mesures, aucun autre agent ne lançait Godot).

(Sections 1 et 3-4 : mesures finales de la chaîne C ci-dessous, banc D finalisé le 2026-12-03.)

## 2. Audit CPU (lecture de code)

### 2.1 `_process` / `_physics_process`

166 fichiers de `scripts/` déclarent `_process` et/ou `_physics_process` (+ `_process_modification` des modificateurs de squelette).
Nombre d'instances ACTIVES mesuré au témoin, monde chargé (inventaire de `sonde_echelle.gd --inventaire`, §1.4) — le tableau ci-dessous
classe les familles par coût :

| famille | scripts | instances | fréquence | coût / croissance |
|---|---|---|---|---|
| PNJ du village | villageois.gd, garde_village.gd (+ Haldor) | 18 + 14 (+1) | physique 60 Hz, « étalé » 1 pas / PAS_ETALE au loin | ~2,5-3 ms/pas avant opti (doc OPTI 11-20), move_and_slide 74-97 µs ; **linéaire en PNJ** |
| squelettes animés | AnimationPlayer/Tree, SkeletonModifier3D (PiedsAuSol, tête, ressorts) | ~88 squelettes | chaque image (AnimLod : 1/2-1/4 hors champ / loin) | ~4 ms/image au feu (doc OPTI) ; linéaire en persos visibles |
| ennemis | draugr.gd, ennemi_base.gd (troll, mage), bete_quat.gd | 5 surface + 36 crypte + grotte + faune ≤ 9 | physique 60 Hz | surface JAMAIS gelée ; crypte/grotte gelées par SalleActive ; faune gelée > 90 m |
| horloges globales | vie.gd (2 Hz), gardes_village.gd, crime.gd (4 Hz + 2 Hz), faune.gd (PAS), musique.gd (10 Hz), hud_combat (5 Hz), camera_tp (2 Hz) | 1 chacune | périodique | **balayages O(N monde)** des groupes « ennemis » / « villageois » |
| AnimLod | anim_lod.gd | 1 (liste de tous les PNJ inscrits) | chaque image | O(PNJ inscrits) par image, même endormis/gelés |
| décor interactif | cassable.gd (`_process` permanent : veille PERIODE), objets_vivants.gd, casse_objets.gd | N cassables | chaque image (accumulateur) | **un appel GDScript par cassable et par image** même au repos |
| joueur | joueur.gd, mains.gd, corps_joueur.gd, camera_tp.gd, hud.gd/_draw, hud_combat/_draw | 1 | chaque image | ~3-4 ms constants (mains 0,7-0,9, HUD _draw ~1,8, joueur 0,6/pas) : **constant** |
| son du monde | monde._remplir_audio (monde.gd:2034-2077) | 1 | chaque image, 22 050 échantillons/s en GDScript | constant ; boucle par échantillon (randf, clamps) — voir D-09 |

### 2.2 Recherches de nœuds et listes d'exclusion reconstruites

Motif systémique (26 appels `get_nodes_in_group("ennemis")` dans 17 fichiers) : **chaque rayon de vue, chaque pas d'un projectile, chaque
rayon de sang reconstruit une liste d'exclusion contenant TOUS les ennemis du monde** (crypte et grotte comprises) :
`draugr.gd:462-471` (`_ligne_de_vue`, 5 Hz par ennemi en patrouille/traque), `combat/ennemi_base.gd:306-313` et `:333-341`
(`_ligne_de_vue_vers`, `_libre`), `projectile.gd:390-395` (chaque pas de physique de chaque flèche ennemie),
`magie/projectile_sort.gd:91-95` (groupes « ennemis » + « cibles_combat » à chaque pas), `combat/sang.gd:264-268` (`_exclus`, chaque
rayon de sol des gouttes), `fx/pixel_critters.gd:240`, `camera_tp.gd:63-66` (bras de caméra : exclusions de tous les ennemis ET
villageois toutes les 0,5 s, puis le SpringArm teste cette liste à chaque image), `combat/rivalites.gd:47` (inactif : Factions.ACTIVES=false).
Coût = O(N ennemis du monde) par rayon → **O(ennemis actifs × N monde) par seconde**, quadratique quand le contenu augmente.
Vivants, les ennemis sont sur le calque 1 par défaut, comme le décor (aucun `collision_layer` posé ; mis à 0 seulement à la mort :
draugr.gd:1483, ennemi_base.gd:580, bete_quat.gd:394) : la correction de fond est un calque « acteurs » dédié et des rayons qui
l'excluent par `collision_mask`, au lieu d'une liste de RID reconstruite ; à défaut, une liste d'exclusion mise en cache (invalidée à
l'ajout/retrait d'un ennemi) ou limitée aux ennemis de la cellule.

Autres balayages O(monde) périodiques : vie.gd:139 `_menaces()` (2 Hz, tous les ennemis), hud_combat.gd:166 (5 Hz), musique.gd:70
(10 Hz), hud.gd:603 (boussole : tous les ennemis à chaque `_draw`), hud.gd:547 (`_ennemi_vise`), crime.gd:1128 (`_ronde_monde`, 2 Hz,
tous les villageois), effets_sol.gd:118 (2 s). One-shot mais O(nœuds du monde) : monde.gd:1281 `_geler_exterieur` →
`find_children("*", "Node3D", true)` sur tout le monde (~18-19 k nœuds) à chaque entrée/sortie de crypte/grotte.

### 2.3 Rayons et requêtes de forme par image
- projectile.gd:390 / projectile_sort.gd:101 : un `intersect_ray` par projectile et par pas (+ exclusions ci-dessus).
- combat/suivi_lancer.gd:46-68 : arme lancée : `find_children("*","CollisionShape3D")` + `find_children("*","PhysicalBone3D", true)`
  pour chaque ennemi traversé + `PhysicsShapeQueryParameters3D.new()` par forme, **à chaque pas de physique** pendant le vol.
- combat/gouttes_sang.gd:184, piege.gd:85-90 : rayons par image (bornés par le nombre de gouttes/pièges actifs).
- PiedsAuSol (IK des pieds) : 2 rayons par PNJ en LOD 0 (< 22 m) — borné par AnimLod (désactivé > 10-12 m).

### 2.4 Entités lointaines jamais gelées
- **Draugrs de surface** (`monde.gd:1365-1381`, 5 aujourd'hui) : `draugr.gd:591` tourne à 60 Hz à n'importe quelle distance ; le gel
  (`geler()`, draugr.gd:535) n'est appelé que par SalleActive (crypte, grotte) et `_geler_exterieur` (joueur sous terre). Un dormeur coûte
  peu (pas de move_and_slide grâce à IMMO_PERIODE, draugr.gd:933-940) mais son squelette, son AnimationPlayer et son rendu restent actifs.
- **Villageois éveillés en LOD 2 (> 90 m)** : `villageois.gd:1052-1064` les CACHE seulement (visible=false) ; leur IA physique continue
  (le mode « étalé » ne s'applique qu'au LOD 1 ou à l'immobile). Les gardes, eux, sont gelés (`garde_village.gd:215`). Incohérence.
- Faune : bien gérée (apparitions autour des joueurs, plafond 9, gel > 90 m : faune.gd) — c'est le seul système déjà « en bulle ».

### 2.5 Instanciations par image
Aucune instanciation de scène par image en régime établi trouvée dans les `_process` (scan automatique) ; les créations sont
événementielles (sorts, sang, éclats : casse_objets.gd gère un pool/vie limitée). `PhysicsShapeQueryParameters3D.new()` par pas
(suivi_lancer.gd:68) et `Array.duplicate()` par pas (projectile.gd:391, projectile_sort.gd:92, crime.gd:1058) : allocations
mineures mais par image.

### 2.6 Traitements synchrones au démarrage
`monde.gd:104-289` : TOUT le monde (terrain 16 morceaux + collisions trimesh, 1500 sapins / 900 buissons / 160 rochers en MultiMesh,
village + intérieurs, eau, PNJ, crypte complète, grotte complète, props) est bâti avant de rendre la main ; `_souffle()` ne fait que
rendre une image entre les étapes (chargement étalé). Mesures : voir §1.3. Le coût est **linéaire en contenu total du monde**, sans
aucune notion de zone : à 1 km² tout serait bâti au lancement.

## 3. Échelle : +0 / 5 / 20 / 45 / 200 draugrs de surface (mesuré)

Sonde `sonde_echelle.gd --lieu=temoin --duree=20 --extra-draugrs=N` (monde.creer_draugr, moitié endormis, moitié en garde, positions réparties ; attend monde.pret + fonds ; jsons `mesures/propres/echelle_d*.json`). **Tourne dans l'ÉDITEUR (build debug) : l'exe exporté refuse `--script` (essai : rc=124, 600 s sans JSON). Seules les comparaisons relatives entre paliers valent, pas les valeurs absolues** ; le GPU Iris Xe partagé est bruité et un seul passage par palier (pas de répétition).

| draugrs en plus | FPS moy | 1 % bas | temps d'image moy (1000/FPS) | scripts process ms | scripts physique ms | nœuds | GPU ms |
|---|---|---|---|---|---|---|---|
| 0 | 38,9 | 19,3 | 25,7 | 5,33 | 2,96 | 18 199 | 11,0 |
| 5 | 41,3 | 20,2 | 24,2 | 4,98 | 2,73 | 18 423 | 10,2 |
| 20 | 35,4 | 18,2 | 28,2 | 5,63 | 4,28 | 19 090 | 10,3 |
| 45 | 26,8 | 14,6 | 37,3 | 7,52 | 6,41 | 20 193 | 11,2 |
| 200 | 7,9 | 5,2 | 126,6 | 24,90 | 52,15 | 27 037 | 23,3 |

Forme de la courbe, ms ajoutées PAR draugr entre paliers (pente locale) :

| palier | Δ image ms/draugr | Δ scripts process ms/draugr | Δ scripts physique ms/draugr |
|---|---|---|---|
| 0 → 5 | −0,30 (bruit) | −0,07 (bruit) | −0,05 (bruit) |
| 5 → 20 | +0,27 | +0,04 | +0,10 |
| 20 → 45 | +0,36 | +0,08 | +0,09 |
| 45 → 200 | +0,58 | +0,11 | +0,30 |

Lecture : de 5 à 45 la montée est à peu près linéaire (≈ 0,09-0,10 ms de physique par draugr) ; de 45 à 200 la pente de la physique est **×3 plus forte (0,30 ms/draugr)** et celle de l'image ×1,6-2 : **pire que linéaire**. Un ajustement quadratique sur les paliers 0/45/200 (indicatif, 3 points) donne physique ≈ 2,96 + 0,028·n + 0,00109·n² et image ≈ 25,7 + 0,186·n + 0,00159·n² ms. Le coût rendu (CPU rendu 3,5 → 3,8 ms, appels 791 → 960) bouge peu ; le GPU double à 200 (squelettes visibles). Le premier palier (0 → 5) est dans le bruit : les 5 draugrs actuels ne se voient pas à cette échelle.
Prudence : à 8 FPS la physique tourne à 60 Hz avec plusieurs pas par image (plafond du moteur) ; le « scripts physique ms » de la sonde est ramené à l'image et peut cumuler plusieurs pas, ce qui amplifie la convexité au palier 200 (spirale de la mort de la physique, pas seulement le coût par draugr). Les rayons de vue ne l'expliquent qu'en partie (micro-mesures, éditeur) :

| draugrs en plus | ennemis dans le groupe | liste d'exclusion µs | ligne de vue draugr µs | tick Vie µs |
|---|---|---|---|---|
| 0 | 18 | 14,5 | 37,7 | 517 |
| 5 | 23 | 11,5 | 22,9 | 269 |
| 20 | 38 | 29,4 | 54,0 | 501 |
| 45 | 63 | 47,5 | 51,2 | 504 |
| 200 | 218 | 72,3 | 110,2 | 1 326 |

Le coût par rayon croît bien avec N (D-01 confirmé, ~linéaire : 72 µs d'exclusion pour 218 ennemis), mais à 200 draugrs à 5 Hz ≈ 1 000 rayons/s × ~110 µs ≈ 0,11 s CPU par seconde, soit ≈ 11 % d'un cœur et ~15 % de l'image en physique de 52 ms. **La majeure partie de la dérive quadratique reste non identifiée** (pistes non mesurées : collisions draugr-draugr sur le même calque 1, move_and_slide, AnimationPlayer/squelettes, balayages O(N) de vie/AnimLod). À ne pas présenter comme prouvé.

Parcours : `route_300s` (marche 300 s, éditeur) : 43,6 FPS, 1 % bas 14,1, p99 57,8 ms, 1 815 images > 33 ms, scripts process 5,3 / physique 1,3 ms, GPU 9,5 ms, appels 517 : pas de dérive visible en 5 min mais la route n'a pas traversé la place de façon soutenue (non établi) ; pas de fuite de nœuds analysée ici.

## 4. Extrapolation 1 km² (×17) et 5 km² (×87) — SI le contenu suivait la surface, sans gel ni streaming

Base : surface actuelle ≈ 240 m de côté (57 600 m²) ; 1 km² = ×17,4 ; 5 km² = ×87. Seul le contenu **draugr** a été mesuré en échelle ; les autres familles (villageois, cassables, squelettes, arbres) s'ajouteraient et ne sont pas chiffrées ici. Hypothèse : 5 draugrs de surface actuels ×17 ≈ 85 (+80) ; ×87 ≈ 435 (+430) ; tous éveillés, aucun gel. Extrapolations hors du domaine mesuré (n ≤ 200), éditeur, **ordres de grandeur seulement** :

| échelle | draugrs en plus | image ms (linéaire 0→200 / quadratique) | FPS éditeur correspondants | physique ms (linéaire / quadratique) |
|---|---|---|---|---|
| actuel | 0 | 25,7 | 39 | 3,0 |
| ×17 | +80 | 45 / 51 | 22 / 20 | 22,6 / 12,1 |
| ×87 | +430 | 151 (linéaire seul, borne basse) / 400 | 6,6 / 2,5 | 109 / 216 |

(Linéaire : pente moyenne 0→200 de 0,50 ms d'image et 0,246 ms de physique par draugr.) Résultat : à 1 km² les draugrs seuls amèneraient le banc éditeur vers ~20 FPS (déjà sous le seuil de jeu), à 5 km² vers 3-7 FPS — avant d'ajouter les PNJ, décors et le chargement. Hors CPU : les nœuds suivent à ≈ +44 par draugr (27 037 − 18 199 pour 200) ; le monde entier est bâti au lancement (D-02) : 18,2 k nœuds, pic RAM processus exe 4,34 Go, chargement 51-53 s jusqu'à `pret` pour 240 m. Linéaire sur ×17 : > 300 k nœuds et ~dizaines de Go : **impossible sans streaming** sur une machine à 7 Go.

Ce que changent les corrections :
- **D-03 (gel par distance)** : le coût CPU ne dépend plus que des entités dans la bulle active (de l'ordre de la mesure à 0-45 draugrs, soit 4-7 ms de physique), plus le coût résiduel des gelés (nœuds, mémoire, balayages O(N) d'index). C'est le levier principal : ramène la courbe de quadratique en N total à ~linéaire en N actif. Il ne résout ni les nœuds (+44 par draugr) ni le chargement/RAM.
- **D-01 (calque acteurs)** : supprime le facteur N de chaque rayon (72 µs → ~constante, estimé de l'ordre de 14 µs mesuré avec 18 ennemis). Gain réel mais modéré seul (~10-15 % de la physique à 200 d'après le calcul ci-dessus) ; important surtout pour éviter que les rayons repartent en O(N²) si le contenu actif augmente. Gain non mesuré après correction.
- Les deux ne remplacent pas le streaming par cellules (D-02) : sans lui, chargement et RAM bloquent avant le CPU.

## 5. A/B `--render-thread separate` (éditeur, place 12 h, `ab_place_*`, 2 répétitions entrelacées)

| config | FPS r1 | FPS r2 | 1 % bas r1 / r2 | scripts process ms r1 / r2 | GPU ms r1 / r2 |
|---|---|---|---|---|---|
| défaut | 18,2 | 17,4 | 9,7 / 7,2 | 17,6 / 16,2 | 23,9 / 22,7 |
| séparé | 16,9 | 22,3 | 10,6 / 11,7 | 22,3 / 10,0 | 26,2 / 22,6 |

Moyennes : 17,8 contre 19,6 FPS (+10 %). Mais le signe s'inverse d'une répétition à l'autre (−7 % puis +28 %) et l'écart entre répétitions de la config séparée (5,4 FPS) dépasse la différence entre configs. **Verdict : NON CONCLUANT** (bruit Iris Xe / machine ; éditeur seulement ; place = zone encore en démarrage de fonds). Cohérent avec la décision volontaire thread_model=1 (docs/COMPAT_GPU.md §10, plantages Intel dans les fils) ; ne motive pas de changement. Un A/B concluant demanderait ≥ 5 répétitions sur l'exe, ce que l'exe ne permet pas pour les sondes.

Sondes « propres » (éditeur, sans biais de banc outil) : témoin 12 h outil 21,5 FPS / joueur 25,7 ; place 12 h outil 13,5 / joueur 13,6. L'écart outil/joueur est dans le bruit à la place ; au témoin +20 % en faveur du joueur, non significatif (une répétition). **Incohérence à noter** : le témoin éditeur « propre » (21,5-25,7 FPS, GPU 25-36 ms) est très inférieur au palier d0 de l'échelle (38,9 FPS, GPU 11 ms) qui est pourtant le même lieu : les deux séries ne sont pas comparables entre elles (machine plus chargée à ce moment-là, ou réglages différents ; non élucidé). Les comparaisons ne valent qu'au sein d'une série.

## 6. Constats (format abrégé)
- D-01 | P1 | draugr.gd:462-471, ennemi_base.gd:306-341, projectile.gd:390-395, projectile_sort.gd:91-95, sang.gd:264-268, camera_tp.gd:63-66 | liste d'exclusion de TOUS les ennemis reconstruite par rayon | MESURÉ : 14 µs (18 ennemis) → 72 µs (218) par liste | O(N) par rayon, O(n²) au total ; explique ~10-15 % du coût physique à 200, pas la totalité | calque « acteurs » + collision_mask.
- D-02 | P1 | monde.gd:104-289 | monde entier bâti au démarrage | exe : 18,1 s moteur+scène avant _ready puis _ready 33-35 s (pret à 51-53 s, fonds 75-82 s) ; RAM processus pic 4,34 Go | linéaire : ×17 ingérable sans streaming | cellules chargées/déchargées autour des joueurs.
- D-03 | P1 | monde.gd:1365, draugr.gd:591 ; villageois.gd:1052-1064 | draugrs de surface jamais gelés ; villageois LOD 2 seulement cachés | MESURÉ : 0,09 → 0,30 ms de physique par draugr (5-45 puis 45-200) | pire que linéaire | gel par distance (comme faune.gd / garde_village.gd:215).
- D-04 | P2 | vie.gd:139, hud_combat.gd:166, musique.gd:70, hud.gd:603, crime.gd:1128, monde.gd:1281 | balayages périodiques O(monde), find_children sur ~19 k nœuds | tick Vie 517 µs → 1 326 µs à 200 draugrs (2 Hz : négligeable aujourd'hui) | linéaire | index spatial / listes par zone.
- D-05 | P2 | banc_fps.gd:86-101, ecran_titre.gd:85 | banc outil mesure pendant la construction de la grotte et des ennemis | gels 4-5 s place, 53-60 pipelines compilés par mesure | faux diagnostics | attendre monde.pret + fonds (fait dans sonde_echelle.gd).
- D-09 | P3 | monde.gd:2034-2077 | audio généré par échantillon en GDScript | — | constant | AudioStreamGenerator en C++/flux préenregistré.

## 7. Notes /100 (jugement argumenté, étayé par les mesures ci-dessus ; subjectif)
- **Performances CPU : 55/100.** Exe au témoin : scripts process ≈ 5 ms + physique ≈ 1,8 ms + rendu CPU ≈ 3 ms (≈ 10 ms sur ~22 ms d'image) : le CPU tient à 240 m avec 5 draugrs ; mais 1 % bas ≈ 12 FPS, 20-30 FPS à la place (GPU 15 ms), et surface jamais gelée, horloges O(N). Plafond lié aussi au GPU Iris Xe.
- **Évolutivité : 30/100.** Courbe mesurée plus que linéaire (0,09 → 0,30 ms/draugr), 7,9 FPS à +200 ; balayages O(monde) et listes d'exclusion O(N) partout ; seule la faune est déjà « en bulle ». Corrigeable (D-01, D-03) mais non fait.
- **Capacité 1 km² : 15/100.** Monde entier bâti au lancement (51-53 s pour 240 m), RAM processus 3,6 Go en régime et pic 4,34 Go sur une machine 7 Go, ~18 k nœuds → > 300 k à ×17 ; le CPU seul donnerait ~20 FPS éditeur avec les seuls draugrs. Exige streaming par cellules + gel par distance + calque acteurs avant toute extension.
Limites : éditeur (debug), GPU partagé bruité, un passage par palier, extrapolation hors domaine ; les notes engagent l'estimateur, pas la mesure.
