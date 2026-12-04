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

## Suite du 2026-12-04 après-midi (points 1, 3, 4, 5)
- **Point 3, projectiles / integration4 : confirmé à l'exécution.**
  - `souris_reelle = false` ajouté dans test_projectiles, test_integration4 et test_pvp (même motif), commit 9b28eae1.
  - Les trois tests passent : /tmp/lotN/n2/{projectiles,integration4,pvp}.out.
- **Harnais, test_combat_solo : le OK de l'essai 3 était faux.**
  - `--path` perdait ses barres obliques dans `bash -c`, si bien que Godot ne lançait rien.
  - Correction dans test_tout_reseau.sh : chemin `wslpath -m`, plus un contrôle « Invalid project path / Could not load ». Commit 9b28eae1.
- **Point 1, test coop G/D : OK des deux côtés.** Commits f3f2acd3 et d317207d ; journaux dans /tmp/lotN/n3/test_gel_depouilles_coop/.
  - D1 : la dépouille proche de l'invité est gardée.
  - D2 : la dépouille loin des deux est retirée par l'hôte, puis disparaît chez l'invité.
  - G1 : un draugr endormi à 40 m de l'invité et à 256 m de l'hôte n'est pas gelé, puis il est gelé quand l'invité part.
  - G2 : un draugr loin des deux est gelé, puis dégelé quand l'invité s'approche.
  - Premier essai invalide : à 5 m, l'invité réveillait le draugr (état REVEIL, non gelable). Le test est désormais strict, sans repli.
  - Ajouté à test_tout_reseau.sh (PORT_BASE+90).
- **Point 4, test_sauvegarde_multi : faux positif confirmé.**
  - Sans `--nouvelle` : ECHECS 0.
  - Avec `--nouvelle` : 8 ÉCHEC, tous dus au `charger()` sauté.
  - Journaux : /tmp/lotN/sm/{sans,avec}.log.
  - Entrée TESTS_ETENDUS changée en `--port=25735` (commit ecf9eb70).
- **Point 5, tests solo de fin de suite (essai 3) :**
  - villageois, menu_personnage, crime_sommeil : OK.
  - combat_solo : faux OK, voir le harnais ci-dessus.
  - sommeil : ÉCHEC par délai (300 s). Relance seule en cours (délai 900 s, --fixed-fps 60), journal /tmp/lotN/sommeil/sommeil.log ; résultat non relevé au moment du rapport.

## Reste à faire
1. Relever le verdict de test_sommeil (/tmp/lotN/sommeil/sommeil.log, dernière ligne `rc=… duree=…`).
2. Point 2, plus tard : sur une machine calme, relancer banc_reseau, monde_vivant, integration2 et avatars ici et sur nordique_lotN_base (6fe6c391).
