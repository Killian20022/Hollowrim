# Lot G — gel par distance (HR-030, feuille de route étape 1)

Branche `audit/lot_G_gel` (worktree `nordique_lotG`), partie de `audit/avant_carte_1203` (77cab59d). Pas de fusion, pas de push.

## ÉTAT À LA PAUSE (2026-12-03, pause demandée par l'utilisateur)

**Fait (commité)** :
- `3822ce29` correction : `scripts/gel_distance.gd` (nouveau, créé par `monde._draugrs()`, 1 ligne dans monde.gd). Toutes les 0,25 s, un
  draugr de dehors (méta `exterieur`) calme — `peut_geler()` (dort / garde / patrouille), pas `en_combat()`, sans `rival`, pas
  `marionnette`, process en mode hérité — à plus de **120 m de TOUS les joueurs** (`ReseauMondeVivant.distance_joueurs`) est gelé par
  `draugr.geler()` (le gel de SalleActive : process, physique, animation, squelette coupés, caché, collision gardée) ; dégel sous **110 m**.
  Sous terre : aucune passe (`_geler_exterieur` garde la main). Coop : seul l'hôte gèle (marionnettes jamais touchées).
  `--sans-gel-distance` : comportement d'avant (A/B). **draugr.gd, villageois.gd, ennemi_base.gd, `_geler_exterieur` : non modifiés**
  (aucun conflit avec les lots « dépouilles » et R).
