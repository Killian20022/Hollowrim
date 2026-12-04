# Lot N — exécution des tests réseau sur la fusion 7c09a96f (2026-12-04)

Worktree nordique_lotC, branche `audit/tests_reseau` (depuis 7c09a96f). Aucun code du jeu modifié.
Base de comparaison préparée : worktree `nordique_lotN_base` (6fe6c391, détaché, .godot + addon EOS copiés). **Pas encore lancée** (interruption).

## Conditions : la machine était saturée, et cela fausse les tests
D'autres sessions d'audit (lotG ×2 en 2700 s, lotR ×2, lotD, nordique_audit) prenaient les créneaux 1 à 3 de `/tmp/godot_slot.sh`.
Les créneaux sont partagés entre agents. Il restait 1,7 à 1,9 Go de RAM libre.
- **Essai 1 (GODOT_MAX=4) et essai 2 (GODOT_MAX=5) : invalides.** L'invité attendait un créneau. Il ne démarrait qu'une fois l'hôte fini
  (« not connected », « délai dépassé »). Les journaux sont gardés dans /tmp/lotN/essai1 et /tmp/lotN/essai2.
- **Essai 3 (GODOT_MAX=7, PORT_BASE=25600) : celui qui compte.** Journaux : `/tmp/lotN/tout_reseau/<test>.log`, `/tmp/lotN/<test>/`,
  `/tmp/lotN/test_resilience/`, résumé dans `/tmp/lotN/suite.out`. Les journaux de monde_vivant et d'integration2 ont des chemins fixes
  (/tmp/mv_*.log, /tmp/int2_*.log). Ils ont été copiés dans /tmp/lotN/tout_reseau/.

## Résultats bruts, essai 3 (`outils/test_tout_reseau.sh`)
| test | instances | résultat |
|---|---|---|
| banc_reseau | 2 | ÉCHEC |
| test_coop_proto | 2 | OK |
| test_rejoindre | 3 | OK |
| test_lieux | 2 | OK |
| test_monde_vivant | 2 | ÉCHEC |
| test_integration2 | 2 | ÉCHEC |
| test_pause_vote | 2 | OK |
| test_combat_coop | 2 | OK |
| test_projectiles | 2 | ÉCHEC |
| test_cadavres | 2 | OK |
| test_avatars | 2 | ÉCHEC |
| test_integration4 | 2 | ÉCHEC |
| test_economie_quetes | 2 | OK |
| test_sauvegarde_multi (.sh, sans --nouvelle) | 1-2 | OK |
| test_integration5 | 2 | OK |
| test_integration6 | 2 | OK |
| test_resilience (13 scénarios, **debit4 compris**) | 2 à 4 | **OK 13/13** |
| test_duplication_coop | 2 | OK |
| test_transport_choix | 1 | OK |
| villageois, menu_personnage, sommeil, crime_sommeil, combat_solo | 1 | non relevés (suite interrompue au moment du rapport) |

