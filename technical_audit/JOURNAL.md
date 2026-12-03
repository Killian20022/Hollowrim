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
