# Lot corr V — test_vie (NEW-V1) : graphe de points de passage du village

Branche `corr/vie` (worktree `Jeux/nordique_corrV`), base 3aef5e82. Godot 4.7.2 headless via `/tmp/godot_slot.sh` (`GODOT_MAX=3`),
machine chargée (sessions longues d'autres agents en parallèle). Sondes temporaires (`outils/_sonde_corrV*.gd`, `outils/_test_vie_dbg.gd`
= test_vie + impressions de positions) jamais commitées, rangées dans `/tmp/corrV/sondes/` à la fin. Worktree temporaire de comparaison `Jeux/_corrV_base` (détaché sur 3aef5e82) laissé en place
(à retirer par `git worktree remove`).

## 1. Avant (base 3aef5e82)

`test_vie.gd -- --nouvelle --paisible` → **4 ÉCHEC** (journal `/tmp/corrV/vie_avant.log`) :

| contrôle | résultat | positions relevées |
|---|---|---|
| rentrée : 16 endormis | 13 / 16 | — |
| rentrée : personne en route | 3 en route | chasseuse à (52,82 ; 32,08) vers la porte des chasseurs (58,75 ; 28,65) ; hab_paysan_1 à (36,27 ; 82,96), porte (36,0 ; 81,09) ; hab_paysanne_1 à (37,32 ; 83,14), porte (36,7 ; 80,79) |
| réveil à pied : 18 à leur poste | 15 / 18 | hab_chasseur_1 5,2 m, hab_chasseresse_1 6,3 m, hab_chasseresse_2 3,4 m (état RENTRE) |
| danger passé : 18 de retour | 17 / 18 | hab_chasseur_1 à 4,9 m |

(L'audit en comptait 3 : le nombre varie d'une simulation à l'autre, cf. LOT_V §5.)

## 2. Causes (preuves par sonde de capsule, la même que `villageois.chemin_libre` : 0,35 × 1,8 m)

Carte d'occupation du village relevée au mètre (x 22-69, z 18-92) et au demi-mètre autour des deux points de blocage :

- **h5 (haute rue)** : la maison h5 occupe x 33-39, z 82-88 (sol 12,42). La chaîne fixe d'E7 (`_route_haute_rue`) finissait sur
  « le palier en face du but » = (clamp(36 ; 37,6..54,4) ; clamp(81,09 ; 83,0..90,2)) = **(37,6 ; 83,0), DANS la maison** (case
  bloquée). Les deux habitants entraient par le côté ouvert, puis visaient leur point de porte (z 81,1), derrière la façade : ils
  marchaient dans le mur (vitesse voulue 1,04-1,15 m/s, vitesse réelle 0). Ce n'était pas une rampe de collision.
- **Chasseurs** : la ligne droite place (39,5 ; 42) → porte des chasseurs (58,75 ; 28,65) passe à (52,8 ; 32,4), dans le bloc d'étals
  x 49-55, z 30-35 ; (52,8 ; 32,1) est le fond d'une poche concave (bloqué au nord z 30-31,5 et à l'est x ≥ 53) d'où le pilote
  (±30° à ±92°) ne sort pas. Même poche pour h1 → postes (57,4 ; 30,4) / (57,2 ; 28,4) au réveil. Sous les yeux du joueur
  (621eb725), pas de saut : il réessayait sans fin.
- Autres pièges vus en cours de route : la sonde voit le tablier du pont et les rampes de l'escalier comme des obstacles ; le passage
  entre le puits et l'étal (44,5 ; 38) est libre pour la sonde mais occupé par des civils (corps ignorés par la sonde).

## 3. Correctif

