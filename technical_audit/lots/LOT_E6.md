# Lot E6 — les 5 échecs ouverts de la suite STRICT=1 (suite 7c09 du 2026-12-04)

Branche `audit/fix_e6_echecs` (worktree `Jeux/nordique_lotR`), partie de `audit/integ_e` (65b0f31b). Godot 4.7.2 headless uniquement,
`--fixed-fps 60`, toujours avec `-- --nouvelle` (sauvegarde de test du worktree ; `user://sauvegarde.json` jamais touchée). Machine très
chargée (autres agents + une suite) : aucun Godot d'autrui arrêté. Sondes de diagnostic (`outils/diag_e6_*.gd`) écrites, lancées puis
supprimées, jamais commitées. Journaux : `/tmp/e6/` (avant : `/tmp/e6/avant/`, après : `/tmp/e6/apres/`).

Aucune animation de coup retouchée, aucun seuil de test changé.

| Test | Cause | Décision | Avant | Après |
|---|---|---|---|---|
| test_shaders_sans_discard | 4 discards ajoutés volontairement (feu v2, voile, orbe) dans des shaders TRANSPARENTS, liste non mise à jour | liste de référence complétée (b0981e76) | ECHECS : 4 | ECHECS : 0 |
| test_coups_tps | mesure du cou périmée dans le TEST (accroche créée et lue dans la même image) depuis le corps JoueurBase | test corrigé (6a1241b1) | ECHEC (repos +0,05 m) | OK (repos -0,11 m) |
| test_combat_epee | clip coup_t6 recadré les 26-27/11 : le plat mène au coup 3 (fil 70° -> 59° -> 31°) | **laissé ouvert** (coup capturé : pas de retouche) | ECHEC | ECHEC (inchangé) |
| test_arme_deux_mains | c2_a « tranchant qui mène » (c6361fec) : la lame ne passe plus devant le réticule ; + 2e défaut trouvé (Cœur de braise, sprint) | **laissé ouvert** | ECHEC | ECHEC (inchangé) |
| test_crypte_combat | les 2 ERROR = « Parameter "material" is null » (rendu factice), déjà en liste blanche (Lot V, 8d4b6fc5) ; l'échec de la suite 7c09 est un seuil de TEMPS sous charge | rien à corriger dans le jeu ; fragilité du test documentée | ECHEC (suite 7c09) | OK seul, 2 lancements (24,6 ms puis 19,5 ms), voir §5 |

## 1. test_shaders_sans_discard — test (liste de référence) en retard sur des changements voulus

Journal 7c09 : 4 ÉCHEC = `feu_v2_corps` (3, autorisé 0), `feu_v2_roussi` (1, 0), `magie_voile` (2, 1), `orbe_esprit` (1, 0).
- Origine (`git log -S discard`) : 08205e44 et 2c697428 (feu v2, 24-25/11), 746f4380 (26/11, voile d'enchantement coupé à la naissance de
  la lame : nouveau `discard` hors lame), d81d4bed (24/11, orbe de l'esprit). Changements voulus, postérieurs à la liste.
- Les quatre shaders sont transparents (`blend_mix` / `blend_add` / `blend_premul_alpha`, `depth_draw_never`) et dessinent des effets
  locaux, jamais une surface plein écran. La règle du test (docs/BANC_PERF.md §4) vise le test de profondeur précoce des surfaces
  OPAQUES ; dans la passe transparente le discard évite le mélange. Même décision déjà prise par 23d9ddd5 et f6df1de9 (météo v2, PixelFX).
- Correction : les 4 entrées ajoutées UNE À UNE dans `outils/banc_perf_reference.json` (pas de `--maj` global, qui aurait accepté tout le
  reste sans relecture). Le test reste une barrière pour tout autre fichier.
- Preuve : avant ECHECS : 4 (`/tmp/e6/avant/test_shaders_sans_discard.log`), après ECHECS : 0.

## 2. test_coups_tps — « torche levée pendant les coups » : défaut du TEST

Journal : `main gauche (torche) sous le cou : 0.05 m au repos, au plus bas -0.17 m`, seuil : chute < 0,15 m.
Anciens journaux (worktrees `nordique`, `nordique_integ_lot2`, 4-23/11) : `-0.12 m au repos, -0.18 m` → OK. Le minimum pendant les coups
n'a pas bougé ; c'est la valeur au REPOS qui a monté de 17 cm.
- `--heros-ancien` (ancien corps HerosSkarnholt, option de 9039de69) : `-0.12 / -0.18` → OK. Le changement vient du corps JoueurBase
  (9039de69, 26/11).
- Sonde image par image (cou, bassin, main en absolu dans le repère du joueur) :
  - JoueurBase : repos cou **1,247 m**, main 1,29 m ; image suivante (geste à 21 %) cou **1,40 m**, bassin 0,71 inchangé, main 1,29 inchangée.
  - ancien héros : repos cou 1,297 m → 1,30 m, aucun saut.
  Un cou qui « monte » de 15 cm sans que le bassin bouge est impossible : c'est la lecture qui est fausse. `_cou_local()` du test cherche une
  BoneAttachment3D `neck_01` ; l'ancien héros en avait une, JoueurBase non : le test la crée et lit sa `global_position` dans la même image,
  avant toute mise à jour par le squelette (valeur périmée).
- Correction du test (6a1241b1) : l'accroche est créée dans `_reset()` avant les 0,6 s d'attente, la mesure du repos lit une accroche à jour.
  Seuil inchangé. Résultat : `-0.11 m au repos, -0.17 m` → OK ; test_coups_tps entier OK.
- Le jeu n'est pas en faute : pendant les coups la main gauche est au même endroit avec les deux corps (-0,12 à -0,17 m sous le cou).
- Limite : je n'ai pas réussi à provoquer un vrai échec de ce contrôle (forcer `poids_bras_gauche_occupe = 1` ne change rien : CorpsMainsTps
  repose le bras de la torche après CorpsCoupsTps). Il reste sensible seulement aux mouvements du buste.

