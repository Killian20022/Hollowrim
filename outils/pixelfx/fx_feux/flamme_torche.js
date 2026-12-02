// Variante « flamme seule » des feux de PixelFX (https://github.com/patch-gg/pixelfx, MIT) pour Hollowrim : même recette (burn), SANS bûches,
// support, manche, ni halo de lumière (glow = 0) : le foyer 3D du jeu reste en place, seule la flamme est un sprite.
// Copiés dans <pixelfx_src>/src/fx/fire/ par export_game.mjs (imports relatifs de la source).

import { fit, mix } from "../../core/index.js";
import { hotFirst, burn, noiseFor } from "./_lib.js";

export const meta = {
  name: "Flamme de torche (seule)",
  desc: "Flamme de torche sans manche ni halo : langues, lèches, bouffées et braises.",
  tags: ["fire", "torch", "loop"],
  size: [72, 120],
  origin: [36, 100],
  duration: 2,
  loop: true,
  fps: 30,
  bg: "dark",
  options: { palette: ["#5a1a1c", "#8a2a1c", "#b3341f", "#d84a1f", "#ec6a1f", "#f58f2c", "#fcb53a", "#fdd978", "#fff0a8"], seed: 4 },
};
const D = meta.duration, NL = noiseFor(D);
const TONGUES = [
  [-1.9, -1, 0.74, 2.0, 1],
  [2.1, -1, 0.7, 2.0, 1],
  [-3.4, 0.5, 0.42, 1.6, 0],
  [3.6, 0.5, 0.46, 1.6, 0],
  [0, 0, 1, 2.9, 0],
];
export function draw(p, t, o) {
  const H = hotFirst(fit(o.palette, 9));
  burn(p, t, TONGUES, { H, D, NL, S: o.seed, x: 0, y: 0, height: 23, lean: 0.12, spread: 4, puffs: 10, licks: 5, smoke: 0, embers: 9, glow: 0, wind: 2 });
}
