# PERFORMANCE_BENCHMARKS — chiffres retenus, chiffres retirés (rapport final, 2026-12-05)

Tête `f12de1b3`. Sources : `technical_audit/brouillons/D_banc_reference.md`, `D_cpu_echelle.md`, `C_memoire_gpu.md`,
`technical_audit/contradictoire/PERF_MEMOIRE.md` (arbitre de ce qui est défendable), `technical_audit/lots/LOT_E4.md`, `LOT_E5.md`,
`Jeux/audit_sessions/s8h_*`, `mesures/`, `mesures_lotR/rows.json`. Brouillon : `technical_audit/brouillons/rapports/PERFORMANCE_BENCHMARKS.md`.

**Règle appliquée** : ne figure au §2 que ce qui est défendable, avec ses réserves. Tout le reste est au §5.

## 0. Fiche §16

| rubrique | contenu |
|---|---|
| fichiers analysés | bancs exe11 (2 répétitions), sondes d'échelle éditeur, mesures des lots R, G, D, L, E4, E5, 4 sessions 8 h |
| problèmes par criticité | P1 ouverts : HR-034 (ombres), HR-035 (personnages), HR-036 (lumières), HR-037 (mesures non représentatives, partiel), NEW-M1 (mémoire statique) ; P2 : saccades C/D/E, ennemis50, PERF-1 |
| corrigés | HR-030, HR-031, HR-032 (CPU / accumulation) ; saccades E5 (compagnon, menu, carte) ; fuite CasseObjets |
| non résolus | tout le GPU ; saccades C/D/E ; O(N_monde) ; compilations de pipelines |
| fichiers modifiés | monde.gd, menu_personnage.gd, onglet_carte.gd, crypte_donjon.gd (E5) ; exclusions_groupes.gd (R) ; gel_distance.gd (G) ; casse_objets.gd (E4) |
| tests exécutés / non exécutés | §2-§4 ; aucun banc exe après correction (§6) |
| performances avant / après | §4 |
| limites, risques, recommandations | §1, §7, §8 |

## 1. Conditions de mesure (valent pour TOUS les chiffres)

- Machine : WSL2 7 Go, 8 fils, Intel Iris Xe (GPU partagé), Windows hôte. Pas une configuration « modeste » de référence
  (i5-11700 + 16 Go + iGPU demandés par la consigne : non disponible).
- Machine souvent chargée : 4 à 21 processus Godot d'autres agents pendant une partie des mesures. Exception : la session 8 h finale
  (0 autre Godot au départ).
- En général **un seul passage** par configuration ; E5 : médiane de 3 processus neufs, A et B alternés.
- Beaucoup de mesures en headless (renderer factice : GPU non mesuré) ou dans l'éditeur (build debug). L'exe refuse `--script`
  (rc=124) : aucune sonde dans l'exe.
- **Aucune mesure exe refaite après correction. Il n'existe aucun « après » opposable pour le joueur.**

## 2. Chiffres défendables (avec réserves)

### 2.1 Exe, configuration joueur, avant correctifs (D_banc_reference)
| scénario | FPS moy | 1 % bas | GPU ms | remarque |
|---|---|---|---|---|
| témoin 12 h | 48,3 | 11,5 | 10,5 | |
| place du village 12 h | 30,4 | 2,1 | 14,4 | p99 107 ms, 151 images > 33 ms |
| place 21 h | 27,3 | — | 14,7 | |
| pluie, témoin | 52,8 | — | — | |
| pluie, place | 27,0 | — | 15,4 | |

Réserves : 1 passage, machine non calme. Ordre de grandeur fiable, pas la décimale. L'objectif de 60 FPS n'est atteint dans aucun
scénario de surface de l'exe sur cette machine.

