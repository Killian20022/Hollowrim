# FIXES_CHANGELOG — correctifs de l'audit (6fe6c391 → f12de1b3), rapport final 2026-12-05

Source : `git log 6fe6c391..f12de1b3` (139 commits dont 121 hors fusion), `technical_audit/lots/LOT_*.md`, `technical_audit/JOURNAL.md`,
`technical_audit/contradictoire/*.md`. Brouillon (arrêté à 521dc198) : `technical_audit/brouillons/rapports/FIXES_CHANGELOG.md`.

## 0. Fiche §16

| rubrique | contenu |
|---|---|
| fichiers analysés | historique complet de la branche, 19 rapports de lot (C à V, E1-E6, N ; E7 résumé §15) |
| problèmes corrigés par criticité | P0 9 ; P1 23 ; P2/P3 31 (BUGS_AND_RISKS.md) |
| non résolus | BUGS_AND_RISKS.md §3-§4 |
| fichiers modifiés | §1 |
| tests exécutés par lot / non exécutés | dans chaque section ; synthèse TEST_COVERAGE.md |
| performances avant / après | par lot ; synthèse PERFORMANCE_BENCHMARKS.md |
| limites, risques, recommandations | §17-§18 |

## 1. Volume

| périmètre | fichiers | lignes |
|---|---|---|
| tout le dépôt | 318 | +84 250 / −400 (essentiellement `technical_audit/`) |
| `scripts/` (code du jeu, .uid compris) | 76 | +2 243 / −369 |
| `outils/` (tests, sondes) | 49 | +5 974 / −31 |
| `project.godot` | 0 | inchangé |
| depuis le brouillon (521dc198 → f12de1b3), `scripts/` | 20 | +522 / −135 |

Fichiers du jeu les plus touchés : monde.gd (+271 / −91 ; 2 876 lignes), sauvegardes.gd, butin.gd, reseau/marchand_coop.gd,
objets_vivants.gd, combat/exclusions_groupes.gd (neuf), reseau/reseau_lieux.gd, monde_leger.gd (neuf), gel_distance.gd (neuf),
palette.gd, combat/suivi_lancer.gd, vie/vie.gd, rpg/armure_visible.gd, reseau/rejoindre.gd, crypte_donjon.gd ; bornes.gd (neuf).

Ordre de fusion : S (d781a70b) → F (c904e5de) → J (b842a5f6) → T (4306a0c7) → C (ff380772) → R (39e8c922) → G (c935b63c) →
L (f1b0c348) → D (9d994dc5) → correctifs contradictoires (521dc198) → audit/integ_nuit = S2 + C2 (7c09a96f) → audit/integ_e =
E1-E6 + N + liste blanche Jolt + bed9e94f (merge 9118050d) → E7 en avance rapide (5f8857ab, f12de1b3).

## 2. Lot S — sauvegardes (d781a70b)
03d0fb5b, 1f94f214, fbb5a240, 98d1339c, 2c9a91a2. Écriture tmp + rotation `.bak` / `.bak2`, import transactionnel, renommage atomique,
secours local, NaN/INF rejetés (HR-001, 002, 009, 010, 012, 040-042, E-13). Tests : test_sauvegarde_robuste 68/68, non-régression
11/11. Non lancé : test_sauvegarde_multi_reseau. Reste : fsync (HR-011), SAUV #7-#15.

## 3. Lot F — fils et états joueur (c904e5de)
2a6ccaec (W1), 28d093a3 (W2), 3c915224 (W3), dc0a953f (C1-C3, C10), 4a0784d2 (C4), 0fead67a (W5/W6). Tests : test_etats_joueur 43 ;
test_dragon_sous_terre 8/8 ; test_fils_construction ; passe « vrais fils » 12 tours / 415 s. Effet de bord trouvé par le lot N : la
garde C3 (`souris_reelle`) a cassé trois TESTS d'arc (corrigés 9b28eae1, jeu non touché).

## 4. Lot J — journaux bornés (b842a5f6)
14aff21d, 4c3f84bb, 0ff51509, 949e1cd9 (HR-053..055, HR-101). test_journaux_bornes 41/41. A cassé l'outil de session
(`Palette.materiaux`) : 1re session 8 h morte (corrigé 14792740).