- `scripts/vie/graphe_village.gd` (nouveau, sans class_name, chargé par preload) : petit graphe AStar3D lu dans
  **`data/vie/graphe_village.json`** (18 nœuds, 19 arêtes vérifiées par la sonde, 3 arêtes `sans_sonde` pont → paliers de l'escalier).
  Aucune coordonnée dans le code. `route(n, a, b)` : accès par le nœud joignable en ligne droite le plus proche (8 candidats,
  même étage à 2,5 m près ; à défaut le plus proche à moins de 6 m), A*, raccourci d'un nœud à chaque bout si la ligne droite passe,
  détour refusé s'il dépasse 2,5 × la ligne droite + 15 m (départ dans la forge ouverte à 3 m de sa porte). `[]` → ancien repli (la place).
- `scripts/vie/vie.gd` : `_via` et `_sortie` passent par `_detour` (graphe, sinon la place). **Supprimés** : `_route_haute_rue` et
  `_en_haute_rue` d'E7 (chaîne fixe et bornes en dur x 30..58). `Vie.chemin(n, a, b)` : détour pour un civil coincé.
- `scripts/villageois.gd` (`_vers_but`) : coincé ET vu par un joueur → jusqu'à **3 détours par trajet** (`REPLANS_MAX`, remis à 0 par
  `rentrer`) demandés à Vie, sans raccourci et sans reprendre comme entrée le nœud qui l'a coincé ; ensuite l'attente / changement de
  côté d'avant. Pas de téléportation sous les yeux du joueur (le saut hors vue est inchangé).
- `outils/test_vie.gd` : nouveau contrôle « graphe du village » : pour chaque civil dont la ligne droite porte ↔ poste est barrée, tous
  les points de route sont libres (aucun point dans une maison), et les 4 civils coincés à l'audit (h5, h1) ont une route dans les
  deux sens. Il échoue sans le correctif (pas de graphe).

Coût mesuré (sonde, version à 5 nœuds candidats ; non remesuré à 8) : 1,7 à 9,1 ms pour deux routes porte ↔ poste (aller + retour) d'un civil, appelées aux changements de mode
seulement, étalés par l'emploi du temps.

## 4. Après

Commande : `GODOT_MAX=3 bash /tmp/godot_slot.sh "$GODOT" --headless --fixed-fps 60 --path <worktree> --script res://outils/test_vie.gd -- --nouvelle --paisible`
(base : worktree temporaire `Jeux/_corrV_base` détaché sur 3aef5e82 ; « dbg » = même test + impressions de positions). Journaux `/tmp/corrV/`.

| passage | code | graphe | endormis | en route | réveil | abri | retour | résultat |
|---|---|---|---|---|---|---|---|---|
| vie_avant | base | — | **13** | **3** | **15** | 10/8 | **17** | ÉCHEC (4) |
| base_dbg1 | base | — | **13** | **3** | **15** | **9/10** | **16** | ÉCHEC (5) |
| base_dbg2 | base | — | **13** | **3** | **15** | 9/8 | **16** | ÉCHEC (4) |
| vie_apres2-4 | intermédiaire (1 détour par point) | — | 16 | 0 | **14 / 16 / 17** | OK | 18 | ÉCHEC (1) |
| vie_apres5-6 | intermédiaire (contrôle trop strict) | **ÉCHEC** | 16 | 0 | 18 | OK | 18 / **17** | ÉCHEC |
| vie_apres7 | final (dbg) | OK | 16 | 0 | 18 | 8/8 | 18 | **OK** |
| vie_apres8 | final (dbg) | OK | 16 | 0 | 18 | **7/10** | 18 | ÉCHEC (1) |
| vie_final1 | final 201588a2 | OK | 16 | 0 | 18 | **7/9** | 18 | ÉCHEC (1) |
| vie_final2 | final 201588a2 | OK | 16 | 0 | 18 | **8/9** | **17** | ÉCHEC (2) |

- **Les 3 contrôles de NEW-V1 sont verts sur les 4 passages du code final** : rentrée 16/16 endormis (13 avant), personne en route
  (3 avant), réveil à pied 18/18 (15 avant). Positions après : plus aucun civil dans la poche (52,8 ; 32,1) ni sur la façade de h5.
- Contrôle du graphe (nouveau) : OK sur les 4 passages finaux ; échoue sur la base (pas de graphe).
- **test_vie n'est vert qu'une fois sur 4** : « les fuyards sont à l'abri » (12 s après l'alerte) échoue 3 fois sur 4 après, 1 fois sur 3
  à la base (9/10) ; « danger passé : 18 de retour » 1 fois sur 4 après (17/18), 3 fois sur 3 à la base. Échantillon trop petit pour
  trancher si le graphe rend la fuite plus lente ; voir §5.
