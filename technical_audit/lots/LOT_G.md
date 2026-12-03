# Lot G : gel par distance (HR-030, feuille de route étape 1)

Branche `audit/lot_G_gel` (worktree `nordique_lotG`), partie de `audit/avant_carte_1203` (77cab59d). Pas de fusion, pas de push.
Travail interrompu par une pause de l'utilisateur, puis repris le même jour. Ce rapport remplace la section « ÉTAT À LA PAUSE » du commit 2fac9aef.

## Constats vérifiés

| Constat (HR-030 / D §2.4) | Vérifié dans le code | Suite donnée |
|---|---|---|
| Draugrs de surface jamais gelés | **Vrai.** `draugr.gd:591` tourne à 60 Hz à toute distance. `geler()` (draugr.gd:535) n'est appelé que par SalleActive (crypte, grotte) et `_geler_exterieur` (joueur sous terre). | Corrigé (ci-dessous). |
| Villageois LOD 2 seulement cachés, IA active | **Faux.** `villageois.gd:1065` met `process_mode = DISABLED` quand n == 2, juste après `visible = n < 2`, depuis le 2026-11-05, exactement comme les gardes (`garde_village.gd:215`). L'audit a lu la ligne `visible` sans la suivante. Les « 18 villageois actifs » de l'inventaire venaient du témoin : à cet endroit, le village est à ~40 m, donc en LOD 1. | Aucune modification. Le comportement est prouvé par le test : 18 / 18 villageois éveillés gelés au loin, 18 / 18 repris de près. |

## Correction

`3822ce29` : nouveau script `scripts/gel_distance.gd`, créé par `monde._draugrs()`. C'est la **seule ligne ajoutée** à monde.gd.
**Non modifiés :** draugr.gd, villageois.gd, ennemi_base.gd, garde_village.gd et `_geler_exterieur`. Aucun conflit possible avec les lots « dépouilles » et R.

