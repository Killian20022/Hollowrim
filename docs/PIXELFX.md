# PixelFX : étude et lecteur (branche fx/pixelfx_etude, 2026-12-01)

Source : https://github.com/patch-gg/pixelfx (licence MIT, commit 5294518 du 2026-11-12, 232 effets en JavaScript). Cloné hors projet
(`/tmp/pixelfx_src`), outil d'export `tools/render.mjs` lu avant lancement (aucune dépendance : seul ffmpeg est appelé, pour les GIF) et lancé avec bun.

## Ce qui est livré (ADDITIF : aucun effet existant modifié)
| Fichier | Rôle |
|---|---|
| `scripts/fx/pixel_fx.gd` (`PixelFx`) | lecteur : planche PNG + JSON Aseprite -> billboard animé, cache, pool, plafonds, passerelle `PixelFx.evenement` |
| `shaders/pixel_fx.gdshaderinc`, `pixel_fx_mix`, `pixel_fx_add` | carré de pixels entiers face caméra, filtre au plus proche, occlusion `magie_occ`, calque de la couche fine |
| `assets/fx/pixelfx/*.png|json` (13 planches) | recolorées avec les rampes de la bible, exportées par `outils/pixelfx/export_game.mjs` + `config.json` |
| `scenes/demo_pixel_fx.tscn`, `scripts/fx/demo_pixel_fx.gd` | galerie AVANT (jeu) / APRES (PixelFX), `--perf`, vidéo |
| `outils/test_pixel_fx.gd` | test headless (planches, convention shader, pool, plafonds, passerelle) |

Régénérer : `bun outils/pixelfx/export_game.mjs <pixelfx_src> outils/pixelfx/config.json assets/fx/pixelfx` puis `--import`.
Le script recadre, ajoute une marge de lueur et retire les pixels sous le seuil d'opacité (`alpha_min`, 0,3 par défaut : pas de halo lissé, la bible interdit les dégradés).

## Conventions respectées
- Additif = `blend_premul_alpha` avec `ALPHA = 0` (jamais blend_add + ALPHA : masse noire) ; mélange = `blend_mix` ; nœud sur `CoucheMagie.CALQUE` (1 pixel de sprite = 1 à 3 pixels écran en couche fine, même carré dans le monde en rétro) puis `ps1_post`.
- Filtre `filter_nearest`, taille d'un pixel de sprite arrondie à l'entier (quarts de pixel en dessous de 1), plafond 70 % de la hauteur d'écran, fondu à moins de 1,6 m de l'œil (`fondu_oeil: false` pour un effet tenu en main).
- Pool : `MAX_ACTIFS` 32, `POOL_GARDE` 16, planches et matériaux en cache ; aucune lumière dynamique. Un objet libéré n'est pas toujours `== null` : `is_instance_valid` partout.

## Brancher sur le réseau (NON fait, à décider)
`reseau_projectiles.gd` (l.390-399, 452, 462) et `lanceur_sorts.gd` (l.314-348) appellent `EffetsMagie.impact(ecole, point, normale, force)`. Pour essayer un effet :
`PixelFx.evenement("impact", s.ecole, point, normale, k)` juste après, côté tous les pairs (aucun état à répliquer : l'effet est local et déterministe par planche).
`export_presets.cfg` : ajouter `assets/fx/pixelfx/*.json` à `include_filter` avant tout export.

## Verdicts
Voir le rapport de session et `Jeux/rendus/pixelfx_2026-12-01/` (planches avant/après, film, mesures).

---

# PixelFX v2 : distance, statuts, neige, eau (branche fx/pixelfx_v2, 2026-12-01)

Base : 79855b16 (sorts déjà en style Pixel) + cherry-pick de 4aaf3d73 (lecteur, planches, shaders, licence MIT). Le premier essai posait les sprites en gros plan
devant la caméra : décevant (anneaux debout, aucune profondeur). v2 ne les met que là où un sprite 2D passe bien : **de loin et de face**, en **statut** sur un ennemi,
et pour le **petit décor**. Tout est derrière `--pixelfx` (ou Options > Affichage > « Effets lointains PixelFX », défaut : coupé) ; `--sans-pixelfx` coupe,
`--sans-pixelfx-neige` garde la neige du jeu avec le reste. Rien n'est supprimé : les effets du jeu restent ceux de près et ceux en main.

| Fichier | Rôle |
|---|---|
| `scripts/fx/pixel_fx_loin.gd` (`PixelFxLoin`) | choix par distance (6 m : jeu seul, 8 m : PixelFX seul, fondu entre), impact / projectile / statut |
| `scripts/magie/effets_magie.gd` | 3 crochets : `impact`, `projectile_visuel`, `statut_cible` (donc sorts du joueur, des ennemis, du réseau) |
| `scripts/fx/pixel_fx.gd` | + `loin` (fondu de distance par sprite), `joue`, `prolonger` ; catalogue + 9 planches |
| `scripts/fx/pixel_fx_plat.gd` + `shaders/pixel_fx_plat.gdshader` | sprite d'eau POSÉ À PLAT sur la surface (le sprite écrasé de PixelFX remis à l'échelle en profondeur) |
| `scripts/fx/pixel_fx_eau.gd` | clapotis lointains sur l'eau libre + gerbe quand un nœud des groupes surveillés tombe à l'eau ; posé par `monde.gd` |
| `scripts/fx/pixel_fx_neige.gd` + `assets/fx/pixelfx/flocons.png` | flocons de `weather/snow` (atlas 9x9 extrait par `outils/pixelfx/glyphes_neige.mjs`) à la place de `Neige` |
| `outils/pixelfx/config_v2.json` + `export_game.mjs` | export des planches v2 ; options `t_min`, `drop` (retire le mannequin des statuts), `dense` (retire les images où le corps est plein) |
| `scenes/demo_pixel_fx_v2.tscn`, `scripts/fx/demo_pixel_fx_v2.gd` | démo AVANT/APRÈS : mêmes plans avec ou sans `--pixelfx` ; `--lieu=dehors|crypte --nuit --cible=15 --fps --sans-hud` |

