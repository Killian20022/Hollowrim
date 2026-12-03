# Lot V — échecs de la suite complète après fusion des lots S, F, J, T, C, R, G, L

Branche `audit/avant_carte_1203` (worktree `Jeux/nordique_audit`), à partir de f2b05d13. Aucune nouvelle fonctionnalité, gameplay et
direction artistique inchangés. Point de départ : `STRICT=1 HORODATE=1 TEMPS_MAX=600 outils/tous_les_tests.sh` → 99 OK, 70 ÉCHEC
(journaux `/tmp/suite_fusion2/20261203_181418/`). Godot 4.7.2, un seul Godot à la fois (`/tmp/godot_slot.sh`, `GODOT_MAX=1`), headless
sauf les deux comparaisons à fenêtre HORS ÉCRAN du §4. Sondes temporaires (`outils/_sonde_lotv*.gd`) supprimées, jamais commitées.
Vraie partie `user://sauvegarde.json` (%APPDATA%\Hollowrim) : md5 49aa2fb8… relevé avant le premier lancement, identique après (07:23).

## 1. test_menu_titre (nouvel échec de logique) — cause : copies de secours d'autres tests, comportement du lot S correct

- Reproduit : avec `sauvegarde_test_83a72777.json.bak/.bak2` (laissés par les tests précédents) → 2 ÉCHEC ; ces deux fichiers mis de côté
  → OK ; base du lot S (`Jeu.sauvegarde_valide` de cfa21d09 remis en place le temps d'un lancement, `.bak` présents) → OK.
- Mécanisme : `{ corrompue }` écrit dans la sauvegarde de test → `Sauvegardes.lire_partie` → `reparer` trouve un `.bak` sain, garde
  l'illisible en `.corrompue` et le remplace → « Continuer » actif. C'est la récupération VOULUE par le lot S (E-05/E-06). Pas de défaut.
- Correction du TEST (765067e0) : satellites (`.bak`, `.bak2`, `.corrompue`, `.tmp`) mis de côté au début et remis à la fin ; deux cas :
  illisible SANS secours → grisé, focus Nouvelle partie ; illisible AVEC `.bak` sain → actif, focus Continuer, partie du `.bak`, illisible
  gardé en `.corrompue`. Vérifié avec et sans `.bak` présents au départ : OK, et satellites identiques (md5) après le test.
- Isolement : les autres tests qui écrivent une sauvegarde volontairement illisible n'utilisent pas le fichier partagé
  (`test_sortie` : dossiers temporaires ; `test_autosave` : `Sauvegardes.ecrire` refuse l'illisible ; `test_sauvegarde_robuste` : efface
  tout par `Sauvegardes.effacer`). Les `.bak` laissés par `remove_absolute` restent sans effet ailleurs (une cible ABSENTE n'est jamais
  recréée depuis un `.bak`). Les tests qui écrivent vérifient `!= "user://sauvegarde.json"` avant tout.

## 2. « Lambda capture at index 0 was freed » (35, test_sauvegarde_robuste) — OUVERTE, source dans butin.gd (fichier du lot D)

- Localisé par sonde (Logger + lambda instrumentée, puis rétablie) : les 35 erreurs sont les 35 lambdas
  `func() -> void: poser_sur_terrain(m)` de `Butin.modele_depouille` (butin.gd:114-116, commit 09c862d7, ANTÉRIEUR à l'audit), branchées
  sur `physics_frame` par le `tree_entered` différé de chaque dépouille. Le test appelle `m.charger()` plusieurs fois dans la MÊME image
  (T-S3, T-S2, E-10) : chaque chargement crée les dépouilles, le suivant les libère, puis au `physics_frame` suivant la lambda trouve sa
  capture `m` libérée. Ni le fil d'autosauvegarde ni `Sauvegardes.ecrire` ne sont en cause (lambda du fil : ne capture que tableau et
  chaînes).
- Risque en jeu : faible et sans effet fonctionnel (`poser_sur_terrain` reçoit null et sort) ; seulement une ERROR au journal quand une
  dépouille est libérée entre son entrée en scène et l'image physique suivante (deux chargements rapprochés, ou un retrait immédiat —
  à surveiller avec le retrait des dépouilles du lot D).
