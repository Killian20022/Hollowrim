# FIXES_CHANGELOG — correctifs de l'audit (6fe6c391 → 521dc198)

État au 2026-12-04 01h15. Source : `git log 6fe6c391..521dc198` (107 commits dont 97 hors fusion, 10 fusions),
`technical_audit/lots/LOT_*.md`, `technical_audit/JOURNAL.md`, `technical_audit/contradictoire/*.md`.

## 0. Volume

| périmètre | fichiers | lignes |
|---|---|---|
| tout le dépôt | 272 | +78 994 / −352 (essentiellement `technical_audit/` : mesures, journaux) |
| `scripts/` (code du jeu) | 66 (dont fichiers neufs) | +1 815 / −328 |
| `outils/` (tests, sondes) | 35 | +4 484 / −24 |
| `project.godot` | 0 | inchangé |

Fichiers du jeu les plus touchés : monde.gd +319 (déjà dieu-objet, HR-029 aggravé), sauvegardes.gd +251, butin.gd +156,
objets_vivants.gd +106, reseau/marchand_coop.gd +99 ; neufs : combat/exclusions_groupes.gd (88), monde_leger.gd (74),
gel_distance.gd (70), bornes.gd (39).

Ordre de fusion dans la branche : S (d781a70b) → F (c904e5de) → J (b842a5f6) → T (4306a0c7) → C (ff380772) →
R (39e8c922) → G (c935b63c) → L (f1b0c348) → D (9d994dc5) → correctifs contradictoires (521dc198).

## 1. Lot S — sauvegardes (fusion d781a70b)
Commits 03d0fb5b, 1f94f214, fbb5a240, 98d1339c, 2c9a91a2.
- écriture tmp + rotation `.bak` / `.bak2`, import transactionnel, renommage atomique, secours local (HR-001, 002, 009, 010, 012, 040-042) ;
- 2c9a91a2 : rejet des NaN/INF à la relecture (E-13).
- Tests : test_sauvegarde_robuste 68/68 ; 11/11 non-régression. **Non lancé : test_sauvegarde_multi_reseau.**
- Reste : fsync (HR-011), points SAUV #7-#15.

## 2. Lot F — fils et états joueur (fusion c904e5de)
Commits 2a6ccaec (W1), 28d093a3 (W2), 3c915224 (W3), dc0a953f (C1-C3, C10), 4a0784d2 (C4), 0fead67a (W5/W6).
- Tests : test_etats_joueur 43 ; test_dragon_sous_terre 8/8 (avant 4/8 échecs) ; test_fils_construction (échouait avant W3) ;
  une passe à fenêtre « vrais fils » 12 tours OK en 415 s.
- Reste : B-08 non corrigé. Rappel : en headless les fils sont sérialisés (fil_verrou.gd:24), les tests headless ne prouvent pas
  l'absence de course.

## 3. Lot J — journaux bornés (fusion b842a5f6)
Commits 14aff21d, 4c3f84bb, 0ff51509, 949e1cd9. HR-053..055, HR-101.
- Test : test_journaux_bornes 41/41. combat_coop / integration6 : ÉCHEC identique à la base (EOS), non imputable au lot.

