// Hollowrim : lueur de butin SOBRE, dérivée de pickups/loot-beam (patch-gg/pixelfx, MIT) : on garde la lumière posée sous l'objet et les grains qui montent,
// on retire l'épée, le pilier et l'ombre ; la flaque est un dôme DEBOUT tramé (un anneau à plat se réduit à une ligne vu de côté) qui respire doucement.
// Copié dans <pixelfx_src>/src/fx/pickups/ par export_game.mjs ("module").
import { fit, TAU, cycle } from "../../core/index.js";
import { glint } from "./_lib.js";

export const meta = {
  name: "Loot glow",
  desc: "A quiet dithered dome of light over something lying on the floor, with a few motes and glints rising: marks something to pick up.",
  tags: ["pickup", "loot", "glow", "rarity", "loop"],
  size: [64, 64],
  origin: [32, 54],
  duration: 3.0,
  loop: true,
  fps: 24,
  bg: "ground",
  options: { palette: ["#5a5448", "#7a7262", "#948a76", "#b0a58e", "#c8bca4", "#ddd2ba", "#f0e8d4", "#fff8ec"], seed: 4 },
};

const H = 36;

export function drawBack(p, t, o) {
  const C = fit(o.palette, 8), ph = t / meta.duration;
  const breathe = 0.9 + 0.1 * Math.sin(ph * TAU);
  const rx = 13 * breathe, ry = 11 * breathe;
  // dôme debout : 2 px de base lumineuse, puis une trame en damier qui s'éclaircit vers le bord
  for (let y = 0; y >= -ry; y--) {
    for (let x = -Math.ceil(rx); x <= Math.ceil(rx); x++) {
      const d = Math.sqrt((x / rx) ** 2 + (y / ry) ** 2);
      if (d >= 1) continue;
      const f = 1 - d;                                   // 1 au centre bas, 0 au bord
      const damier = ((x + y) & 1) === 0;
      if (f > 0.55) p.dot(x, y, C[4], 0.9);
      else if (f > 0.22 && damier) p.dot(x, y, C[3], 0.85);
      else if (f > 0.08 && damier && ((x >> 1) + (y >> 1) & 1) === 0) p.dot(x, y, C[2], 0.8);
    }
  }
  for (let x = -10; x <= 10; x++) {
    const q = Math.abs(x) / 10.5;
    p.dot(x, 0, q < 0.4 ? C[6] : C[5], 1.2);
    if (q < 0.6) p.dot(x, 1, C[4], 0.9);
  }
}

export function draw(p, t, o) {
  const C = fit(o.palette, 8), T = meta.duration;
  cycle(t, T, 12, o.seed, (g) => g.range(1.2, 2.0), (age, life, r) => {
    const x = r.range(-10, 10) + Math.sin(age * r.range(1.5, 3) + r.range(0, TAU)) * 1.4, y = -3 - r.range(7, 15) * age;
    const k = Math.min(1, age / 0.3, (life - age) / 0.5);
    if (k <= 0 || y < -H) return;
    if (r.chance(0.4)) {
      const tw = 0.5 + 0.5 * Math.sin(age * r.range(8, 12) + r.range(0, TAU));
      if (tw * k > 0.35) glint(p, x, y, tw > 0.8 ? 2 : 1, C[6], 0.3 * k);
      return;
    }
    p.dot(x, y, C[7], k * 1.4);
    p.dot(x, y + 1, C[5], k * 0.9);
  });
}
