# BUGS_AND_RISKS — Hollowrim, registre final des problèmes (2026-12-05)

Branche `audit/avant_carte_1203`, tête `f12de1b3`, base de l'audit `6fe6c391`.
Ce fichier remplace la version de phase 2 (commit 065fddad : 114 problèmes, P0 8 / P1 31 / P2 50 / P3 25), toujours lisible par
`git show 065fddad:technical_audit/BUGS_AND_RISKS.md`. Il la met à jour avec les lots S, F, J, C, T, R, G, D, L, V, S2, C2, E1-E7,
N, les contre-audits `technical_audit/contradictoire/*.md` et les deux sessions 8 h (s8h_521dc198, s8h_f12de1b3).
Brouillon intermédiaire : `technical_audit/brouillons/rapports/BUGS_AND_RISKS.md`.

Conventions. **CORRIGÉ (commit)** = correctif dans la branche d'audit, avec un test qui échoue sans et passe avec, sauf mention.
**PARTIEL** = une partie seulement. **OUVERT** = aucun correctif. Aucun correctif n'a été validé sur 2 PC réels, aucun en suite
`STRICT=2`, aucun banc de performance exe n'a été refait. S2 (16ef8d6b) et C2 (747eb3bd), non fusionnés au brouillon, sont
**fusionnés** depuis (audit/integ_nuit → 7c09a96f).

## 0. Fiche §16

| rubrique | contenu |
|---|---|
| fichiers analysés | 742 entrées de registre (444 scripts du jeu, 92 outils, shaders, ressources, scènes, autoloads) ; corps lu pour ~80 fichiers |
| problèmes par criticité | P0 9 ; P1 38 ; P2/P3 suivis 65 (+ 63 de phase 2 non traités) — §1 |
| corrigés | P0 9 ; P1 23 ; P2/P3 31 |
| non résolus | P1 11 ouverts + 4 partiels ; P2/P3 31 ouverts + 3 partiels ; 63 P2/P3 de phase 2 non traités |
| fichiers modifiés | voir FIXES_CHANGELOG.md (76 fichiers de `scripts/`, 49 de `outils/`) |
| tests exécutés / non exécutés | colonne « preuve » ci-dessous ; détail TEST_COVERAGE.md |
| performances avant / après | PERFORMANCE_BENCHMARKS.md (aucun « après » exe) |
| limites, risques, recommandations | §6, §7, §8 |

## 1. Bilan chiffré

| criticité | recensés | corrigés | partiels | ouverts |
|---|---|---|---|---|
| P0 | 9 (8 phase 2 + 1 contre-audit) | 9 | 0 | 0 |
| P1 | 38 (31 phase 2 + 5 contre-audits + 2 sessions 8 h) | 23 | 4 | 11 |
| P2/P3 suivis | 65 | 31 | 3 | 31 |
| P2/P3 de phase 2 non suivis | 63 | — | — | 63 (non traités) |

## 2. P0 — tous corrigés, aucun validé sur 2 PC

| id | problème | statut | preuve |
|---|---|---|---|
| HR-001 | fermeture pendant chargement → sauvegarde corrompue | CORRIGÉ lot S (03d0fb5b, 1f94f214…) | test_sauvegarde_robuste 68/68, puis 0/82 échecs avec S2 |
| HR-002 | personnage invité écrasé | CORRIGÉ lot S | idem ; `test_sauvegarde_multi_reseau` sur 2 PC jamais joué |
| HR-003 | restes de coffre dupliqués (coop) | CORRIGÉ lot C | test_duplication_coop OK, 2 instances locales (lots C, C2, N) |
| HR-004 | décor local non répliqué | CORRIGÉ lot C | idem |
| HR-005 | double vente | CORRIGÉ lot C | idem |
| HR-006 | invité se croit hôte | CORRIGÉ lot C | idem |
| HR-007 | W1 `_coll_fil` (fil de construction) | CORRIGÉ lot F 2a6ccaec | test_fils_construction |
| HR-008 | W2 `refus_neige` | CORRIGÉ lot F 28d093a3 | idem |
| CA-S1 | sacs lâchés par le joueur purgés comme dépouilles après rechargement | CORRIGÉ 33e2a3cf | échoue sans / passe avec |

