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
