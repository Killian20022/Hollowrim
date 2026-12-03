# Journal de mission — audit technique avant agrandissement (reprise possible à tout moment)

Branche : `audit/avant_carte_1203` (worktree `C:\Users\lopezk19\Jeux\nordique_audit`), base `integ/playtest_1201` 6fe6c391 (exe 11 + bancs de brume supprimés).
Consigne utilisateur : voir CONSIGNE.md (copie intégrale de la demande du 2026-12-03). Cible discutée avant l'audit : 5 km² (moteur) / 1 km² (consigne d'audit) → l'audit évalue les deux.
Machine : WSL 7 Go RAM, 8 cœurs, Iris Xe partagé → au plus 2-3 Godot en même temps ; mesures GPU bruitées (le dire).

## Phases
- [x] 0. Branche, inventaire chiffré, journal (2026-12-03 ~08h)
- [ ] 1. Audits par domaine (5 agents, brouillons/A..E) + banc de référence
- [ ] 2. Classement P0-P3 consolidé (BUGS_AND_RISKS.md)
- [ ] 3. Corrections P0/P1 par lots (une branche par lot, tests ciblés, commit par lot)
- [ ] 4. Tests de résistance (30 min / 1 h / 4 h / 8 h headless), montée en charge 100→2000 %
- [ ] 5. Audit contradictoire (agents neufs)
- [ ] 6. Rapports finaux + note /100 par catégorie + GO / GO CONDITIONNEL / NO GO

## Inventaire (git ls-files)
gd 1227 (scripts 452 = 181 425 lignes ; outils 773) ; tscn 51 ; tres 236 ; gdshader 127 ; glb 642 ; png 1042 ; json 216 ; third_party 19 fichiers ; addon EOS (10 autoloads) + 8 autoloads du jeu.

