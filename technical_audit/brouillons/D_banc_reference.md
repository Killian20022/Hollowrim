# D — Banc de référence (PARTIEL, run interrompu par l'orchestrateur) — 2026-12-03

Exe du Bureau (Hollowrim.exe, exe 11, construit depuis c7c18587 qui contient 61befdde → thread_model=1), outils/banc_fps_exe.sh, BANC_DUREE=20, 1re répétition seulement (la 2e et l'éditeur n'ont pas été faits au moment de l'arrêt). Bruts : mesures/banc_exe11/*.json|log. Config OUTIL (mode_outil vrai : EnvMaison, météo dynamique, critters coupés — constat C-12) : NE représente PAS l'exe joué ; série CONFIG JOUEUR non faite.

| lieu h | n | FPS moy | 1 % bas | p99 ms | >33 ms | max ms | scripts process ms | scripts phys ms | rendu CPU ms | GPU ms | appels | prims (k) | nœuds | VRAM Mo | charg. s |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| temoin 12 h | 1 | 45.8 | 12.5 | 65.9 | 83.0 | 125 | 4.8 | 1.8 | 3.0 | 11.0 | 796 | 916 | 18199 | 1064 | 26.0 |
| temoin 21 h | 1 | 46.3 | 14.3 | 50.1 | 119 | 137 | 5.5 | 1.9 | 2.4 | 10.5 | 519 | 612 | 18607 | 1026 | 23.4 |
| place 12 h | 1 | 19.9 | 0.9 | 113 | 267 | 5003 | 8.0 | 2.3 | 5.1 | 15.8 | 1076 | 1618 | 18764 | 1001 | 21.3 |
| place 21 h | 1 | 21.6 | 1.0 | 134 | 234 | 4237 | 6.6 | 2.1 | 4.5 | 16.3 | 1235 | 1777 | 19136 | 1060 | 30.4 |
| foret 12 h | 1 | 72.0 | 17.3 | 39.6 | 23.0 | 172 | 4.8 | 0.9 | 1.9 | 7.9 | 228 | 310 | 18238 | 994 | 25.4 |
| foret 21 h | 1 | 69.0 | 22.4 | 25.4 | 10.0 | 120 | 5.6 | 0.9 | 1.8 | 8.4 | 200 | 299 | 18440 | 1034 | 29.9 |
| crypte 12 h | 1 | 118 | 27.9 | 26.5 | 10.0 | 86.9 | 2.4 | 0.5 | 1.2 | 4.7 | 385 | 235 | 18580 | 1066 | 21.0 |
| crypte 21 h | 1 | 88.4 | 17.4 | 43.5 | 39.0 | 156 | 3.2 | 0.7 | 1.5 | 5.5 | 385 | 235 | 18824 | 1028 | 18.3 |

## Biais constatés du banc (à corriger avant de s'y fier)
1. En mode outil, `Jeu.chargement_etale` est faux (ecran_titre.gd:85 change de scène directement) : banc_fps.gd:86-101 attend seulement le joueur, pas `monde.pret` ni les fonds. La grotte démarre 6 s après l'arrivée (grotte_acces.gd:30 DELAI_PREPARATION) et 14 modèles d'ennemis sont préparés PENDANT la stabilisation/mesure (journaux : « kit grotte … 5412 ms », « Ennemis : 14 modèles » entre « placé » et le JSON). D'où les gels de 4,2-5,0 s à la place (dt_max) et le 1 % bas ~1 FPS : ce n'est pas le régime établi. 53-60 compilations de pipelines pendant chaque mesure.
2. Mode outil ⇒ systèmes du joueur coupés (C-12).
3. MEMORY_STATIC = 0 dans l'exe (build release) : RAM lue au processus Windows.
4. rc=116 à chaque sortie : 119 × « Texture … is not a valid texture » + « Parameter us is null » APRÈS l'écriture du JSON (erreurs de fermeture) ; et l'exe seul ne trouve pas eosg.gdextension (10 erreurs de script EOS au lancement).

## Mémoire (exe)
Processus Hollowrim.exe (tasklist, toutes les 10 s, mesures/ram_processus.log) : 1,0 Go → 4,2-4,3 Go en ~50 s, pic 4 301 176 Ko. VRAM moniteur 994-1066 Mo, nœuds 18 199-19 136. Sur Iris Xe la VRAM est en RAM partagée : une partie du working set est probablement de la mémoire vidéo (non séparé).

## Chargement (exe, mode outil, autoload → joueur présent) : 18,3 / 21,0 / 21,3 / 23,4 / 25,4 / 26,0 / 29,9 / 30,4 s (8 lancements) ; fonds (grotte, ennemis) encore ~10-15 s après. Mesure lancement→contrôle par outils/mesure_chargement_exe.sh : NON lancée.

## thread_model
project.godot:69 = 1 ; 61befdde est VOLONTAIRE (message + docs/COMPAT_GPU.md §10 : minidumps Intel tous dans les fils pendant thread_model=2, « expérimental », banc éditeur sans gain). Pas une régression involontaire, mais contradiction avec docs/OPTI_2026-11-20_physique_reseau_exe.md (exe : 25,6 → 42,1 FPS, >33 ms 338 → 7). A/B `--render-thread separate` : NON mesuré.
