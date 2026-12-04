# AUDIT_REPORT — Hollowrim, audit technique avant agrandissement de la carte

**Brouillon provisoire, 2026-12-04 01h15.** Branche `audit/avant_carte_1203`, tête `521dc198`, base `6fe6c391`.
Godot 4.7.2, GDScript, Jolt, coop 4 joueurs (ENet, hôte arbitre), rendu PS1.
Ce rapport est rédigé **pendant** la session 8 h `Jeux/audit_sessions/s8h_521dc198` (fin ~08h00) : ses résultats manquent
(§6) et les notes comme le verdict sont **provisoires**.

Rapports associés (même dossier) : BUGS_AND_RISKS.md, ARCHITECTURE_REVIEW.md, PERFORMANCE_BENCHMARKS.md,
STRESS_TEST_RESULTS.md, FIXES_CHANGELOG.md, TEST_COVERAGE.md, WORLD_EXPANSION_READINESS.md.

## 1. Résumé en cinq phrases

1. Les 9 problèmes P0 connus (8 de la phase 2 + 1 trouvé au contre-audit) sont corrigés dans la branche, mais **aucun n'a été
   validé sur 2 PC réels** et les correctifs coop ne sont prouvés qu'en 2 instances sur une même machine.
2. Sur 36 P1, 18 sont corrigés dans la branche, 4 sur une branche non fusionnée (S2), 4 partiellement, **10 restent ouverts** —
   dont les 4 qui empêchent structurellement l'agrandissement (monde monolithique, RNG global, bornes en dur, ids d'ordre) et les
   3 qui font le goulot réel du jeu (ombres, personnages, lumières : GPU).
3. **Aucune amélioration de performance n'est démontrée pour le joueur** : les gains mesurés sont des rapports relatifs en
   headless/éditeur, et aucun banc exe n'a été refait après correction.
4. L'audit a corrigé des défauts sans changer la forme du programme ; il a ajouté de l'état global (+31 `static var`), un 3e
   mécanisme de gel et un invariant (« libéré = mort ») incompatible avec le streaming.
5. Verdict provisoire : **NO GO pour agrandir la carte tel quel ; GO CONDITIONNEL pour commencer les fondations** (§7).

## 2. Ce qui a été analysé

- **742 entrées** dans `technical_audit/brouillons/A_registre.csv` : 444 scripts, 107 shaders spatial, 92 outils, 48 ressources,
  13 shaders non typés, 12 scènes, 8 autoloads, 7 canvas_item, 4 particles, 1 sky, 1 config, 5 exclus ; 32 non atteignables.
- Code du jeu : 452 scripts, 181 425 lignes (100 % en métriques et graphe ; corps lu pour ~60 fichiers) ; 133 shaders ;
  48 JSON ; outils : 773 .gd et 86 .sh recensés par famille, non lus un par un (A_architecture §0).
- Inventaire du dépôt (JOURNAL) : 1 227 .gd, 51 .tscn, 236 .tres, 127 .gdshader, 642 .glb, 1 042 .png, 216 .json.
- Machine de mesure : WSL2 7 Go, 8 fils, Intel Iris Xe.

## 3. Problèmes : bilan

Détail complet : BUGS_AND_RISKS.md.

| | total | corrigés (branche) | corrigés hors branche | partiels | ouverts |
|---|---|---|---|---|---|
| P0 | 9 | 9 | 0 | 0 | 0 |
| P1 | 36 | 18 | 4 (S2 16ef8d6b) | 4 | 10 |

