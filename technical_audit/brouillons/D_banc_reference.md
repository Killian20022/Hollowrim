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

## Complément (2026-12-03 matin)
- Rép. 2 exe (outil) : témoin 12 h 41,4 / 21 h 42,0 (rc=5) ; forêt 68,7 / 63,8 ; crypte 12 h 77,8 ; grotte 21 h 87,5 (rc=5). Place 12 h 14,0 et 21 h 16,2, crypte 21 h 68,9, grotte 12 h 76,3 avec autres=1 (un Godot étranger tournait) ; machine chargée (crypte 12 h −34 % sans Godot détecté) → rép. 2 NON fiable, rép. 1 = référence.
- CONFIG JOUEUR (exe, `--env-maison --critters --meteo=neige_forte --meteo-net`) témoin 12 h : 48,3 FPS, 1 % bas 11,5, p99 66,9 ms, >33 ms 88, GPU 10,5 ms, scripts process 5,0 ms, physique 1,7 ms, appels 799 (journal : ENVMAISON actif vent,chauves ; PIXELCRITTERS corbeau,phalene ; la météo n'écrit pas de ligne, non confirmée visuellement). Écart avec l'outil (45,8) dans le bruit : EnvMaison/critters/neige ne coûtent pas de façon mesurable au témoin.
- EN COURS au moment de la remise (chaînes en arrière-plan, résultats à relire) : joueur témoin 21 h + place 12/21 h + pluie (mesures/chaine_B.out, banc_exe11_joueur_*), puis chaîne C (mesures/chaine_C.out, mesures/propres/ : sondes sans biais outil/joueur, A/B render-thread, échelle draugrs 0/5/20/45/200 + micro-mesures, route 300 s, chargement exe ×3 dans mesures/chargement/).
- sonde_echelle.gd compile (check-only rc=0 ; seules erreurs : eosg.gdextension absent, attendu).
- CONFIG JOUEUR témoin 21 h : 44,1 FPS, 1 % bas 11,1, >33 ms 120, GPU 11,0 ms — autres=1 (Godot étranger pendant la mesure, contaminé).
- CONFIG JOUEUR place 12 h : 30,4 FPS, 1 % bas 2,1, p99 107 ms, >33 ms 151, GPU 14,4 ms (autres=0 ; outil rép.1 : 19,9 — même biais de démarrage, écart dû au biais/bruit, pas au joueur).
- CONFIG JOUEUR place 21 h : 27,3 FPS, 1 % bas 2,1, p99 116 ms, >33 ms 173, GPU 14,7 ms (autres=0 ; outil rép.1 : 21,6).
- CONFIG JOUEUR pluie (--meteo=averse) témoin 12 h : 52,8 FPS, 1 % bas 12,9, p99 64 ms, >33 ms 58, GPU 10,0 ms (autres=0).
- CONFIG JOUEUR pluie place 12 h : 27,0 FPS, 1 % bas 2,1, p99 111 ms, >33 ms 215, GPU 15,4 ms (autres=0). Chaîne B terminée.
- Sonde sur l'exe (--script) : échec, rc=124 délai 600 s sans JSON → sondes propres faites sur l'ÉDITEUR (pas comparables en absolu à l'exe).

## FINALISATION (2026-12-03, chaîne C terminée)

Sources : mesures/chaine_C.out, mesures/propres/, mesures/chargement/, mesures/ram_processus.log. Détails d'échelle, A/B et notes : D_cpu_echelle.md §3-7.

**Les sondes « propres » tournent dans l'ÉDITEUR** (l'exe exporté refuse `--script` : rc=124, 600 s sans JSON). Seules les comparaisons relatives valent, pas les chiffres absolus vs l'exe (banc exe 11) ; le GPU Iris Xe partagé est bruité.

### RAM du processus (exe, mesures/ram_processus.log, tasklist toutes les 12 s, 08:04-09:45, ~23 lancements successifs)
Évolution au premier lancement : 1,00 Go → 1,53 → 2,22 → 3,61 → 4,25 Go en ~48 s. Régime ensuite 3,55-3,72 Go (plateaux) ; **pic 4 336 716 Ko (≈ 4,34 Go) à 08:43:34** (ancienne mention : 4 301 176 Ko). Retombées à ~0,2-1,5 Go entre lancements (fin du processus). Dernier enregistrement 265 Mo (processus 10300, lancement de chargement). Même réserve : RAM partagée avec le GPU, VRAM moniteur ≈ 0,94-1,07 Go.

### Chargement exe (3 lancements, mesure_chargement_exe.sh, --chrono)
| lancement | pret (_ready fini) | placé | derniers fonds | _ready seul | moteur+scène avant _ready | chargement_ms (JSON) |
|---|---|---|---|---|---|---|
| 1 | 51,40 s | 62,12 s | 75,57 s | 32,99 s | 18,1 s | 36,5 s |
| 2 | 51,57 s | 62,90 s | 75,09 s | n/d | n/d | 36,5 s |
| 3 | 53,13 s | 65,58 s | 81,99 s | 35,11 s | 17,8 s | 38,7 s |

**Incohérence expliquée en partie : 51-53 s contre 18-30 s plus haut.** La mesure_chargement_exe.sh chronomètre depuis le LANCEMENT DU PROCESSUS (t0 avant l'exe) jusqu'à la ligne « CHRONO TOTAL _ready », donc inclut ≈ 18 s de « moteur + scène (avant _ready) » (démarrage du moteur, pck, scène principale ; chiffre relevé dans le journal) ; le banc exe 11 mesurait `chargement_ms` de banc_fps.gd depuis l'autoload jusqu'au joueur placé, donc sans ces 18 s. Aussi : 18 + 33-35 = 51-53 s. Reste un écart non élucidé : même défini autoload → joueur, ce banc-ci donne 36,5-38,7 s contre 18-30 s plus tôt (8 lancements). Hypothèses non vérifiées : `--chrono` ajoute des mesures, machine plus chargée / disque, différence de contenu (--pose, --nouvelle). À reconfirmer avant d'annoncer un temps de chargement au joueur ; le chiffre utilisateur réaliste est « lancement → jouable » ≈ 51-65 s sur cette machine.

### Éditeur « propre » et A/B : voir D_cpu_echelle.md §3 et §5.
Résumé : propre_temoin 21,5 (outil) / 25,7 (joueur) FPS, propre_place 13,5 / 13,6 ; A/B render-thread separate NON concluant (17,8 vs 19,6 FPS moyens, signe inversé entre répétitions) ; échelle draugrs 38,9 / 41,3 / 35,4 / 26,8 / 7,9 FPS pour +0/5/20/45/200 ; route 300 s 43,6 FPS. Le témoin « propre » (21,5-25,7 FPS) est incohérent avec d0 de l'échelle (38,9 FPS, même lieu) : séries non comparables entre elles.
