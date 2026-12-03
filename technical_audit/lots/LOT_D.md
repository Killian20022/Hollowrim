# Lot D — dépouilles non fouillées (HR-032), registre `monde.draugrs`, gel extérieur (constat T-1)

Branche `audit/lot_D_depouilles` (worktree `Jeux/nordique_lotD`), base `audit/avant_carte_1203` @ 77cab59d. Godot 4.7.2,
lancé seulement sans fenêtre (`/tmp/godot_slot.sh`, `outils/tous_les_tests.sh`, `outils/lot_t_outil.sh`), un seul à la fois.
Ni push ni fusion.

## 1. Constats

| # | Constat | Cause |
|---|---|---|
| D-1 (constat T-1, P1) | SCRIPT ERROR `monde.gd:1277` dans `_geler_exterieur` : sous terre, l'extérieur n'est plus gelé. | `Butin.enregistrer_cadavre` libère les ragdolls au-delà de `max_cadavres` sans les retirer de `monde.draugrs`. La boucle `for d: Node in draugrs.values()` est typée, et la conversion d'une instance libérée l'interrompt. |
| D-2 (constat T-3) | `monde.draugrs` grossit de 15 par cycle de combat (stress : 20 → 200). | Aucune sortie du registre à la libération d'un ennemi. |
| D-3 (HR-028, partiel) | Un identifiant automatique peut être redonné à un autre ennemi. | Le numéro venait de `draugrs.size()`, qui baisse quand la faune, la grotte ou le tertre retirent leurs entrées. |
| D-4 (latent, trouvé par test) | SCRIPT ERROR dans `draugr._physics_process` (minuterie des 30 s), et le ragdoll n'est jamais libéré. | `Butin.corps_a_fouiller(b: Node3D)` reçoit une bourse vide déjà libérée (`_peut_partir`). |
| D-5 = HR-032 | Les dépouilles non fouillées ne sont jamais retirées et sont sauvegardées (stress : `corps_butin` 0 → 238). | Aucune règle de retrait. |
| D-6 (lot V §2) | « Lambda capture at index 0 was freed » ×35 dans `test_sauvegarde_robuste`. | Deux lambdas de `Butin.modele_depouille` capturent une dépouille, qui peut être libérée avant l'image physique (plusieurs `charger()` dans la même image). |
| D-7 (latent, apparu au stress après la correction) | Une dépouille libérée avec sa lueur allumée donne « Parent node is busy adding/removing children » (×8 au stress), puis, après un premier correctif, une SCRIPT ERROR dans `eteindre`. | `_exit_tree` rend la lueur au pool. Pool plein : elle fait `remove_child` sur un parent occupé. Ce cas n'arrivait pas avant ce lot, puisqu'aucune dépouille n'était jamais libérée. |
| outil | `stress_charge` ne compilait pas sur la base. | `outils/lot_t_commun.gd:217` lisait `Palette.materiaux`, qui n'existe plus depuis le lot J. |

## 2. Corrections (commits)

| Commit | Correction |
|---|---|
| 14792740 | Outil : `Palette.nb_materiaux()`. |
| a30aab3d | Registre et gel, D-1 à D-4 (voir le détail ci-dessous). |
| d1eaa3d7 | Dépouilles (HR-032) et retrait coop, D-5 (voir §3). |
| 4430ee30 | Test `outils/test_depouilles.gd`, ajouté à `tous_les_tests.sh` (`--nouvelle`). |
| de89a3e5 | D-6 : `weakref` au lieu de la capture (correctif de LOT_V §2, avec `var ref: WeakRef`, car un avertissement compte comme une erreur). |
| 56331167 | D-7 : `retirer_depouille` éteint la lueur avant `queue_free`, puis vide `_lueur`. |

Détail du commit a30aab3d :
- **Gel extérieur** : `_geler_exterieur` appelle `_purger_registre()`, puis parcourt le registre avec une boucle non typée.
- **Sortie du registre** : `_enregistrer_ennemi` branche `tree_exiting`. Si l'ennemi est en cours de libération et que l'entrée est toujours la sienne, l'entrée est retirée et l'identifiant est noté dans `morts_purges`. Un simple reparentage ne compte pas.
- **Sauvegarde** : `morts_purges` est écrit dans `draugrs_morts` (`exporter_monde` et contributeur Rejoindre). Le format est le même qu'avant, où l'instance libérée restait dans le registre et comptait comme morte.
- **Réapparition** : `tertre.reinitialiser` et `grotte_jeu.reinitialiser` effacent leurs identifiants de `morts_purges`. La réapparition est donc inchangée.
- **Identifiants** (D-3) : `_numero_ident()` est monotone, et identique à l'ancien tant que rien n'est sorti du registre. HR-028 reste ouvert : les identifiants dépendent toujours de l'ordre de création (lot I).
- **D-4** : le paramètre de `corps_a_fouiller` est passé en Variant.