Palettes : rampes du projet (braise, glace, foudre = bible visuelle / DIRECTION_ARTISTIQUE.md), jamais de blanc ni de noir purs. Additif = `blend_premul_alpha`, `ALPHA = 0` ;
les planches de statut passent en mélange (`mix`) quand l'additif se lave sur la neige de jour. Tout passe par `ps1_post` (grain PS1).

Verdicts effet par effet : voir `Jeux/rendus/pixelfx_v2_2026-12-01/RAPPORT.md`.

---

# PixelFX v3 : créatures (branche fx/pixelfx_creatures, 2026-12-01)

Famille CRÉATURES : morts, réveils, souffle et course des bêtes, respawn du joueur, butin. Tout est dans `scripts/fx/pixel_fx_creatures.gd` (`PixelFxCreatures`) ;
même interrupteur que PixelFxLoin (`--pixelfx` / `--sans-pixelfx` / Options > Affichage). Les effets du jeu restent (ragdoll, sang, os, gerbes) : PixelFX AJOUTE
poussière, cendres, givre et âme, et remplace seulement le nuage de particules du dragon.

| Événement | Crochet (1 ligne) | Effet |
|---|---|---|
| mort d'un ennemi / PNJ / bête (hôte ET invité : marionnettes) | `CombatEnnemi.effets_mort` | `poussiere_os` (neige/os/froid selon la matière) à la chute, `cendres` si sort de feu, `eclat_glace` si sort de glace, `flamme_esprit` qui monte (âme du draugr) |
| réveil d'un draugr | `draugr._reveiller` | neige soulevée + buée froide |
| bêtes (loup, cerf, cheval...) | `BeteQuat._process` | `souffle` toutes les 4-6 s à l'arrêt, poussière de neige à la course ; plafond 22 effets actifs, rien à plus de 26 m |
| respawn du joueur | `joueur.ressusciter` | `respawn_pilier` (lueur d'esprit, fondu de sortie) |
| butin qui jaillit | `butin._jaillir` | `butin_eclat` doré |
| dragon (impact au sol) | `dragon._poudrerie` | `poussiere_os` géante à la place des particules |

Planches : `outils/pixelfx/config_creatures.json` (dirt-explosion avec rampes os et cendres, frost-breath, respawn-beam, collect-burst). Lecteur : `fondu_fin` (fondu de sortie).
Test / film / mesure : `outils/film_pixelfx_creatures.gd` (en-tête).

### Créatures, passe 2

- Perf : les planches `"monde": true` (shader `pixel_fx_monde`) sont dessinées dans la caméra du monde (calque 1) et ne réveillent jamais la couche fine magie. Écart FPS mesuré en A/B alterné : 7,5 %, -3,4 %, 4,4 % (machine bruitée).
- Actif par défaut ; coupure : option `pixelfx_creatures` (menu Options) ou `--sans-pixelfx-creatures`.
- `colonne_esprit` (âme du draugr, pilier de respawn, échelle 6) ; respawn aussi pour les avatars distants (mort → vivant).
- Limites : souffle/poussière des bêtes peu lisibles de nuit sur la neige ; cadrage crypte non obtenu.

## Passe 3 (creatures)
- Nouvelles planches (generees par outils/pixelfx/gen_creatures_v3.py) : neige_gerbe, buee_froide, butin_or, respawn_lueur (mode monde).
- Correctif shader pixel_fx_monde.gdshaderinc : sprites inverses verticalement en camera monde (PROJECTION_MATRIX[1][1] < 0 sous Vulkan).
