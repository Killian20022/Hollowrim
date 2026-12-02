// Hollowrim : étincelles qui montent d'un coffre qu'on ouvre (sobre : pas de pièces, pas de rayons). Inspiré de pickups/chest-open et
// pickups/collect-burst (patch-gg/pixelfx, MIT) : un petit éclat à la fente, quelques brillances et grains qui montent puis s'éteignent.
import { fit, rand, flare, ease, WHITE } from "../../core/index.js";
import { glint } from "./_lib.js";

export const meta = {
  name: "Chest sparks",
  desc: "A small flare at the seam of a chest opening and a few sparks and glints drifting up and winking out.",
  tags: ["pickup", "chest", "sparks", "one-shot"],
  size: [72, 64],
  origin: [36, 50],
  duration: 1.5,
  loop: false,
  fps: 24,
  bg: "ground",
  options: { palette: ["#5a5448", "#7a7262", "#948a76", "#b0a58e", "#c8bca4", "#ddd2ba", "#f0e8d4", "#fff8ec"], count: 14, seed: 5 },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 8);
  const f = t / 0.28;
  if (f < 1) flare(p, 0.5, -1, 3 + 9 * ease.outCubic(f), 1 - f, C);
  for (let i = 0; i < o.count; i++) {
    const delay = rand(i, 1, o.seed) * 0.3, life = 0.7 + rand(i, 2, o.seed) * 0.55, age = t - delay;
    if (age < 0 || age > life) continue;
    const x = (rand(i, 3, o.seed) - 0.5) * 22 + (rand(i, 4, o.seed) - 0.5) * 16 * age;
    const y = -2 - (16 + rand(i, 5, o.seed) * 26) * age + 18 * age * age;
    const k = Math.min(1, (life - age) / 0.3);
    if (rand(i, 6, o.seed) < 0.45) {
      const tw = 0.5 + 0.5 * Math.sin(age * 20 + i);
      if (tw * k > 0.3) glint(p, x, y, tw > 0.75 ? 2 : 1, C[6], 0.3 * k);
    } else {
      p.dot(x, y, C[6], k * 1.4);
      p.dot(x, y + 1, C[4], k);
    }
  }
}
