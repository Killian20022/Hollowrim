# BUGS_AND_RISKS — Hollowrim, état au 2026-12-04 01h15 (version mise à jour)

Branche `audit/avant_carte_1203`, tête `521dc198`. Base de l'audit `6fe6c391`.
Document de référence de la phase 2 : `technical_audit/BUGS_AND_RISKS.md` (commit 065fddad, 114 problèmes :
P0 8 / P1 31 / P2 50 / P3 25). Ce fichier le MET À JOUR avec les lots S, F, J, C, T, R, G, D, L, V, les
contre-audits `technical_audit/contradictoire/*.md` (non commités) et les lots S2 / C2 (NON fusionnés).

Conventions : **CORRIGÉ (commit)** = correctif dans la branche d'audit et test qui échoue sans / passe avec,
sauf mention. **CORRIGÉ hors branche** = sur une branche de lot non fusionnée (S2 `16ef8d6b`, C2 `747eb3bd`).
**OUVERT** = aucun correctif. **PARTIEL** = une partie seulement. Aucun correctif n'a été validé sur 2 PC réels ;
aucun n'a été validé en suite `STRICT=2` ; aucun banc de performance n'a été refait après correction.

## 1. Bilan chiffré

| | phase 2 | corrigés dans la branche | corrigés hors branche (S2/C2) | partiels | ouverts |
|---|---|---|---|---|---|
| P0 | 8 + 1 nouveau (contre-audit) = 9 | 9 | 0 | 0 | 0 |
| P1 (HR-009..039 = 31, + 5 nouveaux) | 36 | 18 | 4 | 4 | 10 |

P2/P3 : seuls les points cités ci-dessous ont été suivis ; le reste de la liste phase 2 est inchangé (non traité).

## 2. P0 — tous corrigés, aucun validé en conditions réelles (2 PC)

| id | problème | statut | preuve |
|---|---|---|---|
| HR-001 | fermeture pendant chargement → sauvegarde corrompue | CORRIGÉ lot S (03d0fb5b, 1f94f214…) | test_sauvegarde_robuste 68/68 (lots/LOT_S) |
| HR-002 | personnage invité écrasé | CORRIGÉ lot S | idem ; `test_sauvegarde_multi_reseau` NON lancé |
| HR-003 | restes de coffre dupliqués (coop) | CORRIGÉ lot C | test_duplication_coop OK ×3, 2 instances locales |
| HR-004 | décor local non répliqué | CORRIGÉ lot C | idem |
| HR-005 | double vente | CORRIGÉ lot C | idem |
| HR-006 | invité se croit hôte | CORRIGÉ lot C | idem |
| HR-007 | W1 `_coll_fil` (fil de construction) | CORRIGÉ lot F 2a6ccaec | test_fils_construction |
| HR-008 | W2 `refus_neige` | CORRIGÉ lot F 28d093a3 | idem |
| CA-S1 (nouveau) | sacs lâchés pris pour des dépouilles d'ennemi et purgés | CORRIGÉ 33e2a3cf (fusion 521dc198) : `depouille = cle.begins_with("ennemi:")` | contradictoire/SAUVEGARDES_TESTS.md #1 ; test échoue sans / passe avec (JOURNAL 23:52) |

Risque résiduel P0 : les correctifs coop (HR-003..006) n'ont été prouvés qu'en 2 instances sur la même machine.
La latence, la perte de paquets et l'ordre des messages d'un vrai réseau ne sont pas couverts
(`test_resilience` debit4 ÉCHEC, préexistant, non investigué — lots/LOT_C).

## 3. P1 — état

