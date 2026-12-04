# PERFORMANCE_BENCHMARKS — chiffres retenus, chiffres retirés

État au 2026-12-04. Sources : `technical_audit/brouillons/D_banc_reference.md`, `D_cpu_echelle.md`, `C_memoire_gpu.md`,
`technical_audit/contradictoire/PERF_MEMOIRE.md` (arbitre de ce qui est défendable), `mesures/`, `mesures_lotR/rows.json`.

**Règle appliquée** : ne figure en §2 que ce que PERF_MEMOIRE.md juge défendable, avec ses réserves. Tout le reste est en §4.

## 1. Conditions de mesure (valent pour TOUS les chiffres)

- Machine : WSL2 7 Go, 8 fils, Intel Iris Xe (GPU partagé avec la RAM), Windows hôte. Pas une machine « joueur » définie.
- Machine chargée : pendant plusieurs mesures, 4 à 10 processus Godot d'autres agents tournaient (PERF_MEMOIRE.md).
- **Un seul passage par configuration** ; pas d'IQR, pas de répétitions.
- Une partie des mesures en headless (renderer factice : GPU et rendu non mesurés) ou dans l'éditeur (build debug) ;
  l'exe exporté refuse `--script` (rc=124, D_cpu_echelle §3), donc les sondes d'échelle n'ont pas pu tourner dans l'exe.
- Aucune mesure exe n'a été refaite APRÈS les correctifs (R, G, D, L). **Il n'existe donc aucun « après » opposable.**

## 2. Chiffres défendables (avec réserves)

### 2.1 Exe, configuration joueur, avant correctifs (D_banc_reference)
| scénario | FPS moy | 1 % bas | GPU ms | remarque |
|---|---|---|---|---|
| témoin 12 h | 48,3 | 11,5 | 10,5 | |
| place du village 12 h | 30,4 | 2,1 | 14,4 | p99 107 ms, 151 images > 33 ms |
| place 21 h | 27,3 | — | 14,7 | |
| pluie, témoin | 52,8 | — | — | |
| pluie, place | 27,0 | — | 15,4 | |

Réserves : 1 passage, machine non calme, configuration non « modeste » définie. Ordre de grandeur fiable, pas la décimale.

