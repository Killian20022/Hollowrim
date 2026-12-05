# LOT FOND 0-2 — Fondations de l'agrandissement : empreintes par système, contrat de coordonnées, morts explicites

Branche `carte/fondations_0_2` (worktree `nordique_fond02`, base `a0843e99`). Feuille de route : WORLD_EXPANSION_READINESS.md §2 (P-1, P-2)
et §3 (étapes 0, 1, 2) ; ARCHITECTURE_REVIEW.md §6 (recommandations 1 et 2).

**Rien n'a été exécuté** : interdiction de lancer Godot avant 22h10 (session de validation de 8 h sur la machine). Le code a été relu
à la main (typage, chemins `res://`, constantes, ordre des signaux). Les chiffres attendus ci-dessous sont des **attentes**, pas des
mesures. Validation : `bash outils/valider_fondations_0_2.sh` (après 22h10).

Commits : `7aa9e12a` (étape 0), `10e5ca85` (étape 1), `b1923be1` (étape 2), `b3a5d2c4` (script de validation), puis ce rapport.

## 1. Ce qui est fait

### Étape 0 — empreintes par système (`outils/empreinte_systemes.gd`)
- Part de `outils/empreinte_monde.gd` (lot L) : même construction (`--nouvelle`, arbre en pause), mais une ligne
  `SYSTEME <nom> n=<entrées> md5=<hex>` par système, puis le détail en lignes `D <nom> <entrée>` (pour trouver la différence).
- Systèmes : `relief` (octets de `hauteurs_maillage` + `hauteur()` sur une grille de 1 m décalée de 0,5 m + hauteurs de référence des
  lieux), `foret` (arbres + poses MultiMesh de vegetation / sous_bois / details_sol + `CollisionsArbres`), `rochers` (rochers.gd,
  sol_v2.gd, `CollisionsRochers`, `SolV2Decor`), `village` (sous-arbre du village, abords / rues / mobilier / eau, PNJ),
  `grotte`, `crypte` (tertre + crypte), `ennemis` (id@position), `ennemis_pos` (positions sans les ids), `cercle`, `reste`
  (tous les autres Node3D : rien n'échappe), `rng`.
- Les poses MultiMesh viennent de `Instanciation.journal` (les MultiMesh sont vides en `--headless`), rangées par fichier source
  sans numéro de ligne.
- N'utilise que ce qui existe à `a0843e99` : la même commande tourne avant et après (le script la recopie dans le worktree de base).

### Étape 1 — contrat de coordonnées (`scripts/etendue_monde.gd`, `class_name EtendueMonde`)
- Source unique : `TAILLE` 240, `CASES` 120, `MORCEAU` 30, `DEMI`, `ORIGINE`, `PAS`, `NOEUDS`, `COTE_MORCEAU` (60 m) ;
  bords actuels (`LIMITE_JOUEUR` 108, `BORD_SAPINS` 116, `BORD_DECOR` 112, `BORD_GROS_ROCHERS` 118, `RAYON_POURTOUR` 100,
  `CUVETTE` (70, 118) × 24) ; lieux (`CERCLE`, `VILLAGE`, `TUMULUS`, `TUMULUS_DISQUE` + variantes `_XZ`).
- Constantes et fonctions pures, aucune `static var`. Grille des morceaux **sans borne** : `cle_morceau(x, z)` (alignée sur l'origine,
  toute coordonnée), `coin_morceau`, `local_morceau`, `morceaux_du_terrain`, `rect`, `dans_terrain` (terrain généré aujourd'hui, pas
  une borne du jeu). Les 4 × 4 morceaux de `monde._terrain` tombent exactement sur cette grille (−120 est un multiple de 60).
- **Valeurs identiques au bit près** : toutes les valeurs dérivées (120 − 12 = 108, etc.) sont exactes en flottant. Là où l'ancien code
  écrivait `x + 38.0`, le nouveau écrit `x - EtendueMonde.CERCLE.x` (x − (−38) == x + 38 en IEEE), sans passer par un `Vector2` float32
  qui arrondirait autrement.
- `monde.gd` garde ses noms (`monde.TAILLE`, `monde.CERCLE`…) comme alias : les lectures existantes (details_sol, rues_village,
  eau_village, objet_monde, village, carte_monde) ne changent pas.
- Shader `ps1.gdshader` (variante couche de neige) : la grille du relief vient de l'uniform `relief_grille` (posé par `CoucheNeige`
  depuis EtendueMonde) et de `textureSize(relief_hauteurs, 0)` ; plus de 120 / 119 / 4,0 en dur.

