# STRESS_TEST_RESULTS — stress et sessions longues (rapport final, 2026-12-05)

Tête `f12de1b3`. Sources : `Jeux/audit_sessions/s8h_f12de1b3/` (session.csv, ram.csv, moteur.log, resume.txt, session.log) et
`s8h_f12de1b3.out` ; `Jeux/audit_sessions/s8h_521dc198/` ; `technical_audit/lots/LOT_T.md`, `LOT_D.md`, `LOT_E1..E6.md` ;
`technical_audit/JOURNAL.md`. Brouillon : `technical_audit/brouillons/rapports/STRESS_TEST_RESULTS.md`.

## 0. Fiche §16

| rubrique | contenu |
|---|---|
| fichiers analysés | journaux des 4 sessions 8 h (dont 2 valides), des essais E3 (2 × 2 400 s), E4 (4 × 1 500 s), stress des lots T et D |
| problèmes par criticité | session finale : 1 critère en ÉCHEC (mémoire statique, P1 NEW-M1) ; session 521dc198 : 6 critères, 3 défauts du jeu et 4 défauts d'outil trouvés |
| corrigés | 31 SCRIPT ERROR (3 causes), 22 ERROR + 610 WARNING (env_nuee, ObjetVivant), fuite CasseObjets, 2 saccades, 2 faux invariants de l'outil |
| non résolus | mémoire statique ; ennemis50 ; 1re grotte ; ragdoll Jolt (toléré) |
| fichiers modifiés | voir FIXES_CHANGELOG.md (lots E1-E5) |
| tests exécutés / non exécutés | §2-§5 |
| performances avant / après | §3.2 (session ratée contre session finale) |
| limites, risques, recommandations | §6-§8 |

## 1. Validité des sessions longues

- **s8h_4e2f7283** : morte au démarrage (outil `lot_t_commun.gd` lisant `Palette.materiaux` supprimé par le lot J). Aucune donnée.
- **s8h_9d994dc5** : **invalide** (relance via « Retour au titre », 2 301 s sur 28 800, « VERDICT OK » rc 0). Corrigé par e43e3b5a.
- **s8h_521dc198** : valide, complète (28 818 s, 480 relevés, 1 processus). **ÉCHEC 6 critères.**
- **s8h_f12de1b3** : valide, complète (28 845 s, 481 relevés, 1 processus, 0 autre Godot lourd au départ). **ÉCHEC 1 critère.**

Les sessions longues du lot T antérieures à e43e3b5a ne valent que comme indices.

## 2. Stress ciblés (headless, 1 passage chacun)

| scénario | avant | après | verdict | source |
|---|---|---|---|---|
| accumulation draugrs (cycles mort/réapparition) | +15 / cycle | 200 → 31 (lot D) | OK | LOT_D |
| corps_butin | 238 | 109 | OK | LOT_D |
| nœuds, même scénario | 25 889 | 20 532 | OK | LOT_D |
| projectiles500 | — | OK | OK | LOT_T |
| ennemis50 | +9 % | +9,6 % | **ÉCHEC** | LOT_T, LOT_D |
| ennemis100 | +14 % | non rejoué | ÉCHEC (avant) | LOT_T |
| 1re entrée de grotte | image de 1,6-2,6 s (machine chargée) | 348 ms dans la session finale (headless, calme) | ÉCHEC du critère 250 ms en stress ; non traité spécifiquement | LOT_T, session finale |
| échelle +0/5/20/45/200 draugrs (éditeur) | 38,9 / 41,3 / 35,4 / 26,8 / 7,9 FPS | — | indicatif | D_cpu_echelle §3 |
| 120 casses d'objets déplacés (E4) | +120 entrées de cache, +7,0 Mo | +0 entrée, +0,1 Mo | OK | LOT_E4 |
| sessions ciblées 25 min E4 (pnj/TK, combat, lieux, sauvegarde/mort/menus) | — | mémoire plate après les coûts de premier usage | OK (pentes LT en ÉCHEC sur la fenêtre de montée) | LOT_E4 |
| fenêtre « vrais fils » (lot F) | — | 12 tours OK, 415 s | OK, 1 passage | LOT_F |

Non joués : stress réseau à 4 joueurs ; stress sur exe ; stress de chargement/déchargement de lieux en boucle sur plusieurs heures
hors session longue.

## 3. Sessions 8 h valides