- `3b1d4e9e` `outils/test_gel_distance.gd` + entrée dans `tous_les_tests.sh` : **30 / 30 OK** ; avec `--sans-gel-distance` **9 ÉCHECS**
  (le test distingue bien l'ancien comportement).
- `085d8ebc` sonde : `--extra-dist-min=150 --extra-etendue=115` (extras à ≥ 150 m du témoin) + `extras_geles_fin` dans le JSON.
- Constat corrigé : les **villageois LOD 2 sont DÉJÀ gelés** (`villageois.gd:1065`, `process_mode = DISABLED` à n == 2, depuis le
  2026-11-05, comme les gardes). L'audit (HR-030 / D §2.4) a lu `visible = n < 2` sans la ligne suivante ; l'inventaire « 18 villageois
  actifs » venait du témoin (village à ~40 m : LOD 1). Vérifié par test_gel_distance (18 / 18 gelés au loin, 18 / 18 repris de près).
  Aucune modification de villageois.gd.

**Rayon** : `camera.far = 90 m` (joueur.gd:182, camera_tp.gd:37), brouillard fini à 75 m au plus, caméra ≤ 2,6 m derrière la tête :
rien n'est dessiné au-delà de ~93 m. Dégel à 110 m = ~17 m de marge (> 2 s de course entre deux passes de 0,25 s) ; gel à 120 m = 10 m
d'hystérésis. Détection 17 m, abandon 45 m, tir 15 m : aucune règle du draugr ne porte à 110 m.

**Mesures partielles** (sonde `sonde_echelle.gd`, ÉDITEUR, `--headless --fixed-fps 60` = un pas de physique par image, `--paisible`,
extras à ≥ 150 m, 20 s, 1 passage, A/B entrelacés ; machine CHARGÉE : 7 à 10 autres Godot d'autres agents tournaient à chaque lancement ;
FPS = débit CPU sans rendu, pas des FPS de jeu). JSON : `technical_audit/mesures/lot_G/`.

| draugrs en plus | config | gelés fin | scripts physique méd ms | p95 | scripts process méd ms | FPS CPU headless |
|---|---|---|---|---|---|---|
| 0 | sans gel | 0 | 1,99 | 3,57 | 5,03 | 66,3 |
| 0 | gel | 0 | 2,03 | 4,01 | 5,23 | 59,6 |
| 5 | sans gel | 0 | 2,29 | 3,97 | 5,16 | 60,5 |
| 5 | gel | 5 | 2,45 | 4,09 | 5,95 | 55,0 |
| 20 | sans gel | 0 | 3,19 | 5,16 | 6,14 | 46,8 |
| 20 | gel | 20 | 1,71 | 3,00 | 4,52 | 75,6 |
| 45 | sans gel | 0 | 4,86 | 7,21 | 7,97 | 32,2 |
| 45 | gel | 45 | 2,60 | 5,41 | 6,70 | 49,2 |
| 200 | sans gel | — | (en cours à la pause : `d200_sans_r1`) | | | |
| 200 | gel | — | non lancé | | | |

Lecture provisoire : sans gel, la physique des scripts monte de 2,0 à 4,9 ms entre 0 et 45 (≈ 0,064 ms/draugr) ; avec gel elle reste
entre 1,7 et 2,6 ms (pente ≈ 0,013 ms/draugr, dans le bruit d'une machine chargée). 0 et 5 : différences dans le bruit (aucun extra ou
5 seulement). Une seule répétition : à confirmer.

**Tests AVANT (base 77cab59d, `STRICT=1 SUITE=etendue`, machine chargée)** — journaux `/tmp/lotG_out/avant*` :
- OK : test_villageois, test_draugr, test_draugr_zombie, test_retour_combat, test_faune, test_factions, test_dragon_sous_terre.
- ÉCHEC STRICT seul (logique OK, `ECHECS : 0` / test OK) : 2 × `ERROR: Parameter "material" is null` (serveur de rendu factice du
  headless, `material_get_instance_shader_parameters`) : test_gel_exterieur, test_salle_active, test_combat_guide, test_patrouille,
  test_cadavres_couches (2e essai), test_chargement ×2, test_gardes_village (TEMPS_MAX=600) ; + Jolt / « Disabling a CollisionObject
  during a physics callback » : test_gardes_maison (31), test_garde_mort_repulsion (210).
- ÉCHEC réel préexistant : test_gardes_armes (`grand_marteau 1p garde : main gauche … hors cadre`, déjà dans les 8 échecs de LOT_T) ;
  test_vie : délai de 240 s dépassé, puis avec TEMPS_MAX=600 (501 s) **5 ÉCHECS** de marche (rentrée, réveil à pied, danger passé) sur
  la base, non liés au lot (machine chargée ; à reconfirmer au calme).
- test_gel_exterieur, test_salle_active : logique OK sur la base.

**Reste à faire** :
1. Sondes : `d200_sans_r1` (tournait à la pause, son JSON arrive dans `/tmp/lotG_out/sondes/`), puis `d200_avec_r1` ; 2e répétition de
   0 / 45 / 200 si le temps le permet.
2. Tests APRÈS (même sélection, même mode) et comparaison ; test_vie et test_gardes_village avec `TEMPS_MAX=600`.
3. Compléter ce rapport (chiffres finaux, risques) et commiter.

**Prochaines commandes** (worktree `/mnt/c/Users/lopezk19/Jeux/nordique_lotG`, un seul Godot à la fois) :
```bash
cp technical_audit/mesures/lot_G/{sondes.sh,resume.py,suite.sh} /tmp/lotG_out/ 2>/dev/null; mkdir -p /tmp/lotG_out
bash /tmp/lotG_out/sondes.sh /tmp/lotG_out/sondes "200" 1 20        # relance aussi d200_sans si son JSON manque
python3 /tmp/lotG_out/resume.py /tmp/lotG_out/sondes
/tmp/lotG_out/suite.sh apres                                         # sélection STRICT=1 SUITE=etendue (~45 min, machine chargée)
MOTIFS="test_vie test_gardes_village" TEMPS_MAX=600 /tmp/lotG_out/suite.sh apres600
```
(Les `.uid` non suivis de `outils/` et `technical_audit/` viennent de `--import` lancé pour rafraîchir le cache de classes — `Bornes`
manquait dans le `.godot` copié — et appartiennent à d'autres lots : non commités.)

**Risques connus** :
- Réapparition après téléportation (voyage rapide, chargement) : un draugr gelé est caché ; il réapparaît à la passe suivante
  (≤ 0,25 s). Il est alors à plus de ~93 m seulement si le point d'arrivée est loin de lui ; sinon il peut « apparaître » jusqu'à
  0,25 s après l'arrivée (même comportement que gardes et villageois, réglés à 0,25-0,5 s).
- La distance « tous les joueurs » repose sur `ReseauMondeVivant.distance_joueurs` (registre réseau, déjà utilisé par les gardes et la
  Vie) : non testé à plusieurs instances dans ce lot (tests réseau à 2 processus non lancés).
- Seuls les draugrs de dehors (méta `exterieur`) sont concernés ; troll / mage (EnnemiBase) créés dehors par `creer_ennemi` n'ont pas
  la méta : aucun aujourd'hui en surface, à brancher si on en pose.
