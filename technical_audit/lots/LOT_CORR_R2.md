# LOT CORR R2 : deux échecs de la suite STRICT=1 sur audit/corrections_1205 (3c5f3bc7)

Branche `corr/regr_1206` (worktree `nordique_regr`), depuis 3c5f3bc7. Rien n'est fusionné.

## 1. test_vie : « réveil à pied : les 18 civils sont à leur poste… » (16 ou 17 sur 18)

### Bissection
Le test est ALÉATOIRE (les villageois tirent `randf()` global, non graîné : promenades, haltes, délais), donc un seul passage ne prouve rien.
Passages observés (`--nouvelle --paisible --fixed-fps 60`, machine calme) :

| Commit | Résultat « réveil à pied » |
|---|---|
| f50331be (corr/vie) | OK (rapport de Max) |
| fba7af63, 45a32352, 42e1ccba (fondations 0-2), 5592f086, 513a1fab, f496e94f | OK, 1 passage chacun |
| 94c4e68c (râtelier T2) | réveil OK mais « danger passé : 17 / 18 » en échec : même symptôme, plus tard dans le test |
| 3c5f3bc7 (HEAD) | ÉCHEC 5 fois sur 7 passages (16, 17, 17, 16, 17 sur 18) |

Aucun commit ne « casse » le comportement : aucun diff de 42e1ccba..3c5f3bc7 ne touche un villageois (objets cassables, lambdas à
références faibles, râtelier de la grotte). La fréquence d'échec a varié avec l'ordre des tirages aléatoires ; la cause est une impasse
latente, découverte par la bissection puis diagnostiquée.

### Cause (instrumentation temporaire dans le test, non conservée)
Sur le pont du village (x ≈ 44, z de 47 à 57,2 : pont_s ↔ pont_n), la **ronde de la rue** (`Garde_ronde_rue`, va-et-vient de 49,8 à 86 m)
croise des villageois qui rentrent à leurs postes dans l'autre sens. Face à face :
- les deux corps (CharacterBody3D) se bloquent mutuellement dans `move_and_slide` ;
- le garde ne cède qu'au JOUEUR (`_doit_ceder`) ; ses blocages le font seulement sauter au point suivant de sa route, sans bouger ;
- les villageois épuisent leurs 3 replanifications (`REPLANS_MAX`) ; comme le joueur du test est à 11 m (`EvitementActeur.vu` : < 12 m),
  ils ne sont jamais replacés d'un coup (règle « jamais de saut sous les yeux du joueur ») : ils réessaient indéfiniment.
Mesures : garde figé en (44,2 ; 50,495) de t+35 s à t+70 s, `hab_paysanne_1` et `hab_chasseresse_2` figés en (44,0 ; 50,8 / 51,5),
`vu = true`, `repl = 3`, intersection physique : « Garde_ronde_rue » à 0,2 m. Dans les passages réussis le garde et les civils se
croisent par hasard de timing.
C'est un vrai défaut du jeu (impasse permanente sur le pont quand le joueur est près), pas un défaut du test.

### Correctif
`EvitementActeur.laisser_passer(corps)` (scripts/evitement_acteur.gd) : les CharacterBody3D vivants (hors joueur) qui touchent `corps` au
dernier `move_and_slide` cessent de se bloquer mutuellement pendant 3 s (exceptions de collision réciproques, rendues par minuterie à
références faibles), ils se croisent comme deux passants. Appelé :
- par `Villageois` quand il est coincé (`_bloque > 3`, piétinement, `_t > 120`), avant la logique « vu / replanifier / replacer » ;
- par `GardeVillage` quand `_bloque > BLOCAGE_T`, avant de sauter au point suivant.
Rien d'autre ne change : le joueur reste solide, le décor aussi.

## 2. test_chargement : « carte de sol : cache valide (statut « perime ») »
La signature SHA-256 de `assets/sol/carte_sol.res` / `carte_traces.res` inclut le TEXTE de `res://scripts/sol.gd` (docs/SOCLE_TECHNIQUE.md §6).
Les fondations 0-2 (aab92675) ont remplacé les littéraux de `sol.gd` par `EtendueMonde.*` (même valeurs : 960, 0,25, −120) : la signature
change, le cache est déclaré périmé, le jeu recalcule (0,6 s de plus au chargement) et le test le dit. Ce n'est PAS une empreinte instable :
la signature est déterministe (relue « lu » dans un autre processus après régénération). Précédent identique : b37e1181, e5c50e8f.
Correctif : `precalculer_tout.gd -- --seulement=carte_sol` (≈ 58 s), fichiers `carte_sol.res` et `carte_traces.res` commités.
Vérification `--verifier --seulement=carte_sol` : code 0 (calcul direct identique octet par octet au cache).
`rues_village` n'était pas périmé (statut « lu »).

## Tests (STRICT=1, sortie réelle de tous_les_tests.sh, code à dde3fb47)
```
OK     test_chargement (48 s) [SE 0 ERR 42 WARN 217 FUITE 3 RID 8 ORPH 0]
OK     test_chargement (91 s) [SE 0 ERR 41 WARN 107 FUITE 3 RID 7 ORPH 0]   (le motif « chargement » couvre 2 tests)
OK     test_vie (213 s) [SE 0 ERR 41 WARN 106 FUITE 3 RID 7 ORPH 0]
OK     test_gardes_village (81 s) [SE 0 ERR 41 WARN 107 FUITE 3 RID 7 ORPH 0]
OK     test_marche_pnj (25 s)   OK test_villageois (29 s)   OK test_pnj_village (24 s)
OK     test_sommeil (129 s)     OK test_crime_sommeil (68 s)   OK test_patrouille (29 s)
```
test_vie lancé en plus 4 fois seul (2 worktrees en parallèle, 2 tours) : « OK réveil à pied (18) », `ECHECS : 0` à chaque fois
(contre 5 échecs sur 7 avant correctif). Les ERROR du relevé sont l'addon epic-online-services-godot absent (attendu).
Limite : test_vie reste aléatoire (randf global) ; l'impasse corrigée était la seule observée, la fréquence d'échec avant correctif
(≈ 70 %) rend 4 réussites sur 4 + 1 sous STRICT=1 significatives sans être une preuve.
