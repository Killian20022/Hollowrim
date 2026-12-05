# AUDIT_REPORT — Hollowrim, audit technique avant agrandissement de la carte

**Rapport final, 2026-12-05.** Branche `audit/avant_carte_1203`, tête `f12de1b3`, base de l'audit `6fe6c391`.
Godot 4.7.2, GDScript, Jolt, coop 4 joueurs (ENet, hôte arbitre), rendu PS1.
Brouillon d'origine (2026-12-04 01h15, tête 521dc198) conservé dans `technical_audit/brouillons/rapports/AUDIT_REPORT.md`.

Rapports associés (même dossier) : BUGS_AND_RISKS.md, ARCHITECTURE_REVIEW.md, PERFORMANCE_BENCHMARKS.md,
STRESS_TEST_RESULTS.md, FIXES_CHANGELOG.md, TEST_COVERAGE.md, WORLD_EXPANSION_READINESS.md.

## 1. Résumé

1. Les 9 P0 connus sont corrigés dans la branche. **Aucun n'a été validé sur 2 PC réels** ; les correctifs coop ne sont prouvés
   qu'en plusieurs instances sur une même machine.
2. La session 8 h finale (s8h_f12de1b3, machine calme, mêmes réglages que la session ratée s8h_521dc198) lève **5 des 6 critères**
   ratés : 0 erreur de script (31 avant), 3 WARNING (611), 1 image > 250 ms hors transitions (63), nœuds −104 /h en 2e moitié
   (+192 /h), aucune pause bloquée ni sortie de lieu ratée, 0 fuite à la sortie. **Verdict de l'outil : ÉCHEC sur 1 critère** :
   la mémoire statique Godot monte de +2,07 Mo / 10 min en 2e moitié (≈ 12 Mo/h), **un peu plus** qu'avant (+1,52 Mo / 10 min).
3. Contradiction non résolue : la RAM du processus Windows **baisse** (pente 2e moitié −21,7 Mo/h) pendant que la mémoire statique
   Godot **monte**. La lecture de `ram.csv` montre deux chutes brutales du working set (t = 12 241 s : 1 738 → 817 Mo ;
   t = 22 732 s : 853 → 747 Mo) sans baisse de la mémoire statique : la « pente RAM OK » vient très probablement de pages retirées
   du working set par Windows, pas d'une mémoire libérée. **Ni la fuite ni son absence ne sont démontrées.**
4. Aucune amélioration de performance n'est démontrée pour le joueur : seuls des gains CPU relatifs, en headless, existent ;
   le goulot mesuré (GPU, ombres) n'a pas été touché et aucun banc exe n'a été refait.
5. **Verdict : NO GO pour agrandir la carte tel quel ; GO CONDITIONNEL pour les fondations par morceaux (étapes 0 à 2)**, avec
   des conditions à lever avant l'étape 3 (§8). Une seule session de 8 h ne prouve pas la stabilité (CONSIGNE §14) : le jeu n'est
   **pas** déclaré stable.

## 2. Ce qui a été analysé

- **742 entrées** au registre `technical_audit/brouillons/A_registre.csv` : 444 scripts, 107 shaders spatial, 92 outils,
  48 ressources, 13 shaders non typés, 12 scènes, 8 autoloads, 7 canvas_item, 4 particles, 1 sky, 1 config, 5 exclus justifiés ;
  32 scripts non atteignables.
- Code du jeu : 452 scripts, 181 425 lignes à la base (100 % en métriques et graphe de références ; corps lu pour ~60 fichiers en
  phase 1, plus les ~20 fichiers touchés par les lots E1-E7) ; 133 shaders ; 48 JSON ; outils : 773 .gd et 86 .sh recensés par
  famille, non lus un par un.
- Inventaire du dépôt : 1 227 .gd, 51 .tscn, 236 .tres, 127 .gdshader, 642 .glb, 1 042 .png, 216 .json.
- Machine de mesure : WSL2 7 Go, 8 fils, Intel Iris Xe. Une seule machine.

## 3. Problèmes : bilan

Détail : BUGS_AND_RISKS.md.

| criticité | recensés | corrigés dans la branche | partiels | ouverts |
|---|---|---|---|---|
| P0 | 9 | 9 | 0 | 0 |
| P1 | 38 (36 + 2 trouvés par les sessions 8 h) | 23 | 4 | 11 |
| P2/P3 suivis (phase 2, contre-audits, sessions, lots) | 65 | 31 (dont 9 défauts de test ou d’outil) | 3 | 31 |
| P2/P3 de phase 2 jamais traités | 63 | — | — | 63 |

