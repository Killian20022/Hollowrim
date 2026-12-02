// Hollowrim : orbe de ramassage (passe 2). Inspiré de pickups/xp-orb (patch-gg/pixelfx, MIT ; coque, cœur et traîne) mais plus gros, droit, et prévu pour être
// déplacé par le jeu : la tête est à l'origine, la traîne s'étire vers la gauche (-x = derrière, l'axe +x du sprite suit la vitesse). Sobre : un orbe, une queue, quelques grains.
// Cerclé d'un trait sombre de 1 px pour lire sur la neige. Copié dans <pixelfx_src>/src/fx/pickups/ par export_game.mjs ("module").
import { fit, TAU, WHITE, hex, cycle } from "../../core/index.js";

export const meta = {
  name: "Collect orb",
  desc: "A fat glowing orb with a short tapering tail and a few shed flecks, outlined, for a pickup flying to the player.",
  tags: ["pickup", "orb", "loop"],
  size: [64, 36],
  origin: [52, 18],
  duration: 0.4,
  loop: true,
  fps: 24,
  bg: "ground",
  options: { palette: ["#5a5448", "#7a7262", "#948a76", "#b0a58e", "#c8bca4", "#ddd2ba", "#f0e8d4", "#fff8ec"], seed: 7 },
};

const INK = hex("#0a0810");
const TAIL = 36;

export function draw(p, t, o) {
  const C = fit(o.palette, 8), ph = t / meta.duration, beat = 0.5 + 0.5 * Math.sin(ph * TAU);
  const R = 5.2 + 0.5 * beat;
  const seg = (i) => { const u = i / TAIL; return [-i, 0.8 * Math.sin(i * 0.35 + ph * TAU) * u, R * 0.9 * Math.pow(1 - u, 1.25)]; };
  // 1) contour sombre (queue puis tête)
  for (let i = TAIL; i >= 0; i -= 1) { const [x, y, r] = seg(i); if (r > 0.5) p.circle(x, y, r + 1.3, INK); }
  p.circle(0, 0, R + 1.5, INK);
  // 2) queue : se refroidit le long de la rampe
  for (let i = TAIL; i >= 1; i -= 1) {
    const [x, y, r] = seg(i), u = i / TAIL;
    if (r > 0.5) p.circle(x, y, r, u < 0.3 ? C[4] : u < 0.6 ? C[3] : C[2]);
  }
  // 3) grains perdus par la queue
  cycle(t, meta.duration, 5, o.seed, (g) => g.range(0.2, 0.35), (age, life, r) => {
    const x = -8 - r.range(0, 26) - age * 20, y = r.range(-5, 5) + age * r.range(-8, 8);
    const k = 1 - age / life;
    if (k < 0.2) return;
    p.rect(Math.round(x) - 1, Math.round(y) - 1, 3, 3, INK, 1);
    p.rect(Math.round(x), Math.round(y), 1, 1, C[7], 1.2);
  });
  // 4) tête : coque, cœur blanc, reflet
  p.circle(0, 0, R, (d, a) => (d > 0.7 ? (Math.cos(a + 2.4) > 0.2 ? C[3] : C[2]) : d > 0.4 ? C[4] : C[6]));
  p.rect(-3, -3, 2, 1, C[6], 1.3);
  p.dot(-3, -2, C[5], 1.3);
}