## 5. Lot T — outillage (4306a0c7) + e43e3b5a
14 commits d'outils (HR-038). e43e3b5a : garde contre « Retour au titre », « rc 0 sans VERDICT OK » = ÉCHEC, pente RAM > 5 Mo/h = ÉCHEC.
Sessions longues antérieures à requalifier.

## 6. Lot C — coop (ff380772)
62044595, 392a7c6c, acb79732, a13927f4, 45d25921, e0adc875, 36a67eeb, 003c597f (HR-003..006, HR-021..023). test_duplication_coop OK ×3.

## 7. Lot R — exclusions de rayons (39e8c922)
bf174805, 0798b385 (HR-031). Équivalence 75/75 ; 35 ciblés : 33 OK, 2 préexistants. Gain « −9 à −16 % » non opposable.

## 8. Lot G — gel par distance (c935b63c)
3822ce29, 3b1d4e9e, 085d8ebc (HR-030). test_gel_distance 30/30 (9 échecs sans). Coop : test_gel_depouilles_coop OK (lot N).

## 9. Lot L — monde léger (f1b0c348)
ff817906 … 7cac2db9. `_ready` 23 → 3,55 s en test ; empreinte du monde complet inchangée (md5 7fdff0c7…).

## 10. Lot D — dépouilles (9d994dc5)
14792740, a30aab3d, d1eaa3d7, 4430ee30, de89a3e5, 56331167 (HR-028 partiel, HR-032). draugrs 200 → 31, corps_butin 238 → 109,
nœuds 25 889 → 20 532 ; ennemis50 toujours ÉCHEC. Invariant « libéré = mort » introduit.

## 11. Lot V — liste blanche et petits défauts
765067e0, ea27c229 (pantalon), 30e9aef2 (trace_lame), c0d0fdf3 (arc / magie), 8d4b6fc5 (liste blanche « material is null »).
Suite STRICT=1 99 / 70 → 163 OK / 6 ÉCHEC.

## 12. Correctifs contradictoires (521dc198)
33e2a3cf : P0 sacs lâchés purgés comme dépouilles (`depouille = cle.begins_with("ennemi:")`) ; P1 marionnette d'invité gelée.
Échouent sans / passent avec.

## 13. S2 et C2 (fusionnés dans 7c09a96f via audit/integ_nuit)
| branche | commit | contenu | preuve |
|---|---|---|---|
| S2 | 16ef8d6b | 4 P1 + SAUV #6 : lecture sans réparation à l'écran titre, avis de récupération, « Continuer » sur le fichier réellement chargé, tmp complet plus récent adopté, import refusé si erreur de script ; tolérance « ERREURS DE SCRIPT ATTENDUES : n » dans tous_les_tests.sh | test_sauvegarde_robuste 11/82 échecs sans → 0/82 ; test_menu_titre ÉCHEC sans → OK |
| C2 | 747eb3bd | COOP #2, 3, 4, 6, 7 | test_duplication_coop 14 ÉCHEC sans → OK ; butin 5/5, marchand, lieux, cadavres, sauvegarde_multi, economie_quetes OK |
Fusion sans conflit. Testée par la suite complète 7c09a96f (157 / 13, machine saturée) et la session finale.

## 14. Lots E et N (fusionnés dans 9118050d via audit/integ_e)