### Corrigés dans la branche
| id | problème | commit |
|---|---|---|
| HR-009 | import non transactionnel | lot S |
| HR-010 | renommage non atomique | lot S |
| HR-012 | secours local | lot S |
| HR-014..017 | états joueur / arrêt du temps incohérents | lot F (dc0a953f, 4a0784d2) — test_etats_joueur 43 |
| HR-018 | W3 grotte | lot F 3c915224 |
| HR-019 | dragon sous terre | lot F — test_dragon_sous_terre 8/8 (avant : 4/8 échecs) |
| HR-020 | W6 cible libérée | lot F 0fead67a |
| HR-021..023 | N1-N3 coop | lot C |
| HR-030 | entités lointaines jamais gelées | lot G 3822ce29 (test_gel_distance 30/30, contre-épreuve 9 échecs sans). Constat phase 2 partiellement faux : villageois LOD2 déjà gelés en physique pour les gardes ; réseau NON testé |
| HR-031 | exclusions de rayons O(N monde) | lot R 0798b385 — cache ; **pas de calque « acteurs »** ; reste O(N_monde) à la reconstruction (exclusions_groupes.gd:84), cache invalidé par convention (contradictoire/PERF_MEMOIRE.md) |
| HR-032 | dépouilles accumulées | lot D d1eaa3d7 — corps_butin 238→109, draugrs 200→31 ; test cadré sur la bourse, pas sur le ragdoll (butin.gd:256-262, 314-316) |
| HR-038 | verdict de session ignorant les ERROR | lot T + e43e3b5a |
| CA-C1 (nouveau) | marionnette d'invité gelée par le gel par distance | CORRIGÉ 33e2a3cf (fusion 521dc198) |

