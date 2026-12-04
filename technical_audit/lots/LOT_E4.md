# Lot E4 — croissance mémoire de la session de 8 h (s8h_521dc198)

Branche `audit/fix_e4_croissance` (worktree `nordique_lotG`), partie de 7c09a96f. Consigne : CONSIGNE.md §7.
Aucune fonctionnalité retirée, aucun changement de gameplay ni de visuel.

## 1. Ce que dit la session de 8 h (session.csv, 480 relevés)

| Mesure | Référence → fin | Lecture |
|---|---|---|
| nœuds | 17 998 → 21 824 (pente 2e moitié +192/h) | +4 400 dans les 15 premières minutes (chauffe : premiers combats, premières grotte/crypte, caches paresseux), puis bruit 21,5–22,3 k. La pente s'explique surtout par la population : régression nœuds ~ ennemis vivants (~39 nœuds), morts (~96), `corps_butin` (~10, 0 → 79, surtout des sacs lâchés par le bot, sauvegardés par conception). Reste non expliqué ≈ +45 nœuds/h. |
| orphelins | 447 → ~1 000 | Marche à la chauffe, puis plateau 966–1 092 (gabarits mis en cache hors de l'arbre, voir §3). |
| mémoire statique | 1 246,6 → 1 494,9 Mo (+1,52 Mo/10 min ; 9,1 Mo/h sur la 2e moitié) | Marches de +15 à +35 Mo à t ≈ 420, 10 510, 12 672, 19 278, 25 643 s, sans variation de nœuds correspondante, sans lien avec les erreurs SCRIPT (statuts.gd:159, liquides.gd:196, autre lot). |
| RAM processus | +10,9 Mo/h | voir §5 |

## 2. Reproduction ciblée (25 min chacune, headless, bot `session_longue_solo.gd`)

Nouveaux outils : `--seules=a,b` (n'active que ces actions) et `--inventaire` (inventaire des nœuds par classe:script, arbre `A`,
orphelins `O`, racines orphelines `O^`, écarts au relevé de référence à chaque minute et à la fin) — `outils/lot_t_commun.gd`
(`inventaire`, `inventaire_ecarts`), `outils/session_longue_solo.gd`. Sorties : `audit_sessions/e4/A_pnj_tk`, `audit_sessions/e4/B_combat`.

| Session | Actions | Nœuds | Orphelins | Mém. statique | Lecture |
|---|---|---|---|---|---|
| A | pnj, télékinésie, marcher | 17 997 → 18 759, pente 2e moitié −1 492/h | 447 → 789 (marche unique à t≈300) | 1 246,8 → 1 283,7, pente 2e moitié +0,16 Mo/10 min | plateau. `RigidBody3D:objet_vivant.gd` oscille 1 123–1 319 selon la position (réveil/sommeil des objets) : borné. |
| B | combat, sorts, armes rapides, équiper, marcher | 17 997 → 20 167 | 447 → 789 (marche à t≈120) | 1 244,4 → 1 344,0 ; **plate de t=300 à t=1 515 s (1 338–1 348 Mo)** | la montée = 30 dépouilles au plafond `Butin.MAX_DEPOUILLES` (ragdolls : +208 PhysicalBone3D, +30 Skeleton3D, +29 Decal), marche +49 Mo à t=302 avec +35 squelettes en vie. Puis plateau. |

Les critères « pente » du verdict LT échouent pour B parce que la fenêtre de 25 min contient la montée jusqu'au plafond des
dépouilles ; une fois le plafond atteint, rien ne grossit. Les orphelins supplémentaires (+150 MeshInstance3D, +71 Node3D, +42 Marker3D,
+17 Skeleton3D, +14 racines `TripoDraugr`) sont les gabarits `EnnemisNordiques._modeles` / caches d'armes : une entrée par variante
(clé finie), pas par ennemi.

Plafonds vérifiés : dépouilles `Butin.MAX_DEPOUILLES = 30` tenu (B : `butin.gd` 30 en fin) ; registres de `scripts/bornes.gd` (lot J) non
concernés par les écarts observés.

## 3. Coupable trouvé et corrigé : `CasseObjets._decoupes` (scripts/casse_objets.gd)

- Cache `static var _decoupes` / `_donnees`, clé `"<id d'instance du maillage>|<matière>"`, jamais vidé.
- `Cassable.casser()` sur un objet **déplacé** (`deplace = true` : saisi par la télékinésie, bousculé par un choc) découpe
  `_maillage_entier()`, un ArrayMesh NEUF propre à l'objet. Chaque casse de ce type laissait donc une entrée à vie (clé d'un maillage
  libéré, jamais relue) avec les ArrayMesh de tous ses morceaux.