### 3.1 Conditions
Graine 4, `--config-joueur`, période de relevé 60 s, rayon 100 m, `--test-butin` (mode de l'outil), headless `--max-fps 60`.
s8h_f12de1b3 : machine calme au départ (aucun autre Godot), monde prêt en 27,6 s. s8h_521dc198 : machine de plus en plus chargée en fin
de session (59 des 63 images longues dans les 27 dernières minutes, à 24 FPS : contention, LOT_E5 §1).

### 3.2 Comparaison critère par critère

| mesure | s8h_521dc198 (521dc198) | **s8h_f12de1b3 (f12de1b3)** |
|---|---|---|
| durée, processus, relevés | 28 818 s, 1, 480 | 28 845 s, 1, 481 |
| ennemis créés / morts du joueur / sauvegardes | 1 714 / 53 / — | 1 778 / 52 / 96 |
| SCRIPT ERROR | 31 | **0** |
| ERROR moteur | 50 (env_nuee 11, rappel physique 6 + 6, ragdoll Jolt 28…) | **137** (comptées par l'outil ; 139 lignes par le lanceur), **toutes** « Failed to correctly scale body … PhysicalBone3D » (ragdoll du joueur tué en transition accroupi → debout, y 0,868-0,879, x et z ≈ 0,9998), dans la liste blanche resserrée (8560b614) |
| WARNING | 611 (looking_at colinéaire) | **3** (référence ; « composition de grotte refusée partout : T2 pq_rack_armes » ; « Filet anti-chute : joueur ramené ») |
| pire image | 732 ms (en transition, crypte) | **348 ms** (pendant « grotte », t = 265 s) |
| images > 250 ms hors transitions | 63 | **1** (0 en transition) |
| FPS moyen (headless) | 56,6 | 59,1 |
| nœuds : pente 2e moitié | +192 /h | **−104 /h** (18 011 → 21 744) |
| objets : pente 2e moitié | +339 /h | **−59 /h** (44 010 → 54 525) |
| ressources : pente 2e moitié | — | −3 /h (1 785 → 2 016) |
| orphelins | 447 → ~1 000 | 447 → 956 (40 min) → 1 128 (plateau dès ~3 h) |
| **mémoire statique Godot** | +1,52 Mo / 10 min (≈ 9 Mo/h) ; 1 246,6 → 1 494,9 Mo | **+2,07 Mo / 10 min (≈ 12 Mo/h) : ÉCHEC** ; 1 247,1 → 1 473,6 Mo |
| RAM du processus (working set) | +10,9 Mo/h (2e moitié) : ÉCHEC | début 613, max 1 738, fin 780 Mo, pente 2e moitié −21,7 Mo/h : « OK » pour l'outil, **non interprétable** (§3.4) |
| fuites à la sortie (ObjectDB, RID, orphelins) | 0 / 0 / — | 0 / 0 / 0 |
| pause_bloquee / sortie_lieu_ratee | 5 / 1 | 0 / 0 (`.out` et session.log) |
| fenêtres refermées par le bot (E3) | — | e_fenetre_porte 75, interieur 3, donjon 2 ; lieu_hors_outil 7 |
| **critères ratés** | **6** | **1** |

### 3.3 Mémoire statique : la courbe
1 383 Mo à 40 min, 1 411 Mo à 2 h, 1 428 Mo à 4 h, 1 436 Mo à 5 h 20, 1 449 Mo à 7 h 20, 1 473 Mo à 8 h. Croissance lente, à peu près
linéaire, avec un saut de ~24 Mo dans la dernière demi-heure. Le maximum relevé (`mem_statique_max_mo`) atteint 1 486,7 Mo.
Valeur finale plus basse que dans la session ratée (1 473,6 contre 1 494,9 Mo), mais pente de 2e moitié plus forte.
Piste : la colonne `corps_butin` passe de 29 (t = 2 402 s) à 70 (fin), soit environ +5 par heure : sacs lâchés par l'action
`ramasser_jeter` (141 fois) et corps gardés par conception en mode `--test-butin`. Non prouvée : aucun essai ne la confirme ni ne
l'écarte. Le lot E4 n'avait trouvé qu'un coupable (cache CasseObjets, corrigé, présent dans f12de1b3) et attribuait les marches
tardives de 521dc198 à l'allocateur, hypothèse **non prouvée**.

### 3.4 RAM du processus : contradiction à ne pas interpréter comme une bonne nouvelle
La RAM du processus Windows **baisse** pendant que la mémoire statique Godot **monte**. `ram.csv` montre deux chutes brutales :
t = 12 241 s, 1 738 → 817 Mo ; t = 22 732 s, 853 → 747 Mo. La mémoire statique ne baisse pas à ces instants (1 415,7 Mo à 12 010 s,
1 444,4 Mo à 21 618 s). En fin de session le working set (780 Mo) est inférieur à la mémoire statique Godot (1 473 Mo) : une partie des
pages allouées n'est plus dans le working set (hypothèse : mise en veille ou compression mémoire de Windows ; non vérifiée).
La pente « −21,7 Mo/h » vient donc de ces chutes. Entre elles, la pente du working set est positive : +2,3 Mo/h de 12 600 à 23 300 s,
+27,9 Mo/h de 23 500 à 28 900 s (90 relevés). **Cause de la contradiction non démontrée ; fuite non démontrée ; absence de fuite non
démontrée.** Le critère RAM de l'outil (working set) est à remplacer par la mémoire privée engagée du processus.

### 3.5 Ce que la session prouve et ne prouve pas
- Prouvé pour cette graine et cette durée : pas de plantage, pas d'erreur de script, pas de croissance de nœuds ni d'objets, pas de
  blocage de pause, sauvegardes répétées sans erreur, une seule image longue.
- Non prouvé : la stabilité (une session, une graine : §14 interdit de conclure), l'absence de fuite mémoire, la tenue en rendu réel,
  en coop, sur exe, sur plus de 8 h.

## 4. Défauts trouvés grâce à la session s8h_521dc198 (lots E1-E5)

| critère raté | cause | lot | statut |
|---|---|---|---|
| 18 SE statuts.gd:159 | brûlure sur un villageois (`vie` = nœud Vie) | E1 | corrigé (jeu) |
| 11 SE liquides.gd:196 | `Cassable.matiere()` lue comme propriété | E1 | corrigé (jeu) |
| 2 SE outil | course sur `m.draugrs` | E1 | corrigé (outil) |
| 11 ERROR env_nuee | axe de quaternion non normalisé | E2 | corrigé |
| 6 + 6 ERROR rappel physique | ObjetVivant cassé dans son propre rappel | E2 | corrigé |
| 610 WARNING | `looking_at` vertical | E2 | corrigé |
| 28 ERROR Jolt | ragdoll du joueur accroupi | E2 | toléré (liste blanche resserrée, décision) |
| pause_bloquee ×5 | E du bot ouvrant une fenêtre de butin devant la porte | E3 | corrigé (outil) |
| sortie_lieu_ratee ×1 | crypte rallumée pendant « menus » | E3 | corrigé (outil) ; vrai défaut trouvé en route : porte de maison la nuit (corrigé) |
| nœuds / objets / mémoire | population (ennemis, sacs), caches ; fuite CasseObjets | E4 | fuite corrigée ; reste mémoire statique |
| 63 images > 250 ms | 59 = contention ; menus, compagnon | E5 | 2 familles corrigées ; C, D, E ouvertes |

## 5. Tests longs non joués

| test | raison |
|---|---|
| 2e session 8 h, autre graine | non faite (temps) ; indispensable avant l'étape 3 |
| session 4 h `--fenetre` (rendu réel) | une fenêtre s'ouvre sur l'écran de l'utilisateur |
| session longue en coop | outil non prévu |
| session longue sur exe | l'exe refuse `--script` (rc=124) |
| session sans `--test-butin` | non faite ; permettrait de tester la piste `corps_butin` |
| test 2 PC réel | nécessite l'utilisateur et un 2e PC |

## 6. Limites
Une graine ; headless (`--max-fps 60`, renderer factice) ; outil de session qui pilote un bot, pas un joueur (téléportations,
touches au hasard) ; une seule machine ; mesure RAM de Windows inexploitable en l'état.

## 7. Risques résiduels
Croissance mémoire sur de très longues parties ou avec beaucoup de sacs ; rendu et pilote GPU non couverts ; ragdoll du joueur avec
formes de collision ~4 % trop petites pendant l'écrasement ; « Filet anti-chute » déclenché une fois (joueur passé sous le sol).

## 8. Recommandations
1. Session de 2 h combat + `ramasser_jeter` + sauvegarde, avec relevé de `corps_butin`, taille du fichier de sauvegarde et
   MEMORY_STATIC ; la même sans `--test-butin`.
2. Ajouter à l'outil la mémoire privée engagée du processus et la charge machine (autres Godot) dans chaque relevé.
3. 2e session 8 h graine différente, après correction ou explication de NEW-M1.
4. Chercher l'origine du « Filet anti-chute » (position (-41,1 ; -2,4 ; -58,0)).