### Corrigés hors branche (NON fusionnés)
| id | problème | branche | preuve |
|---|---|---|---|
| CA-S2..S5 (nouveaux, SAUVEGARDES_TESTS #2-5) | 4 P1 de sauvegarde | S2 16ef8d6b (`nordique_lotS`) | test_sauvegarde_robuste 11/82 échecs sans → 0/82 avec ; menu_titre ÉCHEC sans → OK |

### Partiels
| id | problème | ce qui reste |
|---|---|---|
| HR-011 | fsync absent | écriture tmp+rotation corrigée ; durabilité sur coupure d'alimentation non prouvée |
| HR-028 | ids = rang d'ordre de création | lot D : `_n_idents` monotone ; l'identifiant reste un rang, il cassera dès que l'ordre de création dépend des morceaux chargés |
| HR-033 | textures monde entier | « empreintes 1 Go » FAUX (ARCHI_GENERATION) ; la carte de sol 960² reste dimensionnée au monde |
| HR-037 | mesures non représentatives | protocole écrit (PERF_MEMOIRE.md), pas appliqué |

### Ouverts
| id | problème | conséquence pour la carte |
|---|---|---|
| HR-013 | plantage à la sortie masqué par `OS.kill` | rc=116 + 119 erreurs de texture à la sortie de l'exe (D_banc_reference) ; bloque le déchargement complet |
| HR-024 | « joueur unique » implicite ; hôte sous terre gèle la surface pour les invités | bloque l'activation par joueurs (étape 7) |
| HR-025 | bornes 240 m en dur | manquants relevés : carte_monde.gd:42, tertre.gd:1009 (sous terre déduit de l'altitude) |
| HR-026 | monde monolithique (monde.gd:104-289 bâtit tout) | bloque tout streaming |
| HR-027 | RNG à graine fixe 1234 | bloque la génération par morceau |
| HR-029 | monde.gd dieu-objet (+319 lignes pendant l'audit) | aggravé par l'audit lui-même |
| HR-034 | ombres ≈ 60 % du GPU (649 casters, 644 k tris) | goulot réel du jeu ; aucun lot n'y a touché |
| HR-035 | personnages ≈ 45 % des appels de rendu | idem |
| HR-036 | limite 8 lumières | idem |
| HR-039 | réseau non prêt pour le passage à l'échelle | aucun test de pertinence |

## 4. P2 / P3 suivis

| id | statut |
|---|---|
| HR-040..042 | CORRIGÉS lot S |
| HR-053..055, HR-101 | CORRIGÉS lot J (journaux bornés, test_journaux_bornes 41/41) |
| HR-061 | thread_model=1 (project.godot:69) : DÉCISION assumée (61befdde, minidumps Intel) ; conséquence : fils sérialisés en headless (fil_verrou.gd:24), donc **aucun test headless n'exerce la concurrence réelle** |
| HR-062 | PERIODE_TEST_EQUIPEMENT : CORRIGÉ 0585852e (décision utilisateur) |
| HR-069/070 | PARTIELS lot T |
| HR-088 | EOS / exe : OUVERT |
| HR-089 | flèches plantées sans plafond : OUVERT |
| SAUV #6 | CORRIGÉ S2 (non fusionné) |
| SAUV #7-#15 | OUVERTS : valider_partie avant rotation, premier_libre, échecs d'autosauvegarde silencieux, `.nouveau.json` jamais relu, faux positif `test_sauvegarde_multi --nouvelle`, liste blanche EOS trop large, tests de sauvegarde/butin en monde léger, outils jamais compilés (`--check-only` proposé), session longue qui ne relit pas ses sauvegardes |
| COOP #2-4, #6, #7 | CORRIGÉS C2 747eb3bd (non fusionné) — test_duplication_coop ÉCHEC sans / OK avec |
| COOP #5 (P2) | double récompense de quête en coop : documenté, NON corrigé |
| C-res (P2) | `test_resilience` debit4 : ÉCHEC préexistant, jamais investigué (lots/LOT_C) |
| COOP #8 | dégel par distance pendant l'arrêt du temps : OUVERT |
| COOP #9 / PERF P3 | monde.gd:1300 sans garde en monde léger : OUVERT |
| COOP #10 | menu coop lâche la télékinésie : à valider par l'utilisateur |
| COOP #11 | `Interieurs._modules` lu hors verrou : OUVERT |
| PERF P2 | O(N_monde) par rayon à la reconstruction ; evitement_acteur, camera_tp, AnimLod O(PNJ) ; `_sur_noeud` ~36 k appels au chargement non mesuré ; ennemis50 encore +9,6 % (ÉCHEC du critère) |
| NEW-1 (P3, nouveau) | scripts/env/env_nuee.gd:113 `_amplifier_battement` : `Quaternion(axe, angle)` avec un axe quasi nul non normalisé → 11 `ERROR` moteur à la 1re entrée de grotte (session s8h_521dc198, moteur.log l.123+). OUVERT |
| LOT T | draugrs +15 / cycle, ~450 orphelins de référence, garde_mort_repulsion modifie la physique en callback, 1re entrée de grotte : image de 1,6-2,6 s — OUVERTS |

## 5. Nouveaux risques apparus pendant l'audit

1. **Outillage de test peu fiable jusqu'à e43e3b5a** : deux sessions 8 h perdues (s8h_4e2f7283 morte au démarrage —
   `SCRIPT ERROR: Nonexistent function 'new'` session_longue_solo.gd:81 ; s8h_9d994dc5 relancée par le menu, 2 301 s sur
   28 800, « VERDICT OK » rc 0). Toutes les sessions longues du lot T antérieures à e43e3b5a sont à requalifier.
2. **Monde léger** (`--monde=leger`, monde_leger.gd) : accélère les tests (−52 %) mais certains tests de sauvegarde et de
   butin y tournent alors qu'ils dépendent du monde complet (SAUV #13).
3. **31 `static var` ajoutées** (889 au total, ARCHI_GENERATION) : état global incompatible avec plusieurs mondes / morceaux.
4. **Trois mécanismes de gel concurrents** (SalleActive, `_geler_exterieur`, gel_distance.gd:38 lié à l'hôte).
5. **Invariant « libéré = mort »** du lot D (monde.gd:1380-1393, 1749-1756), défait par tertre.gd:1027 et grotte_jeu.gd:734 :
   incompatible avec un déchargement de morceaux ; il faut un ensemble de morts explicite.
6. **Empreinte md5 globale du lot L** (7fdff0c7…) : cassera à la première graine par morceau ; il faut des empreintes par système.
7. Branches S2 et C2 non fusionnées : ordre S2 puis C2, conflit possible dans butin.gd.

## 6. Ce qui n'a pas pu être vérifié

Réseau 2 instances pour G et D ; `test_tout_reseau.sh` sur la fusion ; suite `STRICT=2` ; suites à fenêtre ;
session 4 h `--fenetre` ; test 2 PC réel ; banc exe après correction ; session 8 h valide (en cours, voir
STRESS_TEST_RESULTS.md).
