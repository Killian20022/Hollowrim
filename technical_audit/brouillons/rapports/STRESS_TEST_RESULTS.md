# STRESS_TEST_RESULTS — stress et sessions longues

État au 2026-12-04 01h15. Sources : `technical_audit/lots/LOT_T*.md`, `LOT_D*.md`, `technical_audit/JOURNAL.md`
(incidents 23:06, 23:45, 23:52), `Jeux/audit_sessions/*/` (session.log, session.csv, ram.csv, moteur.log, resume.txt),
`technical_audit/brouillons/D_cpu_echelle.md`.

## 1. Avertissement préalable : la validité des sessions longues

Jusqu'au commit e43e3b5a, l'outil de session longue pouvait **produire « VERDICT OK » sur une session tronquée** :
- **s8h_4e2f7283** (1re session 8 h + session 30 min, sur 4e2f7283) : morte au démarrage. `lot_t_commun.gd` lisait
  `Palette.materiaux`, supprimé par le lot J → `SCRIPT ERROR: Nonexistent function 'new'` (session_longue_solo.gd:81).
  Résultat : **aucune donnée.**
- **s8h_9d994dc5** (2e session 8 h) : **INVALIDE.** L'action « menus » a validé « Retour au titre » → `Jeu.relancer` a lancé
  un nouveau processus à 23h16 ; fin 23h44 ; **2 301 s sur 28 800** ; resume.txt « VERDICT OK », rc 0.
  Pente RAM sur les 10 relevés : **+838,2 Mo/h** (546 → 1 617 Mo) — non interprétable (relance + chargement), mais l'outil
  l'aurait laissée passer.
- Correctifs e43e3b5a : garde `_taper` (GARDE_MENU), « rc 0 sans ligne VERDICT OK » = ÉCHEC tronquée, pente > 5 Mo/h = ÉCHEC.

**Conséquence : toutes les sessions longues du lot T antérieures à e43e3b5a sont à requalifier.** Elles ne peuvent servir que
d'indices (« le jeu n'a pas planté pendant N s »), pas de preuve d'absence de fuite ou de dérive sur la durée annoncée.

## 2. Stress ciblés (valables, headless, 1 passage chacun)

| scénario | avant | après | verdict | source |
|---|---|---|---|---|
| accumulation draugrs (cycles mort/réapparition) | +15 draugrs / cycle | 200 → 31 (lot D) | OK | LOT_D |
| corps_butin | 238 | 109 | OK | LOT_D |
| nœuds sur le même scénario | 25 889 | 20 532 | OK | LOT_D |
| projectiles500 | — | OK | OK | LOT_T |
| ennemis50 | +9 % | +9,6 % | **ÉCHEC** (seuil non tenu) | LOT_T, LOT_D |
| ennemis100 | +14 % | non rejoué | ÉCHEC (avant) | LOT_T |
| 1re entrée de grotte | image de 1,6-2,6 s | non corrigé | ÉCHEC du critère 250 ms | LOT_T |
| échelle +0/5/20/45/200 draugrs (éditeur) | 38,9 / 41,3 / 35,4 / 26,8 / 7,9 FPS | — | indicatif | D_cpu_echelle §3 |
| orphelins de référence | ~450 au démarrage | inchangé | constat ouvert | LOT_T |
| fenêtre « vrais fils » (lot F) | — | 12 tours OK, 415 s | OK, 1 passage | LOT_F |

Non joué : stress réseau (2 instances) pour G et D ; stress 4 joueurs ; stress sur exe.

## 3. Session 8 h valide : s8h_521dc198 — EN COURS

Lancée à 23h52 sur 521dc198 (outil corrigé), fin prévue ~08h00. Un essai de 4 min de l'outil corrigé a donné la session
complète et le verdict ÉCHEC attendu (trop courte) (JOURNAL 23:52).

### 3.1 Relevé intermédiaire (t ≈ 5 165 s, 01h15) — NE VAUT PAS VERDICT

| indicateur | référence (t=0) | maintenant | min / max observés |
|---|---|---|---|
| `SCRIPT ERROR` | 0 | **0** | 0 / 0 |
| erreurs moteur | 0 | 11 | 11 erreurs apparues à t ≈ 66 s (entrée de grotte), aucune depuis |
| nœuds | 17 998 | 21 736 | 17 998 / 22 668 ; oscillent 20 400-22 700 depuis t ≈ 480 s |
| orphelins | 447 | 1 020 | 447 / 1 092 ; 875 à 480 s, 1 018-1 036 ensuite, 1 092 vers t ≈ 4 900 s (crypte) |
| MEMORY_STATIC | 1 246,6 Mo | 1 398,3 Mo | plateau 1 386-1 406 Mo depuis t ≈ 780 s |
| RAM processus (working set) | 611 Mo (t=1) | 1 737 Mo (t=5 006) | 1 555 Mo à 61 s |
| images > 250 ms | — | 0 sur la dernière minute | max 2 / minute (au chargement) |
| dt_max | — | 119 ms | 54 / 532 ms |
| FPS (headless) | — | 59,6 | 38,6 / 60 |
| GARDE_MENU déclenchée | — | 18 fois | la garde fonctionne |

