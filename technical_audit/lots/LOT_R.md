# LOT R — HR-031 : listes d'exclusion des rayons (calque « acteurs » ou cache)

Branche `audit/lot_R_acteurs` (worktree `nordique_lotR`, base `audit/avant_carte_1203` = 77cab59d). Commits :
`bf174805` (test d'équivalence + sonde), `0798b385` (correction), puis ce rapport.

## 1. Inventaire des calques de collision (scripts, scènes, project.godot)

Aucun `collision_layer` / `collision_mask` dans les `.tscn` / `.tres` ni dans `project.godot` (pas de noms de calques, moteur
**Jolt**). Tout est fixé dans les scripts ; tout le reste garde la valeur par défaut de Godot : **calque 1, masque 1**.
Aucun `Area3D`, `RayCast3D` ni `ShapeCast3D` dans le jeu ; un seul `SpringArm3D` (caméra 3e personne).

### 1.1 Corps : qui est sur quel calque

| Corps | calque | masque | source |
|---|---|---|---|
| Décor statique (sol, murs, maisons, crypte, grotte, collisions importées) | 1 | — | défaut |
| **Joueur** (`joueur.gd`), avatars réseau (`reseau/avatar_distant.gd`) | 1 | 1 | défaut ; `ragdoll_joueur.gd:161` met le masque à 0 pendant le ragdoll et le rend (`:352`, `:458`) |
| **Ennemis vivants** : draugr, EnnemiBase (troll, mage, bêtes, pnj_combat), dragon | 1 | 1 | défaut ; dragon : 0/0 puis 1 selon l'altitude (`dragon.gd:172-173, 744, 755, 898`) |
| Villageois, gardes du village, faune | 1 | 1 | défaut |
| Ennemi **mort** | 0 | 0 | `draugr.gd:1483-1484`, `ennemi_base.gd:580-581`, `bete_quat.gd:394-395` ; reste dans le groupe « ennemis » tant qu'il est dans l'arbre |
| Ennemi en finisher / ragdoll d'un sort de l'esprit | 0 / 0 puis restauré | | `combat_ennemi.gd:219-262` (sauve et rend), `ragdoll_esprit.gd:154-177, 588, 655-656` |
| Os des ragdolls (`PhysicalBone3D`) | 16 (`Ragdoll.CALQUE_OS`) | 1 (ou masque donné) | `ragdoll.gd:168-169, 251-252` ; 0/0 au gel `:319-320` |
| Morceaux démembrés, têtes, mannequin | 16 | 1 | `demembrement.gd:443, 698`, `decapitation.gd:55`, `mannequin.gd:169` |
| Éclats d'os, débris de casse | 0 | 1 | `eclats_os.gd:141, 163`, `casse_objets.gd:722` |
| Cassables (urnes, tonneaux) | 64 (+1 si bloquant) | 0, puis 1\|64 en chute | `cassable.gd:63-64, 186, 209, 292` |
| Objets vivants (props mobiles, télékinésie) | 64 (+1 si bloquant) | 1\|64 | `objet_vivant.gd:52-53`, `objets_vivants.gd:643, 737-738, 786-787` ; 0/0 rangés |
| Arme lancée en vol | 1 | 1 | `arme_lancee.gd:33-34` |
| Arme / flèche plantée | 64 | 0 | `impacts_lances.gd:744-745` (rend les calques d'origine en la retirant, `:770-771`) |
| Eau du village (corps de pont) | 0 | | `eau_village.gd:69` |

Calques 1 << 15 à 1 << 19 cités dans le code (`arret_temps`, `avant_bras`, `couche_magie`, `plaies`, `gestion_magie`) sont des
**calques de rendu** (VisualInstance3D.layers), pas de physique.

### 1.2 Requêtes : qui détecte quoi

- ~80 `PhysicsRayQueryParameters3D.create` dans 40 fichiers : ~24 avec le masque par défaut (**tous les calques**, donc décor +
  acteurs + os 16 + objets 64), ~30 avec le masque **1** (décor ET acteurs vivants), quelques `1 | Cassable.CALQUE`.
- Requêtes de forme : `trace_lame.gd` (lame de mêlée, `MASQUE = 1 | 64` : c'est le calque 1 qui lui fait toucher les ennemis,
  `trace_lame.gd:84`), `suivi_lancer.gd` (`1 | 16 | 64`), `evitement_acteur.gd` (masque du corps | 64, acteurs exclus par une
  liste déjà recalculée une fois par pas), `objet_vivant.gd` (64 ; 1), `ragdoll_esprit.gd`, `ragdoll_joueur.gd`, `garde_village.gd`,
  `mage_nordique_ia.gd`, `villageois.gd`, `vie/sommeil.gd`, `abords_props.gd`.
- Plusieurs rayons de masque 1 **comptent** sur le fait de voir les acteurs puis les traitent à part : `sorts_esprit.gd:216`
  (boucle qui écarte les CharacterBody3D touchés), `ragdoll_esprit.gd:469, 604, 615`, `ragdoll_joueur.gd:388, 399`,
  `crime.gd:644` (témoin caché par un corps), `liquides.gd:628`, `sang_v3.gd:353`, `hud.gd:567` (viseur), `mains.gd`.
- SpringArm de la caméra : masque 1, exclusions de tous les « ennemis » et « villageois » rafraîchies toutes les 0,5 s
  (`camera_tp.gd:29, 59-66`).
- Collisions corps/corps : draugr↔draugr, draugr↔joueur, draugr↔villageois, os de ragdoll↔ennemis vivants (masque 1),
  objets lancés / cassables en chute / débris ↔ ennemis vivants (masque 1) : **toutes passent par le calque 1**.

### 1.3 Les rayons qui excluent « tous les ennemis » (HR-031)

| Site | groupes exclus | fréquence |
|---|---|---|
| `projectile.gd:392-395` (flèches et carreaux ennemis) | ennemis | chaque pas de chaque projectile |
| `magie/projectile_sort.gd:93-96` (vol) et `:139-142` (`_mur_entre`) | ennemis + cibles_combat | chaque pas de chaque sort |
| `draugr.gd:466-469` (`_ligne_de_vue`) | ennemis | 5 Hz par draugr en garde / traque |
| `combat/ennemi_base.gd:306-308` (`_ligne_de_vue_vers`), `:333-335` (`_libre` avec origine) | ennemis | 5 Hz par ennemi ; sorts du mage |
| `bete_quat.gd:450-452` (`_sol_normale`) | ennemis | à la mort d'une bête (pose sur le sol) |
| `combat/sang.gd:262-266` (`_exclus`, utilisé par sang, sang_v3, gouttes_sang) | ennemis | chaque rayon de sol des gouttes |
| `combat/rivalites.gd:47-49` (`_en_vue`) | ennemis | recherche de rival 2 Hz |
| `fx/pixel_critters.gd:240-242` | ennemis | chaque rayon des critters |
| `magie/lanceur_sorts.gd:122-125` (`_exclus_rids`) | ennemis + cibles_combat | chaque visée de sort |
| `camera_tp.gd:59-66` | ennemis + villageois | 2 Hz, une seule caméra : **laissé tel quel** |
| `evitement_acteur.gd:22-44` | 7 groupes d'acteurs + portes | déjà une liste par pas de physique : **laissé tel quel** |

## 2. Choix : cache exact, PAS de calque « acteurs »

Le calque « acteurs » obligerait à toucher, pour garder **exactement** les mêmes contacts : le masque de chaque corps qui heurte les
ennemis aujourd'hui (joueur, villageois, avatars, ennemis entre eux, os de ragdoll, morceaux, débris, armes lancées, cassables et objets
vivants en chute), le masque de la lame (`trace_lame`), du lancer (`suivi_lancer`), du viseur, et la trentaine de rayons de masque 1
dont plusieurs voient volontairement les acteurs (§1.2) ; plus le dragon qui écrit `collision_layer = 1` en vol, les sauvegardes /
restaurations de calques (finisher, ragdoll de l'esprit, armes plantées) et la question « villageois / PNJ / joueur : sur le même
calque ou non » (le joueur et les PNJ sont exclus par d'autres listes). Chaque oubli = flèches qui traversent, lame qui ne touche plus,
ragdoll qui passe à travers un vivant : exactement les régressions interdites (§14), pour un gain mesuré par l'agent D de 10-15 %
du coût physique par draugr. **Le cache donne le même gain côté GDScript sans toucher un seul masque.**

`scripts/combat/exclusions_groupes.gd` (préchargé, pas de `class_name` : rien à régénérer dans le cache des classes) :
- `ajouter(ex, arbre, "ennemis")` / `rids(arbre, "ennemis|cibles_combat")` rendent les RID des `CollisionObject3D` des groupes,
  **contenu identique à l'ancienne boucle au moment de l'appel** ;
- cache jeté : (a) `SceneTree.node_added` / `node_removed` d'un nœud membre d'un groupe suivi (mort par `queue_free`, copies de la
  grotte, morceaux libérés, libéré + ajouté dans la même image) ; (b) nombre de membres d'un groupe différent de celui de la
  construction (`add_to_group` dans `_ready`, après `node_added`) ; (c) `invalider()` appelé par `pnj_combat._regler_groupes`
  (seule bascule de groupe en cours de partie : nombre parfois inchangé) ;
- les variantes « `e != self` » ajoutent maintenant aussi le RID de l'ennemi lui-même, qui était DÉJÀ dans la liste
  (`[get_rid(), …]`) : l'exclusion est un ensemble, aucun effet ;
- un ennemi mort reste exclu tant qu'il est dans l'arbre et le groupe (calque 0) : comme avant ;
- fil principal seulement (tous les appelants le sont).

Reste en O(N) par rayon : la conversion du tableau d'exclusion en ensemble par le moteur (C++, `PhysicsRayQueryParameters3D.exclude`)
et la copie du tableau (`append_array`, C++). Seule la boucle GDScript (get_nodes_in_group + test de type + get_rid par membre)
disparaît. Le vrai O(1) par rayon demande le calque dédié : à faire, si besoin, dans un lot qui touche toute la physique avec
une validation de gameplay (liste ci-dessus).

`combat/suivi_lancer.gd` : une `PhysicsShapeQueryParameters3D` par objet lancé réutilisée (marge remise à 0, sa valeur d'une
requête neuve, avant chaque forme ; `exclude` et masque posés une fois par pas au lieu d'une fois par forme : même liste) ; formes
de l'objet relues sur `child_order_changed` (ajout, retrait, déplacement d'un enfant) au lieu d'un `find_children` par pas ; os des
ragdolls des corps ignorés relus quand un `PhysicalBone3D` entre ou sort de l'arbre, ou à chaque `ignorer()`.

## 3. Mesures (sonde `technical_audit/outils/sonde_echelle.gd`)

Éditeur Godot 4.7.2 **--headless** (FPS = cadence de boucle CPU, pas de GPU), `--nouvelle --paisible --lieu=temoin --duree=20
--proches --extra-draugrs=N` : N draugrs à 8-28 m du joueur, tous éveillés, un sur deux archer (vraies flèches), joueur immortel.
Avant / après lancés en ALTERNANCE par palier (même charge machine) ; machine PARTAGÉE (4 à 10 processus Godot d'autres agents,
colonne « autres »). **Une seule passe complète** (la 2e répétition a été interrompue au palier 0 : dispersion non mesurée par
répétition ; l'écart avant/après à 0 et 5 draugrs, où le code changé ne tourne presque pas, donne l'ordre du bruit : ±25-40 % en FPS).

| N | FPS avant → après | scripts physique ms/image (médiane) | pas de physique / image | **scripts physique ms par pas** | ligne de vue draugr µs (micro) |
|---|---|---|---|---|---|
| 0 | 51,8 → 70,0 (bruit) | 2,39 → 1,80 | 1,16 → 0,86 | 2,07 → 2,11 | 39,5 → 26,3 |
| 5 | 29,3 → 52,1 (bruit) | 5,42 → 2,65 | 1,98 → 1,15 | 2,74 → 2,30 | 55,0 → 23,0 |
| 20 | 15,7 → 18,1 | 21,4 → 15,5 | 3,80 → 3,28 | 5,63 → 4,71 (−16 %) | 67,2 → 33,0 |
| 45 | 5,6 → 6,5 | 90,3 → 78,0 | 7,99 → 7,90 | 11,29 → 9,88 (−12 %) | 211 → 36 |
| 200 | 2,1 → 2,3 | 297 → 271 | 8,00 → 8,00 | 37,2 → 33,9 (−9 %) | 259 → 45 (÷5,8) |

Lecture :
- Le « scripts physique ms/image » de la sonde CUMULE les pas de physique de l'image ; dès 45 draugrs proches le moteur est au plafond
  de 8 pas par image (spirale de la mort) : il faut lire la colonne **par pas**. Pente par pas, 20 → 200 draugrs : avant 0,175 ms/draugr,
  après 0,162 ms/draugr (−7 %) ; 0 → 45 : 0,205 → 0,173 ms/draugr (−15 %). Cohérent avec l'estimation de l'agent D (10-15 %).
- Le coût d'un rayon de vue ne dépend plus du nombre d'ennemis : 26-45 µs quel que soit N (avant : 39 → 259 µs).
  Cache : 2 reconstructions pour 11 194 appels à 200 draugrs (1 085 à 20, 3 083 à 45).
- FPS : +10-15 % à 20-200 draugrs proches, dans une machine bruitée ; le gain reste faible parce que le coût principal est ailleurs.

### 3.1 Les ~85 % restants (documentation, rien corrigé)
- **move_and_slide en foule** : micro-mesure (vitesse nulle, 200 appels) 41-70 µs par appel d'un draugr dans la mêlée (0 hors
  foule à N=0). Un draugr qui traque appelle move_and_slide à chaque pas : 200 × ~60 µs ≈ **12 ms par pas, ~35-40 % du coût scripts
  par pas à 200**. Cause probable : capsules sur le même calque 1, collisions draugr↔draugr↔joueur résolues à chaque pas (piste
  « collisions corps/corps » de D confirmée en ordre de grandeur).
- **Plafond de 8 pas par image** : au-delà de ~40 draugrs actifs, chaque image fait 8 pas de physique, ce qui multiplie TOUT le coût
  physique par 8 et explique la convexité vue par D (pas un coût quadratique par draugr).
- TIME_PHYSICS_PROCESS (max d'un pas, moteur compris) − scripts par pas ≈ 14 ms à 200 (48,2 − 33,9) : part Jolt + synchro, ~30 %.
- Reste non attribué (~25-30 % : IA, Rivalites, CombatCoop, animations) : l'ablation des AnimationMixer (`--ablation=anim`, ajoutée
  à la sonde) et le scénario « loin » de D n'ont PAS pu être lancés (temps).


## 4. Tests

Test ajouté : `outils/test_exclusions_rayons.gd` (scène fixe, `--fixed-fps 60`) — lancé sur le commit d'AVANT (bf174805, code non
corrigé) puis APRÈS (0798b385) :
- avant : `RESUME OK`, rc 0, 0 SCRIPT ERROR (partie A sautée : pas de cache) ;
- après : `RESUME OK`, rc 0, 0 SCRIPT ERROR, **75 vérifications OK** : liste du cache = ancienne boucle et 400 rayons identiques après
  chacune des 10 mutations (ajout dans `_ready`, libéré + ajouté dans la même image, bascule pnj_combat, sous-arbre, retrait/remise,
  membre non physique remplacé, reparentage, add_to_group en place, mort à calque 0) ; vraies fonctions = ancienne boucle ;
- **signatures SIG identiques avant / après** (lignes de vue draugr ×36, EnnemiBase/BeteQuat ×36, Rivalites ×14, Sang.sol_sous ×108,
  ProjectileSort ×36, 12 flèches ennemies réelles : mêmes points d'impact au centième).

**Non exécutés** (le lancement enchaîné a dû être arrêté) : la liste ciblée avant/après (combat_epee, coups_tps, arc_joueur, archer,
magie*, impacts_lances, lancer_double, projectiles_plantes, releve_sol, degats_*, ragdoll*, telekinesie, sorts_*, draugr*, camera_corps,
sang_v2/v3, critters, betes_quat, mage_ia, troll_ia, crime, patrouille — script prêt : `technical_audit/mesures_lotR/tests_cibles.sh`, liste dans
le rapport du lot), test_projectiles (réseau), la suite complète `tous_les_tests.sh`. suivi_lancer n'est couvert par aucun test lancé :
**à lancer avant fusion** (test_impacts_lances, test_lancer_double, test_telekinesie, test_releve_sol).


## 5. Risques et limites

- Exactitude du cache : un nœud qui quitte un groupe suivi pendant qu'un autre y entre, SANS changement d'arbre et sans
  `invalider()`, donnerait une liste périmée jusqu'au prochain changement. Seul pnj_combat fait cela aujourd'hui (couvert). Tout nouveau
  `remove_from_group("ennemis"/"cibles_combat")` en cours de partie doit appeler `ExclusionsGroupes.invalider()` (écrit dans l'en-tête
  du script).
- Un gestionnaire GDScript est appelé à chaque `node_added`/`node_removed` de l'arbre (retour immédiat si le cache est déjà vide) :
  coût au chargement non mesuré séparément (temps de chargement des sondes inchangé dans le bruit, 70-75 s).
- `suivi_lancer` : formes et os mis en cache sur signaux (child_order_changed, PhysicalBone3D entrant/sortant) ; non testé en jeu ici.
- Le coût O(N) C++ (copie + ensemble d'exclusion par requête) reste ; le calque dédié reste la correction de fond, à faire avec une
  campagne de gameplay (§2). Le gain mesuré (−7 à −16 % par pas) ne règle pas l'échelle : move_and_slide en foule et le plafond
  de 8 pas dominent (§3.1), à traiter avec le gel par distance (lot G).
- Diffs localisés : draugr.gd touché aux l.25 et 466-469 seulement (pas de recouvrement avec les lots G / D vers 591-600).
- Mesures sur machine partagée, une passe : chiffres relatifs, pas absolus.


## ÉTAT À LA PAUSE (2026-12-03)

**Fait** — liste ciblée lancée sur b583333d (code corrigé), un Godot à la fois, délai 600 s ; résultats dans
`technical_audit/mesures_lotR/tests_cibles_apres_resume.txt` (journaux complets : `/tmp/lotR/tests_apres_v2/`).
- 25 tests lancés sur 35 : 23 OK, dont les 4 de suivi_lancer : OK test_exclusions_rayons, arc_joueur, archer, magie, effets_magie,
  articulations_magie, gestes_magie, sons_magie, pixel_fx_magie, **impacts_lances, lancer_double**, projectiles_plantes,
  **releve_sol**, degats_projection, degats_ragdoll, degats_sanctuaire (523 s), ragdoll, ragdoll_esprit, mort_ragdoll,
  **telekinesie**, sorts_charges, sorts_esprit, draugr. 0 SCRIPT ERROR partout.
- 2 ÉCHECS, critères d'animation sans erreur de script, **pas encore vérifiés sur la base 77cab59d** :
  - test_combat_epee : « coup 3 : le tranchant mène (fil moyen 31° ≥ 70) » ;
  - test_coups_tps : « torche levée pendant les coups (la main gauche ne retombe pas) ».
- Erreurs moteur hors EOS à comparer à la base : arc_joueur 12 × `!is_inside_tree()` (Transform3D), archer 2,
  degats_sanctuaire 2, mort_ragdoll 2, telekinesie 2.

**Reste**
1. Les 10 tests non lancés : test_draugr_zombie (interrompu par la pause), camera_corps, sang_v2, sang_v3, critters, betes_quat,
   mage_ia, troll_ia, crime, patrouille.
2. Relancer sur la base 77cab59d test_combat_epee, test_coups_tps et les 5 tests à erreurs moteur (dans ce worktree :
   `git checkout --detach 77cab59d`, lancer, puis `git checkout audit/lot_R_acteurs`).
3. Compléter §4 avec les résultats, commiter, rapport au coordinateur.

**Prochaine commande** (depuis `/mnt/c/Users/lopezk19/Jeux/nordique_lotR`, aucun autre Godot de ce lot ne doit tourner) :
`LISTE="test_draugr_zombie test_camera_corps test_sang_v2 test_sang_v3 test_critters test_betes_quat test_mage_ia test_troll_ia test_crime test_patrouille" DELAI=600 bash technical_audit/mesures_lotR/tests_cibles.sh apres_v3`
(en cas de dépassement dû à la charge, relancer le test seul avec `DELAI=900`).