Risque résiduel : les correctifs coop ne sont prouvés qu'en instances locales ; un vrai réseau (latence, pertes, ordre, NAT, EOS)
n'est pas couvert. Les fils de construction sont sérialisés en headless (fil_verrou.gd:24) : HR-007/008 ne sont prouvés que par
lecture, tests headless et une passe « vrais fils » à fenêtre (12 tours, 415 s).

## 3. P1

### Corrigés (23)
| id | problème | commit / lot | preuve |
|---|---|---|---|
| HR-009 | import non transactionnel | S | test_sauvegarde_robuste |
| HR-010 | renommage non atomique | S | idem |
| HR-012 | secours local | S | idem |
| HR-014..017 | états joueur / arrêt du temps incohérents | F (dc0a953f, 4a0784d2) | test_etats_joueur 43 |
| HR-018 | W3 grotte | F 3c915224 | test_fils_construction |
| HR-019 | dragon sous terre | F | test_dragon_sous_terre 8/8 (4/8 avant) |
| HR-020 | W6 cible libérée | F 0fead67a | |
| HR-021..023 | N1-N3 coop | C | test_duplication_coop |
| HR-030 | entités lointaines jamais gelées | G 3822ce29 | test_gel_distance 30/30 (9 échecs sans) ; coop : test_gel_depouilles_coop OK (N, d317207d) |
| HR-031 | exclusions de rayons O(N monde) | R 0798b385 | équivalence 75/75 ; reste O(N_monde) à la reconstruction (exclusions_groupes.gd:84) |
| HR-032 | dépouilles accumulées | D d1eaa3d7 | corps_butin 238 → 109 ; test cadré sur la bourse, pas sur le ragdoll (butin.gd:256-262, 314-316) |
| HR-038 | verdict de session ignorant les ERROR | T + e43e3b5a | sessions longues valides depuis |
| CA-C1 | marionnette d'invité gelée par le gel par distance | 33e2a3cf | échoue sans / passe avec |
| CA-S2..S5 | lecture sans réparation à l'écran titre ; avis de récupération ; « Continuer » sur la date du fichier chargé ; tmp plus récent adopté / import refusé si erreur de script | S2 16ef8d6b, fusionné 7c09a96f | test_sauvegarde_robuste 11/82 échecs sans → 0/82 ; test_menu_titre ÉCHEC sans → OK |
| NEW-E1 | `Statuts.infliger` sur un villageois (`vie` = nœud Vie) : 18 SCRIPT ERROR par brûlure ; brûlure perdue pour le PnjCombat | E1 58eac289 | test_erreurs_scripts_e1 : 14 SE sans → 0 ; session finale 0 SE |

### Partiels (4)
| id | problème | ce qui reste |
|---|---|---|
| HR-011 | fsync absent | tmp + rotation faits ; durabilité sur coupure d'alimentation non prouvée |
| HR-028 | ids = rang d'ordre de création | compteur `_n_idents` monotone (D) ; l'id reste un rang, cassera avec des morceaux chargés dans un ordre variable |
| HR-033 | textures dimensionnées au monde | « empreintes 1 Go » FAUX (ARCHI_GENERATION) ; la carte de sol 960² reste dimensionnée au monde |
| HR-037 | mesures non représentatives | protocole écrit (PERF_MEMOIRE.md), jamais appliqué |

