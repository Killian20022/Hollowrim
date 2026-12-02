# Code tiers

Les fichiers ci-dessous reprennent des idées et du code de projets sous licence MIT. Les textes de licence sont recopiés tels quels.

| Fichier du jeu | Ce qui est repris | Projet d'origine |
|---|---|---|
| shaders/ps1_post.gdshader (`fondu_psx`) | fondu au noir par soustraction quantifiée en 32 pas | AnalogFeelings/godot-psx — Shaders/psx_fade.gdshader |
| assets/fx/pixelfx/*.png, *.json (13 planches de sprites) | effets dessinés par le code de PixelFX (fireball, small-explosion, ice-lance, snowflake-burst, zap-hit, arcane-beam, dark-explosion, arcane-orb, spirit-flame, heal-aoe, hit-spark, parry, dirt-explosion), recolorés avec les rampes de la bible visuelle et exportés par `outils/pixelfx/export_game.mjs` (commit 5294518 du dépôt) | patch-gg/pixelfx (Patch + Hugo Duprez), MIT : https://github.com/patch-gg/pixelfx |

## AnalogFeelings/godot-psx

```
MIT License

Copyright (c) 2022 Analog Feelings

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

---

# Effets d'environnement (essais env/essais_environnement, 2026-12-01)

Dossier : `third_party/env_effets/`. Licences relevées sur la PAGE SOURCE le 2026-12-01. Rien d'ambigu n'est utilisé (l'eau « Y2k/6th Gen Water », dont la page évoque GPL et CC0, n'est PAS reprise).

| Fichier du jeu | Source | Auteur | Licence (preuve) | Usage |
|---|---|---|---|---|
| `third_party/env_effets/shaders/neige_vent.gdshader` (dérivé) | https://godotshaders.com/shader/wind-driven-falling-particles-leaves-petals-feathers/ + dépôt https://github.com/profesorshader/shader-wind-driven-falling-leaves-petals-feathers | Profesor Shader | page : « under CC0 license » ; dépôt : fichier LICENSE = MIT, © 2026 Profesor Shader. Deux licences permissives : on applique la plus exigeante (MIT, texte ci-dessous et `LICENSE_profesorshader_MIT.txt`) | neige / poudrerie / cendre portées par le vent (option `--env-neige=vent`) ; l'original est conservé tel quel : `shaders/falling_leaves_profesorshader_MIT.gdshader` (non utilisé) |
| `third_party/env_effets/shaders/brouillard_bandes.gdshader` (réécriture simplifiée de la technique) | https://godotshaders.com/shader/banded-depth-fog/ | KnightNine | CC0 (« The shader code and all code snippets in this post are under CC0 license ») | brouillard en bandes (option `--env-brouillard=bandes`) |
| `third_party/env_effets/shaders/torche_flamme_gennai_MIT.gdshader` (copie) | https://godotshaders.com/shader/torch-flame-shader-fire-on-one-quad/ | gennai (https://gennai.itch.io) | MIT, « Copyright (c) 2026 gennai » (en-tête du shader et page) | essai A/B de flamme seulement (rejeté, non branché au jeu) |
| `third_party/env_effets/shaders/feu_pixel_dardevv_CC0.gdshader` (copie) | https://godotshaders.com/shader/3d-pixelated-fire-shader/ | dardevv | CC0 (même mention sur la page) | essai A/B de flamme seulement (rejeté, non branché au jeu) |
| `third_party/env_effets/modeles/bat_quaternius_cc0.glb` (copie) | https://poly.pizza/m/hNO9XvjlKa (Bat) | Quaternius | « Public Domain (CC0) » affiché sur la page | chauves-souris de la crypte (option `--env-faune`) |

Non utilisés, licence relevée : « Modular Environmental Particles » (nuzcraft, CC0 ; c'est un shader de particules 2D, seule l'idée de palette est reprise : les flocons gardent la palette neige du jeu) ; « PSX Style Camera Shader » (GEG-fairbear8974, MIT : bruit + limiteur de couleurs + tramage, redondant avec `ps1_post.gdshader`, non repris) ; Raven / Crow de Poly Pizza (CC-BY 3.0, « Poly by Google », non animés : corbeau refait à la main, `scripts/env/env_corbeau.gd`).

## Profesor Shader — shader-wind-driven-falling-leaves-petals-feathers
## patch-gg/pixelfx

Licence MIT, textes et notices recopiés dans `assets/fx/pixelfx/LICENSE_PIXELFX.txt` et `NOTICE_PIXELFX.md`. Les effets repris adaptent en partie
le code de Sprite Fusion (Hugo Duprez, MIT) ; ces mentions doivent rester avec les planches. La police de la galerie PixelFX n'est PAS reprise.

```
MIT License

Copyright (c) 2026 Profesor Shader
Copyright (c) 2026 Patch
Copyright (c) 2026 Hugo Duprez

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## gennai — Procedural Torch Flame (One Quad)

Licence MIT, « Copyright (c) 2026 gennai (https://gennai.itch.io) » ; texte MIT identique à celui ci-dessus avec ce copyright.
## PixelFX v2 : atlas de flocons (assets/fx/pixelfx/flocons.png)
Formes de flocons extraites de l'effet `weather/snow` de https://github.com/patch-gg/pixelfx (licence MIT, Patch / Hugo Duprez ; voir `assets/fx/pixelfx/LICENSE_PIXELFX.txt`)
par `outils/pixelfx/glyphes_neige.mjs`. Même licence et mêmes mentions que les planches PixelFX existantes.

## PixelFX feux (assets/fx/pixelfx_feux/, fx/feux_pixel)
4 planches (feu_torche, feu_bougie, feu_brasero, feu_camp) exportées par `outils/pixelfx/export_game.mjs` + `config_feux.json` à partir de variantes « flamme seule » des effets
fire/torch, fire/candle, fire/brazier, fire/campfire de patch-gg/pixelfx (MIT, recette de flamme adaptée de Sprite Fusion, Hugo Duprez, MIT), écrites dans `outils/pixelfx/fx_feux/`
(bûches, manche, vasque et halo retirés). Mêmes mentions de licence que ci-dessus (`assets/fx/pixelfx/LICENSE_PIXELFX.txt`).
