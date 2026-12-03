# C — Audit MÉMOIRE & GPU (phase 1 : constat, lecture seule) — 2026-12-03

Auteur : auditeur mémoire/GPU. Branche `audit/avant_carte_1203`. **Aucun fichier du jeu modifié, Godot non lancé** (banc de référence en cours).
Toutes les preuves ci-dessous sont des lectures de code (fichier:ligne) ou des chiffres déjà mesurés dans les docs (cités). Ce qui est
une HYPOTHÈSE à confirmer par mesure est marqué **[H]** ; la mesure correspondante est dans le protocole §5.

## 0. Méthode et couverture

- Recherches systématiques sur `scripts/` (452 .gd) : `static var` conteneurs (344 trouvés, tous passés en revue pour la clé et la purge),
  `.new()` de nœuds (AudioStreamPlayer*, OmniLight3D, GPUParticles3D, Decal, MultiMeshInstance3D), `instantiate()`, `queue_free/free`,
  `create_tween/create_timer`, `ShaderMaterial.new` (165), `StandardMaterial3D.new` (52), `.duplicate()` de matériaux (31), `Palette.suivre`
  (45), `ImageTexture.create_from_image` (139), `Image.create*` (197), `visibility_range_end` (45), constantes de plafond `MAX_*` (≈ 60).
- Lus en détail : butin.gd, butin_tables.gd, sons.gd, palette.gd, textures_bati.gd, interieur.gd (chargement paresseux), interieurs.gd,
  env/env_maison.gd, neige.gd, fx/pixel_fx_neige.gd, effets_sol.gd, projectile.gd (cycle de vie), combat/demembrement.gd, decapitation,
  reseau/{replicateur, combat_coop, reseau_sol, reseau_projectiles, pvp_coop, avatars_coop}.gd, monde.gd (_environnement, _lune,
  _sous_terre, _neige, _exit_tree), jeu.gd (relance de processus, sortie directe), tertre.gd/grotte_acces.gd (construction en fil),
  arriere_plan.gd, ps1.gdshader (boucles et lectures), project.godot, les 628 `.glb.import` et 488 `.png.import`.
- Docs relues : OPTI_2026-11-20_{effets_lumieres, gpu_rendu, appels_dessin}, BANC_PERF, PERF_2026-10-26 (seuls chiffres mémoire existants).

## 1. Ce qui est BIEN (à ne pas casser)

- Effets bornés et recyclés : PixelFx pool `MAX_ACTIFS 32` (fx/pixel_fx.gd:26, `_libres`/`_en_cours`), magie `MAX_PARTICULES 3000/4500`,
  `MAX_EMETTEURS 64/110`, `MAX_LUMIERES 4`, `MAX_PROJECTILES 24` (magie/gestion_magie.gd:124-135), sang `MAX_TRACES 48`, gouttes 48,
  plaies 6/corps, têtes `MAX_TETES 6` (decapitation.gd:13,130-133), éclats de casse `MAX_ECLATS 64`, glace `MAX_BLOCS 10`, liquides
  (flaques 24, taches 48…), sons de magie en voix fixes (sons_magie.gd:355-370), sons d'impact plafonnés par image (retour_impact.gd).
- Giclées de sang libérées par minuteur en plus de `finished` (b55a1626 : 101 giclées orphelines → 0).
- Seul vrai **streaming** du jeu : contenu des intérieurs construit < 24 m, libéré > 42 m, libération étalée (interieur.gd:36-41, 281-310).
- Végétation en MultiMesh par cellule de 20 m avec portée (instanciation.gd:8,37-46) ; pluie : impacts et brume en MultiMesh anneau.
- Une seule lumière à ombres dehors (lune/soleil, monde.gd:646-649, 2 découpes, 62 m) ; torches sans ombre ; ombre du feu intérieur
  seulement avec `--ombre-feu` (interieurs.gd:1316-1328) ; neige `cast_shadow OFF`.
- LOD auto activé sur 624/628 glb (`meshes/generate_lods=true`), ombres de maillage générées (628/628).
- Occlusion culling (ArrayOccluder3D) allumée seulement caméra dedans (mesuré rentable dedans, coûteux dehors : OPTI appels_dessin).
- Réplicateur : se purge des nœuds libérés (replicateur.gd:89-91) ; anneau anti-doublon borné `MAX_VUS 256` (reseau_sol.gd:14,66-70).

## 2. Constats MÉMOIRE

Format : `ID | P | fichier:ligne | cause | conséquence (aujourd'hui → 1 km² / 5 km² ; contenu ×2 ×5 ×10 ×20) | correction sans perte visuelle | preuve`.
Classe : **K** coût constant, **L** linéaire en contenu/surface/temps, **S** pire que linéaire.