## Diagnostics
1. **test_projectiles et test_integration4 : régression de l'audit dans les TESTS, introduite par le lot F (dc0a953f, C3).**
   - Échecs : « flèche de l'invité / de l'hôte » (aucun tir de l'arc du joueur, dans les deux sens). Le reste passe.
   - Cause : `arc_joueur.gd::_lacher_force()` annule le tir si `souris_reelle and not tenu_force and souris non capturée`.
   - Les tests tirent avec `arc.appuyer()/relacher()` sans mettre `souris_reelle = false`, alors que les outils film_arc* le font.
     En headless, la souris n'est jamais capturée : au relâcher, le tir est annulé.
   - Aucun code du jeu n'appelle `appuyer()` : le joueur réel n'est donc pas touché.
   - Correction suggérée (côté test, non faite) : `_j.arc.souris_reelle = false` dans `_equiper_arc`. À confirmer sur 6fe6c391.
2. **banc_reseau, test_monde_vivant : délais trop courts quand la machine est chargée.**
   - Ces tests ont des garde-fous de 30 à 60 s. Sous la charge, l'invité Godot met des dizaines de secondes à démarrer.
   - Exemple dans monde_vivant : l'hôte a quitté (14:29:41) avant que l'invité n'ait pu se joindre, d'où « connexion échouée ».
   - banc : l'invité est connecté, mais après les 30 s d'attente de l'hôte.
   - Le code de connexion n'a pas changé (reseau.gd : +17 lignes du lot C, poignée de main intacte).
   - Probablement préexistant / dû à l'environnement. À relancer machine calme et sur 6fe6c391.
3. **test_integration2 :**
   - Échecs : « coffre déjà pris : perdu chez l'invité », « PNJ marchent chez l'invité (bougés=0) », « joueur le plus proche du 3e PNJ ».
   - Ce test a des attentes fixes de 1 à 3 s, sensibles à la charge. Non tranché sans la comparaison avec 6fe6c391.
   - Suspect secondaire : le gel LOD 2 des villageois (lot G) pour « bougés=0 ».
4. **test_avatars :**
   - Côté hôte, l'avatar de l'invité existe, puis a disparu après la barrière (SCRIPT ERROR du test : `av` nul, test_avatars.gd:194).
   - L'invité n'a jamais vu la barrière. Cela ressemble à une coupure de liaison sous charge. Non tranché sans relance ni base.
5. **debit4 (connu en échec avant l'audit) : OK ici. Cause probable de l'échec historique : la limite de créneaux, pas le réseau.**
   - Avec GODOT_MAX=4 partagé avec d'autres sessions, le 3ᵉ invité attend un créneau. Il démarre après la fin des autres.
   - Il ne trouve donc plus d'hôte : registre solo `[1]`, ce qui correspond exactement au symptôme « 4 joueurs en ligne ([1]) ».
   - Avec 4 créneaux libres, les 4 instances voient `[1, a, b, c]`.
6. **test_sauvegarde_multi | --nouvelle : faux positif du lanceur (analyse du code, pas encore exécuté pour preuve).**
   - Dans monde.gd:256, l'argument `nouvelle` saute `charger()`.
   - Or `test_sauvegarde_multi.gd::_ancienne_sauvegarde()` écrit une sauvegarde v1, puis attend que le monde la charge.
   - Avec `--nouvelle`, tous les contrôles « ancienne sauvegarde » échouent donc par construction.
   - L'entrée `"test_sauvegarde_multi|--nouvelle"` de tous_les_tests.sh (TESTS_ETENDUS) est à corriger.
   - Le même test lancé par test_sauvegarde_multi.sh, sans --nouvelle, est OK (essai 3).

## Scénarios coop G et D
- Ils ne sont pas couverts par les tests existants.
  - test_gel_distance et test_depouilles sont solo.
  - test_duplication_coop ne teste que la marque « prise » après diffuser_retrait, et l'invité orphelin.
- Test écrit (non exécuté : interruption) : `outils/test_gel_depouilles_coop.gd` + `.sh`.
  - Monde réel des deux côtés ; hôte en (-100,-100), invité en (100,100).
  - D1 : dépouille près de l'invité non retirée par l'hôte.
  - D2 : dépouille loin des deux retirée, puis disparue chez l'invité.
  - G1 : draugr endormi près de l'invité non gelé.
  - G2 : draugr loin des deux gelé, puis dégelé quand l'invité s'approche.
  - Lancer : `GODOT_MAX=7 TMPDIR=/tmp/lotN bash outils/test_gel_depouilles_coop.sh`.

## Reste à faire
1. Lancer test_gel_depouilles_coop.
2. Relancer seuls, machine calme : banc_reseau, monde_vivant, integration2, avatars. Les lancer aussi sur nordique_lotN_base (6fe6c391).
3. Vérifier test_projectiles avec `souris_reelle=false`.
4. Exécuter test_sauvegarde_multi avec et sans --nouvelle.
5. Relever les 5 tests solo de fin de suite.
