// Variante « flamme seule » des feux de PixelFX (https://github.com/patch-gg/pixelfx, MIT) pour Hollowrim : même recette (burn), SANS bûches,
// support, manche, ni halo de lumière (glow = 0) : le foyer 3D du jeu reste en place, seule la flamme est un sprite.
// Copiés dans <pixelfx_src>/src/fx/fire/ par export_game.mjs (imports relatifs de la source).

import { fit, mix } from "../../core/index.js";
import { hotFirst, burn, noiseFor } from "./_lib.js";

export const meta = {
  name: "Flamme de feu de camp (seule)",
  desc: "Grand feu sans bûches ni halo : onze langues, lèches, bouffées, gerbes de braises qui montent.",
  tags: ["fire", "campfire", "loop"],
  size: [160, 200],
  origin: [80, 170],
  duration: 3,
  loop: true,
  fps: 30,
  bg: "dark",
  options: { palette: ["#5a1a1c", "#8a2a1c", "#b3341f", "#d84a1f", "#ec6a1f", "#f58f2c", "#fcb53a", "#fdd978", "#fff0a8"], seed: 3 },
};
const D = meta.duration, NL = noiseFor(D);
const TONGUES = [
  [-7.5, -7, 0.42, 1.8, 1], [7.5, -7, 0.46, 1.8, 1], [-3, -9, 0.78, 2.0, 1], [3.2, -9, 0.82, 2.0, 1],
  [-12, -3, 0.14, 1.3, 0], [12.5, -3, 0.16, 1.3, 0], [-9.5, -4.5, 0.3, 1.9, 0], [9.5, -4.5, 0.34, 1.9, 0],
  [-5, -6, 0.6, 2.6, 0], [5.2, -6, 0.66, 2.6, 0], [0, -7, 1, 3.4, 0],
];
// feu large : les langues sont écartées (x 1,35) et plus épaisses (x 1,2) : un vrai feu de camp, pas une flamme de bougie géante
const LARGE = TONGUES.map(([x, y, h, w, back]) => [x * 1.35, y, h, w * 1.2, back]);
export function draw(p, t, o) {
  const H = hotFirst(fit(o.palette, 9));
  burn(p, t, LARGE, { H, D, NL, S: o.seed, x: 0, y: 0, height: 30, lean: 0.1, spread: 9, puffs: 8, licks: 4, smoke: 0, embers: 22, glow: 0, wind: 3 });
}