Fonctionnement :
- **Quels draugrs.** Toutes les 0,25 s, le script passe sur les draugrs de dehors (méta `exterieur`, posée par `monde._draugr` et par la sonde). Il ne touche que les draugrs calmes, c'est-à-dire qui remplissent toutes ces conditions :
  - `peut_geler()` est vrai (le draugr dort, garde ou patrouille) ;
  - `en_combat()` est faux (la traque, l'attaque, la titubation, etc. excluent le gel) ;
  - pas de `rival` ;
  - pas une `marionnette` ;
  - process en mode hérité. Un draugr déjà désactivé par `--paisible` ou par le gel sous terre n'est jamais touché.
- **Gel.** Un draugr calme est gelé à plus de **120 m du joueur le plus proche parmi TOUS les joueurs** (`ReseauMondeVivant.distance_joueurs`, la même fonction que les gardes et la Vie).
- **Mécanisme.** Le gel réutilise `draugr.geler()` / `degeler()`, le mécanisme de SalleActive : process, physique, AnimationPlayer et modificateurs de squelette coupés, corps caché, **collision conservée**, signaux actifs.
- **Dégel.** Dès qu'un joueur repasse sous **110 m**, le draugr est dégelé. Il reprend avec la même position, la même vitesse et la même pose. Aucun pas de temps n'est rattrapé, donc ni saut ni chute.
- **Réveils déjà existants.** `alerter()`, un coup reçu et un événement de réveil dégèlent d'eux-mêmes. Le système oublie alors ce draugr, et ne le regèle pas tant qu'il est en combat.
- **Sous terre.** Aucune passe : `_geler_exterieur` garde la main. Il saute les draugrs déjà gelés par la distance, qui le restent, puis sont dégelés par la distance en mode hérité au retour. C'est vérifié par le test.
- **Coop.** L'hôte (ou le solo) décide seul. Les marionnettes de l'invité ne sont jamais touchées : elles reçoivent `vis` de l'hôte, et la distance utilisée est celle de tous les joueurs. Une marionnette proche d'un invité n'est donc jamais cachée.
- **A/B.** `--sans-gel-distance` remet le comportement d'avant (même construction, pour les mesures).

**Pourquoi ces rayons :**
- `camera.far = 90 m` (joueur.gd:182, camera_tp.gd:37) et le brouillard finit à 75 m au plus ; la caméra est au plus 2,6 m derrière la tête. Rien n'est donc dessiné au-delà de ~93 m.
- Dégel à 110 m : ~17 m de marge, soit plus de 2 s de course entre deux passes.
- Gel à 120 m : 10 m d'hystérésis, donc pas d'aller-retour gel / dégel au bord.
- Aucune règle du draugr ne porte à cette distance (détection 17 m, abandon 45 m, tir 15 m).
- Aucun draugr visible ne peut donc se figer, et aucune distance de jeu perceptible ne change.

## Mesures (réelles)

Conditions :
- Sonde `technical_audit/outils/sonde_echelle.gd`, avec deux options ajoutées dans `085d8ebc` : `--extra-dist-min=150 --extra-etendue=115`, soit N draugrs en plus, tous à ≥ 150 m du témoin (moitié endormis, moitié en garde).
- Lancement : ÉDITEUR (build debug), `--headless --fixed-fps 60` (un pas de physique par image), `--paisible`, 10 s de stabilisation puis 20 s de mesure. A/B entrelacés, 2 répétitions.
- Unités : « FPS » = débit CPU sans rendu, **pas des FPS de jeu**. `scripts_physics_med` = temps des scripts dans le pas de physique, en ms (médiane par image).
- Charge de la machine : 7 à 10 autres Godot d'autres agents tournaient pendant r1, 6 à 9 pendant r2. Les valeurs absolues diffèrent du simple au double entre r1 et r2 ; **seules les comparaisons au sein d'une répétition valent.**
- Données : `technical_audit/mesures/lot_G/` (JSON, `resume.md`, scripts de lancement).

| draugrs en plus | r1 sans gel | r1 gel | r2 sans gel | r2 gel | extras gelés à la fin (gel) |
|---|---|---|---|---|---|
| 0 | 1,99 ms / 66 FPS | 2,03 ms / 60 FPS | 0,90 ms / 152 FPS | 0,93 ms / 147 FPS | 0 / 0 |
| 5 | 2,29 / 60 | 2,45 / 55 | — | — | 5 / 5 |
| 20 | 3,19 / 47 | 1,71 / 76 | — | — | 20 / 20 |
| 45 | 4,86 / 32 | 2,60 / 49 | 1,89 / 74 | 0,96 / 141 | 45 / 45 |
| 200 | **10,16 / 15** | **1,58 / 76** | **5,36 / 28** | **0,99 / 132** | 200 / 200 |

- **Pente de 0 à 200 draugrs :**
  - sans gel : +0,041 ms par draugr (r1) et +0,022 ms par draugr (r2) ;
  - avec gel : −0,002 (r1) et +0,0003 (r2), soit **< 2 % de la pente d'avant**.
  - Le critère de la feuille de route (« pente < 10 % de l'actuelle ») est atteint.
- **Image CPU (`dt_med`) à 200 draugrs :** 62,8 → 11,4 ms (r1) et 34,8 → 6,5 ms (r2), soit le niveau de 0 draugr.
- **Sans effet :** les nœuds (+44 par draugr, 26 809 à 200) et la mémoire, qui restent ceux du streaming (D-02, hors lot).
- **Coût du système lui-même :** 0 et 5 draugrs restent dans le bruit (± 0,2 ms) ; une passe ne coûte que quelques calculs de distance par draugr, 4 fois par seconde.
- **Non mesuré :** le rendu GPU (headless) et l'exe (refuse `--script`, cf. D §3).

## Tests

Conditions :
- `STRICT=1 SUITE=etendue`, même sélection avant (base 77cab59d) et après (3b1d4e9e) ; journaux dans `/tmp/lotG_out/{avant,avant600,apres,apres600}`.
- Le cache `.godot` copié manquait la classe `Bornes` (lot J) : un `--import` headless a été lancé avant les tests avant. Il a généré des `.uid` non suivis pour des fichiers d'autres lots ; ils ne sont pas commités.

| test | avant | après |
|---|---|---|
| test_villageois, test_draugr, test_draugr_zombie, test_retour_combat, test_faune, test_factions, test_dragon_sous_terre | OK | OK |
| test_gel_distance (nouveau) | — | logique **30 / 30 OK** ; échec STRICT seul (même erreur headless) |
| test_gel_exterieur, test_salle_active, test_combat_guide, test_patrouille, test_cadavres_couches, test_chargement ×2, test_factions_vivantes, test_gardes_village (TEMPS_MAX=600) | logique OK ; échec STRICT seul | identique |
| test_gardes_maison (31 ERROR Jolt / matériau), test_garde_mort_repulsion (210 avant, 126 après, « Disabling a CollisionObject during a physics callback ») | logique OK (`ECHECS : 0`) ; échec STRICT seul | identique |
| test_gardes_armes | ÉCHEC `grand_marteau 1p garde : main gauche … hors cadre` (déjà parmi les échecs de LOT_T) | identique |
| test_vie (TEMPS_MAX=600 ; 240 s dépassées dans les deux cas) | 5 ÉCHECS de marche (rentrée, réveil à pied, danger passé) | les mêmes 5 ÉCHECS (comptes légèrement différents : 14 → 12, 2 → 4, 7 → 9) |

Lecture :
- « Échec STRICT seul » : la logique du test est OK, mais STRICT=1 le fait échouer sur 2 × `ERROR: Parameter "material" is null`. Cette erreur vient du serveur de rendu factice du headless (`material_get_instance_shader_parameters`). Elle existe sur la base et n'a aucun lien avec le lot.
- test_vie tourne avec `--paisible`. Les draugrs de surface y sont déjà désactivés et le gel par distance ne les touche pas (process non hérité). Les écarts viennent du bruit d'une machine chargée et ne sont pas causés par le lot.
- **Aucune régression constatée.**

`test_gel_distance` (ajouté à `tous_les_tests.sh`, commit `3b1d4e9e`) vérifie :
- 100 m (visible) : jamais gelé ; 115 m (bande d'hystérésis, éveillé) : pas gelé ;
- 150 m, en garde ou endormi : gelé (process coupé, caché, collision gardée, ne bouge plus) ;
- 150 m en combat (traque) : jamais gelé ; marionnette : jamais touchée ;
- 125 m et 115 m : un draugr déjà gelé le reste ; 95 m : dégelé ;
- réveil : 0,00 m de déplacement horizontal en 1 s, sur le sol (écart 0,02 m), reprend sa garde ;
- alerté pendant le gel : dégelé, et la passe suivante ne le regèle pas ;
- sous terre : rien n'est touché ; au retour, pas de réveil à tort par `_geler_exterieur`, puis dégel en mode hérité ;
- passe minutée réelle (< 1 s) ;
- villageois en LOD 2 gelés et repris.

**Contre-épreuve :** avec `--sans-gel-distance`, 9 ÉCHECS. Le test distingue donc bien l'ancien comportement.

## Non exécuté, et pourquoi

- **Tests réseau à 2 instances** (combat_coop, integration…) : non lancés, car la règle est d'un seul Godot à la fois. La distance « tous les joueurs » repose sur `ReseauMondeVivant.distance_joueurs`, déjà utilisé par les gardes et la Vie. Le refus des marionnettes est testé en solo.
- **FPS de jeu réels (exe, GPU)** : non mesurés. L'exe refuse les sondes, et les fenêtres sont interdites.
- **STRICT** : n'a pas pu être vert, à cause de l'erreur headless « material is null » qui existait déjà.

## Risques restants

- **Téléportation** (voyage rapide, chargement) près d'un draugr gelé : il est caché jusqu'à la passe suivante, soit ≤ 0,25 s de réapparition possible si on arrive à moins de 93 m de lui. Les gardes et les villageois ont déjà ce comportement, avec leurs passes de 0,25 à 0,5 s.
- **Ennemis couverts** : seuls les draugrs de dehors (méta `exterieur`) sont concernés. Un troll ou un mage (EnnemiBase) posé dehors par `creer_ennemi` n'aurait pas la méta ; il n'y en a aucun aujourd'hui.
- **Héritage** : l'unification draugr / EnnemiBase n'est pas faite (hors lot).
- **Ce qui reste en O(N) :** les balayages O(N) des gelés (groupe « ennemis » : Vie, HUD, listes d'exclusion des rayons — lot R) et leurs nœuds. Le gel retire leur coût par image, pas leur présence dans l'arbre (streaming D-02).