| lot | commits | fichiers du jeu | correctif | preuve |
|---|---|---|---|---|
| E1 | 58eac289 | combat/statuts.gd, liquides.gd ; outils/lot_t_commun.gd, session_longue_solo.gd, audit_memoire_cycles.gd | brûlure routée vers le PnjCombat, pas de statut sans vie numérique (DÉCISION) ; `matiere()` lue comme méthode ; `LT.achever_ennemis` | test_erreurs_scripts_e1 : 14 SE / 12 échecs sans → 0 ; non-régression magie, liquides, crime, deux mains (échec préexistant) |
| E2 | 2730ffb1, 1402d1a1, aafe96ce, 8560b614 | env/env_nuee.gd, objet_vivant.gd ; outils/erreurs_moteur_connues.txt | quaternion normalisé ; `looking_at` vertical sans avertissement (base identique) ; casse différée hors rappel ; liste blanche Jolt resserrée (DÉCISION) | test_erreurs_moteur_e2 : 11 ERROR + 4 WARNING + 2 ERROR sans → 0 ; cassables, objets_vivants, degats_ragdoll, casse_realiste, tk OK |
| E3 | f42a05b4 | interieur.gd ; outils/session_longue_solo.gd | porte de maison ouverte de l'intérieur la nuit (DÉCISION) ; l'outil ferme une fenêtre ouverte par E et suit les bascules de lieu | 3 tests ÉCHEC sans / OK avec ; session finale : 0 pause_bloquee, 0 sortie ratée |
| E4 | 1ca8e361, 6f1f5514 | casse_objets.gd ; outils (inventaire, `--seules`) | cache de découpes vidé par lien faible | test_croissance_e4 : +7,0 Mo sans → +0,1 Mo ; cassables ×3 OK |
| E5 | 31cb1fed | monde.gd, menu/menu_personnage.gd, menu/onglet_carte.gd, crypte_donjon.gd ; technical_audit/outils/sonde_saccades.gd | préparations sous l'écran de chargement (DÉCISION, +~1,8 s) ; ombre de contact par boîte (image identique) | A/B médiane de 3 : menu 938 → 23 ms, carte 610 → 30, compagnon 698 → 59 |
| E6 | b0981e76, 6a1241b1, 9eaf6c90 | aucun (tests seuls) | liste de discards complétée (4 shaders transparents) ; mesure du cou à jour | shaders_sans_discard et coups_tps OK ; combat_epee et arme_deux_mains laissés ouverts (coups capturés, bisection faite) |
| N | f3f2acd3, 9b28eae1, d317207d, ecf9eb70, 9f4fbcd5 | aucun (tests seuls) | tests d'arc (`souris_reelle = false`) ; harnais `--path` ; test coop G/D ; sauvegarde_multi sans `--nouvelle` | 13 OK réseau ; G/D OK des deux côtés ; 4 non tranchés |
| — | bed9e94f | aucun | test_remappage compare aux défauts du jeu, pas au `options.cfg` réel | OK seul |

## 15. E7 (partiel, sur la branche d'audit)
- 5f8857ab (outils/test_vie.gd) : le contrôle « danger passé » attend la file de sortie d'abri introduite par 452cebcc et vérifie
  l'écart entre deux sorties (plus strict qu'avant). Preuve : avec `--ancien-retour-abri` le contrôle passait, sans lui 8 fuyards au
  délai fixe.
- f12de1b3 (scripts/vie/vie.gd, +47 / −2) : `Vie._via` rendait la ligne droite (rivière, murs) vers les maisons de la haute rue ; depuis
  621eb725 un villageois vu par le joueur n'est plus téléporté et réessayait sans fin. Route fixe pont → escalier (`_route_haute_rue`).
  Effet : 15 civils sur 18 à leur poste au réveil (13 avant). **test_vie échoue encore sur 3 contrôles** (2 paysans à 1,9 m de leur
  porte, chasseurs coincés vers (52,8 ; 32,1)). Non-régression : test_villageois, test_crime_sommeil, test_sommeil OK.

## 16. Décisions
De l'auditeur : brûlure au PnjCombat (E1) ; porte ouverte de l'intérieur la nuit (E3) ; liste blanche Jolt resserrée au lieu de toucher
au visuel (E2) ; menu préparé au chargement (E5).
De l'utilisateur : PERIODE_TEST_EQUIPEMENT = false (0585852e) ; dépouilles non fouillées retirées, boss et quêtes garantis ; pas de
sauvegarde à la mort ; échelle des gardes en liste blanche.

## 17. Non fait, et pourquoi
- Coups d'arme (épée coup 3, claymore c2_a, Cœur de braise) : à régénérer par la chaîne de capture, jamais à la main, à montrer à
  l'utilisateur avant fusion.
- Isolation des tests (test_sortie, test_retour_combat) : documentée, non corrigée.
- Double récompense de quête en coop ; goulot GPU ; banc exe ; saccades C/D/E ; HR-013.
- Lots proposés non faits : M, X (sortie propre), P (ombres, personnages, lumières), SV2, V1, V2.

## 18. Limites, risques, recommandations
- Aucun correctif validé sur 2 PC ni en rendu réel prolongé ; aucune suite complète sur la tête f12de1b3.
- Les préparations E5 et les correctifs ont fait grossir monde.gd et l'état statique (889 → 898).
- Recommandé : suite STRICT=1 complète sur f12de1b3 dès que l'isolation des tests est réglée ; garder un commit identifiable par lot.