## 3. Règle des dépouilles (décision utilisateur) et constantes

La règle est dans `butin.gd`, au-dessus de `DEPOUILLE_LOIN`. Le temps compté est le temps de jeu, pause exclue. Le passage d'entretien a lieu une fois par seconde (`PAS_ENTRETIEN`), depuis `monde._process`.

| Constante | Valeur | Rôle et raison |
|---|---|---|
| `DEPOUILLE_LOIN` | 60 m | Aucun joueur plus près, et hors du cadre depuis `DEPOUILLE_DELAI_LOIN` : retirée. 60 m dépasse la zone de combat et de fouille (le plafond de ragdolls est de 10 par zone). |
| `DEPOUILLE_DELAI_LOIN` | 180 s | Le temps de finir un combat, de se soigner et de revenir fouiller. |
| `DEPOUILLE_DELAI_MAX` | 1200 s | Âge maximal : ensuite, retirée même près, dès qu'elle est hors du cadre depuis `DEPOUILLE_HORS_CHAMP_MIN` (10 s). |
| `DEPOUILLE_PROCHE` | 6 m | Jamais retirée en deçà (fouille en cours, fenêtre de butin ouverte). |
| `MAX_DEPOUILLES` | 30 | Plafond de sécurité (valeur de l'audit). Au-delà, la plus ancienne non garantie et hors du cadre part la première. Celles du cadre attendent, donc le plafond peut être dépassé tant qu'un joueur les regarde. |

- **« Dans le cadre »** : pyramide de vue de la caméra du joueur local (`_dans_cadre`), testée au centre et sur 4 points à 1,2 m.
- **Garanties** :
  - Boss : `Draugr.boss` posé dans `garanti`, et `modele_spec.boss` pour les corps restaurés d'une sauvegarde.
  - Objet de quête (`Inventaire.est_quete`) encore présent. Le contenu est relu à chaque passage : une fois l'objet pris, la dépouille ouverte suit la règle commune.
  - Le butin du dragon n'est pas dans ce système (dragon.gd n'est pas touché) : il reste garanti.
- **Dépouille ouverte** : même traitement, sauf si un objet de quête y reste.
- **Retrait** : la dépouille est effacée de `ButinTables.restes` et `corps`, donc plus écrite dans la sauvegarde. Le ragdoll lié est libéré, puis purgé du registre. Le format de sauvegarde ne change pas.
- **Anciennes sauvegardes** : les corps restaurés (`Butin.restaurer`) sont suivis comme dépouilles, sans garantie hors boss.
- **Coop** :
  - Seul l'hôte, ou le joueur seul, entretient les dépouilles. Un invité ne fait rien.
  - `ReseauCorps.diffuser_retrait` marque `cle` et `cle:or` comme pris dans `ReseauLieux._attribue` : une demande de fouille arrivée après est refusée, il n'y a donc pas de duplication.
  - L'hôte diffuse ensuite `corps_retire`. L'invité libère sa copie (`appliquer_retrait`), sans rediffuser.
  - Un invité qui arrive plus tard ne reçoit plus la dépouille, car `exporter` ne lit que les corps présents.

## 4. Tests (résultats réels)

### Suites `/tmp/lotD/avant` puis `/tmp/lotD/apres` (+ `/tmp/lotD/apres2` après les commits D-6 et D-7)

Mêmes motifs avant et après : butin*, lacher, mode_butin, butin_corps, sauvegarde*, crypte*, grotte*, gel_exterieur, cadavres_*.

| Test | Avant | Après |
|---|---|---|
| test_butin, butin_l2, butin_corps, lacher, mode_butin | OK | OK |
| test_sauvegarde, sauvegarde_robuste | OK | OK |
| test_crypte, crypte_mort, crypte_combat | OK | OK |
| test_grotte, grotte_acces, grotte_jeu | OK | OK |
| test_gel_exterieur, cadavres_couches, cadavres_visibles | OK | OK |
| **test_sauvegarde_multi** | ÉCHEC | ÉCHEC, identique (« ancienne sauvegarde », connu, LOT_T §6.1, hors lot) |
| **test_depouilles** (nouveau) | — | OK, SE 0 |

- Aucune SCRIPT ERROR, ni avant ni après.
- Pour chaque test, les compteurs ERROR, fuites et RID sont inchangés ou plus bas.