P1 ouverts : HR-013 (plantage de sortie masqué), HR-024 (joueur unique, hôte sous terre), HR-025 (bornes 240 m en dur),
HR-026 (monde monolithique), HR-027 (RNG 1234), HR-029 (monde.gd dieu-objet, 2 696 → 2 876 lignes), HR-034 (ombres ≈ 60 % du GPU),
HR-035 (personnages ≈ 45 % des appels), HR-036 (8 lumières), HR-039 (réseau non prêt pour l'échelle),
**NEW-M1 (croissance de la mémoire statique Godot, ≈ 12 Mo/h, cause non trouvée)**.

P2 ouverts notables : double récompense de quête en coop ; coups d'arme (épée coup 3, claymore c2_a, Cœur de braise sprint_2m) ;
villageois coincés hors de vue de la haute rue (test_vie, partiel E7) ; isolation des tests (test_sortie, test_retour_combat) ;
saccades E5 non corrigées (1er mage/troll, téléportations du bot, combat 532 ms, PNJ 253 ms) ; ennemis50 +9,6 %.

## 4. Fichiers modifiés

`git diff 6fe6c391..f12de1b3` : 318 fichiers, +84 250 / −400 (surtout `technical_audit/`) ; 139 commits dont 121 hors fusion.
- `scripts/` (code du jeu) : 76 fichiers (fichiers .uid compris), +2 243 / −369. Plus touchés : monde.gd (+271 / −91, 2 876 lignes),
  sauvegardes.gd, butin.gd, reseau/marchand_coop.gd, objets_vivants.gd ; neufs : combat/exclusions_groupes.gd, monde_leger.gd,
  gel_distance.gd, bornes.gd.
- Depuis le brouillon (521dc198 → f12de1b3) : 20 fichiers de `scripts/`, +522 / −135 (S2, C2, E1-E5, E7).
- `outils/` : 49 fichiers, +5 974 / −31. `project.godot` : inchangé.
- Détail par lot et par commit : FIXES_CHANGELOG.md.

## 5. Notes /100

Les notes ne sont pas une moyenne et ne compensent pas un défaut ouvert (§17). Point de départ : notes provisoires du brouillon.

| catégorie | brouillon | **finale** | argument |
|---|---|---|---|
| Qualité du code | 58 | **58** | Inchangée. Typage quasi total, en-têtes explicatifs, 0 TODO, pas de cycle ; correctifs E ciblés, chacun avec un test qui échoue sans. Mais 14 fichiers > 1 500 l., 28 fonctions > 150 l., 195 blocs dupliqués, ~4 500 l. non atteignables, et monde.gd a encore grossi (2 835 → 2 876 l., +2 préparations sous l'écran de chargement). |
| Architecture | 42 | **41** | −1. Rien de structurel n'a changé ; l'état statique continue de croître (889 → 898 lignes `static var`), monde._ready porte deux tâches de plus (E5), 3 mécanismes de gel concurrents, invariant « libéré = mort » toujours en place. Aucune des 10 refactorisations proposées commencée. |
| Stabilité | 60 | **66** | +6. Session 8 h complète sur un seul processus : 0 SCRIPT ERROR, 0 plantage, 0 pause bloquée, 0 sortie ratée, 0 fuite ObjectDB/RID/orphelins à la sortie, 1 image > 250 ms. Plafonnée parce que : 1 seule session valide (§14), aucun test 2 PC, réseau non rejoué sur la tête ni au calme, test_vie encore en échec, coups d'arme cassés, double récompense de quête, HR-013 ouvert, 137 ERROR ragdoll tolérées par liste blanche. |
| Mémoire | 55 | **53** | −2. Une fuite réelle corrigée (cache CasseObjets, ~58 Ko par casse) ; nœuds et objets en baisse en 2e moitié ; 0 fuite à la sortie. Mais le seul critère qui a échoué est mémoire : mémoire statique ≈ 12 Mo/h, plus qu'avant, cause non trouvée ; la mesure RAM du processus est inutilisable (chutes du working set) ; orphelins 447 → 1 128 en plateau, expliqués par des caches mais non bornés par test ; aucune ventilation monde léger / complet. |
| CPU | 55 | **58** | +3. Saccades corrigées et mesurées en A/B (1re ouverture du menu 938 → 23 ms, carte 610 → 30 ms, gel du compagnon 698 → 59 ms) ; FPS moyen headless 59,1 sur 8 h, 1 image > 250 ms. Reste : tout est en headless sur machine chargée (valeurs absolues gonflées ×3-5), ennemis50 en ÉCHEC, O(N_monde) par rayon, saccades C/D/E non corrigées, ≈ +1,8 s de chargement. |
| GPU | 52 | **52** | Inchangée : rien n'a été fait ni mesuré depuis le contre-audit. Le GPU reste le goulot mesuré (14-16 ms à la place, ≈ 60 % ombres, 649 projeteurs, 644 k triangles, 1 % bas 2,1 FPS), 53-60 compilations de pipelines par mesure. Aucune preuve nouvelle dans un sens ou dans l'autre. |
| Sauvegardes | 65 | **72** | +7. S2 fusionné (4 P1 + 1 P2 : lecture sans réparation à l'écran titre, avis de récupération, « Continuer » sur le bon fichier, tmp plus récent adopté, import refusé sans réécriture si erreur) ; 96 sauvegardes en 8 h sans erreur. Reste : pas de fsync, test_sauvegarde_multi_reseau jamais joué sur 2 PC, la session longue ne relit pas ses sauvegardes, fichier de test partagé entre instances (test_sortie). |
| Évolutivité | 30 | **30** | Inchangée : coût de démarrage et mémoire linéaires en contenu total, rien ne se décharge sans relancer le processus, 3 gels, ids d'ordre, bornes en dur, RNG global. |
| Couverture de tests | 60 | **62** | +2. Tests neufs qui échouent sans / passent avec (E1, E2, E3 ×3, E4, coop G/D) ; harnais réseau réparé (faux OK de test_combat_solo, faux échec de sauvegarde_multi --nouvelle) ; debit4 expliqué. Mais aucune suite complète sur la tête, la dernière (7c09a96f, machine saturée) a 13 échecs ; isolation des tests défaillante (fichier de sauvegarde partagé, options.cfg réel écrit) ; STRICT=2, rendu, concurrence réelle et exe jamais testés ; 4 tests réseau non tranchés. |
| Capacité 1 km² | 15 | **15** | Inchangée : aucune étape de la feuille de route commencée. Voir WORLD_EXPANSION_READINESS.md §0. 28-47 j-agent + 2-3 semaines de validations. |

## 6. Tests

### Exécutés (résultats bruts ; détail TEST_COVERAGE.md et STRESS_TEST_RESULTS.md)
- **Session 8 h finale** s8h_f12de1b3 (graine 4, `--config-joueur`, machine calme, 0 autre Godot au départ) : 28 845 s, 1 processus,
  481 relevés, 1 778 ennemis créés, 52 morts, 96 sauvegardes ; **VERDICT ÉCHEC (1 critère : mémoire statique)**.
- Session 8 h précédente s8h_521dc198 : complète, **ÉCHEC 6 critères** (31 SCRIPT ERROR, 50 ERROR, 611 WARNING, invariants, pentes,
  63 images longues).
- Suite complète STRICT=1 sur 7c09a96f (base AVANT les lots E, machine saturée jusqu'à 21 Godot) : **157 OK / 13 ÉCHEC**
  (6 délais sous charge, 4 anciens échecs, objets_vivants, remappage, sortie).
- Tests ciblés STRICT=1 sur 9118050d (machine calme, `/tmp/cible_9118.out`) : 19 OK distincts (dont les 2 tests E3 lancés à part),
  **4 ÉCHEC** : test_sortie (intermittent, course sur le fichier de test partagé), test_vie, test_combat_epee, test_arme_deux_mains.
  test_croissance_e4 n'a pas de ligne de verdict dans ce relevé.
- E7 sur f12de1b3 : test_vie ÉCHEC sur 3 contrôles ; test_villageois, test_crime_sommeil, test_sommeil OK.
- Réseau (lot N, 7c09a96f, machine saturée) : 13 OK dont test_resilience 13/13 (debit4 compris), duplication_coop, sauvegarde_multi,
  integration5/6, rejoindre 3 instances ; test coop gel/dépouilles (G, D) OK ; projectiles/integration4/pvp OK après correctif de test ;
  **banc_reseau, monde_vivant, integration2, avatars : ÉCHEC non tranchés**.
- Antérieurs (rappel) : suite STRICT=1 163 OK / 6 ÉCHEC (8d4b6fc5) ; lots S, F, J, C, R, G, D, L, V, S2, C2 (FIXES_CHANGELOG.md).

### Non exécutés, et pourquoi
| test | raison |
|---|---|
| suite complète STRICT=1 sur la tête f12de1b3 | non relancée après la fusion E et E7 (temps ; la session 8 h occupait la machine la nuit) |
| `test_tout_reseau.sh` sur la tête, machine calme | non fait ; banc_reseau, monde_vivant, integration2, avatars restent à rejouer contre 6fe6c391 |
| test 2 PC réel | nécessite l'utilisateur et un 2e PC |
| 2e session 8 h, autre graine | non faite ; une session ne prouve pas la stabilité |
| suite `STRICT=2` | jamais lancée |
| suites à fenêtre, session 4 h `--fenetre` | ouvrent une fenêtre sur l'écran de l'utilisateur (non autorisé sans accord) |
| banc exe après correction | non fait ; l'exe refuse `--script` (rc=124), pas de mode `--banc` intégré |
| session longue en coop | outil non prévu |
| profil natif des allocations (mémoire statique) | hors de portée des outils GDScript |

## 7. Performances avant / après

Détail : PERFORMANCE_BENCHMARKS.md. Résumé honnête :
- Exe, configuration joueur, **avant** : témoin 48,3 FPS, place du village 30,4 FPS (1 % bas 2,1), GPU 14,4 ms. **Après : non mesuré.**
- Headless, session 8 h : FPS moyen 59,1 (f12de1b3) contre 56,6 (521dc198) — headless, renderer factice, `--max-fps 60` : ne dit
  rien des FPS réels du joueur.
- Gains CPU relatifs reproductibles : rayons ×5-6 (R), monde lointain ×5,4 (G), 1re ouverture du menu 938 → 23 ms, carte
  610 → 30 ms, gel du compagnon 698 → 59 ms (E5, headless, machine chargée, médiane de 3).
- Coût ajouté : ≈ +1,8 s de chargement (préparations E5, mesuré sur machine chargée).

## 8. Verdict (règle §17 : un défaut critique non résolu ou un test indispensable non joué interdit le GO)

### Agrandir la carte tel quel : **NO GO**
- Critère mémoire statique en ÉCHEC sur la seule session 8 h valide, cause inconnue ; mesure RAM du processus non interprétable.
- Tests indispensables non joués : test 2 PC réel, tests réseau sur machine calme (4 non tranchés), suite complète sur la tête,
  2e session longue.
- Prérequis du streaming absents : ensemble de morts explicite, ids stables, relief pur, décision DA sur le relief hors de la cuvette,
  graines par morceau (WORLD_EXPANSION_READINESS.md §1).
- P1 structurels ouverts : HR-024, 025, 026, 027, 029 ; HR-013 ; goulot GPU intact, aucun banc opposable.

### Fondations par morceaux, étapes 0 à 2 de WORLD_EXPANSION_READINESS : **GO CONDITIONNEL**
Périmètre autorisé : étape 0 (empreintes de déterminisme par système), étape 1 (contrat de coordonnées, retrait des bornes en dur),
étape 2 (ensemble de morts explicite + ids de données + migration). Ces étapes ne changent pas ce que voit le joueur et se prouvent
par empreintes et captures identiques. Conditions **pendant** ces étapes :
1. aucune borne en dur ni `static var` d'état de partie nouvelle (décision utilisateur « aucune borne en dur ») ;
2. chaque étape prouvée par empreintes identiques sur 2 processus et captures identiques, et suivie des tests ciblés concernés.

Conditions **à lever toutes avant l'étape 3 et les suivantes** :
1. **comprendre la croissance de la mémoire statique** (piste `corps_butin` 29 → 70 en mode `--test-butin`, ≈ +5 /h ; sinon profil
   natif) et la corriger ou la démontrer bornée ; remplacer le critère « working set » par une mesure insensible aux mises en veille ;
2. **2e session de 8 h avec une autre graine**, verte sur tous les critères ;
3. **tests réseau sur machine calme** (banc_reseau, monde_vivant, integration2, avatars contre 6fe6c391, puis `test_tout_reseau.sh`
   complet sur la tête), **puis test à 2 PC** avec l'utilisateur ;
4. **isolation des tests** : fichier de sauvegarde de test par processus (test_sortie), test_retour_combat sans écrire le vrai
   `options.cfg` ; puis suite STRICT=1 complète sur la tête, sans échec autre que les défauts listés ;
5. **test_vie vert** (villageois de la haute rue et chasseurs) et **coups d'arme** régénérés par la chaîne de capture, montrés à
   l'utilisateur avant fusion ;
6. décision utilisateur sur le relief hors de la cuvette (monde.gd:504) avant l'étape 3 ; protocole de banc opposable avant l'étape 5.

Le streaming (étape 5 et suivantes) reste **NO GO** tant que les prérequis P-1 à P-4 de WORLD_EXPANSION_READINESS.md ne sont pas faits.

## 9. Décisions prises par l'auditeur (à valider ou contester par l'utilisateur)

1. **La brûlure est appliquée au PnjCombat** qui a pris le corps d'un villageois agressé (E1) ; plus aucun statut sur une cible sans
   points de vie numériques (le villageois averti « encaisse sans mal »).
2. **La porte de maison s'ouvre de l'intérieur la nuit** (E3) ; de l'extérieur, serrure et règles de crime inchangées.
3. **La liste blanche du ragdoll Jolt est resserrée** (gardes 0,95-1,05 ; joueur tué accroupi y 0,78-1) au lieu de modifier le visuel
   de la mort accroupie (E2 option 3) : les 137 ERROR de la session finale y entrent.
4. **L'ouverture du menu et de la carte est préparée pendant l'écran de chargement** (E5) : environ +1,8 s de chargement mesurés sur
   machine chargée.

Décisions utilisateur appliquées (rappel) : PERIODE_TEST_EQUIPEMENT = false ; dépouilles non fouillées retirées (boss et quêtes
garantis) ; pas de sauvegarde à la mort ; nouvelle disposition de forêt acceptée ; ménage du code mort seulement s'il est prouvé ;
échelle des gardes en liste blanche ; monde continu 1 km² extensible, sans borne en dur.

## 10. Limites de cet audit

- Une seule machine (7 Go, iGPU), souvent saturée par d'autres processus Godot ; un passage par mesure en général.
- Headless et éditeur pour l'essentiel : rendu, GPU, concurrence réelle (fils sérialisés en headless) et exe peu ou pas couverts.
- Lecture du corps du code limitée à ~80 fichiers sur 452 scripts ; outils non lus un par un.
- Une seule session 8 h valide, une seule graine ; la mémoire statique n'a pas de profil natif.
- Pas de test réseau réel ; les tests réseau ont tourné sur machine saturée.
- Les journaux bruts des suites et lots sont dans `/tmp` ou les worktrees, pas archivés dans le dépôt.
- Les notes sont ajustées à la main à partir des notes de phase 1 ; elles ne viennent pas d'une grille chiffrée.

## 11. Risques résiduels

Croissance de la mémoire statique sur des parties de plus de 8 h ; coop en conditions réelles (latence, pertes, EOS, NAT) ;
course entre fils invisible en headless ; saccades de compilation de pipelines ; plantage de sortie ; dette d'état global qui croît
à chaque lot ; villageois bloqués sous les yeux du joueur ; coups d'arme qui ne touchent pas ; double récompense de quête ;
résultats de tests faussés par le partage de fichiers entre instances ; contenu nécessaire pour remplir 1 km² non estimé.

## 12. Recommandations (ordre)

1. Mémoire statique : session de 2 h combinant combat, `ramasser_jeter` et sauvegarde, avec relevé de `corps_butin`, de la taille du
   fichier de sauvegarde et de MEMORY_STATIC ; essai sans `--test-butin` ; profil natif si rien ne ressort.
2. Isolation des tests, puis suite STRICT=1 complète sur la tête ; tests réseau au calme ; 2e session 8 h autre graine ; test 2 PC.
3. test_vie (graphe de routes ou AStar du village, ou limite d'essais avant replanification) ; coups d'arme par la chaîne de capture.
4. Double récompense de quête en coop.
5. Mode `--banc` de l'exe et protocole opposable ; mesurer la référence ; puis lot P (ombres, personnages, lumières, préchauffage
   des pipelines) : seul levier connu sur les FPS réels.
6. Fondations 0 → 2 sous les conditions du §8 ; puis 3 après décision DA ; puis le chemin critique 4 → 5 → 6 → 8.