## 3. test_combat_epee — coup 3 : le plat mène (fil moyen 31°, seuil 70°) — LAISSÉ OUVERT

Mesure du test : angle entre la normale du plat (+Z de la lame ; +X = tranchant, `ProfilsAnimation.transform_pose`) et le déplacement du
milieu de lame pendant la frappe ; 90° = le tranchant mène. Les coups 1 et 2 passent avec la même mesure (74°, 82°) : l'axe est le bon.
Bisection sur `assets/animations/bras_epee.tres` seul (reste du code à HEAD) :

| bras_epee.tres de | coup 3 : fil moyen | trajet du milieu de lame (écran) |
|---|---|---|
| 3e41dee9^ (= e154bc78, 30/10) | **70°** OK (à la limite) | (1.09, -0.47) -> (-0.79, -0.34) |
| 3e41dee9 (27/11, « main visible tout le long du coup 3 » : rotation rigide du bras 12 -> 48°, amplitude 0,55 -> 0,3) | 59° ECHEC | (0.6, 0.2) -> (-0.65, 0.4) |
| d0fb4f9a (27/11, « lame couchée pendant la frappe, plus d'essuie-glace » : repère de main de la retarget changé) = HEAD | 31° ECHEC | (0.2, 0.07) -> (-1.09, 0.22) |

Les deux commits répondaient à des retours utilisateur (exe 8 : main hors champ, lame en essuie-glace) et annonçaient « tests ciblés
identiques à la base » : test_combat_epee n'était pas dans leurs tests ciblés. Le défaut est donc réel dans le JEU : au coup 3, la lame
couchée frappe surtout du plat. Le seuil n'est pas en cause (70° = valeur des coups 1, 2 et de l'estoc ; le coup 3 l'atteignait).
**Non corrigé** : c'est un coup capturé (UAL2 retargeté, poignet verrouillé) ; aucune retouche à la main. Solution proposée :
régénérer coup_t6 par la chaîne (`sources_blender/scripts/gestes_bras_epee.py`) avec la clé `tranchant=(t0, t1, rampe)` + `theta_max` de
`anim_bras_epee.creer_action_mixamo` (`_thetas_tranchant`, déjà utilisée pour la claymore en c6361fec : torsion de l'avant-bras sur son axe,
poignet verrouillé intact), en gardant le cadrage de 3e41dee9 et la lame couchée de d0fb4f9a ; critères : fil ≥ 70°, main visible
(`outils/mesure_main_combo.gd`), angle écran de la lame +34..+41°. À montrer à l'utilisateur avant fusion (visible, coup d'arme).

## 4. test_arme_deux_mains — LAISSÉ OUVERT (deux défauts du jeu)

### 4.1 c2_a (coup 1, diagonale) ne touche pas le mannequin à 1,7 m (claymore, claymore longue, Cœur de braise)
Journaux : OK le 2026-11-04 et le 2026-11-09 (dégâts 20), ECHEC depuis (journal du 23/11 compris). Bisection sur
`assets/animations/bras_2mains.tres` seul, code à HEAD :

| bras_2mains.tres de | c2_a à 1,7 m |
|---|---|
| 9275b1b7^ (avant claymore v4) | touche (20) |
| 21d60f06 (claymore v6 2/n) | touche (20) |
| 4f8f2aa9 (12/11) | touche (20) |
| **c6361fec** (13/11, « tranchant qui mène, coups 1 et 2 », torsion de l'avant-bras jusqu'à -78°) | **0 touche** |
| HEAD | 0 touche |

