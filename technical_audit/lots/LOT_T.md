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

### Tests hors suite (73 fichiers `outils/test_*.gd` lancés par aucune entrée de la suite)
- **42 sans fenêtre, 1 processus → `TESTS_ETENDUS`** (résultats du passage de validation : §6).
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
joueur hors bornes, entrée / sortie de lieu ratée) ; orphelins > 0 au dernier relevé ; nœuds : pente de la 2e moitié > 0,5 % de la
référence / h ET fin > référence + 5 % ; MEMORY_STATIC : pente 2e moitié > 1 Mo / 10 min (C §5.5) ; OBJECT_COUNT : pente > 1 % / h ;
images > 250 ms hors transitions > 1 par 10 min. Le résumé ajoute la pente de la RAM du processus (critère C : < 5 Mo/h) et les
fuites à la sortie du journal moteur. Moins de 10 relevés = pentes « COURT : indicatif ».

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
Critères (C §5.1-5.2) : orphelins = 0 en fin de cycle ; nœuds de fin ≤ chauffe + 1 % (combat : chauffe = 2 cycles ; lieux : 5) ;
MEMORY_STATIC fin ≤ chauffe + 3 % et pente ≤ 0,3 %/cycle ; vidéo ≤ chauffe + 2 % (fenêtre) ; `Palette.materiaux` sans hausse ;
particules / sons 3D / lumières revenus au niveau d'avant (± 2) ; intérieurs : ressources ± 0,5 %, aucune image > 100 ms.
Variante B : la pente des nœuds est documentée (dépouilles plafonnées) ; échec seulement sans borne (4 derniers cycles en hausse).

## 4. Stress de charge — `outils/stress_charge.gd`

```bash
bash outils/lot_t_outil.sh stress_charge --fenetre --delai=3600                    # FPS significatifs (critère de perf évalué)
bash outils/lot_t_outil.sh stress_charge --delai=3600 -- --scenarios=ennemis100,projectiles500
```
Options : `--scenarios=ennemis50,ennemis100,projectiles500,accumulation,sorts`, `--mesure-s=30`, `--accu=200`, `--sans-perf`.
Durée ≈ 15-25 min (tout, défauts). Par phase : FPS moyen, 1 % bas, p99, pire image, ms process / physique, nœuds, orphelins, erreurs.
Critères : SCRIPT ERROR = 0 ; ennemisN joué deux fois, 2e nettoyage ≤ 1er + 1 % de nœuds, orphelins = 0 ; projectiles : en scène +
armes plantées après la 2e salve ≤ 1re + 10 % ; accumulation : dernier quart ≤ avant-dernier + 2 % (hors ~6 nœuds par sac lâché, objets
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

## 6. Validation du lot (lancements courts réels)
(à compléter : sorties ci-dessous)
