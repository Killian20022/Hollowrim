// Variante « flamme seule » des feux de PixelFX (https://github.com/patch-gg/pixelfx, MIT) pour Hollowrim : même recette (burn), SANS bûches,
// support, manche, ni halo de lumière (glow = 0) : le foyer 3D du jeu reste en place, seule la flamme est un sprite.
// Copiés dans <pixelfx_src>/src/fx/fire/ par export_game.mjs (imports relatifs de la source).

import { fit, mix } from "../../core/index.js";
import { hotFirst, flameTongue, noiseFor, looped, drift, ember } from "./_lib.js";

export const meta = {
  name: "Flamme de bougie (seule)",
  desc: "Flamme calme à racine bleue, sans cire ni coupelle ni halo ; une braise de temps en temps.",
  tags: ["fire", "candle", "loop"],
  size: [40, 60],
  origin: [20, 44],
  duration: 4,
  loop: true,
  fps: 30,
  bg: "dark",
  options: { palette: ["#5a1a1c", "#8a2a1c", "#b3341f", "#d84a1f", "#ec6a1f", "#f58f2c", "#fcb53a", "#fdd978", "#fff0a8"], root: ["#1b2a8a", "#3a62e0", "#7fb4ff"], seed: 2 },
};
const D = meta.duration, NL = noiseFor(D);
const CALM = [[1, 1, 5], [0.8, 0.88, 3], [0.6, 0.72, 2], [0.38, 0.52, 1], [0.18, 0.3, 0]];
export function draw(p, t, o) {
  const H = hotFirst(fit(o.palette, 9)), RT = fit(o.root, 3), S = o.seed;
  const N = (rate, seed = 0, off = 0) => NL(t, rate * 0.5, seed, off);
  const fl = 0.86 + 0.08 * NL(t, 2, S + 1) + 0.06 * NL(t, 7, S + 2), stretch = Math.max(0, NL(t, 1, S + 3) - 0.3) * 0.6;
  const h = 12 * (1 + stretch) * (0.94 + 0.06 * fl), sway = NL(t, 0.8, S + 4) * 1.4 + NL(t, 2, S + 5) * 0.5;
  flameTongue(p, 0, 0, h, 2.6, sway, N, S * 31, H, CALM, 0.25, 0.6);
  for (let dx = -2; dx <= 2; dx++) {
    const a = 1 - Math.abs(dx) * 0.2;
    p.dot(dx, 0, Math.abs(dx) === 2 ? RT[0] : RT[1], a);
    if (Math.abs(dx) <= 1) p.dot(dx, 1, RT[0], 0.7);
  }
  p.px(0, -1, RT[2]);
  const EMB = [H[1], H[2], H[4], H[6]];
  looped(t, D, 2, S + 400, (r) => ({ vx: r.range(-3, 3), vy: -r.range(14, 22), life: r.range(1.0, 1.6) }), (q, age) => {
    const [x, y] = drift(sway, -h, q.vx, q.vy, age, 0, -20, 1.6, 1.6);
    ember(p, x, y, 1 - age / q.life, 1, EMB, age * 40);
  });
}