**C-01 | P1 | K | scripts/jeu.gd:341-370, scripts/monde.gd:1551-1566, scripts/palette.gd:288-290**
- Cause : ~150 caches `static var` gardent des ressources de rendu (ShaderMaterial, ArrayMesh, ImageTexture, PackedScene, AnimationLibrary :
  GuerrierNordique._mats, CachePersos._scenes/_bibs, Sang._mats, PixelFx._planches, PropsQuaternius._mods, ArmureVisible._mats…). À la
  fermeture du monde, `_exit_tree` n'en vide que 5 (Palette, TexturesBati, Humain, Sons + rappels réseau). Le commentaire de Palette.vider
  le dit : « les ressources gardées dans des variables statiques seraient sinon libérées après l'arrêt du moteur de rendu (plantage à la fermeture) ».
- Conséquence : (1) le jeu exporté plante à la sortie (0xC0000374 corruption du tas / 0xC0000005, jeu.gd:363-367) → masqué par `sortie_directe()`
  (fin du processus sans nettoyage) ; (2) recréer le monde dans le même processus plante (jeu.gd:341-342) → TOUTE nouvelle partie / chargement /
  retour au titre relance le processus (≈ 10-13 s de chargement complet à chaque fois). Contraire au §14 (« ne pas masquer »). Indépendant de la carte,
  mais chaque nouveau système avec cache statique aggrave le risque.
- Correction : registre central `CachesStatiques.vider_tout()` appelé dans `Monde._exit_tree` et `NOTIFICATION_WM_CLOSE_REQUEST`, chaque script à
  cache s'y inscrivant (ou un `vider()` par classe, il en existe déjà 38 non appelés). Aucun effet visuel. Puis vérifier sortie propre en debug
  (« ObjectDB instances leaked at exit » = 0) avant de réactiver la sortie normale en release.
- Preuve : lecture (jeu.gd:341-370 : commentaires datés du 2026-10-26 ; monde.gd:1558-1566) ; **[H]** que les caches statiques sont LA cause : à
  confirmer (protocole §5.4).

**C-02 | P1 | L (kills × temps, persiste dans la sauvegarde) | scripts/butin.gd:96-97,164-178,186-189 ; scripts/butin_tables.gd:318-322,341-346**
- Cause : un cadavre non fouillé n'est JAMAIS retiré. Au-delà de `max_cadavres = 10` par zone, le ragdoll est remplacé par une dépouille statique
  (squelette posé + maillages + arme au sol, `modele_depouille`) qui reste jusqu'à la fouille ; la position et le modèle sont écrits dans
  `ButinTables.corps` → sauvegarde → reposés au chargement (`Butin.restaurer`).
- Conséquence : coût en nœuds, maillages skinnés, appels de dessin et ombres proportionnel au nombre d'ennemis tués non fouillés, sans borne ni
  durée. Aujourd'hui peu d'ennemis ; carte 1 km² avec réapparition / contenu ×5-×20 = centaines de dépouilles (chaque perso ≈ 8-48 GI d'après
  OPTI appels_dessin) et sauvegarde qui grossit. Cycle « 50 ennemis » ×10 sans fouiller = jusqu'à 500 dépouilles.
- Correction : plafond global + par zone de dépouilles visibles (ex. 30) ; au-delà, la plus ancienne devient un simple sac « Dépouille »
  (1 maillage, même invite de fouille, même contenu) ou disparaît après N jours de jeu hors champ (comme Skyrim) ; contenu gardé dans
  `ButinTables.restes`. Les dépouilles récentes et proches restent identiques à l'image.
- Preuve : lecture. Mesure : §5.1 (compter `corps_butin`, `ButinTables.corps.size()`).

**C-03 | P2 | L (permanent, par matériau enregistré) | scripts/palette.gd:24,221-224 (45 appelants `Palette.suivre`)**
- Cause : `Palette.materiaux: Array[ShaderMaterial]` garde une référence FORTE à chaque matériau inscrit, jamais retirée (seulement `clear()` à la
  fermeture du monde). Les matériaux créés pour une instance (dupliqués par PNJ : allure_pnj.gd:207-209 `_etoffe`, realisme_pnj.gd:140-148
  `_regler` par surface, col_pnj.gd:98-103 par collet, objets_quat.gd:66-68…) ne sont donc jamais libérés, même quand leur nœud l'est ; la
  bascule ps1 parcourt toute la liste.
- Conséquence : aujourd'hui borné (persos créés au chargement) **[H]** ; dès qu'il y aura des PNJ/ennemis qui apparaissent et disparaissent
  (streaming de la carte 1 km², réapparition), fuite de RID matériau + uniformes à chaque apparition → croissance linéaire avec le temps de jeu.