## 4. Lot T — outillage (fusion 4306a0c7) + e43e3b5a
14 commits d'outils (sessions longues, sondes, verdicts) ; HR-038.
- e43e3b5a (après l'incident 23:45) : garde `_taper` contre le menu (GARDE_MENU), « rc 0 sans ligne VERDICT OK » = ÉCHEC tronquée,
  pente RAM > 5 Mo/h = ÉCHEC.
- **Défaut grave trouvé a posteriori** : avant e43e3b5a, une session pouvait se relancer via le menu et afficher « VERDICT OK »
  sur une durée tronquée. Les résultats longs du lot T sont donc à requalifier (voir STRESS_TEST_RESULTS.md).
- Constats du lot T non corrigés : monde.gd:1277, draugrs +15 / cycle, ~450 orphelins, garde_mort_repulsion en callback physique,
  1re entrée de grotte 1,6-2,6 s.

## 5. Lot C — coop (fusion ff380772)
Commits 62044595, 392a7c6c, acb79732, a13927f4, 45d25921, e0adc875, 36a67eeb, 003c597f. HR-003..006, HR-021..023.
- Tests : test_duplication_coop OK ×3 (2 instances locales) ; test_resilience 12/13 (debit4 ÉCHEC préexistant, non investigué).

## 6. Lot R — exclusions de rayons (fusion 39e8c922)
Commits bf174805, 0798b385 (cache `ExclusionsGroupes`). HR-031.
- Tests : équivalence 75/75 ; 35 tests ciblés : 33 OK, 2 échecs préexistants.
- Gain annoncé « −9 à −16 % » : **non opposable** (contradictoire/PERF_MEMOIRE.md : 1 passe, spirale, bruit ±25-40 %).
- Pas de calque de collision « acteurs » : le coût reste O(N_monde) à chaque reconstruction (exclusions_groupes.gd:84) ;
  l'invalidation repose sur un appel `invalider()` documenté par commentaire seulement.

## 7. Lot G — gel par distance (fusion c935b63c)
Commits 3822ce29, 3b1d4e9e, 085d8ebc. HR-030. Gel à 120 m, dégel à 110 m (camera.far 90).
- Tests : test_gel_distance 30/30 ; contre-épreuve 9 échecs sans le correctif. **Réseau non testé.**
- Gain « pente < 2 % » : sous la résolution de mesure (bruit ±0,4-0,5 ms) ; « < 10 % » seulement défendable.
- Correctif ultérieur 33e2a3cf : la marionnette d'un invité était gelée (P1 contradictoire).

## 8. Lot L — monde léger (fusion f1b0c348)
Commits ff817906 … 7cac2db9. `--monde=leger`.
- `_ready` 23 s → 3,55 s en test ; empreinte md5 du monde complet inchangée (7fdff0c7…) ; 13 tests −52 % de durée.
- Effet de bord : certains tests de sauvegarde / butin tournent en monde léger alors qu'ils dépendent du monde complet (SAUV #13).

## 9. Lot D — dépouilles (fusion 9d994dc5)
Commits 14792740, a30aab3d, d1eaa3d7, 4430ee30, de89a3e5, 56331167. HR-028 (partiel), HR-032.
- Stress : draugrs 200 → 31, corps_butin 238 → 109, nœuds 25 889 → 20 532 ; accumulation OK.
- ennemis50 : toujours ÉCHEC (+9,6 % au lieu du seuil). **Réseau non lancé.**
- de89a3e5 : corrige sauvegarde_robuste en STRICT (35 captures de lambda).
- Introduit l'invariant « libéré = mort » (monde.gd:1380-1393, 1749-1756), contredit par tertre.gd:1027 et grotte_jeu.gd:734.

## 10. Lot V — liste blanche et petits défauts (dans la branche)
Commits 765067e0, ea27c229 (pantalon), 30e9aef2 (trace_lame), c0d0fdf3 (arc / magie), 8d4b6fc5 (liste blanche).
- Suite STRICT=1 : 99 OK / 70 ÉCHEC (f2b05d13) → **163 OK / 6 ÉCHEC** après 8d4b6fc5 (6 104 s).
  Échecs restants : test_shaders_sans_discard, combat_epee, arme_deux_mains, coups_tps, vie (connus), sauvegarde_robuste STRICT
  (corrigé ensuite par de89a3e5, non rejoué dans une suite complète).
- Non lancé : STRICT=2, suites à fenêtre, réseau.

## 11. Correctifs contradictoires (fusion 521dc198)
Commit 33e2a3cf :
- P0 sacs lâchés purgés comme dépouilles : `depouille = cle.begins_with("ennemi:")` ;
- P1 marionnette d'invité gelée → dégelée.
- Tests : échouent sans / passent avec ; tests de fusion depouilles, gel_distance, lacher, butin_corps OK (JOURNAL 23:52).

## 12. Décisions utilisateur appliquées
- PERIODE_TEST_EQUIPEMENT = false (0585852e).
- Dépouilles non fouillées disparaissent ; boss et quêtes garantis.
- Pas de sauvegarde à la mort.

## 13. Correctifs PRÊTS mais NON fusionnés
Rapports : `Jeux/nordique_lotS/technical_audit/lots/LOT_S2.md`, `Jeux/nordique_lotC/technical_audit/lots/LOT_C2.md`.

| branche | commit | contenu | preuve | risque de fusion |
|---|---|---|---|---|
| S2 (`nordique_lotS`) | 16ef8d6b | 4 P1 + 1 P2 de sauvegarde (SAUV #2-6), restaurer_copie | test_sauvegarde_robuste 11/82 échecs → 0/82 ; menu_titre ÉCHEC → OK | lire la ligne « ERREURS DE SCRIPT ATTENDUES : n » ; effacer `%TEMP%\essai_logger_s2` ; limite du Logger en release |
| C2 (`nordique_lotC`) | 747eb3bd | COOP #2, 3, 4, 6, 7 | test_duplication_coop ÉCHEC → OK (hôte 24, invité 48) ; butin 5/5, marchands, lieux, cadavres, sauvegarde_multi, economie_quetes OK | conflit possible butin.gd ; fusionner APRÈS S2 ; §5 (double récompense) non traité |

## 14. Lots proposés, non faits
M, X (sortie propre / HR-013), P (ombres, personnages, lumières), N, SV2, V1, V2.