### Étape 2 — invariants d'état
- **Ensemble explicite des morts** (`monde.ennemis_morts`, id de donnée → vrai) : écrit au signal `mort` (`_sur_mort_ennemi`), relu de
  la sauvegarde (`importer_monde`, instantané coop). Un ennemi **vivant** libéré quitte le registre (lot D, inchangé) mais **n'est plus
  mort**. `morts_purges` et la règle « libéré = mort » sont retirés ; `_purger_registre` ne compte plus mortes les entrées libérées.
- `liste_morts()` (sauvegarde et instantané coop) = ensemble explicite + morts encore au registre (mort constatée sur l'instance) +
  `morts_charges` du tertre et de la grotte. Aucun id n'est ajouté parce qu'une instance manque.
- API : `est_mort(id)`, `marquer_mort(id)`, `oublier_mort(id)` ; `tertre.gd` et `grotte_jeu.gd` appellent `oublier_mort` à la place de
  `morts_purges.erase` (mort du joueur sous terre).
- Bêtes sauvages de la faune (méta `faune_territoire`, posée par Faune) : jamais mortes pour toujours (comme avant : Faune les retirait
  du registre). Domestiques : mortes pour toujours (comme avant).
- **Identifiants de données** : `DRAUGRS_SURFACE` porte ses ids (`guerrier_0`, `sbire_1`, `sbire_2`, `guerrier_3`, `sbire_4`), les mêmes
  que le rang donnait. Raison : l'id sert de graine (apparence, arme, bourse, `ennemi:<id>` du butin) et de clé de sauvegarde ; le
  changer aurait changé ce que voit le joueur et cassé les sauvegardes. `_ident_de` : id de données, sinon nom du boss (draugrs), sinon
  id d'ordre `type_n` réservé aux tests et outils (`push_warning` en jeu). Plus aucun ennemi du jeu normal n'en reçoit.
- `scripts/ids_monde.gd` (`class_name IdsMonde`) : format des futurs ids `lieu:local` et `m<x>_<z>:local` (morceau), table
  `ALIAS_ENNEMIS` (vide), `alias()` en chaîne.
- **Migration** : `Migration.normaliser_morts` est appliquée à toute sauvegarde lue (v1, v2) : alias, doublons retirés, ordre gardé ;
  rien n'est réécrit si rien ne change. **Pas de changement de version** (même clé, mêmes ids) : un ancien exe relit le fichier.

### Tests (dans `outils/`, style des tests existants, ajoutés à `tous_les_tests.sh`)
| test | étape | monde | contenu |
|---|---|---|---|
| `test_contrat_coordonnees.gd` | 1 | non | cohérence et valeurs d'avant ; constantes reprises = EtendueMonde ; Lieux.LIEUX d'accord ; 28 littéraux absents (« grep = 0 ») ; défauts des shaders ; grille sans borne (5 km, 1 000 km) |
| `test_ids_migration.gd` | 2 | non | format des ids, alias (chaîne, boucle), vraie sauvegarde v1 inchangée, v2 (doublons, alias, non-texte), idempotence, JSON, validation |
| `test_morts_explicites.gd` | 2 | oui | ids du cercle ; vivant libéré ≠ mort ; tué puis libéré = mort ; `est_mort` au « rechargement » ; aller-retour exporter → JSON → Migration → importer ; faune ; `oublier_mort` ; id d'ordre |
| `test_depouilles.gd` (modifié) | 2 | oui | l'ancien contrôle « ennemi libéré : toujours compté mort » devient « vivant libéré : pas mort » |
| `empreinte_systemes.gd` | 0 | oui | empreintes par système, 2 processus base + 2 branche |

`test_morts_explicites` est écrit pour **échouer proprement à la base** (ECHEC, pas d'erreur de script) : le script le vérifie.

## 2. Littéraux retirés (fichier:ligne à la base a0843e99) — 42 lignes, 13 fichiers

| fichier | lignes | littéral → remplacé par |
|---|---|---|
| scripts/monde.gd | 11, 12, 13 | `240.0`, `120`, `30` → `EtendueMonde.TAILLE / CASES / MORCEAU` |
| scripts/monde.gd | 15, 16, 32, 41 | `CERCLE`, `VILLAGE`, `TUMULUS`, `TUMULUS_DISQUE` → lieux d'EtendueMonde |
| scripts/monde.gd | 540 | `smoothstep(70.0, 118.0, …) * 24.0` → `CUVETTE`, `CUVETTE_HAUTEUR` |
| scripts/joueur.gd | 22 | `LIMITE := 108.0` → `EtendueMonde.LIMITE_JOUEUR` (clamp 592-593 inchangé, lit LIMITE) |
| scripts/vegetation.gd | 56, 57 | `±116.0` → `BORD_SAPINS` |
| scripts/vegetation.gd | 95, 96 | `±112.0` → `BORD_DECOR` |
| scripts/vegetation.gd | 199 | `Vector2(-38.0, -54.5)` → `TUMULUS_DISQUE` |
| scripts/vegetation.gd | 229, 250 | `x + 38.0, z + 34.0` → `x - CERCLE.x, z - CERCLE.z` |
| scripts/rochers.gd | 11, 12 | cercle, butte → `CERCLE_XZ`, `TUMULUS_DISQUE` |
| scripts/rochers.gd | 48, 49 | `±112.0` → `BORD_DECOR` |
| scripts/chemins.gd | 18 | `CONE_CIBLE (-38, -34)` → `CERCLE_XZ` |
| scripts/abords_tumulus.gd | 7 | `BUTTE (-38, -54.5)` → `TUMULUS_DISQUE` |
| scripts/sol.gd | 10, 13 | `960`, `-120.0` → `CASES * 8`, `ORIGINE` |
| scripts/sol_v2.gd | 11 | `Vector4(±119.5)` → `ORIGINE + 0.5`, `DEMI - 0.5` |
| scripts/sol_v2.gd | 291 | `> 100.0` → `RAYON_POURTOUR` |
| scripts/sol_v2.gd | 355, 357, 413, 415 | `±118.0` → `BORD_GROS_ROCHERS` |
| scripts/couche_neige.gd | 27 | `n != 121` → `EtendueMonde.NOEUDS` (+ pose `relief_grille`) |
| scripts/eau_village.gd | 49 | `_demi := 120.0` → `DEMI` |
| scripts/menu/carte_monde.gd | 42, 44 | `demi := 120.0`, `n := 121` → `DEMI`, `NOEUDS` |
| scripts/menu/carte_monde.gd | 480, 503, 524 | cercle, butte, façade du tertre → lieux d'EtendueMonde |
| scripts/banc_fps.gd | 181 | `(44, 40)`, `(-38, -34)` → `VILLAGE_XZ`, `CERCLE_XZ` |
| shaders/ps1.gdshader | 425 | `clamp(…, ivec2(120))` → `textureSize(relief_hauteurs, 0) - 1` |
| shaders/ps1.gdshader | 428 | `4.0` (2 × pas) → `2.0 / relief_grille.z` |
| shaders/ps1.gdshader | 432, 433 | `(p + 120.0) * 0.5`, `ivec2(119)` → `relief_grille`, `textureSize - 2` |

Étape 2 : `monde.gd` 1378, 1398 (ids `type_<rang>`), 1421, 1428, 1788, 2070 (règle « libéré = mort »), `tertre.gd` 1027, `grotte_jeu.gd` 734.

### Volontairement laissés (et pourquoi)
- **Défauts d'uniforms** `ps1.gdshader:29` (`carte_rect`), `carte_terrain.gdshader:11` (`rect`) : toujours reposés en jeu (sol.gd:132,
  carte_monde.gd:265) ; `carte_rect` sert aussi à TOUS les matériaux PS1, le neutraliser risquait de changer leur rendu. Le test vérifie
  qu'ils valent EtendueMonde. `brume_dist` (112, 205) de `carte_terrain.gdshader:17` et `carte_objet.gdshader:10` : défauts jamais
  utilisés (carte_monde.gd:246 les pose), à revoir avec la carte en tuiles (étape 9).
- `tertre.gd:1009` (« sous terre » décidé par l'altitude) : le remplacer par un volume de lieu change un comportement → étape 7.
- `zone_biome.gd:5-8` (zone témoin du biome) : c'est le biome (P-5, étape 10), pas l'étendue.
- `grotte_acces.gd:73` (x 89..105), `relief_village.gd:21` (`BOITE`) : coordonnées propres à un lieu → étape 6 (lieux comme unités).
- `rpg/lieux.gd` LIEUX : copie des positions pour la carte, vérifiée par le test (et déjà par test_onglet_carte).
- Rayons de jeu (gel 120/110 m, PERTINENCE 120 m réseau/faune, camera.far 90 m) : pas des bornes du monde.
- `arriere_plan.gd` (horizon peint) : étape 9.

## 3. Points incertains — à vérifier EN PREMIER à l'exécution

1. **Cache des `class_name`** : deux nouvelles classes (`EtendueMonde`, `IdsMonde`) lues par des constantes de monde.gd, sol.gd, joueur.gd
   et par l'autochargement BancFps. Sans `--import` préalable, tout script qui les nomme échoue (« Identifier not declared »). Le script
   lance `--import` et contrôle `global_script_class_cache.cfg`. Godot écrira aussi des `.uid` pour les nouveaux scripts (à commiter).
2. **Constantes externes dans des `const`** : `const TAILLE := EtendueMonde.TAILLE` (précédent dans le dépôt : `menu_style.gd:11`),
   `const TAILLE := EtendueMonde.CASES * 8` (sol.gd), `const MONDE := Vector4(EtendueMonde.ORIGINE + 0.5, …)` (sol_v2.gd),
   `DRAUGRS_SURFACE` qui lit `CERCLE.x` à travers l'alias. Je les crois toutes réductibles par l'analyseur ; si l'une refuse, la
   remplacer par la valeur écrite dans EtendueMonde (pas par un littéral).
3. **Ids du cercle = rang d'avant** : j'ai déduit `guerrier_0 … sbire_4` du code (les draugrs du cercle sont les premiers enregistrés) et
   des tests existants (test_sauvegarde « sbire_4 », test_ennemis_nordiques). L'empreinte `ennemis` (et la globale du lot L) base =
   branche le prouve ou le dément.
4. **Empreintes « monde inchangé »** : attendu `systemes_base_1.sys` = `systemes_branche_1.sys` et md5 lot L base = branche. Si `relief`
   ou `rochers` diffère : regarder d'abord sol_v2 (grilles `±BORD_GROS_ROCHERS`) et vegetation (`exclu_decor`, `distance_ruines`).
   Si seul `reste` diffère : un nœud non classé (nom ou position) ; le détail `D reste` le montre.
5. **Journal d'Instanciation sans source** : il dépend de `get_stack()` ; si le journal affiche « N sans fichier source », les poses
   MultiMesh tombent dans `reste` (l'empreinte reste valable, mais moins fine par système).
6. **Couche de neige** : `(p - relief_grille.xy) * relief_grille.z` au lieu de `(p + 120.0) * 0.5` : mêmes valeurs, mais le compilateur
   GPU peut contracter différemment (FMA) → écart possible de l'ordre de l'ULP sur la hauteur de la couche. Elle est invisible au repos ;
   à regarder seulement sur des empreintes de bottes (capture avant / après si besoin).
7. **test_depouilles** : son contrôle n° 3 change de sens (voulu). Les autres contrôles du test ne dépendent pas de la règle retirée
   (à confirmer par l'exécution).
8. **Comportement changé (voulu) de l'étape 2** : un ennemi libéré vivant n'est plus sauvegardé mort ; l'instantané coop envoie
   aussi les morts relus de la sauvegarde (avant : seulement ceux du registre) ; en monde léger (tertre et grotte absents), les morts du
   cercle relus restent morts à la sauvegarde suivante (avant : perdus). Les anciennes sauvegardes ont pu enregistrer un ennemi libéré
   vivant : indiscernable, il reste mort.

## 4. Validation (après 22h10)

```
bash /mnt/c/Users/lopezk19/Jeux/nordique_fond02/outils/valider_fondations_0_2.sh
```
- crée `../nordique_fond02_base` (détaché sur a0843e99) si besoin, copie les `.godot` manquants depuis `nordique_corrFusion`, `--import` ;
- tests ciblés via `tous_les_tests.sh` (19 motifs, ~25 tests) ; `test_morts_explicites` sur la base (doit échouer) ;
- empreintes par système et globale, 2 processus de chaque côté ; résumé dans `captures/fondations_0_2/resume.txt` ;
- code de sortie = nombre de contrôles en échec. Options : `SANS_IMPORT=1`, `SANS_TESTS=1`, `SANS_EMPREINTES=1`, `GODOT_MAX`.

## 5. Ce qui reste ouvert
- Exécution de tout ce qui précède (aucun résultat mesuré dans ce lot).
- Captures avant / après (preuve de sortie de l'étape 1 dans la feuille de route) : non faites (Godot interdit) ; les empreintes
  couvrent la géométrie, pas le rendu des shaders.
- Ids de données des objets persistants hors ennemis (`objets_vivants` « lieu:genre:k », rang dans le lieu) : non traités.
- Étapes suivantes : 3 (relief pur, décision DA P-4) et 4 (graines par morceau), après les conditions du §6 de WORLD_EXPANSION_READINESS.
