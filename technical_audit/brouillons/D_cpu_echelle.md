# D — Performance CPU et passage à l'échelle (agent D, 2026-12-03)

Branche `audit/avant_carte_1203` (6fe6c391), lecture seule du jeu. Mesures : `technical_audit/mesures/`, outils neufs :
`technical_audit/outils/sonde_echelle.gd` (sonde CPU/mémoire/multiplication de contenu), `lancer_sondes.sh`, `resume_banc.py`.
Banc de référence détaillé : `D_banc_reference.md`. Machine : WSL 7 Go / Windows, 8 fils, Iris Xe partagé (GPU et temps
d'image bruités ; un seul Godot à la fois pendant les mesures, aucun autre agent ne lançait Godot).

(Sections 1, 3, 4 et notes : complétées après les mesures — voir plus bas.)

## 2. Audit CPU (lecture de code)

### 2.1 `_process` / `_physics_process`

166 fichiers de `scripts/` déclarent `_process` et/ou `_physics_process` (+ `_process_modification` des modificateurs de squelette).
Nombre d'instances ACTIVES mesuré au témoin, monde chargé (inventaire de `sonde_echelle.gd --inventaire`, §1.4) — le tableau ci-dessous
classe les familles par coût :

| famille | scripts | instances | fréquence | coût / croissance |
|---|---|---|---|---|
| PNJ du village | villageois.gd, garde_village.gd (+ Haldor) | 18 + 14 (+1) | physique 60 Hz, « étalé » 1 pas / PAS_ETALE au loin | ~2,5-3 ms/pas avant opti (doc OPTI 11-20), move_and_slide 74-97 µs ; **linéaire en PNJ** |
| squelettes animés | AnimationPlayer/Tree, SkeletonModifier3D (PiedsAuSol, tête, ressorts) | ~88 squelettes | chaque image (AnimLod : 1/2-1/4 hors champ / loin) | ~4 ms/image au feu (doc OPTI) ; linéaire en persos visibles |
| ennemis | draugr.gd, ennemi_base.gd (troll, mage), bete_quat.gd | 5 surface + 36 crypte + grotte + faune ≤ 9 | physique 60 Hz | surface JAMAIS gelée ; crypte/grotte gelées par SalleActive ; faune gelée > 90 m |
| horloges globales | vie.gd (2 Hz), gardes_village.gd, crime.gd (4 Hz + 2 Hz), faune.gd (PAS), musique.gd (10 Hz), hud_combat (5 Hz), camera_tp (2 Hz) | 1 chacune | périodique | **balayages O(N monde)** des groupes « ennemis » / « villageois » |
| AnimLod | anim_lod.gd | 1 (liste de tous les PNJ inscrits) | chaque image | O(PNJ inscrits) par image, même endormis/gelés |
| décor interactif | cassable.gd (`_process` permanent : veille PERIODE), objets_vivants.gd, casse_objets.gd | N cassables | chaque image (accumulateur) | **un appel GDScript par cassable et par image** même au repos |
| joueur | joueur.gd, mains.gd, corps_joueur.gd, camera_tp.gd, hud.gd/_draw, hud_combat/_draw | 1 | chaque image | ~3-4 ms constants (mains 0,7-0,9, HUD _draw ~1,8, joueur 0,6/pas) : **constant** |
| son du monde | monde._remplir_audio (monde.gd:2034-2077) | 1 | chaque image, 22 050 échantillons/s en GDScript | constant ; boucle par échantillon (randf, clamps) — voir D-09 |

### 2.2 Recherches de nœuds et listes d'exclusion reconstruites

Motif systémique (26 appels `get_nodes_in_group("ennemis")` dans 17 fichiers) : **chaque rayon de vue, chaque pas d'un projectile, chaque
rayon de sang reconstruit une liste d'exclusion contenant TOUS les ennemis du monde** (crypte et grotte comprises) :
`draugr.gd:462-471` (`_ligne_de_vue`, 5 Hz par ennemi en patrouille/traque), `combat/ennemi_base.gd:306-313` et `:333-341`
(`_ligne_de_vue_vers`, `_libre`), `projectile.gd:390-395` (chaque pas de physique de chaque flèche ennemie),
`magie/projectile_sort.gd:91-95` (groupes « ennemis » + « cibles_combat » à chaque pas), `combat/sang.gd:264-268` (`_exclus`, chaque
rayon de sol des gouttes), `fx/pixel_critters.gd:240`, `camera_tp.gd:63-66` (bras de caméra : exclusions de tous les ennemis ET
villageois toutes les 0,5 s, puis le SpringArm teste cette liste à chaque image), `combat/rivalites.gd:47` (inactif : Factions.ACTIVES=false).
Coût = O(N ennemis du monde) par rayon → **O(ennemis actifs × N monde) par seconde**, quadratique quand le contenu augmente.
Vivants, les ennemis sont sur le calque 1 par défaut, comme le décor (aucun `collision_layer` posé ; mis à 0 seulement à la mort :
draugr.gd:1483, ennemi_base.gd:580, bete_quat.gd:394) : la correction de fond est un calque « acteurs » dédié et des rayons qui
l'excluent par `collision_mask`, au lieu d'une liste de RID reconstruite ; à défaut, une liste d'exclusion mise en cache (invalidée à
l'ajout/retrait d'un ennemi) ou limitée aux ennemis de la cellule.