### 2.2 Diagnostic qualitatif retenu
- **Goulot réel = GPU, 14-16 ms à la place** ; ≈ 60 % ombres (649 projeteurs, 644 k triangles). HR-034. Aucun lot n'y a touché.
- Fil principal en série : scripts 8,0 + physique 2,3 + rendu CPU 5,1 ms.
- Saccades : 53-60 compilations de pipelines par mesure ; 1 815 images > 33 ms sur route_300s. Non traité.
- Plafond 8 pas de physique = défaut moteur (pas de `max_physics_steps` réglé, pas d'interpolation physique).

### 2.3 Mémoire
- RAM pic 4,34 Go, régime 3,55-3,72 Go (exe) ; VRAM ~1 Go. Fiable en ordre de grandeur.
- Chargement exe : 51-53 s du lancement à `pret`, dont ~18 s avant `_ready` ; fonds 75-82 s.
- **Manque** : aucune ventilation RAM monde léger / monde complet ; aucune mesure de la carte de sol 960².

### 2.4 Rapports relatifs (pas d'absolu)
| mesure | ce qui tient | ce qui ne tient pas |
|---|---|---|
| lot G, monde lointain 62,8 → 11,4 ms | rapport ×5,4-5,5 reproductible (r2 : 34,7 → 6,5) | la valeur absolue (headless, machine chargée) |
| lot R, rayons 259 → 45 µs | rapport plausible | « coût indépendant de N » : FAUX, 26,3 → 44,7 µs pour 18 → 219 ennemis (+70 %) |
| lot D, nœuds 25 889 → 20 532 ; draugrs 200 → 31 ; corps_butin 238 → 109 | comptages, fiables | aucun effet FPS démontré |
| lot L, durée des tests −52 % | plausible (temps de test, pas perf de jeu) | |
| lot L, `_ready` 23 s → 3,55 s | en monde léger seulement | rien sur le monde complet |

### 2.5 Échelle (éditeur, build debug, 1 passage, spirale) — INDICATIF
+0 / 5 / 20 / 45 / 200 draugrs de surface : 38,9 / 41,3 / 35,4 / 26,8 / 7,9 FPS (D_cpu_echelle §3).
Seule la tendance (dégradation forte au-delà de quelques dizaines d'acteurs actifs) est retenue ; « pire que linéaire » n'est
qu'indicatif (PERF_MEMOIRE.md).

## 3. Avant / après

| correctif | avant | après | statut |
|---|---|---|---|
| R | rayons 259 µs | 45 µs | relatif plausible ; aucun FPS |
| G | 62,8 ms (lointain) | 11,4 ms | relatif ×5,4 ; aucun FPS exe |
| D | 25 889 nœuds | 20 532 nœuds | comptage ; ennemis50 toujours +9,6 % (ÉCHEC) |
| L | 23 s `_ready` (test) | 3,55 s | monde léger uniquement |
| Jeu complet, exe | 30,4 FPS place | **non mesuré** | — |

**Conclusion : on ne peut pas affirmer que le jeu tourne plus vite pour le joueur après l'audit.** Les correctifs ont visé le
CPU et l'accumulation ; le goulot mesuré est GPU.

## 4. Chiffres retirés ou requalifiés (et pourquoi)

| chiffre | verdict | raison (PERF_MEMOIRE.md) |
|---|---|---|
| « Jolt 14 ms par pas » | FAUX | calculé comme max/s − moyenne ; valeurs moteur négatives (−223 / −54 ms) dans mesures_lotR/rows.json ; phys_actifs et paires à 0 avec Jolt |
| « move_and_slide = 35-40 % de la foule » | cause non établie | 69,6 µs à 20 acteurs = 69,5 µs à 200 ; mas null à N=0 ; vitesse nulle pendant la mesure |
| « lot R : −9 à −16 % » | non opposable | 1 passe, 4-10 Godot en parallèle, spirale, médiane ÷ moyenne à N=20, bruit ±25-40 % |
| « rayon indépendant de N » | FAUX | +70 % de 18 à 219 ennemis |
| « lot G : pente < 2 % » | sous la résolution | bruit ±0,4-0,5 ms ; tout est gelé par construction au-delà de 150 m ; « < 10 % » seulement |
| « 62,8 → 11,4 ms » en absolu | sans valeur | seul le rapport tient |
| coût du gel lui-même | non mesuré | estimation ~0,3-1 ms une image sur 15, jamais mesurée |
| « 7,9 FPS à +200 », « pire que linéaire » | indicatif | éditeur, spirale, 1 passage |
| A/B render-thread | non concluant | D_banc_reference |
| banc exe11 config outil (témoin 45,8, place 19,9, forêt 72, crypte 118/88) | requalifié | configuration outil ≠ configuration joueur, 1 répétition |

## 5. Ce qu'il faut pour des chiffres opposables (protocole PERF_MEMOIRE.md, non appliqué)
exe release ; mode banc intégré `--banc` (l'exe refuse `--script`) ; machine calme (autres processus = 0) ; ≥ 5 répétitions,
médiane + IQR ; `--fixed-fps` pour les passes CPU ; scénarios réalistes (place, forêt, crypte, combat 20 ennemis, pluie) ;
configuration « modeste » écrite et figée ; même protocole avant / après chaque lot.

## 6. Points perf ouverts
HR-034 ombres, HR-035 personnages (≈ 45 % des appels), HR-036 8 lumières, compilations de pipelines, O(N_monde) par rayon
(exclusions_groupes.gd:84), evitement_acteur, camera_tp, AnimLod O(PNJ), `_sur_noeud` ~36 k appels au chargement non mesuré,
monde._remplir_audio en GDScript par échantillon (D-09), 1re entrée de grotte 1,6-2,6 s.