### 2.2 Diagnostic qualitatif
- **Goulot = GPU, 14-16 ms à la place** ; ≈ 60 % ombres (649 projeteurs, 644 k triangles) — HR-034. Aucun lot n'y a touché.
- Fil principal en série : scripts 8,0 + physique 2,3 + rendu CPU 5,1 ms.
- Saccades : 53-60 compilations de pipelines par mesure ; 1 815 images > 33 ms sur route_300s. Non traité.
- Plafond de 8 pas de physique par image = défaut moteur (pas d'interpolation physique).

### 2.3 Mémoire
- Exe : RAM pic 4,34 Go, régime 3,55-3,72 Go ; VRAM ~1 Go (ordre de grandeur).
- Headless, session finale : mémoire statique Godot 1 247 → 1 474 Mo sur 8 h (+2,07 Mo / 10 min en 2e moitié) ; working set du
  processus inutilisable (chutes de 1 738 à 817 Mo puis 853 à 747 Mo sans baisse de la mémoire statique — STRESS_TEST_RESULTS §3.4).
- Chargement exe : 51-53 s jusqu'à `pret`, dont ~18 s avant `_ready` ; fonds 75-82 s. Headless calme (session finale) : monde prêt en
  27,6 s. **E5 ajoute ≈ 1,8 s** (préparations du menu, de la carte, des matériaux de bouclier et du sang), mesuré sur machine chargée.
- Manque : ventilation RAM monde léger / complet ; carte de sol 960² ; RAM exe après correctifs.

### 2.4 Rapports relatifs (pas d'absolu)
| mesure | ce qui tient | ce qui ne tient pas |
|---|---|---|
| G, monde lointain 62,8 → 11,4 ms | rapport ×5,4-5,5 reproductible | la valeur absolue |
| R, rayons 259 → 45 µs | rapport plausible | « coût indépendant de N » : FAUX (+70 % de 18 à 219 ennemis) |
| D, nœuds 25 889 → 20 532 ; draugrs 200 → 31 ; corps_butin 238 → 109 | comptages | aucun effet FPS démontré |
| L, durée des tests −52 %, `_ready` 23 → 3,55 s | monde léger seulement | rien sur le monde complet |
| E5, voir §4 | médiane de 3, A/B alterné | durées absolues gonflées ×3-5 par la charge |
| E4, cache CasseObjets | +7,0 Mo → +0,1 Mo pour 120 casses | part de la fuite dans les 8 h non chiffrable |

### 2.5 Sessions 8 h (headless, `--max-fps 60`)
| | s8h_521dc198 | s8h_f12de1b3 |
|---|---|---|
| FPS moyen | 56,6 | 59,1 |
| pire image | 732 ms | 348 ms |
| images > 250 ms hors transitions | 63 (59 dues à la contention de fin) | 1 |
Ces chiffres mesurent l'absence de pics CPU / script en headless ; ils ne disent rien des FPS du joueur.

### 2.6 Échelle (éditeur, build debug, 1 passage) — INDICATIF
+0 / 5 / 20 / 45 / 200 draugrs : 38,9 / 41,3 / 35,4 / 26,8 / 7,9 FPS. Tendance seule retenue.

## 3. Saccades (lot E5, headless, machine chargée, médiane de 3)
| mesure | avant | après |
|---|---|---|
| 1re ouverture du menu : appel `ouvrir()` | 938 ms | 23 ms |
| 1re ouverture du menu : pire image des 15 suivantes | 963 ms | 42 ms |
| 1re ouverture de la carte : pire image | 610 ms | 30 ms |
| ombre de contact du compagnon (6 essais) | 45 ms | 5,6 ms (image identique au pixel) |
| gel du compagnon : pire image des 25 s après « monde prêt » | 698 ms | 59 ms |
| coût déplacé sous l'écran de chargement | — | `preparer_ouverture` 1 032 ms + matériaux du bouclier 742 ms |
Non corrigées : 1re création d'un mage / troll (425-1 057 ms en headless, préchauffage en fil coupé en headless), téléportations du bot
dans les intérieurs (380-570 ms, artefact), combat 532 ms et PNJ 253 ms (non reproduits).

## 4. Avant / après

| correctif | avant | après | statut |
|---|---|---|---|
| R | rayons 259 µs | 45 µs | relatif plausible ; aucun FPS |
| G | 62,8 ms (lointain) | 11,4 ms | relatif ×5,4 ; aucun FPS exe |
| D | 25 889 nœuds | 20 532 nœuds | comptage ; ennemis50 toujours +9,6 % (ÉCHEC) |
| L | 23 s `_ready` (test) | 3,55 s | monde léger uniquement |
| E5 | menu 938 ms, carte 610 ms, compagnon 698 ms | 23 / 30 / 59 ms | relatif, headless ; +1,8 s de chargement |
| E4 | +58 Ko par casse | ≈ 0 | fuite certaine supprimée |
| Session 8 h headless | 63 images longues, 56,6 FPS | 1 image longue, 59,1 FPS | conditions différentes (machine chargée en fin de 521dc198) |
| **Jeu complet, exe** | **30,4 FPS place** | **non mesuré** | — |

**On ne peut pas affirmer que le jeu tourne plus vite pour le joueur après l'audit.** Les correctifs ont visé le CPU, l'accumulation et
les pics ; le goulot mesuré est le GPU.

## 5. Chiffres retirés ou requalifiés

| chiffre | verdict | raison |
|---|---|---|
| « Jolt 14 ms par pas » | FAUX | max/s − moyenne ; valeurs moteur négatives dans mesures_lotR/rows.json |
| « move_and_slide = 35-40 % de la foule » | cause non établie | coût par appel constant de 20 à 200 acteurs |
| « lot R : −9 à −16 % » | non opposable | 1 passe, 4-10 Godot en parallèle, bruit ±25-40 % |
| « rayon indépendant de N » | FAUX | +70 % de 18 à 219 ennemis |
| « lot G : pente < 2 % » | sous la résolution | « < 10 % » seulement défendable |
| « 62,8 → 11,4 ms » en absolu | sans valeur | seul le rapport tient |
| coût du gel lui-même | non mesuré | estimation jamais mesurée |
| « 7,9 FPS à +200 », « pire que linéaire » | indicatif | éditeur, 1 passage |
| A/B render-thread | non concluant | D_banc_reference |
| banc exe11 config outil | requalifié | config outil ≠ config joueur |
| **« RAM du processus −21,7 Mo/h » (session finale)** | **non interprétable** | chutes du working set sans baisse de la mémoire statique |
| « 85 % de la pente RAM = mémoire statique » (E4, session 521dc198) | valable pour 521dc198 seulement | relation cassée dans f12de1b3 par les chutes du working set |

## 6. Bancs non joués
| banc | raison |
|---|---|
| banc exe après correctifs | l'exe refuse `--script` ; pas de mode `--banc` ; non fait |
| A/B E5 sur machine calme | non refait |
| VRAM, draw calls, temps GPU après correctifs | aucun banc rendu depuis la référence |
| configuration « modeste » de la consigne | matériel non disponible |

## 7. Ce qu'il faut pour des chiffres opposables (protocole PERF_MEMOIRE.md, non appliqué)
exe release ; mode banc intégré `--banc` ; machine calme ; ≥ 5 répétitions, médiane + IQR ; `--fixed-fps` pour les passes CPU ;
scénarios place, forêt, crypte, combat 20 ennemis, pluie ; configuration figée ; même protocole avant et après chaque lot.

## 8. Points ouverts, risques et recommandations
- Ouverts : HR-034 ombres, HR-035 personnages, HR-036 8 lumières, compilations de pipelines, O(N_monde) par rayon
  (exclusions_groupes.gd:84), evitement_acteur, camera_tp, AnimLod O(PNJ), `_sur_noeud` au chargement, monde._remplir_audio,
  saccades C/D/E, mémoire statique.
- Risque : chaque étape de la feuille de route peut dégrader le jeu sans qu'on le voie, faute de banc opposable.
- Recommandations : écrire le mode `--banc` et mesurer une référence exe avant l'étape 5 ; lot P (ombres, personnages, lumières,
  préchauffage des pipelines par type de lieu) ; cache statique du maillage du mage (famille C) ; refaire l'A/B E5 au calme.
