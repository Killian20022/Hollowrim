// Planches du combat dessinées à la main (pixel art procédural, passe 3) : éclat d'os / de draugr, anneau de choc et mottes du coup de masse.
// usage : bun gen_combat_pixel.mjs <pixelfx_src> <dossier_sortie>   (même format que export_game.mjs : PNG + JSON Aseprite)
import { join } from "node:path";
import { writeFileSync } from "node:fs";
const [src, out] = process.argv.slice(2);
const png = await import(join(src, "tools/lib/png.mjs"));
const hex = (h) => [parseInt(h.slice(1, 3), 16), parseInt(h.slice(3, 5), 16), parseInt(h.slice(5, 7), 16)];
let seed = 7; const rnd = () => ((seed = (seed * 1664525 + 1013904223) >>> 0) / 4294967296);
class Img {
  constructor(w, h) { this.w = w; this.h = h; this.d = new Uint8ClampedArray(w * h * 4); }
  set(x, y, c) { x = Math.round(x); y = Math.round(y); if (x < 0 || y < 0 || x >= this.w || y >= this.h) return; const i = (y * this.w + x) * 4; this.d[i] = c[0]; this.d[i + 1] = c[1]; this.d[i + 2] = c[2]; this.d[i + 3] = 255; }
  has(x, y) { return x >= 0 && y >= 0 && x < this.w && y < this.h && this.d[(y * this.w + x) * 4 + 3] > 0; }
  disc(cx, cy, r, c) { for (let y = Math.floor(cy - r); y <= cy + r; y++) for (let x = Math.floor(cx - r); x <= cx + r; x++) if ((x - cx) ** 2 + (y - cy) ** 2 <= r * r) this.set(x, y, c); }
  poly(pts, c) { const ys = pts.map((p) => p[1]); for (let y = Math.floor(Math.min(...ys)); y <= Math.max(...ys); y++) for (let x = Math.floor(Math.min(...pts.map((p) => p[0]))); x <= Math.max(...pts.map((p) => p[0])); x++) { let ins = false; for (let i = 0, j = pts.length - 1; i < pts.length; j = i++) { const [xi, yi] = pts[i], [xj, yj] = pts[j]; if ((yi > y) !== (yj > y) && x < ((xj - xi) * (y - yi)) / (yj - yi) + xi) ins = !ins; } if (ins) this.set(x, y, c); } }
  ring(cx, cy, rx, ry, th, c) { for (let a = 0; a < 720; a++) { const t = (a / 720) * Math.PI * 2; for (let k = 0; k < th; k++) this.set(cx + Math.cos(t) * (rx - k), cy + Math.sin(t) * (ry - k * (ry / rx)), c); } }
  outline(c) { const o = new Uint8ClampedArray(this.d); for (let y = 0; y < this.h; y++) for (let x = 0; x < this.w; x++) if (!this.has(x, y) && [[1, 0], [-1, 0], [0, 1], [0, -1]].some(([dx, dy]) => this.has(x + dx, y + dy))) { const i = (y * this.w + x) * 4; o[i] = c[0]; o[i + 1] = c[1]; o[i + 2] = c[2]; o[i + 3] = 255; } this.d = o; }
}
function sheet(name, frames, fps, fw, fh, pivot, outdir) {
  const n = frames.length, cols = Math.min(n, 4), rows = Math.ceil(n / cols), W = cols * fw, H = rows * fh, s = new Uint8ClampedArray(W * H * 4), json = { frames: [], meta: {} };
  frames.forEach((f, i) => { const ox = (i % cols) * fw, oy = Math.floor(i / cols) * fh; for (let y = 0; y < fh; y++) for (let x = 0; x < fw; x++) for (let k = 0; k < 4; k++) s[((oy + y) * W + ox + x) * 4 + k] = f.d[(y * fw + x) * 4 + k]; json.frames.push({ filename: `${name} ${i}`, frame: { x: ox, y: oy, w: fw, h: fh }, rotated: false, trimmed: false, spriteSourceSize: { x: 0, y: 0, w: fw, h: fh }, sourceSize: { w: fw, h: fh }, duration: Math.round(1000 / fps) }); });
  json.meta = { app: "hollowrim gen_combat_pixel", version: "1", image: `${name}.png`, format: "RGBA8888", size: { w: W, h: H }, scale: "1", frameTags: [{ name, from: 0, to: n - 1, direction: "forward" }], pixelfx: { id: "maison/" + name, name, fps, loop: false, frames: n, frameSize: [fw, fh], pivot, columns: cols, licence: "maison" } };
  writeFileSync(join(out, name + ".png"), png.encodePNG(W, H, s)); writeFileSync(join(out, name + ".json"), JSON.stringify(json, null, 1));
}
// ---- éclat d'os : flash en étoile (ivoire / ocre, liseré sombre) tenu ~0,25 s puis fragments qui retombent
function eclat(name, P) {
  seed = 11; const F = 96, N = 16, fr = [], C = P.map(hex);
  const shards = Array.from({ length: 10 }, (_, i) => { const a = -Math.PI / 2 + (rnd() - 0.5) * 3.0 + (i % 2 ? 0.25 : -0.25); const v = 70 + rnd() * 70; return { vx: Math.cos(a) * v, vy: Math.sin(a) * v, r: 2 + rnd() * 2.2, c: C[1 + Math.floor(rnd() * 3)] }; });
  for (let f = 0; f < N; f++) {
    const im = new Img(F, F), t = f / 24, cx = 48, cy = 48;
    if (f < 6) { const R = [14, 24, 26, 22, 17, 12][f], spikes = 9, pts = []; for (let i = 0; i < spikes * 2; i++) { const a = (i / (spikes * 2)) * Math.PI * 2 + 0.2, r = i % 2 ? R * 0.42 : R * (1 + 0.25 * ((i >> 1) % 3 === 0)); pts.push([cx + Math.cos(a) * r, cy + Math.sin(a) * r]); } im.poly(pts, C[2]); im.disc(cx, cy, R * 0.55, C[3]); im.disc(cx, cy, R * 0.28, C[4]); }
    for (const s of shards) { if (f < 1) continue; const tt = t - 1 / 24, x = cx + s.vx * tt * 0.8, y = cy + s.vy * tt * 0.8 + 260 * tt * tt; if (f > N - 3 && ((f + Math.round(s.r)) & 1)) continue; im.poly([[x - s.r, y], [x, y - s.r * 1.3], [x + s.r, y], [x, y + s.r]], s.c); }
    im.outline(C[0]); fr.push(im);
  }
  sheet(name, fr, 24, F, F, [48, 48], out);
}
eclat("combat_os", ["#3a2410", "#f4e6b0", "#e2b45a", "#fff2c8", "#ffffff"]);
eclat("combat_draugr", ["#1a0c08", "#d8c898", "#9c2418", "#e8d8a8", "#fff0d0"]);
// ---- coup de masse au sol : anneau de choc (glace pâle, liseré sombre), poussière, mottes de terre qui jaillissent et retombent
{
  seed = 5; const W = 128, H = 80, N = 16, fr = [], cx = 64, cy = 62, clods = Array.from({ length: 9 }, () => { const a = -Math.PI / 2 + (rnd() - 0.5) * 2.2; const v = 80 + rnd() * 90; return { vx: Math.cos(a) * v, vy: Math.sin(a) * v, r: 2 + rnd() * 2.4, c: hex(rnd() < 0.5 ? "#7a5632" : "#a07a48") }; });
  for (let f = 0; f < N; f++) {
    const im = new Img(W, H), t = f / 24, k = Math.min(1, f / 9), rx = 8 + 52 * k;
    if (f < 3) { im.poly([[cx - 12, cy], [cx - 4, cy - 14 - f * 3], [cx, cy - 6], [cx + 5, cy - 18 - f * 3], [cx + 12, cy]], hex("#fff6d8")); }
    if (f < 13) im.ring(cx, cy, rx, rx * 0.3, f < 8 ? 4 : 3, hex(f < 8 ? "#eaf2fa" : "#b8c8d8"));
    for (let i = 0; i < 5 && f > 0 && f < 10; i++) { const a = (i / 5) * Math.PI * 2, r = rx * 0.8 * k; im.disc(cx + Math.cos(a) * r, cy + Math.sin(a) * r * 0.3 - f * 0.8, 3 + k * 4, hex("#d6dee6")); }
    for (const c of clods) { const x = cx + c.vx * t, y = cy + c.vy * t + 260 * t * t; if (y > cy + 4) continue; im.disc(x, y, c.r, c.c); }
    im.outline(hex("#2a2418")); fr.push(im);
  }
  sheet("combat_sol", fr, 24, W, H, [64, 62], out);
}
console.log("ok");