## Avancement
- 2026-12-03 ~08h15 : phase 1 lancée, 5 agents (A architecture+registre, B stabilité+plan de tests, C mémoire+GPU, D banc de référence+CPU+échelle [seul à lancer Godot], E sauvegardes+génération+couverture). Brouillons attendus dans brouillons/A..E_*.md, mesures dans mesures/. Aucun code modifié en phase 1.
- ~08h30 : C (mémoire+GPU) terminé → brouillons/C_memoire_gpu.md (20 constats, 6 P1 : plantage de sortie masqué par sortie_directe, dépouilles illimitées sauvegardées, bancs en mode_outil sans EnvMaison/météo/critters, ombres, persos 45 % des appels, limite 8 lumières). Message envoyé à D : ajouter série CONFIG JOUEUR.
- ~08h45 : D rapport PARTIEL (banc exe11 1re répétition config outil : témoin 46 FPS, place 20-22 FPS 1% bas ~1, forêt 70, crypte 88-118 ; RAM processus 4,3 Go ; chargement 18-30 s ; rc=116 + 119 erreurs texture à la fermeture ; biais : banc mesure pendant construction grotte/ennemis ; thread_model=1 délibéré (61befdde, plantages Intel) ; P1 D-01 exclusions de rayons O(n²), D-02 tout au démarrage, D-03 entités lointaines non gelées). D relancé pour : config joueur, banc sans biais, A/B render-thread, sondes d'échelle, chargement.
- ~09h00 : B (stabilité) terminé → brouillons/B_stabilite.md : 52 constats (P0 8 : B-01 perte de partie si fermeture pendant chargement, B-02 perso invité écrasé niv. 1, B-03..B-06 duplications coop, W1/W2 écritures concurrentes dans les fils de construction ; P1 13) + campagne T1-T21. Stabilité 52/100 provisoire.
- ~09h10 : E terminé (15 constats ; P0 E-01=B-01, E-02=B-02 ; P1 renommage non atomique Windows, pas de fsync, pas de secours par défaut, chargement non transactionnel, ids d'ordre ; 73 tests hors suite ; verdict de la suite ignore ERROR:). Lancement lots de correction S (sauvegardes) et F (fils) — Godot interdit tant que /tmp/banc_libre n'existe pas (banc D en cours).
- ~09h20 : lots S (sauvegardes, worktree nordique_lotS) et F (fils+états, nordique_lotF) lancés ; Godot bloqué pour eux jusqu'à /tmp/banc_libre (posé automatiquement quand chaine_C.out contient CHAINE_C_FINIE). Grotte 108-123 FPS. Reste A (architecture) en cours. Après chaîne C : agent de lecture des mesures D + arrêter échantillonneur RAM (/tmp/auditD/ram_pid).
- ~09h40 : A terminé (Qualité 58, Architecture 42 ; P1 A-01..A-07 : bornes en dur ~25 fichiers, monde monolithique, RNG ordonné, ids d'ordre, monde.gd dieu-objet, joueur unique, draugr hors EnnemiBase ; PERIODE_TEST_EQUIPEMENT=true actif → décision utilisateur). Lancés : consolidation phase 2 (BUGS_AND_RISKS.md), lot C (coop, nordique_lotC), lot T (outillage, nordique_lotT). 5 agents actifs : S, F, consolidation, C, T. Banc D 2e répétition en cours (témoin reproductible 41-46 FPS).
- ~09h50 : PERIODE_TEST_EQUIPEMENT := false (accord utilisateur), commit sur audit/avant_carte_1203 ; test_periode_test_equipement utilise --test-butin donc non affecté (à vérifier à la suite complète).
- 2026-12-03 ~10h : phase 2 : BUGS_AND_RISKS.md consolidé (114 problèmes : P0 8, P1 31, P2 50, P3 25) ; feuille de route agrandissement (11 étapes + piste GPU, chemin critique ≈ 19-31 j-agent) ; lots proposés M, J, V1 (immédiats), G, R, X, P, N, SV2, V2 ; 7 décisions utilisateur listées. Mesures d'échelle D encore en cours.
- ~10h00 : banc rép. 2 : place 12/21 h CONTAMINÉE (autre Godot actif, origine non identifiée — un seul Hollowrim visible à 10h ; à écarter, refait par la chaîne C) ; rc=5 au témoin 21 h (plantage natif après travail utile, log mesures/banc_exe11/temoin_21_2.log → pour l'audit stabilité / B-08).
- ~10h15 : phase 2 FAITE (065fddad) : 114 problèmes (P0 8, P1 31, P2 50, P3 25) ; chemin critique agrandissement 19-31 jours-agent (≠ mes 4-7 j annoncés : corrigé auprès de l'utilisateur). Lot J lancé (nordique_lotJ). Décisions utilisateur posées : dépouilles, forêt, code mort, comportements voulus.
- ~10h30 DÉCISIONS UTILISATEUR : (1) PERIODE_TEST_EQUIPEMENT=false [fait] ; (2) dépouilles NON fouillées disparaissent après délai/éloignement, butin de boss et objets de quête garantis ; (3) forêt/rochers : nouvelle disposition OK (graine + position) ; (4) ménage du code mort OK, seulement le prouvé inutilisé, tests verts avant/après ; (5) comportements « décide pour moi » → choix Max : ennemis blessés + météo sauvegardés PAR ZONE avec le futur format par morceau (pas maintenant) ; pas de sauvegarde auto à la mort conservé (évite d'enregistrer un état mort).
- ~11h15 : chaîne C FINIE, /tmp/banc_libre posé (lots S/F/C/T/J peuvent lancer Godot), échantillonneur RAM arrêté. Échelle éditeur : +0/5/20/45/200 draugrs → 38,9/41,3/35,4/26,8/7,9 FPS (physique 3→52 ms) ; chargement exe pret 51-53 s, fonds 75-82 s ; A/B render-thread non concluant. Agent sonnet finalise D.
- 2026-12-03 ~12h : banc D finalisé — D_banc_reference.md (RAM pic 4,34 Go, chargement exe 51-53 s dont 18 s avant _ready) et D_cpu_echelle.md (échelle +0..200 draugrs 38,9 → 7,9 FPS, pire que linéaire ; extrapolation ×17/×87 ; A/B render-thread non concluant ; notes CPU 55, évolutivité 30, 1 km² 15).
