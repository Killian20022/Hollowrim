// Hollowrim : lueur de butin SOBRE (passe 2), dérivée de pickups/loot-beam (patch-gg/pixelfx, MIT) : on garde la lumière posée sous l'objet et les grains qui montent,
// on retire l'épée, le pilier et l'ombre. Passe 2 : petit halo bas (lentille tramée, base nette, trait sombre dessous pour lire sur la neige) + paillettes
// de 3 px en croix, cerclées de sombre (1 px), qui montent LENTEMENT jusqu'à ~0,7 m puis s'éteignent (jamais un pilier : peu, dispersées, jamais alignées).
// Copié dans <pixelfx_src>/src/fx/pickups/ par export_game.mjs ("module").
import { fit, TAU, cycle, hex } from "../../core/index.js";

export const meta = {
  name: "Loot glow",
  desc: "A low dithered halo of light over something lying on the floor, with a few outlined motes rising slowly: marks something to pick up.",
  tags: ["pickup", "loot", "glow", "rarity", "loop"],
  size: [64, 64],
  origin: [32, 54],
  duration: 3.0,
  loop: true,
  fps: 24,
  bg: "ground",
  options: { palette: ["#5a5448", "#7a7262", "#948a76", "#b0a58e", "#c8bca4", "#ddd2ba", "#f0e8d4", "#fff8ec"], seed: 4 },
};

const INK = hex("#0a0810");
const CROSS = [[0, 0], [1, 0], [-1, 0], [0, 1], [0, -1]];
const RING = [[2, 0], [-2, 0], [0, 2], [0, -2], [1, 1], [-1, 1], [1, -1], [-1, -1]];

export function drawBack(p, t, o) {
  const C = fit(o.palette, 8), ph = t / meta.duration;
  const breathe = 0.92 + 0.08 * Math.sin(ph * TAU);
  const rx = 15 * breathe, ry = 7 * breathe;
  // trait sombre sous la base (lit sur neige claire) et petits bouts sombres aux extrémités
  for (let x = -Math.floor(rx) + 1; x <= Math.floor(rx) - 1; x++) p.dot(x, 2, INK, 1.2);
  p.dot(-Math.ceil(rx), 0, INK, 1.2); p.dot(Math.ceil(rx), 0, INK, 1.2);
  p.dot(-Math.ceil(rx) + 1, 1, INK, 1.2); p.dot(Math.ceil(rx) - 1, 1, INK, 1.2);
  // lentille : 2 rangs pleins à la base, puis trame en damier qui s'éclaircit vers le haut et les bords
  for (let y = 1; y >= -ry; y--) {
    for (let x = -Math.ceil(rx); x <= Math.ceil(rx); x++) {
      const dd = Math.sqrt((x / rx) ** 2 + ((y - 0.5) / ry) ** 2);
      if (dd >= 1) continue;
      const f = 1 - dd, damier = ((x + y) & 1) === 0;
      if (y >= 0) p.dot(x, y, f > 0.5 ? C[5] : C[4], 1.3);
      else if (f > 0.5) p.dot(x, y, C[4], 1.1);
      else if (f > 0.2 && damier) p.dot(x, y, C[3], 1.0);
      else if (f > 0.06 && damier && (((x >> 1) + (y >> 1)) & 1) === 0) p.dot(x, y, C[2], 0.9);
    }
  }
}

function mote(p, x, y, k, C, vif) {
  const X = Math.round(x), Y = Math.round(y);
  for (const [dx, dy] of RING) p.dot(X + dx, Y + dy, INK, 1.2 * k);
  for (const [dx, dy] of CROSS) p.dot(X + dx, Y + dy, dx === 0 && dy === 0 ? C[6] : C[vif ? 5 : 4], 1.3 * k);
}

export function draw(p, t, o) {
  const C = fit(o.palette, 8), T = meta.duration;
  cycle(t, T, 6, o.seed, (g) => g.range(2.2, 2.9), (age, life, r, i) => {
    const x = (i - 2.5) * 4.6 + r.range(-2, 2) + Math.sin(age * r.range(1.2, 2) + r.range(0, TAU)) * 1.8;
    const y = -5 - r.range(7, 9) * age;
    const k = Math.min(1, age / 0.35, (life - age) / 0.6);
    if (k <= 0.15) return;
    const tw = 0.6 + 0.4 * Math.sin(age * r.range(5, 8) + r.range(0, TAU));
    mote(p, x, y, k, C, tw > 0.55);
  });
}
