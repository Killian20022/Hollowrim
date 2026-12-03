# LOT T — Outillage de la campagne de tests (phase 4)

Branche `audit/lot_T_outillage` (worktree `nordique_lotT`, base `audit/avant_carte_1203` = cfa21d09). **Aucun script du jeu modifié** :
tout est dans `outils/` (le compteur d'erreurs utilise l'API `Logger` de Godot ≥ 4.5 : aucun point d'accroche dans le jeu n'a été nécessaire).

| Fichier | Rôle |
|---|---|
| `outils/lot_t_commun.gd` | briques communes : `CompteurErreurs` (Logger : SCRIPT / ERROR / SHADER / WARNING comptés dans le processus, avec l'action du bot en cours), `construire_monde()` (monde bâti comme par l'écran de chargement : `monde.pret` APRÈS les travaux de fond — corrige le biais 1 du banc D), `releve()` + colonnes CSV, `pente()` |
| `outils/tous_les_tests.sh` | relevé par test, `STRICT`, `SUITE=etendue|hors`, `HORODATE` (verdict par défaut inchangé) |
| `outils/erreurs_moteur_connues.txt` | liste blanche de `STRICT=1` (vide : rien n'est justifié à ce jour) |
| `outils/session_longue_solo.gd` + `.sh` | session solo longue à bot d'actions aléatoires (T16 / T21, C §5.5) |
| `outils/audit_memoire_cycles.gd` | protocole C §5.1 (combat ×12) et §5.2 (crypte / grotte / intérieurs ×50) |
| `outils/stress_charge.gd` | T11-T13 + sorts simultanés : 50 / 100 ennemis, 2 × 500 projectiles, accumulation ×200, rafale de sorts |
| `outils/lot_t_outil.sh` | lanceur commun des deux précédents (journal moteur dédié, RAM du processus, délai, résumé) |

Règles communes : Godot TOUJOURS via `/tmp/godot_slot.sh` (les lanceurs le font) ; un seul de ces outils à la fois par worktree
(ils partagent `user://sauvegarde_test_<hash du worktree>.json`) ; jamais `user://sauvegarde.json` (tous les lancements ont `--script`
et des arguments). Les mesures GPU / FPS ne valent que machine calme (`autres_godot_max = 0`, règle BANC_PERF).

---

## 1. `tous_les_tests.sh` — relevé, mode strict, suite étendue

```bash
bash outils/tous_les_tests.sh [motif]                 # comme avant ; chaque ligne porte [SE n ERR n WARN n FUITE n RID n ORPH n]
STRICT=1 bash outils/tous_les_tests.sh                # échoue aussi sur toute « ERROR: » hors liste blanche
STRICT=2 bash outils/tous_les_tests.sh                # + fuites à la sortie (ObjectDB / RID)
SUITE=etendue bash outils/tous_les_tests.sh           # suite + 42 tests hors suite (sans fenêtre, 1 processus)
SUITE=hors bash outils/tous_les_tests.sh              # seulement les 42
HORODATE=1 JOURNAUX=/tmp/suite bash outils/tous_les_tests.sh   # journaux dans /tmp/suite/<date_heure>/ (rien d'écrasé)
```
- Relevé (grep du journal de chaque test) : `SCRIPT ERROR`, `^ERROR:`, `^WARNING:`, `ObjectDB instances leaked`, `RID allocations of type`,
  `orphan`. Aussi dans `$JOURNAUX/releve_suite.csv` (une ligne par test et par passage).
- **Constat** : « SCRIPT ERROR » faisait DÉJÀ échouer un test (expression du verdict, l.205 d'origine) ; ce qui était ignoré, ce sont les
  `ERROR:` du moteur et les fuites. `STRICT=1/2` les rend bloquants ; sans `STRICT` rien ne change (usage actuel préservé).
- `erreurs_moteur_connues.txt` : une regex étendue par ligne ; n'y entrer qu'une erreur expliquée (cause, preuve, lot correcteur).
  Seule entrée : `epic-online-services-godot/` — l'addon EOS est `.gitignore`, absent des worktrees, et `.godot/extension_list.cfg`
  le référence → ~30 `ERROR:` au démarrage de CHAQUE processus (extension + 10 autoloads), sans lien avec le jeu. Les fuites à la
  sortie (`RID allocations … leaked`, `resources still in use at exit`, `Pages in use exist at exit`) sont comptées en FUITE/RID et
  relèvent de `STRICT=2`, pas de `STRICT=1`.

### Tests hors suite (73 fichiers `outils/test_*.gd` lancés par aucune entrée de la suite)
- **42 sans fenêtre, 1 processus → `TESTS_ETENDUS`** (résultats du passage de validation : §6.1 — 26 OK, 8 échecs propres, 8 STRICT seul).
- **25 à deux instances ou plus** (scripts `.sh` dédiés) — à lancer à part, ports distincts, 2 slots :
  - inclus dans `outils/test_tout_reseau.sh` : test_avatars, test_cadavres, test_combat_coop, test_economie_quetes, test_integration2/4/5/6,
    test_lieux, test_monde_vivant, test_pause_vote, test_projectiles, test_rejoindre, test_resilience, test_sauvegarde_multi_reseau
    (via test_sauvegarde_multi.sh) ;
  - lancés par AUCUN agrégateur (seulement leur `.sh`) : test_anims_distantes, test_arret_temps_coop, test_avatars_connexion,
    test_chargement_invite, test_neige_pred, test_pvp, test_ragdoll_joueurs, test_reperes_allies, test_respawn_coop, test_sorts_hote.
- **6 à fenêtre** : test_biome (`AVEC_FENETRE=1`), test_gel_cache_persos (`AVEC_FENETRE=1`), test_compat_profondeur (pilote de rendu
  choisi), test_mains_glace, test_pnj_popin (culling réel), test_props_village.

---

## 2. Session longue solo — `outils/session_longue_solo.sh`

```bash
bash outils/session_longue_solo.sh --duree=1800 --graine=1                     # 30 min, sans fenêtre (RAM, nœuds, erreurs, logique)
bash outils/session_longue_solo.sh --duree=3600 --graine=2 --config-joueur     # 1 h, EnvMaison + critters + météo changeante
bash outils/session_longue_solo.sh --duree=14400 --graine=3 --fenetre --config-joueur   # 4 h, fenêtre hors écran (VRAM, appels, vrais FPS)
bash outils/session_longue_solo.sh --duree=28800 --graine=4 --config-joueur    # 8 h (la nuit)
```
Options : `--fenetre`, `--config-joueur`, `--meteo=<état>` (fige), `--strict` (ERROR moteur = échec), `--sans=crypte,grotte,mort,…`
(actions exclues), `--avec-f9` (inclut le chargement rapide = rechargement du monde dans le processus, T20), `--periode=60`,
`--max-ennemis=14`, `--rayon=100`, `--dossier=<dir>`. Délai du slot = durée + 20 min. **Occupe un slot Godot toute la durée.**

Déroulé : monde bâti comme en jeu (attente des fonds), 20 s de stabilisation, relevé de référence, puis le bot (graine fixe =
suite d'actions reproductible) jusqu'à la durée RÉELLE. Actions (poids) : marcher sur la carte jouable (22, ±100 m, saut puis
repose si coincé), vagues d'ennemis 3-8 + combat (12 ; draugrs, ~8 % mages, ~4 % trolls ; survivants achevés), sorts (8 ; raccourcis
0-9 dans une main ou les deux, touches de l'esprit), changements d'arme rapides 1-0 pendant les coups (6), équipement pendant
l'animation de coup (5, `InventaireMains.equiper`), menus en rafale Tab/I/K/J/M/T/Échap/flèches/Entrée (8), PNJ : E en rafale
et choix (6), intérieurs (6, entrée par téléportation, sortie à > 60 m = libération), crypte et grotte par la vraie porte (E ;
`_passer` en repli, compté) avec exploration et combat (4 + 4), lâcher / reprendre un objet (5), sauvegarde F5 / autosauvegarde
ASYNCHRONE / synchrone (4), mort et réapparition (2), sauts / esquives / accroupi / vue / torche (6), télékinésie (3).
Après chaque action : touches relâchées, Échap tant que l'arbre est en pause ou qu'un dialogue reste ouvert.

Sorties (`captures/session_longue/<date>_d<durée>_g<graine>[_joueur][_fenetre]/`) : `session.csv` (une ligne par période :
FPS moyen de la période, ms process / physique, dt max, images > 250 ms, OBJECT_COUNT, nœuds, orphelins, ressources, MEMORY_STATIC
(+max), VIDEO / TEXTURE, appels, primitives, objets physiques actifs, ennemis vivants / morts, registre `draugrs`, cadavres suivis,
corps à fouiller, projectiles, armes plantées, flaques, particules, sons 3D, lumières, corps rigides, os physiques, décals,
objets vivants, `Palette.materiaux`, compteurs d'erreurs, time_scale, pause, en_dialogue, mort, lieu, action), `ram.csv` (working
set du processus Windows, 60 s), `session.log`, `moteur.log` (`--log-file` dédié), `resume.txt`.

**Verdict** (`LT VERDICT OK|ECHEC`, rc 0 / 1 ; 3 = monde non prêt ; autre = plantage / délai) — ÉCHEC si : SCRIPT ERROR > 0 ;
une anomalie d'invariant (time_scale < 1 plus de 10 s, pause plus de 30 s hors menus, en_dialogue plus de 60 s, mort plus de 25 s,
joueur hors bornes — y > -60 dehors, > -320 dans la crypte (-140) ou la grotte (≈ -220) —, entrée / sortie de lieu ratée) ;
orphelins au dernier relevé > référence + max(5, 1 %) (référence = max de la 1re moitié des relevés : le jeu garde ~450 nœuds hors
de l'arbre au repos, et la grotte y ajoute ses copies d'ennemis préparées à la 1re entrée ; en cas d'échec la liste
`Node.print_orphan_nodes()` suit « LT ORPHELINS ») ; et, à partir de 10 relevés seulement : nœuds (pente 2e moitié > 0,5 % de la
référence / h ET fin > référence + 5 %), MEMORY_STATIC (pente 2e moitié > 1 Mo / 10 min, C §5.5), OBJECT_COUNT (pente > 1 % / h) ;
images > 250 ms hors transitions > 1 par 10 min (significatif machine calme seulement : le résumé donne le nombre d'« autres Godot
lourds au départ »). Le résumé ajoute la pente de la RAM du processus (critère C : < 5 Mo/h) et les fuites à la sortie.
`LT ACTION t=… <action> lieu=…` à chaque action : l'enchaînement autour d'une anomalie se relit dans `session.log`.

---

## 3. Mémoire par cycles — `outils/audit_memoire_cycles.gd`

```bash
bash outils/lot_t_outil.sh audit_memoire_cycles --delai=10800                       # tout, sans fenêtre (~2 h 30)
bash outils/lot_t_outil.sh audit_memoire_cycles --fenetre --delai=10800             # idem avec VRAM
bash outils/lot_t_outil.sh audit_memoire_cycles --delai=3600 -- --phases=combat --variante=A   # corps fouillés
```
Options : `--phases=combat,crypte,grotte,interieurs`, `--cycles-combat=12`, `--n=50`, `--variante=A|B` (B défaut : corps non fouillés),
`--combat-s=20`, `--cycles-lieux=50`, `--sejour=10`, `--orphelins-detail` (`Node.print_orphan_nodes()` en fin de cycle).
Durée : combat ≈ 12 × (20 + 30) s ≈ 10 min ; chaque lieu ≈ 50 × (2 × séjour + 5) s ≈ 21 min (séjour 10). Sorties : CSV par cycle
(avant / plein / fin, ou dedans / fin), lignes `LT CYCLE`, `LT CRITERE … OK|ECHEC`, `LT DOC`, `LT VERDICT`.
Critères (C §5.1-5.2), tous contre la FIN DU DERNIER CYCLE DE CHAUFFE (combat : 2 cycles ; lieux : 5) — le relevé « avant » tombe
pendant la mise en place (orphelins transitoires, ~2 600) : orphelins ≤ chauffe + max(5, 1 %) ; nœuds de fin ≤ chauffe + 1 % ;
MEMORY_STATIC fin ≤ chauffe + 3 % et pente ≤ 0,3 %/cycle ; vidéo ≤ chauffe + 2 % (fenêtre) ; `Palette.materiaux` sans hausse ;
particules / sons 3D / lumières ≤ chauffe + max(2, 2 %) ; intérieurs (paresseux d'abord, puis rotation sur tous) : ressources ± 0,5 %,
aucune image > 100 ms (jugé en FENÊTRE ; documenté en --headless). Variante B : pente des nœuds documentée ; échec seulement sans
borne (4 derniers cycles en hausse stricte). Pente et borne exigent ≥ 4 cycles après la chauffe, sinon « non évalué ».

## 4. Stress de charge — `outils/stress_charge.gd`

```bash
bash outils/lot_t_outil.sh stress_charge --fenetre --delai=3600                    # FPS significatifs (critère de perf évalué)
bash outils/lot_t_outil.sh stress_charge --delai=3600 -- --scenarios=ennemis100,projectiles500
```
Options : `--scenarios=ennemis50,ennemis100,projectiles500,accumulation,sorts`, `--mesure-s=30`, `--accu=200`, `--sans-perf`.
Durée ≈ 15-25 min (tout, défauts). Par phase : FPS moyen, 1 % bas, p99, pire image, ms process / physique, nœuds, orphelins, erreurs.
Critères : SCRIPT ERROR = 0 ; ennemisN joué deux fois, 2e nettoyage ≤ 1er + 1 % de nœuds, orphelins sans hausse vs repos ;
projectiles (≈ 4 min) : après chaque salve, attente de `Projectile.VIE_RAMASSABLE` (90 s, durée de vie d'une flèche ramassable)
+ 9 s, puis projectiles + armes plantées ≤ max(10, 2 % de la salve) ; accumulation : dernier quart ≤ avant-dernier + 2 % (hors ~6 nœuds par sac lâché, objets
sauvegardés du joueur) ; sorts : orphelins = 0 et time_scale revenu à 1 ; **en fenêtre seulement** : 50 ennemis → FPS moyen ≥ 30 et
1 % bas ≥ 15 (« PERF ECHEC » sinon, compté sauf `--sans-perf`).

---

## 5. Plan de campagne proposé (à planifier par Max, slots partagés)
| Ordre | Commande | Durée | Slot |
|---|---|---|---|
| 1 | `SUITE=etendue HORODATE=1 bash outils/tous_les_tests.sh` (puis `STRICT=1` pour mesurer l'écart) | ~3-4 h | 1 |
| 2 | `bash outils/test_tout_reseau.sh` + les 10 `.sh` réseau hors agrégateur | ~1 h | 2 |
| 3 | `lot_t_outil.sh stress_charge --fenetre` (machine calme) | ~25 min | 1 |
| 4 | `lot_t_outil.sh audit_memoire_cycles` (headless) puis `--fenetre -- --phases=combat,crypte` | 2 × ~1-2 h | 1 |
| 5 | session 30 min headless, puis 1 h `--config-joueur --fenetre` | 1 h 30 | 1 |
| 6 | sessions 4 h puis 8 h `--config-joueur` (nuit) | 12 h | 1 |

## 6. Validation du lot (lancements courts réels, 2026-12-03, headless, machine PARTAGÉE avec 0-4 autres Godot)
Chaque lancement a d'abord révélé des défauts DE L'OUTIL, corrigés et recommités (rien dans le jeu). FPS / images longues ci-dessous
non significatifs (machine chargée, headless).

| Lancement | Durée réelle | Résultat utile | Défauts d'outil trouvés → corrigés |
|---|---|---|---|
| `--check-only` des 4 scripts | 4 × ~60 s | compilent après correction | types inférés sur `m.*` non typé, `Butin` sans class_name (preload) |
| `STRICT=1 HORODATE=1 tous_les_tests.sh test_filet` | 170 s | `ÉCHEC test_filet (170 s, STRICT : 42 ERROR: hors liste) [SE 0 ERR 45 WARN 132 FUITE 0 RID 8 ORPH 0]` ; relu après correction : 2 hors liste (`Parameter "material" is null` ×2) | liste blanche lue VIDE (substitution `<(…)` dans `$(…)` sous WSL → fichier temporaire) ; fuites de sortie comptées en STRICT=1 (→ STRICT=2) ; EOS en liste blanche |
| session 180 s graine 1 | 405 s | 0 SCRIPT ERROR, 3 relevés, RAM 546 → 1515 Mo (chargement) | vagues à 0 ennemi (le monde en a déjà 20 : borne → ennemis du bot seulement) ; critère orphelins = 0 impossible (447 au repos) ; pentes jugées sur 3 points ; EOS dans le résumé |
| session 240 s graine 2 `--config-joueur` | ~7 min | météo / EnvMaison / critters sans erreur ; liste des orphelins obtenue | bornes y > -60 fausses sous terre (grotte à -215) → `_rentrer()` refermait la grotte (fausse « entrée impossible ») |
| session 240 s graine 3 combat / crypte / grotte seuls | 598 s | 29 ennemis en 5 vagues, crypte et grotte entrées et quittées ; **2 SCRIPT ERROR du jeu** (§7.1) | `dessous` non typé ; E ne déclenche pas la porte dans ce cadrage → repli `_passer` (compté `*_par_passer`) |
| `audit_memoire_cycles` 3 × 15 ennemis, 3 cycles / lieu, séjour 3 s | 872 s | crypte et grotte STABLES dès le 2e cycle (21 236 / 21 286-21 290 nœuds en sortie) ; combat : registre `draugrs` +15 / cycle ; **9 SCRIPT ERROR** = §7.1 | référence « avant » transitoire (2 615 orphelins) → fin de chauffe ; pente sur 1 point ; intérieurs non paresseux testés en premier ; images > 100 ms jugées en headless |
| `stress_charge` mesures 8 s, accu 40 | 617 s | 0 SCRIPT ERROR ; accumulation OK ; sorts OK (time_scale 1) ; orphelins stables (789) ; ennemis50/100 : 2e nettoyage +9 % / +14 % de nœuds (§7.2) | flèches ramassables jugées après 20 s alors qu'elles vivent 90 s par conception (confirmé : 877 → 466 → 0) → attente VIE_RAMASSABLE |
| `stress_charge --scenarios=projectiles500` (2 relances) | 549 s puis 498 s | 1re relance : 41 et 339 restantes après 99 s d'HORLOGE (physique en retard à 2-4 FPS) ; 2e relance, attente en temps physique : **VERDICT OK** — 500 → 0 et 478 → 0 projectiles, nœuds revenus (18 679 / 18 731), orphelins 789 stables | attente à l'horloge → `LT.secondes_physiques` (ticks de physique) |

### 6.1 Suite étendue — `STRICT=1 SUITE=hors HORODATE=1 JOURNAUX=/tmp/lotT_hors bash outils/tous_les_tests.sh` (3 417 s, 1 slot)
`== 26 OK, 16 ÉCHEC`. Tous les 42 tournent en headless à un processus (aucun à retirer). Classement :
- **OK (26)** : relief, meteo, eau, transport_choix, torche, feu_v2, feu_buches, foudre_v2, effets_sol, effets_elements, pixel_fx,
  pixel_fx_feux, pixel_fx_magie, pixel_fx_pickups, sobriete, mains_aura, lancer_double, arc_equipement, articulations_bras,
  casse_realiste, controle_modele, os_mort, pieces_vides, pieds_opti, projectiles_plantes, compteur_ips.
- **Échec dû à STRICT seul (8)**, verdict propre du test OK : determinisme_monde (36 hors liste), neige_pente, nuit_gfx,
  cadavres_visibles, compagnon_mort, porte_repaire, tk_camp_depart (2 chacun : `Parameter "material" is null`),
  garde_mort_repulsion (120 : `Disabling a CollisionObject node during a physics callback…` ×32 et
  `Can't disable contact monitoring during in/out callback…` ×32 — désactivation de collision à différer, piste réelle).
- **Échec propre (8)** : sauvegarde_multi (« ancienne sauvegarde » : sac, heure / jour, compétences, position non relus — format
  ancien), ecran_multi (1 SCRIPT ERROR `Index p_index = 0 is out of bounds`, messages de formulaire vides), eos_plugin (addon EOS
  absent du worktree : environnement), son (coupé au délai de 240 s, aucun verdict), degats_projection (répulsion : l'ennemi
  projeté prend 12 PV), gardes_armes (grand marteau 1re personne : main gauche hors cadre 30 images), joueur_base (partie
  rechargée : modèle homme au lieu de la femme, cuirasse perdue), releve_sol (pas de relevé après un lancer vertical ; relevé tardif
  sur la table).
Ces 16 lignes sont des RÉSULTATS à confier aux lots concernés ; `TESTS_ETENDUS` les garde (eos_plugin et son annotés).

## 7. Constats sur le jeu relevés par les outils (NON corrigés : hors lot T, à confier au lot concerné)
1. **SCRIPT ERROR reproductible — `monde.gd:1277-1278` `_geler_exterieur`** : `Trying to assign invalid previously freed instance`
   à CHAQUE entrée dans la crypte ou la grotte après un combat dehors. Cause : `Butin` libère les cadavres au-delà de son plafond
   (`butin.gd:195`, `n.queue_free()`) sans les retirer de `monde.draugrs` ; la boucle typée `for d: Node in draugrs.values()` échoue
   sur l'instance libérée AVANT le `is_instance_valid(d)`, et le reste de `_geler_exterieur` est sauté → l'extérieur (village,
   villageois, abords, interactifs) n'est PAS gelé sous terre ce jour-là (perf + logique). Preuve : session graine 3 (×2),
   audit cycles (×9). Pistes : boucle non typée + `is_instance_valid`, et/ou purge du registre quand Butin libère un corps.
2. **Corps fouillables sans plafond** (groupe `corps_butin`) : un par ennemi tué non fouillé, persistant et sauvegardé
   (`ButinTables.corps`) jusqu'à la fouille ; ~42 nœuds chacun. Stress : 44 → 87 → 182 → 268 → 373 ; ennemis50 : +1 800 nœuds par
   vague, ennemis100 : +3 600. Le plafond (10) ne vaut que pour les ragdolls. À trancher : conception assumée ou plafond / fusion.
3. **Registre `monde.draugrs` qui grossit** de 15 par cycle de combat (entrées libérées gardées, cf. 1) : 35 → 50 → 65.
4. **Orphelins au repos ≈ 450-790** et +340 à la 1re entrée dans la grotte : modèles complets (TripoDraugr ×16, GardienNordique ×9…)
   gardés hors de l'arbre — copies préparées (`GrotteJeu._preparer_ennemis`) ; vraisemblablement voulu, à confirmer par le lot mémoire.
5. **Première entrée dans la grotte** : image de 1,6 à 2,6 s (intégration synchrone de `obtenir()` quand la construction en fil
   n'est pas finie) ; `Palette.materiaux` +3 sur 3 cycles de combat (à surveiller sur 12 cycles).

## 8. Limites
- En `--headless`, VIDEO = 0, appels = 0 et les FPS sont une cadence de boucle CPU : VRAM et perf réelles exigent `--fenetre`
  (fenêtre hors écran via godot_slot) et une machine CALME (règle BANC_PERF ; le résumé compte les autres Godot au départ).
- MEMORY_STATIC vaut 0 dans un exe release : critère mémoire = `ram.csv` (working set du processus Windows, tasklist).
- Le bot entre dans la crypte / grotte par `_passer` quand la touche E ne déclenche pas la porte (compté `crypte_par_passer`,
  `grotte_par_passer`) : le passage, le fondu et le gel sont réels, pas la visée de l'interactif.
- Les outils partagent `user://sauvegarde_test_<hash du worktree>.json` avec les tests du même worktree : un seul à la fois.
- Une session de 8 h occupe un slot Godot 8 h 20 ; machine chargée = chargement du monde 2 à 6,5 min.
- Les pentes (session) et la borne (cycles) ne sont jugées qu'à partir de 10 relevés / 4 cycles après chauffe : les lancements
  courts ci-dessus valident les OUTILS, pas le jeu.