- Non-régression : test_sommeil OK (2 passages, dont le code final), test_crime_sommeil OK (2 passages, dont le code final),
  test_villageois OK (rc 0, 0 SCRIPT ERROR, 2 passages dont le code final).

## 5. Ce qui reste ouvert

- **Quai / moulin à eau** hors du graphe : entre la berge (x 30-40, z 56,5-57) et la tête de pont, le passage sous la lanterne
  (41,4 ; 56,4) et le garde-corps est plus étroit que la capsule de la sonde ; arête non vérifiable, donc non déclarée. Les habitants
  du moulin et de h3 (poste au quai) gardent l'ancien comportement (ligne droite / place) ; ils n'échouaient pas.
- La sonde ignore les corps : une arête peut être bouchée par des civils arrêtés (cas du puits, arête retirée). Le détour par le
  graphe couvre le cas, au prix de petits allers-retours (hab_paysan_3 en fuite : place_n puis place_ne autour de l'étal).
- **« les fuyards sont à l'abri » reste intermittent** (3/4 après, 1/3 avant). Relevés (sonde dbg) des fuyards encore dehors à 12 s :
  hab_paysan_3, parti de son poste collé à l'étal (51 ; 30), contourne l'étal par place_n puis place_ne (un détour) — lié au graphe ;
  hab_chasseresse_1 et hab_paysanne_2 « fuit » mais route vide et immobiles (aussi vus à la base : cause hors graphe, non trouvée) ;
  hab_chasseur_1 à 0,4 m de la porte, route vide, pas encore couché. Pistes : abri choisi par distance à vol d'oiseau (`_abri_proche`)
  alors que la route réelle est plus longue ; vérifier pourquoi `rentrer` laisse une route vide à un fuyard.
- Modifier le village (bâtiments, étals, rues) = refaire passer la sonde sur les arêtes du JSON (sonde d'une trentaine de lignes, cf.
  §2 ; pas d'outil commité).
- Au-delà de NEW-V1 : la forge attribue au forgeron un lit à (52,4 ; 55,6), dans un autre bâtiment (vu en relevé, non traité).

---

# V2 — « les fuyards sont à l'abri » et « danger passé : 18 de retour » (2026-12-05, soir)

Même branche `corr/vie`, partie de 7e5cf906. Commits **32c8c2ef** (correctif) et **9053ad66** (test). Sondes temporaires
(`outils/_test_vie_dbg2.gd` = test_vie + relevé par civil toutes les 0,5 s pendant la fuite, `outils/_sonde_v2_*.gd`) jamais
commitées, rangées dans `/tmp/corrV2/sondes/`. Journaux : `/tmp/corrV2/`. Comparaison : worktree `Jeux/_corrV_base` détaché sur
**7e5cf906** (code du lot V, avant V2) avec le nouveau test copié en `outils/_test_vie_v2.gd` (non suivi).

## V2.1 Cause (relevé par civil : position, état, séquence de lit, route, détours, temps)

Journal `dbg_a1.log` (code 7e5cf906). Les fuyards « restés dehors » **étaient arrivés à leur abri**, puis en sont ressortis :

- `Vie._fuir` envoie le civil à la porte de l'abri le plus proche (`rentrer(porte, entre = true)`). À l'arrivée,
  `villageois._arrive` appelait `coucher_au_lit` dès qu'il avait un lit (attribué la nuit précédente par Sommeil) — **même à la
  porte d'un autre bâtiment**. La séquence « assoir » le fait glisser en 0,35 s jusqu'à son lit : hab_chasseresse_1 passe de
  (58,2 ; 28,7) à (38,0 ; 51,9) entre deux relevés (**31 m, visible, sous les yeux du joueur**) ; volva 26 m ; hab_mage_tripo 20 m.
- Couché dans son lit à moins de 15 m du loup (hab_chasseur_1 à (54,7 ; 33,6), hab_paysanne_2 à (47,4 ; 36,3)), `Vie._evaluer`
  le **réveille en sursaut** (branche « au lit : un hostile tout près le réveille ») : il se lève, état POSTE, route vide, et
  reste planté là. `_fuir` ne sert qu'une fois (`if not c["fuit"]`) : il ne repart jamais vers l'abri. C'est exactement le cas
  « fuit, route vide, immobile » non expliqué au §5 (vu aussi sur la base 3aef5e82, même code d'arrivée).
- Au retour, un fuyard couché dans le lit d'une maison lointaine sort par la porte de **cette** maison (`porte_int_lit`) : 30 m
  de plus, d'où « danger passé : 17 / 18 » (hab_chasseresse_1 encore en route 50 s après).
- Le retard lié au graphe était réel mais secondaire : un poste collé à un étal ou au puits rend **toutes** les lignes droites
  de la sonde « barrées » (la capsule touche déjà le décor au départ), le graphe prenait alors le nœud le plus proche même s'il
  est à l'opposé de la porte : hab_paysan_3 18,2 m pour une porte à 7,7 m (place_n puis place_ne) ; hab_paysanne_2 25,4 m pour
  12,4 ; et le détour d'un civil coincé visait le nœud qui l'avait coincé avant de reprendre la route d'origine (aller-retour
  place_ne → place_n → place_ne relevé).

## V2.2 Correctif (32c8c2ef)

- `scripts/villageois.gd` `_arrive` : il ne se couche dans son lit que s'il est arrivé **au bord du lit** (`_au_bord_du_lit`,
  `D_ABORD_LIT` = 1,5 m, trajet de `_vers_le_lit`) ; sinon il entre caché derrière la porte (`coucher`, comme un civil sans lit).
  Plus de glissade vers un lit lointain. `en_route()` exposé à Vie.
- `scripts/vie/vie.gd` : `_relancer_fuite` — un civil « fuit » arrêté dehors pendant le danger repart vers la porte de son abri.
  `replanifier(n, a, route)` : le détour d'un civil coincé vise le premier point non-nœud de la route restante (porte, poste, lit)
  en évitant le nœud qui l'a coincé (remplace l'appel à `chemin` dans `_vers_but`). `_via` sonde à 0,5 m du départ.
