// Variante « flamme seule » des feux de PixelFX (https://github.com/patch-gg/pixelfx, MIT) pour Hollowrim : même recette (burn), SANS bûches,
// support, manche, ni halo de lumière (glow = 0) : le foyer 3D du jeu reste en place, seule la flamme est un sprite.
// Copiés dans <pixelfx_src>/src/fx/fire/ par export_game.mjs (imports relatifs de la source).

import { fit, mix } from "../../core/index.js";
import { hotFirst, burn, noiseFor } from "./_lib.js";

export const meta = {
  name: "Flamme de brasero / foyer (seule)",
  desc: "Feu de brasero sans bol ni trépied : langues, lèches, bouffées et braises.",
  tags: ["fire", "brazier", "loop"],
  size: [112, 170],
  origin: [56, 140],
  duration: 3,
  loop: true,
  fps: 30,
  bg: "dark",
  options: { palette: ["#5a1a1c", "#8a2a1c", "#b3341f", "#d84a1f", "#ec6a1f", "#f58f2c", "#fcb53a", "#fdd978", "#fff0a8"], seed: 8 },
};
const D = meta.duration, NL = noiseFor(D);
const TONGUES = [
  [-7, -1.5, 0.5, 2.0, 1], [7.2, -1.5, 0.55, 2.0, 1], [-3, -2.5, 0.84, 2.2, 1], [3.3, -2.5, 0.86, 2.2, 1],
  [-11.5, 0.5, 0.2, 1.5, 0], [11.5, 0.5, 0.22, 1.5, 0], [-8.3, 0, 0.34, 2.0, 0], [8.5, 0, 0.38, 2.0, 0],
  [-4.7, -0.5, 0.6, 2.8, 0], [4.9, -0.5, 0.64, 2.8, 0], [0, -1, 1, 3.6, 0],
];
export function draw(p, t, o) {
  const H = hotFirst(fit(o.palette, 9));
  burn(p, t, TONGUES, { H, D, NL, S: o.seed, x: 0, y: 0, height: 33, lean: 0.1, spread: 7, puffs: 8, licks: 4, smoke: 0, embers: 14, glow: 0, wind: 3 });
}