- Mesure (test ci-dessous, tonneau 24 côtés) : **+1 entrée et ≈ 58 Ko de mémoire statique par casse**, sans borne (un objet plus gros
  coûte plus). Le chemin des objets vivants (`objet_vivant.gd`, maillage partagé `ObjetsVivants._maillages`) restait borné.
- Correctif : `_sources` (clé → WeakRef du maillage source), noté par `_noter_source()` dans `preparer()` et `morceaux()` ; à chaque
  nouvelle entrée, les entrées dont le maillage source est libéré sont retirées des trois dictionnaires (sous `_verrou`, en sautant une
  découpe encore en cours dans `_taches`). Un maillage vivant garde son cache : aucune découpe en plus, rendu des éclats inchangé.

## 4. Tests

Nouveau : `outils/test_croissance_e4.gd` (ajouté à `outils/tous_les_tests.sh`) — 10 cycles de chauffe, puis 120 × (cassable monté,
déplacé, cassé, libéré) ; seuils : cache +2 entrées, nœuds hors éclats +10, orphelins +5, MEMORY_STATIC +1 Mo.

| | cache `_decoupes` | nœuds hors éclats | orphelins | MEMORY_STATIC | verdict |
|---|---|---|---|---|---|
| sans correctif (7c09a96f) | 10 → 130 | 48 → 46 | 0 → 0 | 332,85 → 339,86 Mo (+7,0) | **ECHEC** (2), rc=1 |
| avec correctif | 1 → 1 | 48 → 47 | 0 → 0 | 332,76 → 332,86 Mo (+0,1) | **OK**, rc=0 |

Non-régression avec le correctif : `test_cassables`, `test_cassables_partout`, `test_casse_realiste` : ECHECS : 0, rc=0.

## 5. RAM : moteur / pilote contre jeu

- Session headless : serveur de rendu factice, aucun pilote GPU dans le processus.
- Sur les 8 h, RAM du processus − mémoire statique Godot = 272–321 Mo, presque constante (dérive ≈ +1,4 Mo/h).
  **≈ 85 % de la croissance de RAM (10,9 Mo/h) est donc de la mémoire statique Godot**, c'est-à-dire des allocations faites par le
  jeu ou pour lui via l'allocateur de Godot (Jolt et les maillages du serveur de rendu factice passent aussi par lui) ; ≈ 1,5 Mo/h
  est hors Godot (allocateur système, bibliothèques).
- En jeu fenêtré, la part « pilote » ne peut pas être mesurée ici (headless) ; elle n'entre pas dans les 10,9 Mo/h mesurés.

## 6. Ce qui reste

- Les marches de mémoire statique de la session de 8 h (+15 à +35 Mo, 5 fois) ne se reproduisent pas dans les scénarios pnj/TK et
  combat de 25 min (plateaux). Les actions absentes de A et B — grotte (103), crypte (117), intérieur (142), sauvegarde (83), mort (53),
  menus (216), ramasser_jeter (133) — sont les candidates ; aucune corrélation nette action ↔ marche n'apparaît dans le journal de 8 h.
  Prochaine étape : mêmes sessions de 25 min avec `--seules=interieur,crypte,grotte,marcher --inventaire` puis
  `--seules=sauvegarde,mort,menus,marcher --inventaire`.
- La part de la mémoire statique due aux casses dans les 8 h n'est pas chiffrable (nombre de casses non journalisé) : le correctif
  supprime une fuite certaine, sans prétendre expliquer les 100 Mo.
- Hypothèse non prouvée : seuils hauts conservés par les blocs de RID_Owner / de l'allocateur après les pics d'ennemis.
- Vu en passant (autre lot) : A journalise 3 × « Can't disable contact monitoring during in/out callback » et 3 × « Disabling a
  CollisionObject node during a physics callback » pendant « marcher » (TK).