- `scripts/vie/graphe_village.gd` : `libre(n, a, b)` = sonde de capsule commencée à `D_DEPART` (0,5 m) du départ ; accès au
  graphe trié par |p → nœud| + |nœud → autre bout| (le nœud sur le chemin, pas derrière soi) ; `detour(..., evite)`, `est_noeud`.
- `data/vie/graphe_village.json` : nœuds `place_e_s` (57,5 ; 36,5) et `place_rue_e` (49 ; 44), 7 arêtes, toutes sondées
  (`chemin_libre` vrai). Aucune coordonnée ni borne dans le code, aucune `static var`.

Trajets mesurés (sonde `_sonde_v2_routes.gd`, poste → porte, longueur / ligne droite) :

| civil | trajet | avant (7e5cf906) | après |
|---|---|---|---|
| hab_paysan_3 | poste → abri (chasseurs) | 18,2 m / 7,7 | **7,9 m** |
| hab_paysanne_2 | poste → abri (halle) | 25,4 m / 12,4 | **18,7 m** |
| hab_paysan_2 | poste → abri (h2) | 23,6 m / 8,8 | **15,6 m** |
| chef | poste → abri (halle) | 6,6 m / 2,0 | **2,0 m** (ligne droite) |
| volva | poste → maison | 47,2 m / 20,0 | **25,6 m** |
| hab_chasseur_1 / hab_chasseresse_1 | poste → maison | 46,8 / 53,9 m | **37,0 / 41,8 m** |

Rapport max d'un trajet de fuite poste → abri : 3,33 avant, **1,78** après. Coût : 0,1 à 9,8 ms par route (54 routes sondées,
une fois par changement de mode). Aucun point de route dans le décor (`_libre`).

Délai du contrôle : 12 s après le relevé à 1,5 s, soit 13,5 s depuis l'apparition du loup. Plus long trajet de fuite après V2 :
18,7 m, à 3,6 m/s (`COURSE`) ≈ 5 s plus départ et virages (estimation) ; relevé avant correctif : hab_paysanne_2 à la porte à
≈ 8,5 s pour 25 m avec deux points de passage. Le délai est réaliste (marge × 1,5 à × 2,5) ; non modifié.