P1 ouverts : HR-013 (plantage de sortie masqué par `OS.kill`), HR-024 (joueur unique / hôte sous terre), HR-025 (bornes 240 en
dur), HR-026 (monde monolithique), HR-027 (RNG 1234), HR-029 (monde.gd dieu-objet, 2 696 → 2 835 lignes), HR-034 (ombres ≈ 60 %
du GPU), HR-035 (personnages ≈ 45 % des appels), HR-036 (8 lumières), HR-039 (réseau non prêt).
P2 notables ouverts : double récompense de quête en coop (STABILITE_COOP #5), `test_resilience` debit4, SAUV #7-#15, COOP #8,
#9, #11, flèches plantées sans plafond (HR-089), 1re entrée de grotte 1,6-2,6 s.
Nouveau P3 trouvé dans la session 8 h : env_nuee.gd:113, `Quaternion` avec axe non normalisé (11 ERROR moteur).

## 4. Fichiers modifiés

`git diff 6fe6c391..521dc198` : 272 fichiers, +78 994 / −352 (surtout `technical_audit/`). Code du jeu : 66 fichiers de
`scripts/`, +1 815 / −328 (monde.gd +319, sauvegardes.gd +251, butin.gd +156, objets_vivants.gd +106, marchand_coop.gd +99 ;
neufs : exclusions_groupes.gd, monde_leger.gd, gel_distance.gd, bornes.gd). Outils : 35 fichiers, +4 484 / −24.
project.godot inchangé. Détail par lot et par commit : FIXES_CHANGELOG.md.
Non commités dans la branche : `technical_audit/contradictoire/` (4 contre-audits), JOURNAL.md modifié, fichiers .uid.

## 5. Notes /100 — PROVISOIRES

| catégorie | note | justification (sources) |
|---|---|---|
| Qualité du code | **58** | inchangée depuis A §4 : typage quasi total (38 868 / 151), en-têtes explicatifs, 0 TODO, pas de cycle ; mais 14 fichiers > 1 500 l., 28 fonctions > 150 l., 195 blocs dupliqués, ~4 500 l. non atteignables. Les correctifs sont ciblés et testés, mais ont fait grossir monde.gd (+319). |
| Architecture | **42** | inchangée (A §4) : une scène, un `_ready` qui bâtit tout, dieu-objet, état statique (889 `static var`, +31), RNG à ordre imposé, ids d'ordre, taille en dur. Aucune des 10 refactorisations de A §5 commencée ; 3 mécanismes de gel concurrents. |
| Stabilité | **60** | +8 sur B (52, plafond 60) : P0 tous corrigés, états joueur et fils (F), coop (C) ; mais aucun test 2 PC, réseau non rejoué sur la fusion, G/D jamais testés à 2 instances, C2 non fusionné, double récompense de quête ouverte, sortie qui plante (HR-013), session 8 h non conclue. Plafond tant que ces tests ne sont pas joués. |
| Mémoire | **55** | +3 sur C : accumulation des dépouilles corrigée (nœuds 25 889 → 20 532), journaux bornés (J) ; mais working set +12,9 Mo/h en 2e moitié au relevé intermédiaire de la 8 h (seuil 5), orphelins 447 → ~1 020-1 092 non expliqués, pas de ventilation RAM monde léger / complet, RAM pic 4,34 Go pour 0,058 km². |
| CPU | **55** | inchangée (D) : gains relatifs réels (rayons 259 → 45 µs, monde lointain ×5,4) mais non opposables en absolu, ennemis50 toujours en ÉCHEC (+9,6 %), O(N_monde) restant par rayon, fil principal en série 15,4 ms à la place. |
| GPU | **52** | −6 sur C (58) : le contre-audit établit que le GPU est LE goulot (14-16 ms à la place, ≈ 60 % ombres, 649 projeteurs, 644 k tris), 1 % bas 2,1 FPS et 151 images > 33 ms à la place, 53-60 compilations de pipelines par mesure ; aucun lot n'y a touché. |
| Sauvegardes | **65** | +13 sur E (52) : tmp + rotation, import transactionnel, renommage atomique, NaN rejetés (S), sacs lâchés (33e2a3cf) ; 4 P1 supplémentaires corrigés mais **non fusionnés** (S2 : ce serait ~72) ; fsync, échecs d'autosauvegarde silencieux, `.nouveau.json` jamais relu, multi_reseau non lancé. |
| Évolutivité | **30** | inchangée (D) : coût de démarrage et mémoire linéaires en contenu total, rien ne se décharge, 3 gels, invariant « libéré = mort », empreinte globale. |
| Couverture de tests | **60** | +10 sur E (50) : verdict STRICT=1 qui compte les ERROR, ~10 tests neufs dont la plupart prouvés « échoue sans », sessions longues réparées (e43e3b5a), suite 163/169 ; mais réseau hors suite et non joué sur la fusion, STRICT=2 jamais joué, rien sur le rendu, la concurrence réelle (fils sérialisés en headless), l'exe ; aucune suite complète sur la tête. |
| Capacité 1 km² | **15** | inchangée (D) : voir WORLD_EXPANSION_READINESS.md §0 ; 28-47 j-agent + 2-3 semaines de validations avant d'y être. |

Ces notes ne sont pas une moyenne pondérée et ne s'additionnent pas. Elles seront revues après la session 8 h.

## 6. Tests

### Joués (résultats bruts, détail dans TEST_COVERAGE.md et STRESS_TEST_RESULTS.md)
- Suite STRICT=1 : 99 OK / 70 ÉCHEC (f2b05d13, 6 040 s) → **163 OK / 6 ÉCHEC** (8d4b6fc5, 6 104 s). Échecs : test_shaders_sans_discard,
  combat_epee, arme_deux_mains, coups_tps, vie (connus), sauvegarde_robuste STRICT (corrigé de89a3e5, non rejoué en suite).
- Ciblés post-D STRICT=1 : 17/17 ; lot T suite étendue : 26 OK / 16 ÉCHEC ; lot R : 33/35 (2 préexistants) ; lot S 68/68 + 11/11 ;
  lot F : etats_joueur 43, dragon_sous_terre 8/8, fils_construction OK, fenêtre « vrais fils » 12 tours / 415 s ; lot J 41/41 ;
  lot C duplication_coop OK ×3 (2 instances), resilience 12/13 ; lot G 30/30 (9 échecs sans) ; lot D stress OK sauf ennemis50 ;
  fusion 521dc198 : depouilles, gel_distance, lacher, butin_corps OK. S2 : 0/82 échecs (11/82 sans). C2 : duplication_coop OK (ÉCHEC sans).
- Sessions 8 h : 1re morte au démarrage (s8h_4e2f7283) ; 2e **invalide** (s8h_9d994dc5 : relance via le menu, 2 301 s / 28 800,
  « VERDICT OK » rc 0). Toutes les sessions longues antérieures à e43e3b5a sont à requalifier.

### Non joués, et pourquoi
| test | raison |
|---|---|
| réseau 2 instances pour G et D | machine occupée (session 8 h), temps |
| `test_tout_reseau.sh` sur la fusion | idem |
| suite `STRICT=2` | jamais lancée |
| suites à fenêtre, session 4 h `--fenetre` | ouvrent une fenêtre sur l'écran de l'utilisateur |
| test 2 PC réel | nécessite l'utilisateur et un 2e PC |
| banc exe après correction | non fait ; l'exe refuse `--script` (rc=124), pas de mode `--banc` intégré |
| suite complète sur la tête 521dc198 | non relancée après D et les correctifs contradictoires |

### À COMPLÉTER : résultats session 8 h
Session `Jeux/audit_sessions/s8h_521dc198`, lancée à 23h52 sur 521dc198, fin prévue ~08h00. Critères (tous requis) :
durée complète ≥ 28 800 s sans relance (un seul pid) et ligne `VERDICT OK` ; 0 `SCRIPT ERROR` ; aucune erreur moteur nouvelle
hors liste blanche ; **pente RAM (working set, 2e moitié) < 5 Mo/h** ; nœuds et orphelins sans dérive (dernière heure ≤ max de la
1re moitié) ; 0 image > 250 ms en régime. Relevé intermédiaire à t = 5 165 s : 0 SCRIPT ERROR, 11 ERROR env_nuee à t ≈ 66 s,
nœuds 20 400-22 700, orphelins 1 020-1 092 (réf. 447), MEMORY_STATIC en plateau ~1 395 Mo, **working set +12,9 Mo/h** (au-dessus du
seuil). Tableau à remplir : STRESS_TEST_RESULTS.md §4.

## 7. Verdict provisoire (règle §17 : un critique non résolu ou un test indispensable non joué interdit GO)

### Agrandir la carte tel quel : **NO GO**
- P1 structurels ouverts : HR-025, 026, 027, 028 (partiel), 029 ; HR-024 ; HR-013.
- Tests indispensables non joués : session 8 h valide (en cours, tendance RAM défavorable), réseau sur la fusion, G/D en coop, 2 PC.
- Correctifs non fusionnés : S2, C2.
- Aucune mesure de performance opposable, goulot GPU intact.

### Commencer les fondations de la génération par morceaux : **GO CONDITIONNEL**
Périmètre : étapes 0, 1, 2 de la feuille de route (empreintes par système, contrat de coordonnées, ensemble de morts explicite + ids
de données), puis 3 (relief pur) après la décision DA. Ces étapes ne changent pas ce que voit le joueur et se prouvent par
empreintes et captures identiques. Conditions, toutes requises avant le 1er commit de fondation :
1. session 8 h s8h_521dc198 **verte** sur tous les critères (sinon : corriger, relancer, re-juger) ;
2. fusion S2 puis C2, puis suite STRICT=1 complète sur la tête, sans nouvel échec ;
3. `test_tout_reseau.sh` vert sur la fusion, et tests G et D à 2 instances ;
4. décision utilisateur sur le relief hors de la cuvette (monde.gd:504) avant l'étape 3 ;
5. protocole de banc opposable mis en place (PERFORMANCE_BENCHMARKS.md §5) avant l'étape 5 ;
6. correction du test D pour qu'il vérifie le ragdoll et pas seulement la bourse (butin.gd:256-262, 314-316) ;
7. les fondations n'introduisent aucune borne en dur ni état statique nouveau (décision utilisateur « aucune borne en dur »).

Le streaming lui-même (étape 5 et suivantes) reste **NO GO** tant que les prérequis P-1 à P-4 de WORLD_EXPANSION_READINESS.md
ne sont pas faits.

## 8. Limites de cet audit
- Une seule machine, chargée par d'autres processus Godot pendant une partie des mesures ; un passage par mesure.
- Headless et éditeur pour l'essentiel : rendu, GPU, concurrence réelle et exe peu ou pas couverts.
- Lecture du corps limitée à ~60 fichiers sur 452 scripts ; outils non lus un par un.
- Les contre-audits (`technical_audit/contradictoire/`) ne sont pas commités ; les journaux des suites complètes sont dans les
  worktrees ou `/tmp`, pas archivés dans le dépôt.
- Les notes de phase 1 (A-E) servent de base ; elles ont été ajustées, pas recalculées par une grille.

## 9. Risques résiduels
Coop en conditions réelles (latence, pertes, EOS) ; fuite lente de working set ; course entre fils invisible en headless ;
saccades de compilation de pipelines ; plantage de sortie ; dette d'état global qui croît à chaque lot ; contenu nécessaire pour
remplir 1 km² non estimé.

## 10. Recommandations (ordre)
1. Attendre et juger la 8 h ; si rouge sur la RAM, chercher la croissance hors MEMORY_STATIC avant tout.
2. Fusionner S2 puis C2 ; suite STRICT=1 complète ; `test_tout_reseau.sh` ; tests 2 instances G et D ; puis test 2 PC avec l'utilisateur.
3. Corriger la double récompense de quête (COOP #5) et env_nuee.gd:113.
4. Écrire le mode `--banc` de l'exe et le protocole opposable ; mesurer la référence.
5. Lot P (ombres, personnages, lumières, préchauffage des pipelines) : c'est le seul levier sur les FPS réels.
6. Fondations 0 → 3 sous les conditions du §7 ; puis le chemin critique 5 → 6 → 8.
