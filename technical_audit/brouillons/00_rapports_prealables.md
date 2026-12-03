# Rapports préalables (3 agents lecture seule, 2026-12-03 matin) — POINT DE DÉPART, à vérifier, pas à recopier

## A. Terrain / génération
- Terrain 240 m (−120..+120, monde.gd:11-13 TAILLE/CASES=120/MORCEAU=60 m), joueur bloqué ±108 (joueur.gd:22, clamp 592-593).
- Relief analytique : `_hauteur_brute` (monde.gd:485) 2 FastNoiseLite (graines 7/11) + cuvette `smoothstep(70,118)*24` (:488) + aplanissements empilés (clairières :513, ReliefVillage, chemins :518-538, tumulus :549, GrotteAcces :546, fermes :577). `hauteur()` (:540) appelée 84× dans scripts/.
- `_terrain()` (monde.gd:668-736) : 16 morceaux SurfaceTool de 60 m, pas de LOD, tout au démarrage ; collision 16 trimesh.
- ps1.gdshader : `carte_rect` (−120,−120,1/240) :29 ; `relief_hauteurs` 121² figé (:425 clamp ivec2(120), :432 (p+120)*0.5).
- sol.gd : image unique 960² à 0,25 m, cache `assets/sol/carte_sol.res` signé SHA. couche_neige.gd:27-28 refuse si n≠121.
- Végétation 1500 sapins ±116, 900 buissons ±112 ; rochers 160 ±112 ; MultiMesh cellules 20 m (instanciation.gd:8) = seule grille réelle.
- arriere_plan.gd 150-2500 m centré (0,0). eau_village/eau/chemins en coordonnées absolues.
- « Chunks 80 m » = papier seulement (docs/SOCLE_TECHNIQUE.md:45-61, BIBLE §4).
- Bornes en dur : voir liste (sol_v2.gd:11, faune.gd:108, eau_village.gd:49, details_sol.gd:50-61, rues_village.gd:89-96, carte_monde.gd:42,66, camera.far 90 ×3, cycle FIN_MAX 75, portées végétation 48/80, abords 80/70, tertre −140, grotte −182 / pos (−300,−220,260), PILOTE_DEFAUT z −132, VUES_PRECHAUFFE absolues).
- Déterminisme : `monde.rng` global seed 1234 consommé dans l'ordre (textures :135-139 → forêt vegetation.gd:46 → rochers) = incompatible chunks ; randf audio :2063.
- Chargement ~10-13 s, tout séquentiel dans _ready (monde.gd:104-289).
- Lieux tous en constantes absolues (CERCLE, VILLAGE (44,40), TUMULUS, grotte (92,−27), feu (0,0), dragon (46,50)…).
- Terrain3D (essai/terrain3d 4d8a083e) : GPU ≈ identique, chargement terrain 1013→516 ms, MAIS torche/feu n'éclairent plus le sol la nuit (limite lumières/objet rendu Mobile). Non fusionné.

## B. Perf / docs
- Goulot = CPU. Témoin 12 h ≈ 49 FPS (GPU 7,5 ms) ; place 12 h 30-39 FPS ; forêt 116 FPS. Exe témoin 12 h : 35,5 FPS, 1 % bas 18,1.
- Rendu en fil séparé : 25,6 → 42,1 FPS (fef05e41 thread_model=2) MAIS **61befdde (12-01) a remis thread_model=1** (valeur actuelle de project.godot) → à vérifier (régression ?).
- Coûts dehors : PNJ ~7,4 ms/image au feu (squelettes 4 ms, rendu 2 ms/88 squelettes, IA physique 1,5) ; ombres soleil −3,6 ms (feu) / −8,6 ms (place) si coupées, 649 projeteurs, 644 k tris ; place 21 h 629 appels + 386 ombre ; persos ≈ 45 % des appels.
- Plans : AUDIT_2026-11-04_perf.md (branche audit/2026-11-04_perf §6, lots P3-P9 : Monde.etendue, HauteurMonde pure thread-safe, morceaux 80 m 2 LOD, sol en tuiles 256², RNG par morceau, population sérialisée…), docs/SOCLE_TECHNIQUE.md, PLAN_MULTIJOUEUR.md « Pour la carte 1 km² ». Bible §4 : carte ENTIÈRE 480×480 m en 6×6 cases de 80 m.
- Outils : outils/tous_les_tests.sh (163 tests ; échecs connus : vie, shaders_sans_discard, combat_epee, arme_deux_mains, coups_tps ; intermittents escaliers_village, cassables_partout), banc_perf.sh (~75 min), banc_fps_exe.sh <exe|editeur> (JSON), compare_fps.sh, audit_appels.gd, mesure_ab_rendu.gd, mesure_pics.gd, godot_slot.sh (fenêtre hors écran, 3 Godot max). Aucune mesure FPS plus récente que le 2026-11-20.

## C. Simulation / réseau / persistance
- Pas de MultiplayerSpawner/Synchronizer ; RPC `evenement` fiable diffusé à TOUS sans filtre (reseau.gd:131) ; Replicateur 15 Hz unreliable_ordered ZSTD, pertinence 90 m (replicateur.gd:7,58-62), marionnettes hors pertinence FIGÉES visibles.
- Chaque invité génère tout le monde localement ; instantané d'arrivée = monde entier (rejoindre.gd).
- Tout sur le fil principal. LOD Vie/Gardes 22/90 m au joueur le plus proche ; faune gelée >90 m, plafond 9 bêtes ; draugrs/dragon de surface JAMAIS gelés (draugr.gd:590-600).
- Joueur unique supposé : `monde._sous_terre()` (monde.gd:1208-1227) gèle toute la surface + cycle quand l'HÔTE descend ; météo au climat de l'hôte ; `static var joueur` elements.gd:33 ; ~60 injections `x.joueur = joueur` ; get_first_node_in_group("joueur_local") ×7.
- Sauvegarde : JSON plat unique (monde.gd:1653-1698) + personnages invités ; ids d'ennemis `"%s_%d" % [type, draugrs.size()]` (monde.gd:1323,1343) = dépendants de l'ordre ; position des objets déplacés non répliquée.
- Crypte y=−140 / grotte <−182 dans la même scène (téléportation) ; intérieurs sur place.
- Risques classés : bloquants (sous_terre hôte, génération+instantané monde entier, ids d'ordre, marionnettes figées, terrain monolithique) ; élevés (draugrs jamais gelés, Replicateur O(entités×pairs), balayages O(monde), évènements sans pertinence, météo/faune à l'hôte, fil unique) ; moyens (sauvegarde plate, objets déplacés, AnimLod caméra locale).
