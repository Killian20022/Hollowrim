# ARCHITECTURE_REVIEW — architecture et qualité du code

État au 2026-12-04, tête 521dc198. Sources : `technical_audit/brouillons/A_architecture.md` (constats A-01..A-29, base 6fe6c391),
`A_registre.csv`, `technical_audit/contradictoire/ARCHI_GENERATION.md`, `git diff 6fe6c391..521dc198 -- scripts`.

## 1. Périmètre analysé

| ensemble | fichiers | lignes | profondeur |
|---|---|---|---|
| scripts/*.gd | 452 | 181 425 | 100 % : métriques, en-têtes, graphe de références, atteignabilité ; corps lu pour ~60 fichiers (A §0) |
| shaders | 133 | — | registre |
| outils/*.gd (773) et *.sh (86) | recensés par famille | — | non lus un par un |
| registre `A_registre.csv` | 742 lignes | | 444 scripts, 107 shaders spatial, 92 outils, 48 ressources, 13 shaders non typés, 12 scènes, 8 autoloads, 7 canvas_item, 4 particles, 1 sky, 1 config, 5 exclus ; **32 non atteignables** |

Inventaire global du dépôt (JOURNAL) : 1 227 .gd, 51 .tscn, 236 .tres, 127 .gdshader, 642 .glb, 1 042 .png, 216 .json.
Limite : l'essentiel du code n'a été lu qu'au niveau métrique et graphe ; les jugements de qualité locale reposent sur ~60 fichiers.

## 2. Forme actuelle

- Une seule scène de jeu (`scenes/foret_test.tscn` = un Node3D + monde.gd). Tout le monde est généré par code dans
  `monde._ready()` (monde.gd:104-289, ≈ 40 étapes séquentielles) : terrain 16 morceaux + trimesh, 1 500 sapins, 900 buissons,
  160 rochers (MultiMesh), village + intérieurs, eau, PNJ, crypte complète, grotte complète, props (A-02, D_cpu_echelle §2.6).
- Le monde ne se décharge pas : le retour au titre relance le PROCESSUS (`Jeu.relancer`, A-02) — c'est ce qui a invalidé la 2e session 8 h.
- 18 autoloads, dont 10 EOS chargés même hors ligne (A-27).
- État global : 859 `static var` dans 228 fichiers à la base (A-20) ; **+31 pendant l'audit, 889** (ARCHI_GENERATION).
- monde.gd : 2 696 lignes, 151 fonctions, 659 accès externes, 78 attributs (A-05) à la base ; **2 835 lignes aujourd'hui**
  (+319 / −… pendant l'audit). Le dieu-objet a grossi.
- Taille du monde en dur dans ≥ 25 endroits, GDScript ET shaders (A-01 ; TAILLE 240 / CASES 120 / MORCEAU 30, monde.gd:11-13) ;
  manquants relevés au contre-audit : carte_monde.gd:42, tertre.gd:1009.
- RNG global graine 1234 consommé dans un ordre imposé (A-03, monde.gd:116).
- Ids d'ennemis = rang de création (A-04, monde.gd:1323, 1343) ; le lot D a rendu le compteur monotone, l'id reste un rang.
- « Un seul joueur » structurant : 84 `.joueur =`, gel du monde quand l'HÔTE descend (A-06, monde.gd:1208).
- draugr.gd (1 662 l.) duplique EnnemiBase (~43 blocs) au lieu d'en hériter (A-07).
- Balayages d'arbre entier : arrêt du temps ×5 (A-08), `_geler_exterieur` (A-09, ~18-19 k nœuds), exclusions de rayons (A-10,
  atténué par le cache du lot R).
- Options d'essai : 233 appels `OS.get_cmdline_user_args()` dans 137 fichiers, ~496 options, ~500 lignes d'outillage dans monde.gd (A-12).
- 133 `_process` + 29 `_physics_process` ; 259 `connect` pour 11 `disconnect` (A-19) : conçu pour un monde qui ne se libère jamais.
- Concurrence : thread_model=1 (project.godot:69), fils sérialisés en headless (fil_verrou.gd:24), 10 minidumps dans
  WorkerThreadPool (ARCHI M5) ; un mode « sans fil » est obligatoire pour tout futur streaming (M4).

## 3. Ce que l'audit a changé dans l'architecture

| ajout | effet positif | effet négatif / dette |
|---|---|---|
| bornes.gd (lot J) | bornes d'anneaux centralisées | ne couvre pas la taille du monde |
| combat/exclusions_groupes.gd (lot R) | cache des exclusions | pas de calque « acteurs » ; invalidation par convention ; reste O(N_monde) à la reconstruction (l.84) |
| gel_distance.gd (lot G) | 3e mécanisme de gel, fonctionnel en solo | **3 mécanismes concurrents** (SalleActive, `_geler_exterieur`, gel_distance) ; lié à l'hôte (gel_distance.gd:38) ; a gelé une marionnette d'invité (corrigé 33e2a3cf) |
| monde_leger.gd (lot L) | tests −52 % | une 2e forme du monde à maintenir ; tests de sauvegarde en monde léger (SAUV #13) |
| invariant « libéré = mort » (lot D, monde.gd:1380-1393, 1749-1756) | purge des dépouilles | **contradictoire avec tout déchargement** ; déjà défait par tertre.gd:1027 et grotte_jeu.gd:734 |
| empreinte md5 globale (lot L) | garde de non-régression | cassera dès la 1re graine par morceau → empreintes par système |
| sauvegardes.gd +251 (S), butin.gd +156 (D, contradictoire) | robustesse | sauvegardes.gd plus complexe ; branches S2/C2 encore à fusionner dans ces fichiers |

Constat net : l'audit a **corrigé des défauts** sans **changer la forme** du programme ; il a ajouté de l'état global et des
mécanismes parallèles au lieu d'en retirer. Aucune des 10 refactorisations de A §5 n'a été commencée.

## 4. Points forts réels (A §4)

Typage statique quasi systématique (38 868 déclarations typées / 151 non typées) ; en-têtes datés qui expliquent les « pourquoi » ;
zéro TODO/FIXME ; aucun cycle de preload ; écriture de sauvegarde atomique avec relecture ; sous-systèmes récents mieux composés
(combat, ZoneBiome.graine, EnnemiBase) ; faune déjà « en bulle » autour des joueurs (plafond 9, gel > 90 m).

## 5. Points faibles

14 fichiers > 1 500 lignes, 28 fonctions > 150 lignes (A-15) ; 195 blocs de 10 lignes dupliqués (A-17) ; versions empilées
actives (sang / sang_v3…) ; ~4 500 lignes non atteignables et ~62 fonctions mortes candidates (`A_fonctions_mortes_candidates.txt` —
ménage autorisé seulement s'il est prouvé, décision utilisateur) ; outillage mêlé au code de jeu (A-12).

## 6. Recommandations (ordre)

Reprendre les 10 refactorisations de A §5, dans l'ordre de la feuille de route corrigée (WORLD_EXPANSION_READINESS.md) :
1. source unique de l'étendue et des lieux ; 2. ensemble de morts explicite + ids de données ; 3. relief pur `HauteurMonde.hauteur(x,z)`
statique et sans état ; 4. graines par (système, morceau) ; 5. producteurs par zone extraits de monde._ready ; 6. gestionnaire de
morceaux ; 7. activation unifiée par joueurs (remplace les 3 gels) ; 8. registres au lieu de balayages, calque « acteurs » ;
9. remise à zéro centralisée de l'état statique ; 10. interface typée `Monde`.

À ne pas faire (A §5) : réécrire monde.gd d'un bloc ; découper les gros fichiers stables hors chemin (gestion_magie, crypte_decor,
générateurs de textures) ; repasser thread_model à 2 sans résoudre la course de RID ; unifier draugr dans EnnemiBase d'un coup.

## 7. Notes provisoires
Qualité du code **58/100** ; Architecture **42/100** (justification dans AUDIT_REPORT.md §5).
