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
  outline(c, n = 1) { for (let k = 0; k < n; k++) this.outline1(c); }
  outline1(c) { const o = new Uint8ClampedArray(this.d); for (let y = 0; y < this.h; y++) for (let x = 0; x < this.w; x++) if (!this.has(x, y) && [[1, 0], [-1, 0], [0, 1], [0, -1]].some(([dx, dy]) => this.has(x + dx, y + dy))) { const i = (y * this.w + x) * 4; o[i] = c[0]; o[i + 1] = c[1]; o[i + 2] = c[2]; o[i + 3] = 255; } this.d = o; }
}
function sheet(name, frames, fps, fw, fh, pivot, outdir) {
  const n = frames.length, cols = Math.min(n, 4), rows = Math.ceil(n / cols), W = cols * fw, H = rows * fh, s = new Uint8ClampedArray(W * H * 4), json = { frames: [], meta: {} };
  frames.forEach((f, i) => { const ox = (i % cols) * fw, oy = Math.floor(i / cols) * fh; for (let y = 0; y < fh; y++) for (let x = 0; x < fw; x++) for (let k = 0; k < 4; k++) s[((oy + y) * W + ox + x) * 4 + k] = f.d[(y * fw + x) * 4 + k]; json.frames.push({ filename: `${name} ${i}`, frame: { x: ox, y: oy, w: fw, h: fh }, rotated: false, trimmed: false, spriteSourceSize: { x: 0, y: 0, w: fw, h: fh }, sourceSize: { w: fw, h: fh }, duration: Math.round(1000 / fps) }); });
  json.meta = { app: "hollowrim gen_combat_pixel", version: "1", image: `${name}.png`, format: "RGBA8888", size: { w: W, h: H }, scale: "1", frameTags: [{ name, from: 0, to: n - 1, direction: "forward" }], pixelfx: { id: "maison/" + name, name, fps, loop: false, frames: n, frameSize: [fw, fh], pivot, columns: cols, licence: "maison" } };
  writeFileSync(join(out, name + ".png"), png.encodePNG(W, H, s)); writeFileSync(join(out, name + ".json"), JSON.stringify(json, null, 1));
}
// ---- éclat d'os (passe 4) : étoile OCRE saturée (cœur ivoire minuscule), liseré sombre de 2 px, tenue ~6 images (0,25 s), puis éclats d'os qui retombent
const ang = (i, n, o) => (i / n) * Math.PI * 2 + o;
function eclatOs(name) {
  seed = 11; const F = 96, N = 16, fr = [], cx = 48, cy = 48, K = { bord: hex("#2a1606"), ocre: hex("#c27a14"), or: hex("#f0b030"), clair: hex("#ffe08a"), ivoire: hex("#fff4cc"), os: hex("#f2e2a8"), osom: hex("#b8964c") };
  const spikes = Array.from({ length: 9 }, (_, i) => 1 + 0.35 * rnd() + (i % 3 === 0 ? 0.3 : 0));
  const shards = Array.from({ length: 7 }, (_, i) => { const a = -Math.PI / 2 + (rnd() - 0.5) * 3.2; const v = 60 + rnd() * 70; return { vx: Math.cos(a) * v, vy: Math.sin(a) * v, l: 3.5 + rnd() * 3, w: 1.8 + rnd() * 1.2, rot: rnd() * 3, vr: (rnd() - 0.5) * 14 }; });
  for (let f = 0; f < N; f++) {
    const im = new Img(F, F), t = f / 24;
    if (f < 7) {
      // gerbe d'éclats : 9 pointes triangulaires (ocre, arête claire) autour d'un petit cœur ; pas de disque plein (pas un « soleil »)
      const R = [10, 19, 23, 22, 21, 18, 12][f];
      for (let i = 0; i < 9; i++) { const a = ang(i, 9, 0.3 + f * 0.05), L = R * spikes[i] * 0.95, w = 0.42 + 0.14 * (i % 2), a1 = a - w, a2 = a + w;
        im.poly([[cx + Math.cos(a1) * R * 0.28, cy + Math.sin(a1) * R * 0.28], [cx + Math.cos(a) * L, cy + Math.sin(a) * L], [cx + Math.cos(a2) * R * 0.28, cy + Math.sin(a2) * R * 0.28]], i % 2 ? K.ocre : K.or);
        im.poly([[cx + Math.cos(a - w * 0.38) * R * 0.3, cy + Math.sin(a - w * 0.38) * R * 0.3], [cx + Math.cos(a) * L * 0.78, cy + Math.sin(a) * L * 0.78], [cx + Math.cos(a + w * 0.38) * R * 0.3, cy + Math.sin(a + w * 0.38) * R * 0.3]], K.clair); }
      im.disc(cx, cy, R * 0.3, K.or); im.disc(cx, cy, R * 0.18, K.clair); if (f > 0 && f < 6) im.disc(cx, cy, R * 0.08, K.ivoire);
    }
    for (const s of shards) { if (f < 1) continue; const tt = t - 1 / 24, x = cx + s.vx * tt * 0.9, y = cy + s.vy * tt * 0.9 + 240 * tt * tt, a = s.rot + s.vr * tt; if (f > N - 3 && ((f + Math.round(s.l)) & 1)) continue;
      const dx = Math.cos(a), dy = Math.sin(a), nx = -dy, ny = dx; im.poly([[x - dx * s.l, y - dy * s.l], [x - nx * s.w, y - ny * s.w], [x + dx * s.l, y + dy * s.l], [x + nx * s.w, y + ny * s.w]], K.os); im.set(x + nx * s.w * 0.5, y + ny * s.w * 0.5, K.osom); }
    im.outline(K.bord, 2); fr.push(im);
  }
  sheet(name, fr, 24, F, F, [48, 48], out);
}
// ---- éclat de draugr : tache irrégulière NUANCÉE (brun-sang sec, rouille, os terne, givre gris-bleu), plus petite, qui change de forme à chaque image
function eclatDraugr(name) {
  seed = 23; const F = 96, N = 16, fr = [], cx = 48, cy = 48, K = { bord: hex("#150a0a"), sang: hex("#5a1c14"), rouille: hex("#c4501e"), orange: hex("#f08a2c"), os: hex("#c2ae7c"), clair: hex("#e6d8aa"), givre: hex("#8fa8ac"), tissu: hex("#6e4a2c") };
  const lobes = Array.from({ length: 11 }, () => 0.55 + rnd() * 0.75);
  const blob = (R, dx, dy, c, rot) => { const pts = []; for (let i = 0; i < 22; i++) { const a = ang(i, 22, rot); pts.push([cx + dx + Math.cos(a) * R * lobes[(i * 3 + Math.round(rot * 5)) % 11] * (i % 2 ? 0.8 : 1), cy + dy + Math.sin(a) * R * lobes[(i * 3 + Math.round(rot * 5)) % 11] * (i % 2 ? 0.8 : 1)]); } im_.poly(pts, c); };
  let im_ = null;
  const bits = Array.from({ length: 8 }, (_, i) => { const a = -Math.PI / 2 + (rnd() - 0.5) * 3.2; const v = 50 + rnd() * 70; return { vx: Math.cos(a) * v, vy: Math.sin(a) * v, r: 2 + rnd() * 2.2, c: [K.os, K.tissu, K.givre, K.rouille][i % 4] }; });
  for (let f = 0; f < N; f++) {
    const im = new Img(F, F), t = f / 24; im_ = im;
    if (f < 7) { const R = [7, 11, 14, 13, 12, 10, 8][f], r = f * 0.35; blob(R, 0, 0, K.sang, r); blob(R * 0.8, -1, 1, K.rouille, r + 0.4); blob(R * 0.58, -2, -1, K.orange, r + 0.9); blob(R * 0.34, -2, -1, K.os, r + 1.1); if (f > 0 && f < 6) { blob(R * 0.22, -3, -2, K.clair, r + 1.3); im.disc(cx + 9, cy + 6, 2, K.givre); im.disc(cx - 10, cy + 3, 1.6, K.givre); } }
    for (const b of bits) { if (f < 1) continue; const tt = t - 1 / 24, x = cx + b.vx * tt * 0.9, y = cy + b.vy * tt * 0.9 + 240 * tt * tt; if (f > N - 3 && ((f + Math.round(b.r)) & 1)) continue; im.disc(x, y, b.r, b.c); }
    im.outline(K.bord, 2); fr.push(im);
  }
  sheet(name, fr, 24, F, F, [48, 48], out);
}
eclatOs("combat_os");
eclatDraugr("combat_draugr");
// ---- coup de masse au sol (passe 4) : anneau de choc épais (givre blanc, liseré sombre de 2 px) qui s'élargit, poussière brune, mottes franches qui retombent
{
  seed = 5; const W = 160, H = 112, N = 16, fr = [], cx = 80, cy = 78, K = { bord: hex("#1c1710"), fond: hex("#7a8aa4"), clair: hex("#f4f8ff"), mid: hex("#c4d2e6"), terre: hex("#5a3a20"), terre2: hex("#8a6234"), terre3: hex("#c0925a"), pous: hex("#8a7a66"), pous2: hex("#b8a88e"), dusk: hex("#6f7d99"), dusk2: hex("#8e9ab4") };
  const clods = Array.from({ length: 11 }, (_, i) => { const a = -Math.PI / 2 + (rnd() - 0.5) * 2.6; const v = 90 + rnd() * 110; return { vx: Math.cos(a) * v, vy: Math.sin(a) * v, r: 3.5 + rnd() * 3.5, c: i % 3 === 0 ? K.terre2 : K.terre, ph: rnd() * 3 }; });
  for (let f = 0; f < N; f++) {
    const im = new Img(W, H), t = f / 24, k = Math.min(1, f / 8), rx = 10 + 64 * Math.sin(k * Math.PI / 2);
    if (f > 0 && f < 9) { const rr = rx * 0.94; for (let y = -Math.ceil(rr * 0.36); y <= rr * 0.36; y++) for (let x = -Math.ceil(rr); x <= rr; x++) if ((x / rr) ** 2 + (y / (rr * 0.36)) ** 2 <= 1) im.set(cx + x, cy + y, (x / rr) ** 2 + (y / (rr * 0.36)) ** 2 > 0.55 ? K.dusk : K.dusk2); }
    if (f < 3) im.poly([[cx - 16, cy], [cx - 6, cy - 22 - f * 4], [cx - 1, cy - 8], [cx + 6, cy - 28 - f * 4], [cx + 16, cy]], K.clair);
    if (f < 14) { const th = f < 8 ? 6 : f < 11 ? 4 : 3; im.ring(cx, cy, rx, rx * 0.36, th + 1, K.fond); im.ring(cx, cy, rx, rx * 0.36, th, K.mid); im.ring(cx, cy - 1, rx, rx * 0.36, Math.max(1, th - 2), K.clair); }
    for (const c of clods) { const x = cx + c.vx * t, y = cy + c.vy * t + 300 * t * t; if (y > cy + 6) continue; { const pts = []; for (let q = 0; q < 6; q++) { const a = (q / 6) * Math.PI * 2 + c.ph + t * 4, rr = c.r * (q % 2 ? 0.7 : 1.1); pts.push([x + Math.cos(a) * rr, y + Math.sin(a) * rr]); } im.poly(pts, c.c); im.set(x - c.r * 0.3, y - c.r * 0.3, K.terre3); im.set(x - c.r * 0.3 + 1, y - c.r * 0.3, K.terre3); } }
    im.outline(K.bord, 2); fr.push(im);
  }
  sheet("combat_sol", fr, 24, W, H, [80, 78], out);
}
console.log("ok");
