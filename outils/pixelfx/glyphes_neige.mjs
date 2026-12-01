// extrait les flocons (petites formes isolées) de weather/snow en un atlas de cases 9x9 : bun glyphes_neige.mjs <pixelfx_src> <sortie.png>
import { join } from "node:path";
import { writeFileSync } from "node:fs";
const [src, out] = process.argv.slice(2);
const lib = await import(join(src, "tools/lib/fxlib.mjs"));
const png = await import(join(src, "tools/lib/png.mjs"));
const fx = await lib.loadEffect("weather/snow");
const r = lib.renderFrames(fx, { bg: "none", actor: false, margin: 0 });
const W = r.w, H = r.h, seen = new Map();
for (const fi of [0, 60, 120, 200, 300]) {
  const d = r.frames[fi].clear, vis = new Uint8Array(W * H);
  for (let y = 0; y < H - 14; y++) for (let x = 0; x < W; x++) {
    const i = y * W + x; if (vis[i] || d[i * 4 + 3] < 200) continue;
    const st = [i], comp = []; vis[i] = 1;
    while (st.length) { const j = st.pop(); comp.push(j); const cx = j % W, cy = (j / W) | 0;
      for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) { const nx = cx + dx, ny = cy + dy; if (nx < 0 || ny < 0 || nx >= W || ny >= H) continue; const k = ny * W + nx; if (!vis[k] && d[k * 4 + 3] >= 200) { vis[k] = 1; st.push(k); } } }
    let x0 = W, y0 = H, x1 = 0, y1 = 0; for (const j of comp) { const cx = j % W, cy = (j / W) | 0; x0 = Math.min(x0, cx); x1 = Math.max(x1, cx); y0 = Math.min(y0, cy); y1 = Math.max(y1, cy); }
    const w = x1 - x0 + 1, h = y1 - y0 + 1; if (w > 9 || h > 9 || comp.length < 3) continue;
    const key = comp.map((j) => `${(j % W) - x0},${((j / W) | 0) - y0}`).sort().join(";");
    if (!seen.has(key)) seen.set(key, { comp, x0, y0, w, h, d });
  }
}
// formes distinctes : on garde les plus grandes puis quelques petites
const gl = [...seen.values()].sort((a, b) => b.comp.length - a.comp.length);
// 2 étoiles (les plus grandes) + 4 petits points, ceux-ci doublés : ~1 flocon sur 5 est une étoile (cohérence, pas de surcharge)
const petits = gl.slice(Math.max(2, gl.length - 4));
const pick = [gl[0], gl[1], ...petits, ...petits];
const C = 9, n = pick.length, AW = n * C, sheet = new Uint8ClampedArray(AW * C * 4);
pick.forEach((g, k) => { for (const j of g.comp) { const cx = (j % W) - g.x0 + ((C - g.w) >> 1), cy = ((j / W) | 0) - g.y0 + ((C - g.h) >> 1); const o = (cy * AW + k * C + cx) * 4, s = j * 4; for (let q = 0; q < 4; q++) sheet[o + q] = g.d[s + q]; } });
writeFileSync(out, png.encodePNG(AW, C, sheet));
console.log(`${seen.size} formes distinctes, ${n} gardees (cases ${C}x${C})`);
