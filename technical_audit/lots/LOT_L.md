# LOT L — Monde de test léger (outillage des tests automatisés)

Branche `audit/lot_L_monde_leger` (worktree `nordique_lotL`, base `audit/avant_carte_1203`). Consigne : aucune nouvelle
fonctionnalité de jeu ; en jeu normal (sans argument) monde._ready doit rester STRICTEMENT identique (ordre des étapes, RNG graine 1234).

## ÉTAT À LA PAUSE (2026-12-03, pause demandée par l'utilisateur)

**Fait (sans lancer Godot : la création du worktree, ~8 400 fichiers sur C:, a pris tout le temps avant la pause) :**
- Lecture : CONSIGNE, A_architecture (A-02 : _ready ≈ 40 étapes), LOT_T, `jeu.gd mode_outil()`, `monde.gd _ready` et ses étapes.
- Options d'allègement DÉJÀ présentes dans monde.gd (à réutiliser, ne pas dupliquer) : `--sans-arriere-plan`, `--sans-abords`, `--sans-rues`,
  `--sans-eau-village`, `--sans-gardes`, `--sans-vie`, `--sans-betes`, `--faune-fixe`, `--sans-fonds`, `--sans-prechauffe`,
  `--sans-meteo`, `--sans-critters`, `--sans-cache-persos`. Mesure par étape : `--chrono` (scripts/chrono.gd, lignes « CHRONO »).
- Recensement : 79 tests de la suite (`tous_les_tests.sh`, TESTS + TESTS_ETENDUS) instancient `foret_test.tscn` (monde complet) ;
  ~130 autres utilisent déjà des scènes réduites (test_combat.tscn, test_magie.tscn…). En test (pas de chargement étalé),
  `root.add_child(monde)` exécute _ready d'un bloc : tout le coût est payé avant la 1re vérification.
- Candidats au monde léger (références au monde relevées par grep, à confirmer en les lançant) : test_archer, test_mort_ragdoll,
  test_periode_test_equipement, test_mode_butin (bâtit le monde 2 fois), test_butin_corps, test_cadavres_couches, test_patrouille,
  test_boss_phases, test_combat_guide (sbire → `ennemis`), test_armes_ennemis (sbire), test_lacher, test_filet, test_manette,
  test_mecanismes, test_joueur_base, test_tk_camp_depart (`feu`?).
  À NE PAS basculer : génération / végétation / chemins / collisions de biome, village (accessibilité, escaliers, palissade, PNJ, vie…),
  crypte, grotte, entrée crypte/grotte, gel extérieur, sauvegarde/autosave/migration/robuste, chargement, déterminisme, onglet carte,
  dragon_monde, shaders sans discard, persos_tous, perfs.
- Brouillons écrits (dans /tmp/lotL, à copier dans le worktree) : `scripts/monde_leger.gd` (class_name MondeLeger : `--monde=leger`
  + `--construire=arriere_plan,foret,sol,village,feu,ennemis,faune,tertre,grotte,abords` ; `construit()` toujours vrai sans argument)
  et `outils/empreinte_monde.gd` (empreinte du démarrage normal : état du RNG après _ready, arbres, toutes les instances MultiMesh,
  registre des ennemis, villageois, multiensemble des Node3D) pour prouver « jeu normal inchangé » avant/après.

**Reste à faire :**
1. Copier le cache `.godot` (robocopy) et `addons/` dans le worktree.
2. Mesurer AVANT toute modification : `--chrono` sur un test typique (répartition par étape) + durée de 3-4 candidats, 2 passages.
3. Empreinte de référence sur la base (2 passages pour vérifier qu'elle est stable).
4. Ajouter dans monde.gd des gardes `if MondeLeger.construit("x"):` autour des étapes (sans déplacer de code), et `!= null` là où
   un système absent est appelé (ex. `_joueur_mort` : tertre / grotte_acces ; `_villageois` : partie village ; sauvegarde/export).
5. Empreinte après : doit être identique octet pour octet à la référence.
6. Lancer chaque candidat en `--monde=leger` (+ `--construire=` utile) : même verdict, même nombre de vérifications, puis un
   échec provoqué (ex. seuil inversé en copie temporaire) toujours détecté ; basculer leur ligne dans `tous_les_tests.sh`.
7. Mesurer les gains (avant/après lancés l'un après l'autre, répétés) et compléter ce document.

**Prochaine commande à lancer** (après la reprise, depuis le worktree) :
`cmd.exe /c "robocopy C:\Users\lopezk19\Jeux\nordique_audit\.godot C:\Users\lopezk19\Jeux\nordique_lotL\.godot /E /NFL /NDL /NJH /NJS /NP"`
puis `cp -r /mnt/c/Users/lopezk19/Jeux/nordique_audit/addons /mnt/c/Users/lopezk19/Jeux/nordique_lotL/` puis la mesure 2 :
`GODOT_TIMEOUT=400 bash /tmp/godot_slot.sh /mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path C:/Users/lopezk19/Jeux/nordique_lotL --script res://outils/test_mort_ragdoll.gd -- --nouvelle --chrono`