Pente RAM processus calculée sur `ram.csv` :
- t = 1 328 s → 5 006 s : 1 705 540 → 1 737 332 Ko, soit **≈ +30 Mo/h** ;
- t = 3 981 s → 5 006 s : 1 732 720 → 1 737 332 Ko, soit ≈ +16 Mo/h.
Le critère de l'outil porte bien sur le **working set** : régression linéaire sur la 2e moitié des relevés de `ram.csv`,
seuil 5 Mo/h (outils/session_longue_solo.sh:55-64). Appliqué aux données disponibles à 01h15 (même formule) :
**+12,9 Mo/h sur 44 relevés depuis t = 2 654 s → la session serait ÉCHEC si elle s'arrêtait maintenant.**
MEMORY_STATIC est en plateau : la croissance est hors du tas statique Godot (pilotes, allocations natives, caches). Une pente
qui ralentit est compatible avec un remplissage de caches ; ce n'est ni une fuite démontrée, ni une absence de fuite. Le verdict
final dépend de la 2e moitié des 8 h (t ≥ 14 400 s).

Orphelins : passés de 447 à ~1 020-1 092. Si le critère est « ≤ max de la 1re moitié + marge », ils resteront probablement dans
la tolérance ; mais le doublement par rapport à la référence est un constat en soi (déjà relevé ~450 en lot T, non expliqué).

### 3.2 Constat nouveau tiré de la session
11 `ERROR: The axis Vector3 (...) must be normalized` (core/math/quaternion.cpp:290), pile GDScript :
`_amplifier_battement` (scripts/env/env_nuee.gd:113) ← `_creer` (:47) ← `_process` (:248), à la 1re entrée de grotte (t ≈ 66 s).
Axe de rotation quasi nul passé à `Quaternion(axis, angle)` sans normalisation ni garde. P3 (visuel), non corrigé, non présent
dans BUGS_AND_RISKS phase 2. Il rendrait une suite `STRICT=2` rouge si ce chemin y est exercé.

## 4. À COMPLÉTER : résultats session 8 h

À remplir après la fin de `Jeux/audit_sessions/s8h_521dc198` (≈ 08h00), à partir de resume.txt, session.csv, ram.csv,
moteur.log. La session n'est **verte** que si TOUS les critères sont tenus :

| critère | seuil | résultat |
|---|---|---|
| durée complète | t final ≥ 28 800 s, un seul processus (pid.txt inchangé), pas de relance via menu | _à compléter_ |
| ligne `VERDICT OK` présente et rc 0 | les deux | _à compléter_ |
| `SCRIPT ERROR` | 0 | _à compléter_ (0 à t = 5 165 s) |
| erreurs moteur hors liste blanche | aucune nouvelle après le démarrage | _à compléter_ (11 env_nuee à t ≈ 66 s) |
| pente RAM (working set, 2e moitié, session_longue_solo.sh:55) | < 5 Mo/h | _à compléter_ (+12,9 Mo/h au relevé intermédiaire : en route vers ÉCHEC) |
| nœuds | pas de dérive : dernière heure ≤ max de la 1re moitié | _à compléter_ |
| orphelins | idem | _à compléter_ |
| images > 250 ms | 0 en régime (hors chargement) | _à compléter_ |
| lieux visités | dehors, intérieurs, crypte, grotte tous exercés | _à compléter_ |

Si un seul critère échoue : la session est rouge, le verdict global reste NO GO sans conditions levées.

## 5. Tests longs non joués (et pourquoi)

| test | raison |
|---|---|
| session 4 h `--fenetre` (rendu réel) | une fenêtre s'ouvre sur l'écran de l'utilisateur ; non autorisé pendant l'audit / la session 8 h |
| session longue en coop (2 instances) | outil non prévu ; ressources machine (7 Go) occupées par la session 8 h |
| session longue sur exe | l'exe refuse `--script` (rc=124) ; pas de mode `--banc` intégré |
| test 2 PC réel | nécessite l'utilisateur et un 2e PC |