- Non corrigé ici : butin.gd est en cours de modification par le lot D (consigne : ne pas y toucher). Correctif proposé (même
  comportement, plus de capture d'objet) :
  ```gdscript
  	var ref := weakref(m)
  	m.tree_entered.connect(func() -> void:
  		var n := ref.get_ref() as Node3D
  		if n != null and n.is_inside_tree():
  			n.get_tree().physics_frame.connect(func() -> void: poser_sur_terrain(ref.get_ref() as Node3D), CONNECT_ONE_SHOT), CONNECT_ONE_SHOT | CONNECT_DEFERRED)
  ```
  À appliquer après la fusion du lot D ; test : `test_sauvegarde_robuste` (doit passer à 0 « Lambda capture » en STRICT).

## 3. armure_visible.gd:1025 — VRAI défaut visuel, corrigé (ea27c229)

- Cause : branche « pantalon coupé » de `_filtrer` : `add_surface_from_arrays` sans les formes (blend shapes) alors que le maillage du
  joueur de base en a (poings, commit 630a54a3, antérieur à l'audit) → le moteur refuse la surface
  (`p_blend_shapes.size() != blend_shapes.size()`), le maillage filtré a 0 surface, puis `surface_set_material(0)` hors bornes.
- Effet joueur (mesuré par sonde, scène test_combat) : bottes seules, sans jambières → pantalon du joueur 0/1 surface, 0 triangle (il
  disparaissait) ; après correction 1/1 surface, 2064 triangles, visible. Cuirasse seule / cuirasse + bottes : inchangé (1/1).
- Correction : les formes sont calculées par `_formes_surface` (originales si les sommets n'ont pas changé, sinon neutres) et passées dans
  les deux branches. Pas de garde qui masquerait un maillage vide : la surface existe toujours.
- Tests : test_armures_hd 61/61, test_rpg_objets 58/58, test_armure_visible OK (837 lignes OK) ; 0 ERROR.

## 4. Classement de TOUTES les « ERROR: » hors liste des journaux STRICT (suite du 2026-12-03 18h14)

| Erreur | Nb / journaux | Classement | Preuve / correction |
|---|---|---|---|
| `Parameter "material" is null` | 130 / 59 | **liste blanche justifiée** (rendu factice) | 130/130 `at: …/servers/rendering/dummy/storage/material_storage.cpp:264` ; mêmes tests en fenêtre hors écran (Vulkan, Iris Xe) : test_autosave 0 (headless 2), test_gardes_maison 0 (headless 4, dont 2 en plein test au `free()` d'un garde) |
| `Lambda capture at index 0 was freed` | 35 / 1 | **ouverte** (§2) | butin.gd:116, fichier du lot D ; correctif proposé |
| `p_blend_shapes.size() != blend_shapes.size()` + `p_idx = 0 out of bounds` | 20 + 20 / 2 | **corrigée** (ea27c229) | §3 |
| `!is_inside_tree()` → `get_global_transform` | 12 / 1 (test_arc_joueur) | **corrigée** (c0d0fdf3) | `definir_apparence` retire l'ancien corps de l'arbre (libéré en fin d'image) : la magie (main_sort.gd:615, 4) et l'arc (arc_joueur.gd, 8) le croyaient encore bon (`is_instance_valid`). `CorpsMainsTps.installer` rebranche les paumes en 3e personne ; l'arc exige un squelette dans l'arbre. Après : 0, 65/65 |
| `Hull building failed` + `Parameter "jolt_shape" is null` | 1 + 1 / 1 (test_collisions_lame) | **corrigée** (30e9aef2) | requête nulle = coup qui traverse. Sonde : œil fixe, pointes déplacées de 6,4 / 8,8 mm, épaisseur jugée 17,7 mm (> 5 mm, le garde-fou de 873697e3 ne la voyait pas). Balayage < 2 cm → nappe de rayons. Après : 0, 153/153 |
| `Failed to correctly scale body '…:<PhysicalBone3D#…>'` | 27 / 1 (test_gardes_maison) | **liste blanche justifiée** (à arbitrer) | échelle non uniforme VOULUE des gardes (`scale = (h*l, h, h*l)`), Jolt la traite en uniforme (1.0302/1.01 → 1.0235, ≤ 1,4 %) ; identique fenêtre et headless. Corriger = gardes uniformes (DA) ou formes recalculées dans le repère de l'os (réglage des ragdolls) : non fait |
| `Could not create directory: …/captures/test_sortie/…/pas_un_dossier/sous` | 1 / 1 | **liste blanche justifiée** | provoquée exprès par test_sortie (dossier de secours impossible) ; motif limité au chemin du test |

Hors STRICT=1 : fuites à la sortie (`RID allocations`, `resources still in use`, `Pages in use`, `ObjectDB`) relevées mais non traitées
(STRICT=2). En fenêtre seulement (non vu par la suite headless) : `10 shaders of type SceneForwardMobileShaderRD were never freed` à la
sortie, de la même famille.

## 5. Suite complète après le lot V

`STRICT=1 HORODATE=1 TEMPS_MAX=600 JOURNAUX=/tmp/suite_lotV outils/tous_les_tests.sh` (HEAD 8d4b6fc5, 6104 s, journaux
`/tmp/suite_lotV/20261203_202116/`, résumé `/tmp/suite_lotV.out`) : **163 OK, 6 ÉCHEC** (avant : 99 OK, 70 ÉCHEC).

| Échec | Nature | État |
|---|---|---|
| test_shaders_sans_discard, test_combat_epee, test_arme_deux_mains, test_coups_tps | logique, connus, antérieurs à l'audit | mêmes vérifications en échec qu'avant (empreinte identique) |
| test_vie | logique, connu | mêmes 5 vérifications de la rentrée/abri (comptes variables d'une simulation à l'autre : 6 échecs avant, 5 après ; aucun fichier de la vie touché) |
| test_sauvegarde_robuste | STRICT seul (35 « Lambda capture ») | ouverte, §2 (butin.gd, lot D) ; logique 68/68 OK |

Aucun nouvel échec de logique ; test_menu_titre OK. Plus aucune ERROR hors liste sauf les 35 du §2. Tests relancés un par un
pendant le lot (journaux `/tmp/lotV/`) : test_menu_titre (×4 : avec/sans `.bak`, base, corrigé), test_armures_hd, test_rpg_objets,
test_armure_visible, test_arc_joueur (×2), test_collisions_lame, test_gardes_maison (fenêtre + headless), test_autosave (fenêtre).
Non lancé : `STRICT=2` (fuites à la sortie), suites à fenêtre et réseau.

## Commits

765067e0 (test_menu_titre), ea27c229 (armure_visible), 30e9aef2 (trace_lame), c0d0fdf3 (corps_mains_tps + arc_joueur),
8d4b6fc5 (liste blanche), puis ce rapport.
