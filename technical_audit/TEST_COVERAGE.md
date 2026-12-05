# TEST_COVERAGE — couverture de tests après l'audit (rapport final, 2026-12-05)

Tête `f12de1b3`. Sources : `technical_audit/brouillons/E_sauvegardes_generation_tests.md` §3, `technical_audit/lots/LOT_*.md`,
`technical_audit/JOURNAL.md`, `technical_audit/contradictoire/SAUVEGARDES_TESTS.md`, `outils/tous_les_tests.sh`,
`outils/test_tout_reseau.sh`, `outils/session_longue_solo.sh`, `/tmp/cible_9118.out`. Brouillon :
`technical_audit/brouillons/rapports/TEST_COVERAGE.md`.

**Un test non exécuté n'est jamais réussi (CONSIGNE §11).**

## 0. Fiche §16

| rubrique | contenu |
|---|---|
| fichiers analysés | 250 `outils/test_*.gd`, 85 `outils/*.sh`, lanceurs de suite et de session |
| problèmes par criticité (tests et outils) | P1 HR-038 (corrigé) ; P2 : 9 défauts de test ou d'outil corrigés, 2 défauts d'isolation ouverts, 1 contrôle temps réel fragile, 4 tests réseau non tranchés |
| corrigés | voir §2 et BUGS_AND_RISKS §4 (NEW-T1..T8, SAUV #11) |
| non résolus | ISO-1, ISO-2, CRY-1, RES-1 ; STRICT=2, rendu, exe, concurrence réelle non couverts |
| fichiers modifiés | 49 fichiers de `outils/` (+5 974 / −31) |
| tests exécutés / non exécutés | §3, §4 |
| performances avant / après | durée des tests : −52 % sur 13 tests basculés en monde léger (lot L) |
| limites, risques, recommandations | §5-§7 |

## 1. Inventaire

| | phase 1 (E §3.1) | brouillon (521dc198) | **maintenant (f12de1b3)** |
|---|---|---|---|
| `outils/test_*.gd` | 235 | 244 | **250** |
| scripts `outils/*.sh` | — | 84 | 85 |
| tests de `tous_les_tests.sh` | 162 distincts | 169 | 170 dans la suite 7c09a96f (157 OK + 13 ÉCHEC) |
| tests hors suite | 73 | ≈ 75 | ≈ 75 (réseau, déterminisme, météo, eau, relief…) |
| verdict de suite | ignore les `ERROR:` moteur | `STRICT=1` compte les ERROR hors liste blanche | idem ; liste blanche de 33 lignes, motif Jolt resserré (8560b614) ; `STRICT=2` jamais joué |

## 2. Tests ajoutés ou réparés par l'audit (headless sauf mention)

| test | lot | résultat | « échoue sans » prouvé |
|---|---|---|---|
| test_sauvegarde_robuste | S, S2 | 68/68 ; 0/82 échecs (11/82 sans S2) | oui |
| test_etats_joueur | F | 43 OK | oui |
| test_dragon_sous_terre | F | 8/8 (4/8 avant) | oui |
| test_fils_construction | F | OK | oui |
| test_journaux_bornes | J | 41/41 | — |
| test_duplication_coop (instances locales) | C, C2 | OK ; 14 ÉCHEC sans C2 | oui |
| équivalence des exclusions | R | 75/75 | équivalence |
| test_gel_distance | G | 30/30 ; 9 échecs sans | oui |
| test_depouilles + stress | D | OK ; ennemis50 ÉCHEC | partiel (bourse, pas ragdoll) |
| empreinte_monde (md5 global) | L | 7fdff0c7… identique | garde globale |
| sacs lâchés / marionnette gelée | contradictoire | OK | oui |
| **test_erreurs_scripts_e1** | E1 | OK (14 SE, 12 échecs sans) | oui |
| **test_erreurs_moteur_e2** | E2 | OK, 0 ERROR (11 + 2 ERROR, 4 WARNING sans) | oui |
| **test_lot_e3_porte_maison**, **test_lot_e3_outil** ×2 scénarios | E3 | OK | oui |
| **test_croissance_e4** | E4 | OK (+0,1 Mo ; +7,0 Mo sans) | oui |
| **test_gel_depouilles_coop** (2 instances) | N | OK des deux côtés (D1, D2, G1, G2) | non (test neuf, pas de contre-épreuve) |
| réparés : test_projectiles, test_integration4, test_pvp | N | OK | défaut de test |
| réparé : harnais `test_tout_reseau.sh` (faux OK de test_combat_solo) | N | — | défaut de harnais |
| réparé : `test_sauvegarde_multi --nouvelle` | N | 0 ÉCHEC sans `--nouvelle`, 8 avec | faux positif |
| réparés : test_remappage, test_shaders_sans_discard, test_coups_tps, test_vie (contrôle « danger passé ») | bed9e94f, E6, E7 | OK (sauf test_vie : 3 autres contrôles) | défauts de test |
| outil de session : gardes menu, fenêtres, bascules de lieu, achèvement | T, e43e3b5a, E1, E3 | sessions complètes et diagnostiquables | oui |

## 3. Tests exécutés (résultats bruts)

| suite / test | tête, conditions | résultat |
|---|---|---|
| suite complète STRICT=1 | f2b05d13 | 99 OK / 70 ÉCHEC, 6 040 s |
| suite complète STRICT=1 | 8d4b6fc5 (lot V) | 163 OK / 6 ÉCHEC, 6 104 s |
| **suite complète STRICT=1** | **7c09a96f (base AVANT les lots E), machine saturée jusqu'à 21 Godot** | **157 OK / 13 ÉCHEC, 12 498 s** |
| — délais sous charge | | vegetation_biome, palissade, escaliers_village, secousse_boss, vie (240 s) ; crypte_combat (47 ms > 40 ms) |
| — anciens échecs | | shaders_sans_discard et coups_tps (tests corrigés E6) ; combat_epee, arme_deux_mains (défauts du jeu, ouverts) |
| — autres | | objets_vivants (2 ERROR, corrigés E2) ; remappage (test corrigé bed9e94f) ; sortie (course sur le fichier de test partagé) |
| **tests ciblés STRICT=1** | **9118050d, machine calme** (`/tmp/cible_9118.out`) | 19 OK distincts : objets_vivants, remappage, shaders_sans_discard, coups_tps, gel_exterieur, gel_distance, depouilles, erreurs_moteur_e2, erreurs_scripts_e1, menu_personnage, crypte, crypte_mort, crypte_combat, vegetation_biome, palissade, escaliers_village, secousse_boss, lot_e3_porte_maison, lot_e3_outil. **4 ÉCHEC** : test_sortie (intermittent), test_vie, test_combat_epee, test_arme_deux_mains. test_croissance_e4 : pas de ligne de verdict dans ce relevé |
| E7 | f12de1b3 | test_vie ÉCHEC (3 contrôles) ; test_villageois, test_crime_sommeil, test_sommeil OK |
| réseau, `test_tout_reseau.sh` essai 3 | 7c09a96f, machine saturée (GODOT_MAX=7) | 13 OK (coop_proto, rejoindre 3 instances, lieux, pause_vote, combat_coop, cadavres, economie_quetes, sauvegarde_multi, integration5, integration6, resilience 13/13 dont debit4, duplication_coop, transport_choix) ; 6 ÉCHEC dont projectiles et integration4 (tests réparés depuis, OK) ; **banc_reseau, monde_vivant, integration2, avatars non tranchés** |
| réseau, test_gel_depouilles_coop | 7c09a96f + N | OK |
| session 8 h | 521dc198 | ÉCHEC 6 critères |
| **session 8 h** | **f12de1b3, machine calme** | **ÉCHEC 1 critère (mémoire statique)** |
| sessions ciblées E3 (2 × 2 400 s), E4 (4 × 1 500 s) | 7c09a96f + lot | diagnostic, voir LOT_E3, LOT_E4 |
| lots S, F, J, C, R, G, D, L, V, S2, C2, E1-E6 | branches de lot | voir FIXES_CHANGELOG.md |

**Aucune suite complète n'a été jouée sur la tête f12de1b3, ni sur 9118050d.** La dernière suite complète (7c09a96f) précède les
lots E et a tourné sur une machine saturée : ses 6 échecs de délai ne sont pas des verdicts.

## 4. Tests non exécutés, et pourquoi

| test | raison | conséquence |
|---|---|---|
| suite complète STRICT=1 sur f12de1b3 | non relancée (temps ; machine occupée la nuit par la session 8 h) | les lots E ne sont vérifiés que par tests ciblés |
| banc_reseau, monde_vivant, integration2, avatars au calme, contre 6fe6c391 | non faits | régression réseau possible, non tranchée |
| `test_tout_reseau.sh` complet sur la tête | non fait | aucun test réseau sur le code final |
| test 2 PC réel | nécessite l'utilisateur et un 2e PC | latence, pertes, NAT, EOS non couverts |
| `test_sauvegarde_multi_reseau` sur 2 PC | idem | HR-002 prouvé localement seulement |
| suite `STRICT=2` | jamais lancée | WARNING et liste blanche non jugés |
| suites à fenêtre (`AVEC_FENETRE=1`), session 4 h `--fenetre` | ouvrent une fenêtre sur l'écran de l'utilisateur | rendu, shaders, ombres, VRAM non testés |
| compilation des outils (`--check-only`) dans la suite | proposée, non faite | un outil cassé n'est vu qu'à l'exécution |
| tests sur exe | l'exe refuse `--script` (rc=124) | le build livré n'est pas testé |
| 2e session 8 h, autre graine | non faite | une seule session valide |
| contre-épreuve de test_gel_depouilles_coop | non faite | le test peut être trop permissif |

## 5. Trous structurels

1. **Isolation** : toutes les instances lancées depuis un même dossier de projet écrivent le même `sauvegarde_test_<hash>` (course
   observée sur test_sortie) ; test_retour_combat écrit le vrai `options.cfg` du joueur puis le restaure. Une suite parallèle peut donc
   donner de faux échecs, et un test interrompu peut laisser les options du joueur modifiées.
2. **Concurrence** : thread_model=1 et FilVerrou sérialisent les fils en headless (fil_verrou.gd:24).
3. **Rendu / GPU** : renderer factice en headless ; le goulot réel du jeu n'a aucun test.
4. **Temps réel** : des contrôles mesurés à l'horloge murale (crypte_combat 40 ms, délais réseau 30-60 s) échouent sous charge.
5. **Monde léger** : certains tests de sauvegarde et de butin y tournent alors qu'ils dépendent du monde complet (SAUV #13).
6. **Déterminisme** : empreinte md5 globale, un processus ; pas d'empreinte par système ni de test « 2 processus + ordre inverse ».
7. **Mémoire dans le temps** : couverte par la session longue solo, mais son critère RAM (working set) est faussé par Windows
   (STRESS_TEST_RESULTS §3.4) ; rien en coop.
8. **Morceaux / streaming** : sans objet, le système n'existe pas.
9. **Faux positifs restants** : la session longue ne relit pas ses sauvegardes (SAUV #15) ; test_arme_deux_mains imprime
   `ECHECS : 1` quel que soit le nombre d'échecs.

## 6. Appréciation

Couverture fonctionnelle solo bonne (combat, magie, RPG, quêtes, sauvegarde, états joueur), mieux outillée qu'au départ (verdicts
STRICT, tests qui échouent sans le correctif, sessions longues fiables). Faible ou nulle sur : réseau réel, rendu, concurrence réelle,
exe, déterminisme multi-processus, isolation. Note : **62/100** (AUDIT_REPORT.md §5).

## 7. Risques et recommandations
- Risque : un faux vert (test permissif, test neuf sans contre-épreuve) ou un faux rouge (isolation, charge) masque l'état réel.
- Recommandations, dans l'ordre : fichier de sauvegarde de test par processus et `options.cfg` de test isolé ; `--check-only` des
  outils dans la suite ; « 2e essai si échec » pour les contrôles temps réel ; suite STRICT=1 complète sur la tête, puis STRICT=2 ;
  tests réseau au calme puis 2 PC ; empreintes par système avant l'étape 0 de la feuille de route.