Cause (sonde, position ÉCRAN de la lame pendant la frappe c2_a, mannequin au centre, x = 0) : avant c6361fec le milieu de lame passe de
x = +0,24 à -0,28 et la pointe de +0,42 à -0,28 (la lame traverse le réticule) ; depuis, le milieu va de -1,00 à -0,46 et la pointe de -4,6
à -0,52 : toute la lame reste dans la moitié GAUCHE de l'écran. Le tracé (`mains._points_jeu`, cohérent avec l'image) ne peut donc pas
toucher une cible en face. La torsion « tranchant qui mène » a tourné le plan de la lame vers la gauche ; l'exigence de 1a3e41f3 (« la lame
balaie le réticule, les coups touchent ») est perdue. Conséquence aussi : « coup léger plus fort qu'à l'épée » (0 > 14) échoue.
**Non corrigé** (coup capturé). Proposition : régénérer c2_a par `gestes_2mains.py -- --godot` avec, en plus de `tranchant`, la contrainte
`arc` guidé des coups v6 qui fait passer la lame par le réticule pendant la fenêtre de frappe (ou un `theta_max` plus faible pour c2_a),
puis vérifier : c2_a touche à 1,7 m, TRANCHE ≤ 34°, poignets dans les butées (`mesures_coups_v5.gd`), test_coups_tps (3e personne).

### 4.2 Cœur de braise, pose sprint_2m : poings imbriqués (non listé dans la consigne, trouvé en route)
`poing gauche sous le poing droit` échoue pour Cœur de braise seulement : sprint_2m, poings écartés de **4,4 cm** le long de la lame
(seuil 5 cm ; un poing fait ~9 cm), poing gauche à 6,6 cm de la poignée. Le 23/11 : 7,7 cm et 1,9 cm → OK. Ce n'est pas le clip :
l'échec reste avec les `bras_2mains.tres` du 11-12/11 sur le code de HEAD. Ce n'est pas un manque de convergence : même valeur après
160 images au lieu de 40. Recul du viewmodel à ce moment : (-0,003 ; -0,043 ; -0,029) m. Cause exacte NON trouvée ; piste : le suivi
du recul par la cible IK gauche (582125fd) ou l'écart des poings des armes à deux mains (55d5ff87), à départager par bisection de
`scripts/mains.gd`. Laissé ouvert.

## 5. test_crypte_combat — les « 2 ERROR: hors liste »

- La mention « STRICT : 2 ERROR: hors liste » vient de la suite `suite_fusion2` (03/12 18 h). Les deux lignes sont
  `ERROR: Parameter "material" is null.` / `at: material_get_instance_shader_parameters (servers/rendering/dummy/storage/material_storage.cpp:264)`,
  à la sortie, dans le serveur de rendu FACTICE du `--headless`. Lot V (8d4b6fc5, preuve fenêtre hors écran : 0) les a justifiées et
  mises en liste blanche avec un motif exact ; suite lotV : test_crypte_combat OK. Rien de nouveau à ajouter à la liste.
- Dans la suite 7c09, le test a échoué pour une AUTRE raison : `ECHEC 1er coup sur chaque gardien, après préchauffage : pire 47.4 ms`
  (seuil 40 ms, temps mesuré à l'horloge murale), test de 235 s au lieu de ~60 s : machine saturée. Mesures du même contrôle :
  6,8-6,9 ms (suites du 03/12), 24,6 ms seul sur la machine chargée de ce lot (OK), 47,4 ms dans la suite 7c09.
  Aucune ERROR hors liste dans 7c09 (colonne `error_hors_liste` = 0 du CSV).
- Décision : jeu non fautif, seuil non touché (il garde une vraie régression de 150-200 ms). Fragilité : contrôle de temps réel sous
  `--fixed-fps` sans nouvel essai ; pour une suite parallèle, le passer dans `TEMPS_REEL`-like « 2e essai si échec » serait le remède, à
  décider (non fait ici : changerait le verdict de la suite).

## Résultat des 5 tests après le lot (STRICT=1, un par un, machine chargée)

`STRICT=1 TEMPS_MAX=600 JOURNAUX=/tmp/e6/apres bash outils/tous_les_tests.sh <test>` (`/tmp/e6/apres.out`) :

| Test | Avant (`/tmp/e6/avant`) | Après (`/tmp/e6/apres`) |
|---|---|---|
| test_shaders_sans_discard | ÉCHEC (4) | **OK** |
| test_combat_epee | ÉCHEC (coup 3 fil 31°) | ÉCHEC, seul échec : coup 3 fil 31° (ouvert, §3) |
| test_arme_deux_mains | ÉCHEC | ÉCHEC : c2_a ×3 armes + « plus fort que l'épée » ×3 + ordre des poings Cœur de braise (ouverts, §4) |
| test_coups_tps | ÉCHEC (torche) | **OK** |
| test_crypte_combat | OK (1er coup 24,6 ms) | **OK** (1er coup 19,5 ms), ERR 11 toutes en liste blanche ou fuites de sortie |

Remarque : test_arme_deux_mains imprime `ECHECS : 1` quel que soit le nombre d'échecs (booléen, pas un compte) ; le verdict reste juste.
Pas de suite complète relancée (machine partagée) : seuls ces 5 tests ont tourné. Les deux corrections ne touchent que des fichiers de
test (`outils/banc_perf_reference.json`, `outils/test_coups_tps.gd`) : aucun effet possible sur le jeu ni sur les autres tests, sauf
test_shaders_sans_discard qui lit la même liste.
