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

## patch-gg/pixelfx

Licence MIT, textes et notices recopiés dans `assets/fx/pixelfx/LICENSE_PIXELFX.txt` et `NOTICE_PIXELFX.md`. Les effets repris adaptent en partie
le code de Sprite Fusion (Hugo Duprez, MIT) ; ces mentions doivent rester avec les planches. La police de la galerie PixelFX n'est PAS reprise.

```
MIT License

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

## PixelFX v2 : atlas de flocons (assets/fx/pixelfx/flocons.png)
Formes de flocons extraites de l'effet `weather/snow` de https://github.com/patch-gg/pixelfx (licence MIT, Patch / Hugo Duprez ; voir `assets/fx/pixelfx/LICENSE_PIXELFX.txt`)
par `outils/pixelfx/glyphes_neige.mjs`. Même licence et mêmes mentions que les planches PixelFX existantes.