- Correction : `Array[WeakRef]` (purgé au parcours) ou retrait dans `NOTIFICATION_PREDELETE` du propriétaire ; mieux : réglage ps1 en
  `global uniform` (déjà utilisé pour d'autres réglages) → plus aucun registre. Aucun effet visuel.
- Preuve : lecture ; mesure §5.1/§5.2 (`Palette.materiaux.size()` avant/après cycles).

**C-04 | P2 | L (temps de jeu) | scripts/combat/elements.gd:48,110,213**
- Cause : `Elements.journal` (réactions et combos élémentaires) : `append` à chaque réaction, jamais vidé hors tests (outils/test_magie.gd:60).
  Chaque entrée garde aussi le nœud cible (référence pendante après libération).
- Conséquence : petite fuite continue (quelques centaines d'octets par réaction) ; 8 h de combat magique = dizaines de milliers d'entrées.
  Bornée par la session car le processus est relancé à chaque partie (C-01).
- Correction : anneau de 200 comme `ArretTemps.journal` (arret_temps.gd:121-123), ou journal seulement en mode outil.
- Preuve : lecture (`grep Elements.journal` : seul consommateur = test).

**C-05 | P2 | L (temps × joueurs distants) | scripts/reseau/reseau_sol.gd:23,112 ; combat_coop.gd:32 ; reseau_projectiles.gd:56 ; pvp_coop.gd:39**
- Cause : journaux statiques de diagnostic réseau remplis à chaque évènement (pas, sauts, atterrissages, jets des joueurs distants ; coups,
  sorts, soins, pièges), vidés seulement par `reinitialiser()` qui n'est appelé par AUCUN script du jeu (seulement outils/test_lieux.gd).
- Conséquence : ReseauSol seul ≈ 2 pas/s par joueur distant → 3 invités × 8 h ≈ 170 000 dictionnaires (≈ 50 Mo **[H]**) chez chaque machine ;
  la session longue 4 h/8 h du §11 la fera apparaître. Plus d'ennemis/sorts (×5-×20) = proportionnel.
- Correction : anneau borné (512) ou journal activé seulement en mode outil ; appeler les `reinitialiser()` à l'arrivée/départ d'une session.
- Preuve : lecture ; mesure §5.5 (session_longue avec MEMORY_STATIC dans les lignes ETAT).

**C-06 | P2 | L (contenu × surface ; tout résident) | scripts/tertre.gd:216-240 ; scripts/grotte_acces.gd:112-135,700-728 ; monde.gd:1208-1227**
- Cause : crypte, donjon, entrée de grotte et grotte sont construits une fois (en fil) et restent dans la scène pour toute la partie
  (téléportation y = −140 / −182) ; seuls les intérieurs sont libérés à distance.
- Conséquence : aujourd'hui ~12 000-12 800 nœuds, 532-551 Mo statique, 759-769 Mo vidéo (PERF_2026-10-26:85). Entrées/sorties ×50 ne fuient
  pas (rien n'est reconstruit) mais chaque donjon ajouté reste résident : 10 donjons = ×10 de leur part de RAM/VRAM/collisions, même à 1 km de là.
- Correction : appliquer le modèle `Interieur.paresseux` aux donjons (coque + porte permanentes, contenu construit au portail, libéré
  N minutes après la sortie), états persistants déjà sérialisés (cassables, morts).
- Preuve : lecture ; part exacte des donjons à mesurer (§5.2 : OBJECT_NODE_COUNT et VIDEO_MEM avec/sans `--sans-grotte` si l'option existe, sinon
  comptage par sous-arbre).

**C-07 | P2 | L (surface) puis rédhibitoire | scripts/sol.gd:10-11,61-64,127-140 ; shaders/ps1.gdshader:27-35,389-432 ; couche_neige.gd:27-28**
- Cause : textures « monde entier » à résolution fixe : carte de sol 960² RGBA8 (0,25 m/texel, 3,7 Mo, + même image en `carte_relief`),
  empreintes `sol_traces` R8 à 32 texels/m sur la zone témoin (62×68 m → 1 984×2 176 = 4,3 Mo), `relief_hauteurs` 121² figé.
- Conséquence : 1 km² à densité égale : carte de sol 4 000² = 64 Mo, empreintes 32 000² = 1 Go (impossible) ; 5 km² : 8 944² = 320 Mo de carte
  de sol. Linéaire en surface mais hors budget iGPU dès 1 km².
- Correction : tuiles (déjà prévu P3-P9 de l'audit 11-04 : « sol en tuiles 256² ») chargées autour du joueur, empreintes en anneau glissant
  (ex. 64×64 m autour du joueur, comme `effets_sol` 20 m). Même rendu de près.
- Preuve : lecture + calcul.

**C-08 | P2 | K (par effet au sol actif) | scripts/effets_sol.gd:16,131-132,214-218**
- Cause : pendant un effet au sol (feu, glace, pas), `_envoyer()` jusqu'à 20 fois/s : `to_byte_array()` alloue 1,6 Mo (RGBAF 320²) + 0,8 Mo
  (RGF) puis `Image.set_data` + `ImageTexture.update` (téléversement complet).
- Conséquence : ≈ 48 Mo/s d'allocations + téléversements en combat magique (saccades possibles **[H]**, pas une fuite). Indépendant de la carte.
- Correction : garder `PackedByteArray` persistants (écriture en place, pas de `to_byte_array()`), `RenderingServer.texture_2d_update` d'un
  rectangle sale, ou format demi-flottant RGBAH (moitié des octets). Rendu identique.
- Preuve : lecture ; mesure §5.1 (MEMORY_STATIC max − min pendant un combat de feu).

**C-09 | P3 | L (instances touchées) | scripts/fx/pixel_fx_v4.gd:107 (`_dernier[id]`), magie/foudre_v2.gd:471 (`_os_cache[id squelette]`), surface_corps.gd:170-172**
- Cause : dictionnaires statiques indexés par id d'instance (corps, squelette), jamais purgés.
- Conséquence : quelques dizaines d'octets par ennemi touché / foudroyé ; négligeable aujourd'hui, notable à ×20 sur 8 h. Bornés par la session.
- Correction : purge périodique des ids invalides (`is_instance_id_valid`) ou méta sur le nœud.

**C-10 | P3 | K | scripts/sons.gd:54-86, combat/retour_impact.gd:280-295**
- Cause : un AudioStreamPlayer(3D) créé par son, libéré sur `finished` seulement ; pas de plafond global de polyphonie hors impacts.
  Un flux en boucle ou un nœud gelé (process désactivé) garde son lecteur.
- Conséquence : rotation de nœuds (création/libération par pas, porte, pièce) ; pas de fuite démontrée. ×20 ennemis = beaucoup de pas.
- Correction : petit pool de lecteurs 3D (16-32) comme SonsMagie ; minuteur de secours `stream.get_length()+0,5 s`.

**C-11 | P2 | K (VRAM/RAM) | assets/modeles/humains/*.png.import (10 textures 2048² sans compression, mipmaps), assets/fx/pixelfx/comete_ombre.png (2205×1989)**
- Cause : 396/488 textures importées sans compression (`compress/mode=0`) ; les personnages Quaternius/Superhero (homme_vetu, femme_vetue,
  cheveux) importent BaseColor + Normal + Roughness 2048² (22 Mo chacune avec mipmaps) alors que le rendu est 480×270 avec le shader ps1
  qui ne lit que `tex_base` (ps1.gdshader:8-9). Les matériaux glTF d'origine chargent quand même leurs textures **[H]**.
- Conséquence : somme théorique de toutes les textures ≈ 1,45 Go (calcul sur les en-têtes PNG) ; la part chargée n'est pas connue
  (VRAM mesurée 759-769 Mo en octobre). Coût constant, mais l'iGPU partage la RAM système (16 Go visés).
- Correction : réimporter ces textures en `process/size_limit=512` (le tramage PS1 à 480×270 ne voit pas la différence, à vérifier sur
  planche) et ne pas importer Normal/Roughness non lues (option d'import « materials » des glb ou textures retirées). Garder le filtre
  nearest ; pas de compression VRAM sur le pixel art si elle bave (à juger sur planche).
- Preuve : calcul sur fichiers (script Python d'en-têtes) ; part réelle : §5.3 (RENDER_TEXTURE_MEM_USED + liste des textures chargées).

**C-12 | P1 (méthode) | — | scripts/jeu.gd:30-37 ; env/env_maison.gd:64-71 ; fx/pixel_critters.gd:87 ; meteo/meteo.gd:104 ; magie/couche_magie.gd:65-80 ; graphismes.gd:30-37**
- Cause : `Jeu.mode_outil()` est vrai dès qu'un argument utilisateur est présent (sauf 6 listés). Tous les outils de mesure (banc_fps, banc_perf,
  audit_mesure_lieu, audit_appels, mesure_pics) passent des arguments → **EnvMaison (activé par défaut depuis le 2026-12-01 : 4 200 flocons +
  860 rideaux + 1 000 bouffées + nuée de chauves-souris), la météo dynamique, les petites bêtes, le détail/style des sorts choisis par le joueur,
  la vsync et la limite d'images sont TOUS coupés pendant les mesures**.
- Conséquence : aucun chiffre de perf ou de mémoire existant ne correspond à la configuration réelle du joueur ; toutes les mesures FPS datent du
  2026-11-20, avant EnvMaison. Le banc de référence en cours mesure donc aussi la config « outil » (à signaler dans PERFORMANCE_BENCHMARKS).
- Correction (outil, pas jeu) : option `--config-joueur` qui rend `mode_outil()` faux pour ces systèmes (ou forcer `--env-maison --critters
  --meteo=neige`) ; mesurer les deux configurations.
- Preuve : lecture.

## 3. Constats GPU

**C-13 | P1 | L (densité de casters) | scripts/monde.gd:646-649 ; docs/OPTI_2026-11-20_gpu_rendu.md**
- Cause : ombres de la lune/soleil (2 découpes, 62 m) : place 12 h = 649 projeteurs, 644 k triangles d'ombre ; couper les ombres = −8,6 ms GPU
  sur 13,2-14,8 ms (≈ 60 % du GPU de la place) ; gardes 114 maillages projeteurs (chaque pièce d'armure), maillages fusionnés de 92-145 m dessinés
  entiers dans les deux découpes.
- Conséquence : place à 68-76 FPS de plafond GPU aujourd'hui (Iris Xe). Contenu ×2 dans un village (PNJ, bâti, mobilier) ≈ +5-8 ms d'ombres
  → GPU > 16,7 ms : le GPU devient le goulot avant le CPU. Linéaire en densité locale, pas en surface (portée 62 m).
- Correction sans perte visible : une ombre par perso (pièces d'armure intérieures `cast_shadow OFF`, ou maillage d'ombre fusionné par perso) ;
  ombres des petits accessoires coupées (ferrures, bouts de rondins) ; maillages d'ombre simplifiés (`shadow_mesh` des glb déjà générés : vérifier
  qu'ils sont utilisés pour les maillages fusionnés par code) ; `visibility_range_end` d'ombre (GeometryInstance3D.visibility_range + casters
  seuls) pour les PNJ > 30 m. Chaque essai jugé sur planche zoom ×2 (méthode OPTI 11-20).
- Preuve : mesures OPTI 11-20 (A/B entrelacés).

**C-14 | P1 | L (persos) | docs/OPTI_2026-11-20_appels_dessin.md ; scripts/rpg/armure_visible.gd:568-570**
- Cause : personnages ≈ 45 % des appels de dessin de la place (garde 40-48 GI, villageois 8-9 GI ; ~450 k des 870 k primitives visibles) ;
  le LOD automatique des armures est neutralisé (`lod_bias = 64`) parce qu'il « mangeait les silhouettes » en 480×270.
- Conséquence : coût linéaire en nombre de persos visibles ; « combat 50 ennemis » = 50 × (8 à 48) GI + leurs ombres ; contenu ×5 de PNJ au
  village = place à > 1 500 appels **[H]**.
- Correction : fusion des pièces d'armure par matière à l'équipement (même principe que la torche e65cb7e0 : −13 % d'appels, image identique) ;
  LOD par distance au lieu du biais global (lod_bias 64 de près, 1-4 au-delà de 25 m) jugé sur planche ; `visibility_range` sur les pièces
  fines (boucles, rivets) > 20 m.
- Preuve : mesures OPTI 11-20 + lecture.

**C-15 | P1 (agrandissement) | L (lumières par morceau) | rendu Mobile (8 lumières omni/spot par objet) ; terrain en morceaux de 60 m (monde.gd:668-736)**
- Cause : en rendu Mobile, un maillage ne reçoit que 8 lumières omni + 8 spot. Le terrain (morceaux 60 m), les maillages fusionnés du village
  (jusqu'à 145 m) et les cellules MultiMesh reçoivent toutes les lumières qui les touchent ; les lumières des intérieurs n'ont pas de masque de
  calques et éclairent le dehors à travers les murs (OPTI effets_lumieres) ; projectiles de givre avec lumière (projectile.gd:202-207) non
  plafonnés, contrairement aux lumières de sorts (MAX_LUMIERES 4).
- Conséquence : aujourd'hui place la nuit = 9 lumières dans le champ, déjà à la limite. Village ×2, plus de torches/feux, 1 km² avec plusieurs
  villages = lumières qui disparaissent / clignotent sur le sol et le bâti (déjà constaté : Terrain3D a perdu l'éclairage torche/feu, rapport A).
- Correction : découper les maillages fusionnés par quartier de ≤ 32 m (déjà mesuré neutre en GPU, OPTI appels_dessin) pour répartir les lumières ;
  `light_cull_mask` des lumières d'intérieur sur un calque intérieur (+ lueur extérieure dédiée si on veut garder la lueur aux fenêtres) ;
  plafond de lumières de projectiles (les 4 plus proches). Outil de contrôle : compte de lumières par GI > 8 (§5.6).
- Preuve : doc OPTI + lecture ; comptage à faire.

**C-16 | P2 | K | scripts/env/env_maison.gd:19,76-99 ; fx/pixel_fx_neige.gd:11-21 ; neige.gd:9 ; monde.gd:1461-1469**
- Cause : jusqu'à 3 systèmes de neige coexistent : neige PixelFx 8 000 allouées (ou neige du jeu 5 000), plus EnvMaison 4 200 + 860 + 1 000
  (ancienne neige seulement `emitting=false`, env_maison.gd:173-174). `amount_ratio` ne réduit pas le nombre d'instances dessinées
  (particules inactives réduites à zéro mais traitées) **[H]**. `visibility_aabb` de 140×80×140 m.
- Conséquence : ≈ 11-14 k particules par image en permanence dehors ; coût jamais mesuré dans la config par défaut (C-12). Micro-banc 11-20 :
  5 000 flocons ≈ 0,1 ms hors ombres → ordre de grandeur 0,3-0,5 ms **[H]**.
- Correction : libérer (et pas seulement éteindre) l'ancienne neige quand EnvMaison est actif ; allouer `amount` selon la qualité au lieu de
  8 000 + ratio. Visuel identique.
- Preuve : lecture ; mesure §5.6 (audit_effets `--series=base;neige;…` avec `--env-maison`).

**C-17 | P2 | L (surface) | scripts/arriere_plan.gd:36-37,162,169**
- Cause : anneau de fond 150-2 500 m centré sur (0,0), `custom_aabb` géante + `extra_cull_margin 16384` → jamais coupé (dessiné entier,
  5 200 sapins peints + montagnes, ~37 k quads 512×72) ; caché seulement sous terre.
- Conséquence : coût constant aujourd'hui ; à 1 km² l'anneau intérieur (150 m) traverse la zone jouable → doit suivre le joueur ou être repoussé
  (R_MIN > demi-côté + 90 m).
- Correction : anneau recentré par paliers sur le joueur (déplacement invisible au-delà du brouillard), découpe en secteurs pour le frustum.

**C-18 | P2 | L (surface) | terrain (monde.gd:668-736), végétation (instanciation.gd), rochers**
- Cause : tout le terrain (16 morceaux SurfaceTool, 16 trimesh) et toute la végétation sont construits au démarrage, sans LOD ni déchargement ;
  les ArrayMesh générés par code n'ont jamais de LOD (aucun `generate_lod` / ImporterMesh dans scripts/).
- Conséquence : 1 km² ≈ ×17 la surface : ≈ 280 morceaux + 280 trimesh, ≈ 26 000 arbres en ≈ 2 500 cellules MultiMesh (× maillages par essence,
  × ombre) résidents ; 5 km² ≈ ×87. Frustum + portée limitent le GPU, pas la RAM/VRAM ni le nombre de nœuds (OBJECT_NODE_COUNT).
- Correction : morceaux de 80 m à 2 LOD streamés (architecture P3-P9 de l'audit 11-04), cellules de végétation chargées/déchargées avec les morceaux.

**C-19 | P3 | K | scripts/magie/runes_orbite.gd (39 quads séparés), objet_monde.gd:375-395 (matériau et primitives neufs par objet posé : tome, pain, viande)**
- Petits surcoûts d'appels / de matériaux uniques ; MultiMesh ou matériaux par teinte en cache. Gains < 0,1 ms.

**C-20 | P3 | K | shaders/ps1.gdshader:170-195,560-760**
- Le shader commun du sol fait un voronoï 3×3, plusieurs fbm et ≈ 15-20 lectures de textures par fragment dans la branche sol v2 ; pas de
  `discard` hors `RELIEF_COUCHE` (garde-fou test_shaders_sans_discard). Le GPU n'étant pas le goulot dehors (CPU), aucune action ; à surveiller
  si l'iGPU visé devient la limite (place). Rien à changer sans mesure.

## 4. Synthèse par classe de coût

| Classe | Constats |
|---|---|
| Coût constant | C-01 (plantage de sortie / relance de processus), C-08, C-10, C-11, C-16, C-19, C-20 |
| Linéaire en contenu / temps | C-02 (dépouilles, sauvegarde), C-03, C-04, C-05, C-09, C-13, C-14, C-15 |
| Linéaire en surface (rédhibitoire à 1-5 km² sans streaming) | C-06, C-07, C-17, C-18 |
| Pire que linéaire | aucun démontré dans le domaine mémoire/GPU ; à surveiller : C-15 (lumières par objet : dégradation brutale au-delà de 8, non progressive) et Replicateur O(entités × pairs) (domaine réseau) |

## 5. Protocole de mesure de la phase 4 (automatisable)

### 5.0 Grandeurs relevées (toutes les 1 s, et à chaque fin de phase) — CSV
`t, phase, cycle, MEMORY_STATIC, MEMORY_STATIC_MAX, RENDER_VIDEO_MEM_USED, RENDER_TEXTURE_MEM_USED, RENDER_BUFFER_MEM_USED, OBJECT_COUNT,
OBJECT_RESOURCE_COUNT, OBJECT_NODE_COUNT, OBJECT_ORPHAN_NODE_COUNT, RENDER_TOTAL_DRAW_CALLS_IN_FRAME, RENDER_TOTAL_PRIMITIVES_IN_FRAME,
PHYSICS_3D_ACTIVE_OBJECTS` + compteurs propres : `Palette.materiaux.size()`, `Elements.journal.size()`, `ReseauSol.journal.size()`,
`ButinTables.corps.size()`, `get_nodes_in_group("corps_butin").size()`, `Butin.nb_cadavres_suivis()`, nombre de GPUParticles3D /
AudioStreamPlayer3D / OmniLight3D / RigidBody3D dans l'arbre (comme le BILAN de outils/repro_crypte_combat.gd:267), dt (FPS) med/p99.
Avant chaque relevé « fin de cycle » : attendre 3 s + 2 images (queue_free différés), puis `Node.print_orphan_nodes()` en build debug.

### 5.1 Cycle combat « 50 ennemis → mort → nettoyage » (×12 : 2 de chauffe + 10 mesurés)
- Script à écrire : `outils/audit_memoire_cycles.gd` (extends SceneTree, même amorce que repro_crypte_combat.gd / audit_mesure_lieu.gd :
  `scenes/foret_test.tscn`, `--nouvelle`, fenêtre hors écran via godot_slot.sh pour la VRAM réelle ; une passe headless pour la RAM seule).
- Cycle : `monde.creer_ennemi()` (monde.gd:1337) × 50 en anneau dans une clairière (types mêlés : guerrier, archer, mage, draugr, squelette),
  réveillés ; 20 s de combat avec sorts 1-2-3 en rotation (comme `audit_mesure_lieu --lieu=combat`) et flèches ; mort de tous (dégâts directs,
  mode `--direct` de repro_crypte_combat) ; variante A : fouille de tous les corps (fenêtre de butin vidée par code) ; variante B : aucun corps
  fouillé (mesure C-02) ; 10 s d'attente.
- Critères d'échec (variante A) : `OBJECT_ORPHAN_NODE_COUNT > 0` en fin de cycle ; `OBJECT_NODE_COUNT` de fin de cycle k (k = 3..12) > fin du
  cycle 2 + 1 % ; `MEMORY_STATIC` fin de cycle 12 > fin de cycle 2 + 3 % OU pente de régression > 0,3 %/cycle ; `RENDER_VIDEO_MEM_USED` > +2 % ;
  `Palette.materiaux.size()` qui augmente après le cycle 2 ; GPUParticles3D/AudioStreamPlayer3D/OmniLight3D revenus au niveau d'avant combat.
  Variante B : documenter la pente (nœuds, appels de dessin, ombres par dépouille) — échec si aucune borne n'apparaît.

### 5.2 Entrées/sorties crypte et grotte ×50 ; intérieurs ×50
- Par les vrais chemins (`tertre._passer(true/false)`, `grotte_acces._passer`, tertre.gd:1082, grotte_acces.gd:763 ; fondu attendu), 10 s
  dedans, 10 s dehors. Intérieurs : téléportation alternée à 10 m (construit) et à 60 m (libéré, interieur.gd:281) de chaque bâtiment
  enterable, 50 allers-retours, attendre `fin_chargement` / la fin des tâches `_a_poser`.
- Critères : mêmes seuils que 5.1 (après 5 cycles de chauffe) ; en plus pour les intérieurs : `OBJECT_RESOURCE_COUNT` stable ± 0,5 % (les
  matériaux par reconstruction : flammes interieurs.gd:1223, rais :1294 doivent être libérés) ; aucune image > 100 ms à la libération.
- Mesure de la part résidente des donjons (C-06) : différence de nœuds / VRAM entre monde chargé et monde avec donjon libéré (via l'outil).

### 5.3 VRAM détaillée (une fois, en fenêtre)
- `RenderingServer.get_rendering_info(RENDERING_INFO_TEXTURE_MEM_USED / BUFFER_MEM_USED / VIDEO_MEM_USED)` + inventaire des textures chargées :
  parcourir les ressources en cache (`ResourceLoader` / matériaux des GI de l'arbre, `get_rid` → `RenderingServer.texture_get_rd_texture` non
  nécessaire : taille × format suffit) → tableau « texture, taille, format, mipmaps, octets, utilisée par le shader ps1 oui/non ». Valide C-11.

### 5.4 Nouvelle partie / chargement ×20 et sortie propre (processus relancés : C-01)
- 20 lancements alternés `--nouvelle` / chargement de `sauvegarde_test.json` (jamais `sauvegarde.json`) par banc_fps (`--banc-fps=temoin,12,20`)
  en exe ET éditeur : `chargement_ms`, MEMORY_STATIC et VIDEO_MEM au monde prêt, taille du fichier de sauvegarde après 60 s.
  Échec : dispersion > 5 % ou tendance croissante sur 20 ; un seul plantage = échec.
- Sortie propre : build debug, `--verbose`, quitter normalement après chargement → compter « ObjectDB instances leaked at exit » et
  « RID allocations of type … were leaked » (attendu aujourd'hui : non nul **[H]**) ; puis même test avec un `vider_tout()` expérimental (branche
  d'essai) pour confirmer la cause. Critère final : 0 fuite, code de sortie 0 sans `sortie_directe()`.

### 5.5 Stabilité longue (mémoire dans le temps)
- Solo : exe en config JOUEUR (C-12 : `--env-maison --critters --meteo=neige`) 30 min / 1 h / 4 h, parcours scripté en boucle (feu → place →
  crypte → grotte → forêt, combat de 6 toutes les 10 min) ; relevé §5.0 chaque minute. Critère : après 10 min, pente MEMORY_STATIC < 1 Mo/10 min et
  VIDEO_MEM plate ; OBJECT_NODE_COUNT revenant au même niveau à chaque passage au même lieu (± 1 %).
- Coop : `outils/session_longue.sh --invites=3` (existe, lignes ETAT toutes les 5 s avec mémoire) étendu à 1 h/4 h ; ajouter `ReseauSol.journal.size()`
  à la ligne ETAT. Critère : croissance < 5 Mo/h par machine.

### 5.6 GPU
- Config outil ET config joueur pour chaque lieu de banc_perf (témoin, place, forêt, grotte, crypte, combat) jour/nuit : `banc_fps` (FPS moy,
  1 % bas, gpu_med/p95, appels, prims). Écart = coût réel d'EnvMaison/météo/critters.
- `outils/audit_effets.gd --series="base;neige;particules;lumieres;base"` avec `--env-maison` (C-16) ; `outils/audit_appels.gd --lieu=place` pour
  l'inventaire par groupe (persos, ombres) avant/après lots C-13/C-14.
- Lumières par objet (C-15) : petit script qui, pour chaque GI visible, compte les OmniLight/SpotLight visibles dont la sphère touche son AABB ;
  sortie « GI, nb lumières, > 8 ? » à la place 21 h, et dans une scène de test avec village ×2 (copie décalée des gardes/torches, SANS agrandir la carte).
- Montée en charge contenu ×1/×2/×5/×10 (scène de test isolée, §8 de la consigne) : N gardes + N villageois + N dépouilles dans la place ;
  relever appels, primitives (visibles + ombre), gpu_med, VIDEO_MEM. Critère : identifier N où gpu_med > 16,7 ms sur l'Iris Xe.
- Toutes les mesures GPU : `autres_godot_max` = 0 exigé pour conclure (règle BANC_PERF) ; sinon « non concluant ».

## 6. Notes provisoires

**Gestion mémoire : 52/100.**
Points forts réels : effets plafonnés et recyclés presque partout, giclées corrigées, intérieurs en chargement paresseux propre, caches
statiques le plus souvent indexés par des clés finies (assets), fils de construction attendus en `_exit_tree`. Mais : le moteur plante à la
sortie et à la recréation du monde à cause (vraisemblablement) des ressources gardées en statique, et c'est contourné (sortie directe, relance
de processus) au lieu d'être réglé (C-01) ; dépouilles non fouillées sans borne et persistées (C-02) ; registres/journaux statiques qui ne se
vident jamais (C-03 à C-05) ; tout le monde (terrain, végétation, donjons) résident sans streaming, textures monde entier à résolution fixe
(C-06, C-07, C-18) ; aucune mesure mémoire depuis le 2026-10-26 et jamais dans la config réelle (C-12). Aucun test de cycle répété n'existe.

**Performances GPU : 58/100.**
Le GPU n'est pas le goulot dehors aujourd'hui (plafond 70-180 FPS selon le lieu contre 30-116 FPS réels, CPU limitant), la DA PS1 à 480×270 est
peu coûteuse, il y a des garde-fous (discard, banc appels/primitives) et des optimisations mesurées à image identique (torche, fissures,
occlusion intérieure, neige sans ombre). Mais la place est déjà à 13-15 ms GPU dont ≈ 60 % d'ombres, les personnages font ≈ 45 % des appels
avec LOD neutralisé, la limite de 8 lumières par objet du rendu Mobile est déjà atteinte la nuit au village, EnvMaison et la météo n'ont jamais
été mesurés, et rien (terrain, végétation, fond, textures de sol) n'est prêt à 1 km² : à contenu ×2 la place passera sous 60 FPS côté GPU sur
l'iGPU visé **[H]**.
