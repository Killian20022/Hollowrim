// Export PixelFX -> Hollowrim : planche PNG transparente (recadrée) + JSON Aseprite.
// usage : bun export_game.mjs <pixelfx_src> <config.json> <dossier_sortie>
import { join } from "node:path";
import { mkdirSync, writeFileSync, readFileSync, readdirSync, copyFileSync } from "node:fs";
import { dirname } from "node:path";
import { fileURLToPath } from "node:url";
const [src, cfgFile, out] = process.argv.slice(2);
// effets « flamme seule » maison (fx_feux/) : copiés dans la source de PixelFX pour que leurs imports relatifs fonctionnent
const ici = dirname(fileURLToPath(import.meta.url));
for (const f of readdirSync(join(ici, "fx_feux"))) if (f.endsWith(".js")) copyFileSync(join(ici, "fx_feux", f), join(src, "src/fx/fire", f));
const lib = await import(join(src, "tools/lib/fxlib.mjs"));
const png = await import(join(src, "tools/lib/png.mjs"));
const cfgs = JSON.parse(readFileSync(cfgFile, "utf8"));
mkdirSync(out, { recursive: true });
const report = [];
for (const c of cfgs) {
  // pickups : effet dérivé maison (outils/pixelfx/fx_pickups/*.js) copié dans le clone du pack avant chargement (imports relatifs du pack)
  if (c.module) copyFileSync(c.module, join(src, "src/fx", c.id + ".js"));
  const fx = await lib.loadEffect(c.id);
  const fps = c.fps ?? fx.meta.fps;
  const options = { ...(c.palette ? { palette: c.palette } : {}), ...(c.options ?? {}) };
  const mg = c.marge ?? 12; const r = lib.renderFrames(fx, { fps, seed: c.seed, bg: "none", actor: false, options, margin: mg });
  let frames = r.frames;
  if (c.t_max) frames = frames.slice(0, Math.max(1, Math.round(c.t_max * fps)));
  if (c.t_min) frames = frames.slice(Math.round(c.t_min * fps)); // v2 : saute le début (ex. la pierre qui tombe de water/splash)
  const { w, h } = r;
  // halo adouci de PixelFX : les pixels sous le seuil d'opacité (lueur diffuse) sont retirés, le reste est gardé tel quel
  // (pixel art net, pas de bulle pâle de jour ; la bible interdit les dégradés lissés)
  const T = Math.round(255 * (c.alpha_min ?? 0.3));
  for (const f of frames) for (let i = 3; i < f.clear.length; i += 4) if (f.clear[i] < T) { f.clear[i] = 0; }
  // v2 : retire le mannequin des effets de statut (silhouette blanche, contour, corps brun) pour ne garder que flammes, éclairs, givre
  if (c.drop) for (const f of frames) for (let i = 0; i < f.clear.length; i += 4) {
    if (f.clear[i + 3] === 0) continue;
    const r = f.clear[i], g = f.clear[i + 1], b = f.clear[i + 2], lum = (0.3 * r + 0.59 * g + 0.11 * b) / 255, mx = Math.max(r, g, b), mn = Math.min(r, g, b);
    if ((c.drop.lum_below && lum < c.drop.lum_below) || (c.drop.blanc && mn > c.drop.blanc && mx - mn < 40) || (c.drop.rouille && r < c.drop.rouille && r > g && g > b && lum < 0.5) || (c.drop.chaud && r > b + c.drop.chaud)) f.clear[i + 3] = 0;
  }
  // monde : retire les pixels très saturés (étincelles jaunes du « poof ») ; c.sans_eclat = n premières images (flash blanc)
  if (c.sat_max) for (const f of frames) for (let i = 0; i < f.clear.length; i += 4) {
    if (f.clear[i + 3] === 0) continue;
    const mx = Math.max(f.clear[i], f.clear[i + 1], f.clear[i + 2]), mn = Math.min(f.clear[i], f.clear[i + 1], f.clear[i + 2]);
    if (mx > 0 && (mx - mn) / mx > c.sat_max && (mx - mn) > 60) f.clear[i + 3] = 0;
  }
  // feux : retire les pixels gris (fumée des bouffées éteintes) : la fumée est celle du jeu
  if (c.grey_drop) for (const f of frames) for (let i = 0; i < f.clear.length; i += 4) {
    if (f.clear[i + 3] > 0 && Math.max(f.clear[i], f.clear[i + 1], f.clear[i + 2]) - Math.min(f.clear[i], f.clear[i + 1], f.clear[i + 2]) < c.grey_drop) f.clear[i + 3] = 0;
  }
  // v2 : retire les images où le corps du mannequin est plein (masse opaque nettement plus dense que la médiane)
  if (c.dense) {
    const cnt = frames.map((f) => { let n = 0; for (let i = 3; i < f.clear.length; i += 4) if (f.clear[i] > 0) n++; return n; });
    const med = [...cnt].sort((a, b) => a - b)[Math.floor(cnt.length / 2)];
    frames = frames.filter((f, i) => cnt[i] <= c.dense * med);
  }
  // v4 passe 2/3 : `cut_haut` (0-1) = ne garde que la part basse de l'effet (retire les bulles de fumée qui flottent au-dessus des flammes)
  if (c.cut_haut) {
    let ya = h, yb = -1;
    for (const f of frames) for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) if (f.clear[(y * w + x) * 4 + 3] > 40) { if (y < ya) ya = y; if (y > yb) yb = y; }
    const lim = Math.round(ya + (yb - ya) * (1 - c.cut_haut));
    for (const f of frames) for (let y = 0; y < Math.min(lim, h); y++) for (let x = 0; x < w; x++) f.clear[(y * w + x) * 4 + 3] = 0;
  }
  // combat (v3) : `thick` = épaissit d'un pixel (copie la couleur vers la droite et le bas), `outline` = liseré sombre d'un pixel
  // (lisible sur fond pâle : neige, ciel, squelette clair) ; les images sont traitées avant le recadrage.
  if (c.thick || c.outline) {
    const oc = c.outline ? [parseInt(c.outline.slice(1, 3), 16), parseInt(c.outline.slice(3, 5), 16), parseInt(c.outline.slice(5, 7), 16)] : null;
    for (const f of frames) {
      const src = f.clear, A = (x, y) => (x < 0 || y < 0 || x >= w || y >= h) ? 0 : src[(y * w + x) * 4 + 3];
      let cur = src;
      if (c.thick) {
        const out = new Uint8ClampedArray(src);
        for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
          const i = (y * w + x) * 4;
          if (src[i + 3] === 0) for (const [dx, dy] of [[-1, 0], [0, -1], [-1, -1]]) {
            const xx = x + dx, yy = y + dy; if (xx < 0 || yy < 0) continue;
            const j = (yy * w + xx) * 4; if (src[j + 3] > 0) { out[i] = src[j]; out[i + 1] = src[j + 1]; out[i + 2] = src[j + 2]; out[i + 3] = 255; break; }
          }
        }
        cur = out;
      }
      if (oc) {
        const out = new Uint8ClampedArray(cur);
        for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
          const i = (y * w + x) * 4;
          if (cur[i + 3] === 0 && [[1, 0], [-1, 0], [0, 1], [0, -1]].some(([dx, dy]) => { const xx = x + dx, yy = y + dy; return xx >= 0 && yy >= 0 && xx < w && yy < h && cur[(yy * w + xx) * 4 + 3] > 0; })) { out[i] = oc[0]; out[i + 1] = oc[1]; out[i + 2] = oc[2]; out[i + 3] = 255; }
        }
        cur = out;
      }
      f.clear = cur;
    }
  }
  // boîte englobante de l'alpha sur toutes les images
  let x0 = w, y0 = h, x1 = -1, y1 = -1; const th = c.seuil ?? 3;
  for (const f of frames) for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) if (f.clear[(y * w + x) * 4 + 3] > th) { if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y; }
  const pad = 2; x0 = Math.max(0, x0 - pad); y0 = Math.max(0, y0 - pad); x1 = Math.min(w - 1, x1 + pad); y1 = Math.min(h - 1, y1 + pad);
  if (c.recadrer === false) { x0 = 0; y0 = 0; x1 = w - 1; y1 = h - 1; }
  const cw = x1 - x0 + 1, ch = y1 - y0 + 1, n = frames.length;
  const cols = Math.min(n, Math.max(1, Math.ceil(Math.sqrt((n * ch) / cw)))), rows = Math.ceil(n / cols);
  const W = cols * cw, H = rows * ch, sheet = new Uint8ClampedArray(W * H * 4);
  const json = { frames: [], meta: {} };
  frames.forEach((f, i) => {
    const ox = (i % cols) * cw, oy = Math.floor(i / cols) * ch;
    for (let y = 0; y < ch; y++) for (let x = 0; x < cw; x++) { const s = ((y + y0) * w + (x + x0)) * 4, d = ((oy + y) * W + ox + x) * 4; for (let k = 0; k < 4; k++) sheet[d + k] = f.clear[s + k]; }
    json.frames.push({ filename: `${c.name} ${i}`, frame: { x: ox, y: oy, w: cw, h: ch }, rotated: false, trimmed: false, spriteSourceSize: { x: 0, y: 0, w: cw, h: ch }, sourceSize: { w: cw, h: ch }, duration: Math.round(1000 / fps) });
  });
  const o = fx.meta.origin;
  json.meta = { app: "https://github.com/patch-gg/pixelfx", version: "1", image: `${c.name}.png`, format: "RGBA8888", size: { w: W, h: H }, scale: "1",
    frameTags: [{ name: c.name, from: 0, to: n - 1, direction: "forward" }],
    pixelfx: { id: c.id, name: fx.meta.name, fps, loop: !!fx.meta.loop && !c.t_max, frames: n, frameSize: [cw, ch], pivot: c.pivot ?? [o[0] + mg - x0, o[1] + mg - y0], columns: cols, licence: "MIT, patch-gg/pixelfx" } };
  writeFileSync(join(out, `${c.name}.png`), png.encodePNG(W, H, sheet));
  writeFileSync(join(out, `${c.name}.json`), JSON.stringify(json, null, 1));
  report.push(`${c.name.padEnd(18)} ${c.id.padEnd(28)} ${n}f @${fps} ${cw}x${ch} (sheet ${W}x${H}) pivot ${json.meta.pixelfx.pivot}`);
}
console.log(report.join("\n"));