Autres balayages O(monde) périodiques : vie.gd:139 `_menaces()` (2 Hz, tous les ennemis), hud_combat.gd:166 (5 Hz), musique.gd:70
(10 Hz), hud.gd:603 (boussole : tous les ennemis à chaque `_draw`), hud.gd:547 (`_ennemi_vise`), crime.gd:1128 (`_ronde_monde`, 2 Hz,
tous les villageois), effets_sol.gd:118 (2 s). One-shot mais O(nœuds du monde) : monde.gd:1281 `_geler_exterieur` →
`find_children("*", "Node3D", true)` sur tout le monde (~18-19 k nœuds) à chaque entrée/sortie de crypte/grotte.

### 2.3 Rayons et requêtes de forme par image
- projectile.gd:390 / projectile_sort.gd:101 : un `intersect_ray` par projectile et par pas (+ exclusions ci-dessus).
- combat/suivi_lancer.gd:46-68 : arme lancée : `find_children("*","CollisionShape3D")` + `find_children("*","PhysicalBone3D", true)`
  pour chaque ennemi traversé + `PhysicsShapeQueryParameters3D.new()` par forme, **à chaque pas de physique** pendant le vol.
- combat/gouttes_sang.gd:184, piege.gd:85-90 : rayons par image (bornés par le nombre de gouttes/pièges actifs).
- PiedsAuSol (IK des pieds) : 2 rayons par PNJ en LOD 0 (< 22 m) — borné par AnimLod (désactivé > 10-12 m).

### 2.4 Entités lointaines jamais gelées
- **Draugrs de surface** (`monde.gd:1365-1381`, 5 aujourd'hui) : `draugr.gd:591` tourne à 60 Hz à n'importe quelle distance ; le gel
  (`geler()`, draugr.gd:535) n'est appelé que par SalleActive (crypte, grotte) et `_geler_exterieur` (joueur sous terre). Un dormeur coûte
  peu (pas de move_and_slide grâce à IMMO_PERIODE, draugr.gd:933-940) mais son squelette, son AnimationPlayer et son rendu restent actifs.
- **Villageois éveillés en LOD 2 (> 90 m)** : `villageois.gd:1052-1064` les CACHE seulement (visible=false) ; leur IA physique continue
  (le mode « étalé » ne s'applique qu'au LOD 1 ou à l'immobile). Les gardes, eux, sont gelés (`garde_village.gd:215`). Incohérence.
- Faune : bien gérée (apparitions autour des joueurs, plafond 9, gel > 90 m : faune.gd) — c'est le seul système déjà « en bulle ».

### 2.5 Instanciations par image
Aucune instanciation de scène par image en régime établi trouvée dans les `_process` (scan automatique) ; les créations sont
événementielles (sorts, sang, éclats : casse_objets.gd gère un pool/vie limitée). `PhysicsShapeQueryParameters3D.new()` par pas
(suivi_lancer.gd:68) et `Array.duplicate()` par pas (projectile.gd:391, projectile_sort.gd:92, crime.gd:1058) : allocations
mineures mais par image.

### 2.6 Traitements synchrones au démarrage
`monde.gd:104-289` : TOUT le monde (terrain 16 morceaux + collisions trimesh, 1500 sapins / 900 buissons / 160 rochers en MultiMesh,
village + intérieurs, eau, PNJ, crypte complète, grotte complète, props) est bâti avant de rendre la main ; `_souffle()` ne fait que
rendre une image entre les étapes (chargement étalé). Mesures : voir §1.3. Le coût est **linéaire en contenu total du monde**, sans
aucune notion de zone : à 1 km² tout serait bâti au lancement.
