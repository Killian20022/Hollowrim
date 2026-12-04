# TEST_COVERAGE — couverture de tests après l'audit

État au 2026-12-04 01h15. Sources : `technical_audit/brouillons/E_sauvegardes_generation_tests.md` §3 (état phase 1),
`technical_audit/lots/LOT_*.md`, `technical_audit/JOURNAL.md`, `technical_audit/contradictoire/SAUVEGARDES_TESTS.md`,
`outils/tous_les_tests.sh`, `outils/session_longue_solo.sh`.

## 1. Inventaire

| | phase 1 (E §3.1) | maintenant |
|---|---|---|
| `outils/test_*.gd` | 235 | **244** |
| scripts `outils/*.sh` | — | 84 (dont `test_tout_reseau.sh`) |
| tests de `tous_les_tests.sh` | 162 distincts | 169 dans la dernière suite complète (163 OK + 6 ÉCHEC, JOURNAL) |
| tests hors suite | 73 | ≈ 75 (réseau, déterminisme, météo, eau, relief… toujours hors suite) |
| verdict de suite | ignore les `ERROR:` moteur (tous_les_tests.sh:205) | mode `STRICT=1` : ERROR comptées hors liste blanche ; `STRICT=2` existe, **jamais joué** |

## 2. Tests ajoutés par l'audit (tous headless sauf mention)

| test | lot | résultat | « échoue sans » prouvé |
|---|---|---|---|
| test_sauvegarde_robuste | S, puis S2 | 68/68 (S) ; 0/82 échecs avec S2 (11/82 sans) | oui (S2) |
| test_etats_joueur | F | 43 OK | oui |
| test_dragon_sous_terre | F | 8/8 (4/8 avant) | oui |
| test_fils_construction | F | OK | oui (échouait avant W3) |
| test_journaux_bornes | J | 41/41 | — |
| test_duplication_coop (2 instances locales) | C, C2 | OK ×3 ; C2 : ÉCHEC sans / OK avec | oui |
| test d'équivalence des exclusions | R | 75/75 | équivalence, pas régression |
| test_gel_distance | G | 30/30 ; 9 échecs sans | oui |
| test_depouilles + stress accumulation | D | OK ; ennemis50 ÉCHEC | partiel : cadré sur la bourse, pas sur le ragdoll (butin.gd:256-262, 314-316) |
| empreinte_monde (md5 du monde complet) | L | 7fdff0c7… identique | sert de garde de non-régression ; globale (voir §4) |
| tests sacs lâchés / marionnette gelée | contradictoire | échouent sans / passent avec | oui (33e2a3cf) |
| sessions longues solo | T + e43e3b5a | voir STRESS_TEST_RESULTS.md | outil corrigé seulement depuis e43e3b5a |

## 3. Tests exécutés pendant l'audit (résultats bruts)

| suite / test | conditions | résultat | référence |
|---|---|---|---|
| suite complète STRICT=1 | f2b05d13, headless | 99 OK / 70 ÉCHEC, 6 040 s | JOURNAL |
| suite complète STRICT=1 | après 8d4b6fc5 (lot V) | **163 OK / 6 ÉCHEC**, 6 104 s | JOURNAL |
| — échecs restants | | test_shaders_sans_discard, combat_epee, arme_deux_mains, coups_tps, vie (connus) ; sauvegarde_robuste STRICT (corrigé de89a3e5, **suite complète non rejouée après**) | |
| ciblés post-D, STRICT=1 | | 17/17 OK (dont crypte ×4) | JOURNAL |
| suite étendue lot T | | 26 OK / 16 ÉCHEC (8 en STRICT seul, 8 propres) | LOT_T |
| ciblés lot R | | 35 : 33 OK, 2 échecs préexistants | LOT_R |
| non-régression lot S | | 11/11 | LOT_S |
| combat_coop / integration6 | lot J | ÉCHEC identique à la base (EOS) | LOT_J |
| test_resilience | lot C | 12/13 (debit4 ÉCHEC préexistant, non investigué) | LOT_C |
| tests de fusion 521dc198 | | depouilles, gel_distance, lacher, butin_corps OK | JOURNAL 23:52 |
| tests C2 (hors branche) | | butin 5/5, marchands, lieux, cadavres, sauvegarde_multi, economie_quetes OK | nordique_lotC/technical_audit/lots/LOT_C2.md |

**Aucune suite complète n'a été jouée sur la tête actuelle 521dc198.** La dernière suite complète date d'avant D (de89a3e5)
et avant les correctifs contradictoires.

## 4. Tests NON joués et pourquoi

| test | raison | conséquence |
|---|---|---|
| réseau 2 instances pour G (gel) et D (dépouilles) | machine occupée par la session 8 h ; temps | le gel par distance lié à l'hôte (gel_distance.gd:38) n'est pas prouvé en coop ; le 1er défaut coop de G (marionnette) a été trouvé par relecture, pas par test |
| `test_tout_reseau.sh` sur la fusion | idem | aucun test réseau n'a tourné sur la branche fusionnée |
| suite `STRICT=2` | jamais lancée | les WARNING et erreurs en liste blanche ne sont pas jugées ; env_nuee.gd:113 la rendrait probablement rouge |
| suites à fenêtre (`AVEC_FENETRE=1` : test_biome, test_menus, test_gel_cache_persos…) | ouvrent une fenêtre sur l'écran de l'utilisateur | rendu réel, shaders, ombres, VRAM non testés |
| session 4 h `--fenetre` | idem | stabilité du rendu dans le temps inconnue |
| test 2 PC réel | nécessite l'utilisateur | latence / pertes / NAT / EOS non couverts |
| `test_sauvegarde_multi_reseau` | non lancé (lot S) | HR-002 prouvé localement seulement |
| compilation des outils (`--check-only`) | proposé, non fait (SAUV #14) | un outil cassé n'est vu qu'à l'exécution (cf. s8h_4e2f7283) |
| tests sur exe | l'exe refuse `--script` (rc=124) | aucun test n'exerce le build livré |

## 5. Trous structurels (indépendants des tests manquants ci-dessus)

1. **Concurrence** : thread_model=1 et FilVerrou sérialisent les fils en headless (fil_verrou.gd:24). Les tests headless ne
   peuvent pas trouver une course ; une seule passe « vrais fils » à fenêtre (12 tours, lot F).
2. **Rendu / GPU** : renderer factice en headless (« material is null » en liste blanche). Le goulot mesuré du jeu (GPU, ombres)
   n'a aucun test.
3. **Monde léger** : certains tests de sauvegarde / butin tournent en `--monde=leger` alors qu'ils dépendent du monde complet (SAUV #13).
4. **Déterminisme** : une empreinte md5 globale (lot L) dans un seul processus. Pas d'empreinte par système, pas de test
   « 2 processus + ordre inverse » ; c'est la base indispensable de toute génération par morceau.
5. **Mémoire dans le temps** : désormais couverte par la session longue solo (si la 8 h passe) ; rien en coop.
6. **Morceaux / streaming** : sans objet, le système n'existe pas.
7. **Faux positifs connus** : `test_sauvegarde_multi --nouvelle` (SAUV #11) ; la session longue ne relit pas ses sauvegardes (SAUV #15).

## 6. Appréciation (provisoire)

Couverture fonctionnelle solo bonne (combat, magie, RPG, quêtes, sauvegarde), nettement améliorée sur la sauvegarde et les
états joueur. Faible ou nulle sur : réseau (hors suite, non joué sur la fusion), rendu, concurrence réelle, exe, déterminisme
multi-processus. Note provisoire : voir AUDIT_REPORT.md (60/100).