### Ouverts (11)
| id | problème | conséquence |
|---|---|---|
| HR-013 | plantage à la sortie masqué par `OS.kill` (rc=116 + 119 erreurs de texture à la sortie de l'exe) | bloque le déchargement complet |
| HR-024 | « joueur unique » implicite ; hôte sous terre gèle la surface pour les invités | bloque l'activation par joueurs (étape 7) |
| HR-025 | bornes 240 m en dur (≥ 25 endroits, dont shaders, carte_monde.gd:42, tertre.gd:1009) | bloque l'étape 1 |
| HR-026 | monde monolithique (monde.gd:104-289 bâtit tout) | bloque tout streaming |
| HR-027 | RNG global graine 1234 à ordre imposé | bloque la génération par morceau |
| HR-029 | monde.gd dieu-objet : 2 696 → 2 876 lignes pendant l'audit | aggravé par l'audit lui-même |
| HR-034 | ombres ≈ 60 % du GPU (649 projeteurs, 644 k tris) | goulot réel du jeu ; non traité |
| HR-035 | personnages ≈ 45 % des appels de rendu | non traité |
| HR-036 | limite de 8 lumières | non traité |
| HR-039 | réseau non prêt pour le passage à l'échelle (pas de pertinence) | 4 tests réseau non tranchés, pas de 2 PC |
| **NEW-M1** | **mémoire statique Godot +2,07 Mo / 10 min en 2e moitié de la session finale (≈ 12 Mo/h ; 1 383 Mo à 40 min → 1 473 Mo à 8 h), plus qu'en s8h_521dc198 (+1,52 Mo / 10 min)** | seul critère en ÉCHEC de la session finale ; cause inconnue (piste : `corps_butin` 29 → 70, ≈ +5 /h, mode `--test-butin`) ; la RAM du processus baisse en même temps (working set retiré par Windows, §6.3) ; fuite non démontrée, absence de fuite non démontrée |

## 4. P2 / P3 suivis (65)

### Corrigés (31)
| id | problème | lot / commit |
|---|---|---|
| HR-040..042 | sauvegarde (P2) | S |
| HR-053..055, HR-101 | journaux non bornés | J — test_journaux_bornes 41/41 |
| HR-062 | PERIODE_TEST_EQUIPEMENT actif | 0585852e (décision utilisateur) |
| SAUV #6 | coupure entre deux renommages : `.bak` non consulté | S2 |
| SAUV #11 | `test_sauvegarde_multi --nouvelle` : faux positif (charger() sauté) | N ecf9eb70 (8 ÉCHEC avec, 0 sans) |
| COOP #2, #3, #4, #6, #7 | vente coop perdue ; renvoi marchand perdu ; demandes bloquées à vie après coupure ; `corps:<id>` pris à vie ; garde butin de l'orphelin | C2 747eb3bd — test_duplication_coop 14 ÉCHEC sans → OK |
| NEW-E1b | `liquides.gd:196` : `Cassable.matiere()` lue comme propriété (11 SE) | E1 |
| NEW-E2a | `ObjetVivant` cassé dans son propre rappel de contact (6 + 6 ERROR) | E2 1402d1a1 |
| NEW-E2b (P3) | `env_nuee.gd:113` axe de quaternion non normalisé (11 ERROR) | E2 2730ffb1 |
| NEW-E2c (P3) | `env_nuee.gd:450` `looking_at` colinéaire (610 WARNING) | E2 2730ffb1 (base identique à 2·10⁻⁷) |
| NEW-E4 | fuite `CasseObjets._decoupes` / `_donnees` (~58 Ko de mémoire statique par casse d'un objet déplacé) | E4 1ca8e361 — test_croissance_e4 +7,0 Mo sans → +0,1 Mo |
| NEW-E5a | saccade ~10 s après le chargement (gel du ragdoll du compagnon : matériaux du bouclier + ombre de contact) | E5 31cb1fed — 698 → 59 ms, image identique au pixel |
| NEW-E5b | 1re ouverture du menu (938 → 23 ms) et de la carte (610 → 30 ms) | E5 31cb1fed (+~1,8 s de chargement) |
| NEW-E3 | la nuit, porte de maison refermée = crochet exigé pour SORTIR (joueur enfermé, intrusion comptée) | E3 f42a05b4 (DÉCISION : ouverture de l'intérieur) |
| NEW-T1 | tests d'arc (projectiles, integration4, pvp) cassés par la garde C3 du lot F | N 9b28eae1 |
| NEW-T2 | `test_tout_reseau.sh` : faux OK de test_combat_solo (`--path` mal passé) | N 9b28eae1 |
| NEW-T3 | test_remappage comparait les défauts au vrai `options.cfg` du joueur | bed9e94f |
| NEW-T4 | test_shaders_sans_discard : liste de référence en retard (4 shaders transparents) | E6 b0981e76 |
| NEW-T5 | test_coups_tps : accroche du cou lue avant mise à jour (faux échec) | E6 6a1241b1 |
| NEW-T6 | test_vie : contrôle « danger passé » ignorait la file de sortie d'abri (452cebcc) | E7 5f8857ab (plus strict : écart entre sorties) |
| NEW-T7 | outil de session : `pause_bloquee` (fenêtre de butin ouverte par E devant la porte) et `sortie_lieu_ratee` (crypte rallumée pendant « menus ») | E3 f42a05b4 — 0 cas dans la session finale |
| NEW-T8 | outil de session : course sur `m.draugrs` pendant une attente | E1 (`LT.achever_ennemis`) |

### Partiels (3)
| id | problème | ce qui reste |
|---|---|---|
| HR-069 / HR-070 | outillage (lot T) | partiels |
| NEW-V1 | `Vie._via` rend la ligne droite (rivière, murs) vers la haute rue ; depuis 621eb725 un villageois vu par le joueur n'est plus téléporté, il réessaie sans fin | E7 f12de1b3 : route pont → escalier, 15/18 civils à leur poste au réveil (13 avant). Restent 2 paysans bloqués à 1,9 m de leur porte (rampe de collision probable) et les chasseurs coincés vers (52,8 ; 32,1) : **test_vie ÉCHEC sur 3 contrôles**. Piste : navmesh / AStar du village, ou limite d'essais avant replanification |

### Ouverts (31)
| id | problème |
|---|---|
| COUP-1 | épée, coup 3 : le plat mène (fil 31° pour un seuil de 70°), depuis 3e41dee9 / d0fb4f9a — test_combat_epee ÉCHEC |
| COUP-2 | claymore c2_a : la lame reste dans la moitié gauche de l'écran, ne touche plus en face, depuis c6361fec — test_arme_deux_mains ÉCHEC |
| COUP-3 | Cœur de braise sprint_2m : poings imbriqués (4,4 cm pour 5 cm mini), cause non trouvée |
| ISO-1 | test_sortie : course sur `sauvegarde_test_<hash>` partagé par toutes les instances d'un même dossier de projet (intermittent) |
| ISO-2 | test_retour_combat écrit le vrai `options.cfg` du joueur puis le restaure octet par octet |
| RES-1 | banc_reseau, monde_vivant, integration2, avatars : ÉCHEC sur machine saturée, non tranchés (à rejouer au calme contre 6fe6c391) |
| SAC-C | 1re création d'un mage / troll d'un ident neuf : 425-1 057 ms en headless (préchauffage en fil coupé en headless) |
| SAC-D | téléportations du bot dans un intérieur : 380-570 ms (artefact du bot ; intérieur bâti en synchrone) |
| SAC-E | combat 532 ms et PNJ 253 ms (session 521dc198), non reproduits |
| CRY-1 | test_crypte_combat : contrôle en temps réel (40 ms) qui échoue sous charge (47,4 ms) |
| STR-1 | ennemis50 : +9,6 % (seuil non tenu) |
| COOP #5 | double récompense de quête en coop pendant une reconnexion (documenté, non corrigé) |
| COOP #8 | dégel par distance pendant l'arrêt du temps |
| COOP #9 | monde.gd:1300 sans garde en monde léger (tertre absent) |
| COOP #10 | menu coop lâche la télékinésie (à valider par l'utilisateur) |
| COOP #11 | `Interieurs._modules` lu hors verrou |
| SAUV #7-#10, #12-#15 | valider_partie avant rotation ; premier_libre ; échecs d'autosauvegarde silencieux ; `.nouveau.json` jamais relu ; liste blanche EOS trop large ; tests de sauvegarde/butin en monde léger ; outils jamais compilés par la suite (`--check-only`) ; la session longue ne relit pas ses sauvegardes (8 constats) |
| HR-088 | EOS / exe |
| HR-089 | flèches plantées sans plafond |
| PERF-1 | O(N_monde) par rayon à la reconstruction ; evitement_acteur, camera_tp, AnimLod O(PNJ) ; `_sur_noeud` ~36 k appels au chargement |
| T-1 | ~450 orphelins de référence au démarrage (1 128 en plateau en session) — expliqués par des caches (E4), non bornés par un test |
| T-2 | garde_mort_repulsion modifie la physique dans un rappel |
| T-3 | 1re entrée de grotte : 1,6-2,6 s (lot T, machine chargée) ; 348 ms dans la session finale (headless calme) |
| NEW-W1 (P3) | WARNING « Filet anti-chute : joueur ramené » pendant « marcher » (session finale) : le joueur est passé sous le sol, rattrapé ; cause non cherchée |

## 5. Décisions (auditeur et utilisateur)

Décisions de l'auditeur (à valider par l'utilisateur) :
1. brûlure appliquée au PnjCombat qui a pris le corps d'un villageois (NEW-E1) ;
2. porte de maison ouverte de l'intérieur la nuit (NEW-E3) ;
3. liste blanche Jolt resserrée (gardes 0,95-1,05 ; joueur tué accroupi y 0,78-1 ; 8560b614) au lieu de modifier le visuel de la mort
   accroupie : la session finale en produit 137 ERROR (y 0,868-0,879, x et z ≈ 0,9998), toutes dans ce motif. Le défaut (formes de
   collision du cadavre ~4 % trop petites pendant l'écrasement) reste présent ;
4. ouverture du menu et de la carte préparée pendant l'écran de chargement (≈ +1,8 s, machine chargée).

Décisions utilisateur : PERIODE_TEST_EQUIPEMENT = false ; dépouilles non fouillées retirées (boss, quêtes garantis) ; pas de
sauvegarde à la mort ; nouvelle disposition de forêt acceptée ; ménage du code mort si prouvé ; échelle des gardes en liste blanche ;
monde continu 1 km² extensible, sans borne en dur.

## 6. Risques nouveaux apparus pendant l'audit

1. **Outillage de session peu fiable jusqu'à e43e3b5a** : deux sessions 8 h perdues (s8h_4e2f7283 morte au démarrage, s8h_9d994dc5
   relancée par le menu, « VERDICT OK » sur 2 301 s). Corrigé ; les sessions longues antérieures sont à requalifier.
2. **État global** : 889 → 898 lignes `static var` dans `scripts/` ; incompatible avec plusieurs mondes ou morceaux.
3. **Mesure RAM du processus inutilisable** : dans `s8h_f12de1b3/ram.csv`, le working set chute de 1 738 à 817 Mo à t = 12 241 s et de
   853 à 747 Mo à t = 22 732 s sans baisse de la mémoire statique Godot (1 415 Mo à 12 010 s, 1 444 Mo à 21 618 s). Le working set
   final (780 Mo) est **inférieur** à la mémoire statique Godot (1 473 Mo) : des pages ont quitté le working set. Le critère
   « pente RAM < 5 Mo/h » est donc rempli par ces chutes, pas par une libération. Entre les chutes, la pente est positive
   (+2,3 Mo/h de 12 600 à 23 300 s ; +27,9 Mo/h de 23 500 à 28 900 s, 90 relevés). Hypothèse (mise en veille / compression Windows)
   non vérifiée.
4. **Trois mécanismes de gel concurrents** (SalleActive, `_geler_exterieur`, gel_distance lié à l'hôte).
5. **Invariant « libéré = mort »** (lot D, monde.gd:1380-1393, 1749-1756) incompatible avec un déchargement de morceaux.
6. **Empreinte md5 globale** (lot L) : cassera à la première graine par morceau.
7. **Isolation des tests** : instances parallèles qui se partagent un fichier de sauvegarde ; un test qui écrit dans les options réelles.
8. **Liste blanche** : 137 ERROR ragdoll tolérées par session ; une régression de même message mais d'autre cause dans les mêmes bornes
   passerait inaperçue.
9. **Chargement plus long** (+~1,8 s, E5) : coût déplacé, assumé.

## 7. Ce qui n'a pas pu être vérifié

Test 2 PC réel ; tests réseau au calme ; `test_tout_reseau.sh` sur la tête ; suite complète sur la tête ; suite `STRICT=2` ;
suites à fenêtre et session 4 h `--fenetre` ; banc exe après correction ; 2e session 8 h ; origine de la mémoire statique
(profil natif) ; concurrence réelle des fils (sérialisés en headless).

## 8. Recommandations

1. NEW-M1 d'abord (AUDIT_REPORT §12.1) ; remplacer le critère working set par une mesure de la mémoire privée engagée (commit) du
   processus, insensible aux mises en veille.
2. ISO-1, ISO-2, puis suite complète ; RES-1 au calme ; test 2 PC.
3. NEW-V1 (test_vie) ; COUP-1..3 par la chaîne de capture, montrés avant fusion ; COOP #5.
4. Lot P (GPU) après un banc exe opposable.
