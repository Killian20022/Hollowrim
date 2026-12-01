#!/usr/bin/env python3
"""Génère (sans dépendance) les planches PixelFX de la passe 3 créatures : neige_gerbe, buee_froide, butin_or, respawn_lueur.
Usage : python3 gen_creatures_v3.py <dossier assets/fx/pixelfx>. Pixel art gros pixels, palettes froides / dorées, déterministe."""
import json, math, random, struct, sys, zlib

def png(path, w, h, px):
    raw = b"".join(b"\x00" + bytes(c for p in px[y * w:(y + 1) * w] for c in p) for y in range(h))
    def ch(t, d):
        c = struct.pack(">I", len(d)) + t + d
        return c + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + ch(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) + ch(b"IDAT", zlib.compress(raw, 9)) + ch(b"IEND", b""))

class Feuille:
    def __init__(s, nom, fw, fh, n, cols, fps, pivot, fid):
        s.nom, s.fw, s.fh, s.n, s.cols, s.fps, s.pivot, s.fid = nom, fw, fh, n, cols, fps, pivot, fid
        s.rows = (n + cols - 1) // cols
        s.W, s.H = fw * cols, fh * s.rows
        s.px = [(0, 0, 0, 0)] * (s.W * s.H)
    def pset(s, f, x, y, c):
        x, y = int(round(x)), int(round(y))
        if 0 <= x < s.fw and 0 <= y < s.fh:
            ox, oy = (f % s.cols) * s.fw, (f // s.cols) * s.fh
            s.px[(oy + y) * s.W + ox + x] = c
    def rect(s, f, x, y, w, h, c):
        for j in range(h):
            for i in range(w):
                s.pset(f, x + i, y + j, c)
    def disque(s, f, cx, cy, r, c, fade=0.0):
        for j in range(int(-r), int(r) + 1):
            for i in range(int(-r), int(r) + 1):
                if i * i + j * j <= r * r:
                    if fade > 0 and ((int(cx) + i + int(cy) + j) & 1) and random.random() < fade:
                        continue
                    s.pset(f, cx + i, cy + j, c)
    def ecrire(s, dossier):
        png(f"{dossier}/{s.nom}.png", s.W, s.H, s.px)
        fr = [{"filename": f"{s.nom} {i}", "frame": {"x": (i % s.cols) * s.fw, "y": (i // s.cols) * s.fh, "w": s.fw, "h": s.fh}, "rotated": False, "trimmed": False,
               "spriteSourceSize": {"x": 0, "y": 0, "w": s.fw, "h": s.fh}, "sourceSize": {"w": s.fw, "h": s.fh}, "duration": int(1000 / s.fps)} for i in range(s.n)]
        meta = {"app": "gen_creatures_v3.py (Hollowrim)", "version": "1", "image": f"{s.nom}.png", "format": "RGBA8888", "size": {"w": s.W, "h": s.H}, "scale": "1",
                "frameTags": [{"name": s.nom, "from": 0, "to": s.n - 1, "direction": "forward"}],
                "pixelfx": {"id": s.fid, "name": s.nom, "fps": s.fps, "loop": False, "frames": s.n, "frameSize": [s.fw, s.fh], "pivot": s.pivot, "columns": s.cols, "licence": "original Hollowrim"}}
        json.dump({"frames": fr, "meta": meta}, open(f"{dossier}/{s.nom}.json", "w"), indent=1)

def neige_gerbe(d):
    random.seed(11)
    F = Feuille("neige_gerbe", 96, 112, 18, 6, 24, [48, 108], "creatures/neige-gerbe")
    blanc, clair, bleu, ombre = (255, 255, 255, 255), (206, 220, 240, 255), (150, 174, 208, 255), (110, 134, 172, 255)
    flocons = [(random.uniform(-9, 9), random.uniform(-44, -26), random.uniform(0.7, 1.4), random.choice([3, 4, 4, 5]), random.choice([blanc, blanc, clair, bleu])) for _ in range(70)]
    bouffees = [(random.uniform(-34, 34), random.uniform(5, 11)) for _ in range(8)]
    for f in range(F.n):
        u = f / (F.n - 1)
        for bx, r in bouffees:   # nuage rasant : grossit, monte un peu, s'éclaircit par damier
            rr = r * (0.6 + 1.1 * min(1, u * 2.2))
            F.disque(f, 48 + bx * (0.4 + 0.9 * u), 98 - 18 * math.sqrt(u) - rr * 0.4, rr, bleu if u > 0.35 else clair, fade=max(0.0, (u - 0.3) * 1.4))
            F.disque(f, 48 + bx * (0.4 + 0.9 * u), 98 - 18 * math.sqrt(u) - rr * 0.9, rr * 0.7, clair if u < 0.6 else bleu, fade=max(0.0, (u - 0.3) * 1.6))
        t = u * 1.5
        for vx, vy, k, tail, c in flocons:   # gerbe balistique
            x = 48 + vx * 22 * t * k * (1 if vx > 0 else 1)
            y = 100 + vy * 3.0 * t * k + 75 * t * t * k
            if y < 108 and F.fw > x > 0:
                F.rect(f, x, y, tail, tail, c)
                if tail > 2:
                    F.rect(f, x + 1, y + 1, tail - 2, tail - 2, blanc)
    F.ecrire(d)

def buee(d):
    """Buée fine : petits pixels bleutés semi-transparents qui dérivent (aucun aplat)."""
    random.seed(5)
    F = Feuille("buee_froide", 64, 48, 20, 5, 20, [8, 26], "creatures/buee-froide")
    cols = [(196, 218, 240, 150), (150, 184, 224, 130), (120, 156, 204, 110)]
    gr = [(random.uniform(-4, 4), random.uniform(-5, 5), random.uniform(0.6, 1.3), random.choice([3, 3, 4]), random.choice(cols)) for _ in range(46)]
    for f in range(F.n):
        u = f / (F.n - 1)
        for ox, oy, k, t, c in gr:
            if random.random() < u * 0.9:   # s'effiloche en fin de vie
                continue
            x = 8 + 46 * math.sqrt(u) * k + ox * (0.5 + u * 2)
            y = 26 - 9 * u + oy * (0.3 + u * 1.6)
            F.rect(f, x, y, t, t, c)
    F.ecrire(d)

def eclats_sol(d):
    """Éclats anguleux de neige / terre sombre qui jaillissent du sol puis retombent (~0,65 s)."""
    random.seed(23)
    F = Feuille("eclats_sol", 96, 112, 16, 4, 24, [48, 108], "creatures/eclats-sol")
    cols = [(226, 236, 248, 255), (170, 190, 218, 255), (84, 68, 58, 255), (50, 42, 38, 255)]
    poids = [3, 2, 3, 2]
    ec = []
    for _ in range(80):
        a = random.uniform(0, 2 * math.pi)
        r0 = random.uniform(6, 34)
        ec.append((48 + math.cos(a) * r0, 104 + math.sin(a) * 4, math.cos(a) * random.uniform(8, 22), random.uniform(60, 100),
                   random.choice([3, 4, 4, 5, 6]), random.choices(cols, poids)[0], random.choice([0, 1, 2])))
    for f in range(F.n):
        t = f / 24.0
        for x0, y0, vx, vy, tail, c, forme in ec:
            x = x0 + vx * t
            y = y0 - vy * t + 150 * t * t   # jaillit, retombe
            if y > 106:
                continue
            if forme == 0:
                F.rect(f, x, y, tail, tail, c)
            elif forme == 1:   # éclat allongé / anguleux
                F.rect(f, x, y, tail + 1, max(1, tail - 2), c)
                F.rect(f, x + 1, y - 1, max(1, tail - 2), tail, c)
            else:   # triangle
                for j in range(tail):
                    F.rect(f, x, y + j, tail - j, 1, c)
    F.ecrire(d)

def butin(d):
    random.seed(3)
    F = Feuille("butin_or", 64, 64, 16, 8, 24, [32, 32], "creatures/butin-or")
    or1, or2, or3, blanc = (255, 244, 170, 255), (255, 210, 58, 255), (232, 150, 24, 255), (255, 255, 235, 255)
    etoiles = [(random.uniform(0, 6.283), random.uniform(10, 26), random.choice([2, 2, 3])) for _ in range(14)]
    for f in range(F.n):
        u = f / (F.n - 1)
        if u < 0.35:   # éclair central
            r = 6 + 22 * (u / 0.35)
            F.disque(f, 32, 32, r, or2)
            F.disque(f, 32, 32, r * 0.65, or1)
            F.disque(f, 32, 32, r * 0.3, blanc)
        else:           # anneau net qui part vers l'extérieur
            r = 28 + 3 * (u - 0.35)
            for a in range(0, 360, 4):
                x, y = 32 + r * math.cos(math.radians(a)), 32 + r * math.sin(math.radians(a))
                if u < 0.75 or a % 8 == 0:
                    F.rect(f, x - 1, y - 1, 3, 3, or2 if u < 0.6 else or3)
        for k in range(8 if u < 0.5 else 0):   # 8 rayons (début seulement)
            a = k * math.pi / 4 + u
            for s in range(int(6 + 24 * min(1, u * 3))):
                if u < 0.6 or s % 2 == 0:
                    F.rect(f, 32 + (6 + s) * math.cos(a), 32 + (6 + s) * math.sin(a), 2, 2, or1 if s < 12 else or2)
        for a, r0, tl in etoiles:   # étoiles qui montent
            x, y = 32 + r0 * math.cos(a) * (0.6 + u), 32 + r0 * math.sin(a) * (0.6 + u) - 22 * u
            if u > 0.2 and (f + int(a * 3)) % 3 != 0:
                F.rect(f, x - tl, y, tl * 2 + 1, 1, or1)
                F.rect(f, x, y - tl, 1, tl * 2 + 1, or1)
                F.rect(f, x, y, 1, 1, blanc)
    F.ecrire(d)

def respawn(d):
    random.seed(9)
    F = Feuille("respawn_lueur", 96, 160, 26, 6, 16, [48, 150], "creatures/respawn-lueur")
    blanc, cyan1, cyan2, cyan3 = (255, 255, 255, 255), (190, 250, 255, 255), (96, 214, 246, 255), (40, 150, 214, 255)
    motes = [(random.uniform(0, 6.283), random.uniform(6, 34), random.uniform(0.0, 0.5), random.uniform(0.7, 1.4), random.choice([2, 3, 3])) for _ in range(46)]
    for f in range(F.n):
        u = f / (F.n - 1)
        mont = min(1.0, u / 0.22)                    # la colonne monte
        fade = 1.0 if u < 0.7 else max(0.0, (1 - u) / 0.3)
        haut = int(140 * mont)
        for y in range(150 - haut, 150):             # colonne : bords en damier, cœur plein
            ty = (150 - y) / 140
            w = 12 - 4 * ty * (1.0 - fade * 0.4)
            for x in range(int(-w), int(w) + 1):
                if random.random() > fade + 0.15 and ((x + y) & 1):
                    continue
                c = blanc if abs(x) < w * 0.25 else cyan1 if abs(x) < w * 0.55 else cyan2 if abs(x) < w * 0.85 else cyan3
                if abs(x) >= w * 0.55 and ((x + y) & 1) and ty > 0.5:
                    continue
                F.pset(f, 48 + x, y, c)
        rr = 14 + 32 * min(1.0, u / 0.6)             # anneau au sol : ellipse nette
        for a in range(0, 360, 3):
            x, y = 48 + rr * math.cos(math.radians(a)), 150 + 0.30 * rr * math.sin(math.radians(a))
            if fade > 0.5 or a % 6 == 0:
                F.rect(f, x - 1, y - 1, 3, 2, cyan1 if a % 12 else blanc)
        if u < 0.3:                                  # flash au sol
            F.disque(f, 48, 150, 24 * (1 - u / 0.3) + 6, cyan1, fade=0.5)
        for a, rad, ph, v, sz in motes:              # esprits qui montent en tournant
            t = (u * 1.3 + ph) % 1.0
            x = 48 + rad * math.cos(a + 5 * t * v) * (1 - 0.35 * t)
            y = 148 - 138 * t * v
            if y > 4 and u * 1.3 > ph * 0.6 and fade > 0.2:
                F.rect(f, x, y, sz, sz, blanc if sz == 3 else cyan1)
    F.ecrire(d)

if __name__ == "__main__":
    dossier = sys.argv[1]
    for g in (neige_gerbe, buee, eclats_sol, butin, respawn):
        g(dossier)
    print("OK")