`test_depouilles` vérifie :
- retrait loin et hors champ après 180 s ; jamais dans le cadre ;
- boss et quête garantis ; quête prise → dépouille retirée ;
- retrait à l'âge maximal ; joueur qui se retourne ;
- plafond : 36 corps, les 6 plus anciens partent ;
- registre purgé avec la mort sauvegardée ; identifiants distincts ;
- 3 × 15 morts dehors puis 32 s de physique :
  - il reste 10 entrées du combat, soit `max_cadavres`, les ragdolls encore fouillables ;
  - les 2 entrées nées pendant l'attente sont de la faune vivante (`faune_002_0`, `faune_025_0`). Elles expliquaient le « 29 pour 28 » de la pause : la borne est désormais comptée sur les entrées du combat, et les autres doivent être vivantes ;
- instance libérée glissée dans le registre → gel du village et des villageois effectué ;
- ancienne sauvegarde restaurée et suivie.

### STRICT=1

| Test | Résultat |
|---|---|
| `test_sauvegarde_robuste` | Fonctionnellement OK. « Lambda capture » : **35 → 0** ; ERROR 47 → 12, hors liste 37 → 2. |
| test_sauvegarde_robuste, test_depouilles, butin_corps, gel_exterieur, cadavres_visibles | ÉCHEC STRICT uniquement à cause de 2 × « Parameter "material" is null » (rendu factice, `material_storage.cpp:264`). Cette erreur était déjà là avant le lot (`error_hors_liste` = 2 dans le relevé avant) et ne relève pas de ce lot. |

### stress_charge (`ennemis50,accumulation --accu=80`)

| Mesure | Avant (`stress_avant2`) | Après (`stress_apres3`) |
|---|---|---|
| registre `draugrs`, fin d'accumulation | 200 | **31** |
| `corps_butin`, fin (comprend les 80 sacs lâchés par le joueur, sauvegardés, attendus) | 238 | **109** |
| nœuds, fin | 25 889 | 20 532 |
| critère accumulation : dernier quart ≤ avant-dernier + 2 % | ÉCHEC (23 847 → 24 461) | **OK** (19 866 → 19 878) |
| critère ennemis50 : 2e nettoyage ≤ 1er + 1 % | ÉCHEC (20 238 → 22 005, + 8,7 %) | ÉCHEC (19 473 → 21 341, + 9,6 %) |
| SCRIPT / ERROR hors sortie | 0 / 0 | 0 / 0 |

- **Critère ennemis50** : ce n'est pas une régression du lot. Les dépouilles du 2e combat sont sous les yeux du joueur et ont moins de 180 s : la décision interdit de les retirer.
- **Deux passes intermédiaires** (`stress_apres`, `stress_apres2`) ont révélé D-7, corrigé avant `stress_apres3`.
- **FPS** : pas de comparaison possible. Le bruit de la machine est trop fort : la référence au repos donne 73,9 / 59,7 / 54,8 / 60,5 FPS selon les passes, et l'accumulation 11 à 23 FPS selon les passes après correction.

### Non exécuté
- Tests réseau à 2 instances (`test_cadavres.sh`, `test_duplication_coop`) : impossibles avec la règle « un seul Godot ».
- Le retrait diffusé à l'invité est donc vérifié par lecture du code seulement.

## 5. Risques et limites
- **Pas d'occlusion** dans le test du cadre : un corps derrière un mur compte comme vu. Cela retarde le retrait, sans jamais l'avancer.
- **Invité** : l'hôte ne connaît pas sa caméra. Un invité à moins de 60 m compte comme voyant la dépouille.
- **Rechargement** : l'âge et le temps hors du cadre d'une dépouille restaurée repartent de 0.
- **Objets uniques non quête** : ils ne sont pas garantis. Seuls les objets marqués `"quete": true` le sont, comme décidé.
- **Plafond** : il peut retirer une dépouille sortie du cadre depuis peu, près du joueur, mais jamais à moins de 6 m ni dans le cadre.
- **Accès direct** à `ReseauLieux._attribue` (statique) depuis `ReseauCorps.diffuser_retrait`.
- **Fusion** avec `audit/avant_carte_1203` (4e2f7283), essayée avec `git merge-tree` : 2 conflits, triviaux.
  - `monde.gd` `exporter_monde` : garder la garde `tertre != null` de la base ET la boucle `morts_purges`.
  - `tous_les_tests.sh` : garder `--monde=leger` de la base et ajouter la ligne `test_depouilles`.
  - Lot C a remplacé `ReseauCorps.en_ligne()` par `ReseauLieux.coop_actif()` dans `Butin.fouiller` et `_process`. Mon code passe par `ReseauCorps.est_invite()`, `en_ligne()` et `est_hote()` : à aligner si le lot C a changé leur sens.
- **Lot G** : `draugr.gd` lignes 591-600 ne sont pas touchées. Seul `_laisser_butin` change (3 lignes).