## V2.3 Test (9053ad66) — `outils/test_vie.gd`

Trois contrôles nouveaux : (1) trajet de fuite poste → abri le plus proche ≤ 1,8 × ligne droite + 2 m ; (2) fuyards réfugiés à
moins de 2 m de la porte de leur abri et pas au lit ; (3) aucun fuyard visible (vu par le joueur) ne saute de plus de 1,5 m en
0,1 s pendant la fuite. Le contrôle « à l'abri » liste désormais les fuyards dehors (état, distance à la porte, route).

Commande : `GODOT_MAX=3 bash /tmp/godot_slot.sh "$GODOT" --headless --fixed-fps 60 --path <worktree> --script res://outils/test_vie.gd -- --nouvelle --paisible`

| passage | code | trajets | à l'abri | derrière la porte | saut max | retour | résultat |
|---|---|---|---|---|---|---|---|
| avant_v2_1 | 7e5cf906 + nouveau test | **ÉCHEC** (3,33) | **7 / 9** | **ÉCHEC** (volva 26,1 m au lit, ancienne 7,1, hab_mage_tripo 20,5) | **7,41 m** (volva) | 18 | **ÉCHEC (4)** |
| vie_v2_1 | 9053ad66 | OK (1,78) | 11 / 9 | OK | 0,36 m | 18 | **OK** |
| vie_v2_2 | 9053ad66 | OK (1,78) | 11 / 8 | OK | 0,36 m | 18 | **OK** |
| vie_v2_3 | 9053ad66 | OK (1,78) | 11 / 9 | OK | 0,36 m | 18 | **OK** |
| vie_v2_4 | 9053ad66 | OK (1,78) | 10 / 8 | OK | 0,36 m | 18 | **OK** |
| vie_v2_5 | 9053ad66 | OK (1,78) | 11 / 8 | OK | 0,36 m | 18 | **OK** |

**test_vie : 5 passages verts sur 5** (0 échec chacun ; avant V2 : 1 vert sur 4 au lot V, et 4 échecs sur le passage A/B avec le
nouveau test). Rentrée 16/16, personne en route, réveil 18/18 sur les 5 passages.

Non-régression (code 9053ad66, un passage chacun) : test_villageois rc 0, « OK fin », 0 SCRIPT ERROR (`villageois_v2.log` ; les
20 « Failed loading resource » de l'addon EOS absent sont les mêmes qu'au lot V) ; test_sommeil **ECHECS : 0** ; test_crime_sommeil
**ECHECS : 0**.

## V2.4 Ce qui reste ouvert

- Un fuyard qui se réfugie dans un autre bâtiment que le sien y reste caché ; si la nuit tombe pendant l'alerte il y dort (mode
  « maison » : `_fin_abri` le laisse dedans) et ressort le matin par cette porte. Avant, il était transporté dans son lit.
  `lits_poses` peut ensuite le coucher dans son propre lit hors de vue (comportement d'avant, inchangé).
- L'abri reste choisi à vol d'oiseau (`_abri_proche`) ; avec le graphe corrigé le pire trajet de fuite mesuré est 1,78 × la
  ligne droite, donc pas de changement. Un choix par longueur de route coûterait une route par porte candidate.
- Le graphe ne couvre toujours pas le quai / moulin (§5) ; la porte d'un bâtiment haut (rampe de seuil) est vue « barrée » par la
  sonde, d'où des sorties de graphe par le nœud le plus proche (pilote sur les derniers mètres). Trajets poste → maison encore
  1,4 à 1,8 × la ligne droite pour la haute rue (pont + escalier obligatoires).
- `Vie.chemin` n'est plus appelé (gardé pour compatibilité).
- Worktree `Jeux/_corrV_base` laissé en place, désormais détaché sur 7e5cf906 (avec `outils/_test_vie_v2.gd`, `outils/_test_vie_dbg.gd` non suivis) :
  à retirer par `git worktree remove --force`.
