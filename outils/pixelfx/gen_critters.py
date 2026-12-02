#!/usr/bin/env python3
"""Planches PixelFX des « petites bêtes » (fx/critters, 2026-12-02), originales Hollowrim, sans dépendance.
Usage : python3 gen_critters.py <dossier assets/fx/pixelfx> [<dossier des planches du pack déjà exportées : corbeau_vol.*>]
Pixel art en ASCII (gros pixels, palettes froides de la bible), chaque planche en deux sens (droite = « nom », gauche = « nom_g »)
car le sprite est un billboard : le sens est choisi selon le côté de l'écran vers lequel la bête se déplace.
Le corbeau en vol vient du pack (critters/bird, MIT) recoloré par outils/pixelfx/config_critters.json : ici on le retourne et on lui noircit le bec."""
import json, math, struct, sys, zlib, os

def png(path, w, h, px):
    raw = b"".join(b"\x00" + bytes(c for p in px[y * w:(y + 1) * w] for c in p) for y in range(h))
    def ch(t, d):
        c = struct.pack(">I", len(d)) + t + d
        return c + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + ch(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) + ch(b"IDAT", zlib.compress(raw, 9)) + ch(b"IEND", b""))

def lire_png(path):
    d = open(path, "rb").read()
    p = 8; idat = b""; w = h = 0
    while p < len(d):
        n = struct.unpack(">I", d[p:p + 4])[0]; t = d[p + 4:p + 8]; c = d[p + 8:p + 8 + n]
        if t == b"IHDR": w, h = struct.unpack(">II", c[:8])
        if t == b"IDAT": idat += c
        p += 12 + n
    raw = zlib.decompress(idat); bpp = 4; st = w * bpp; out = bytearray(); prev = bytearray(st); i = 0
    for y in range(h):
        f = raw[i]; i += 1; ln = bytearray(raw[i:i + st]); i += st
        for x in range(st):
            a = ln[x - bpp] if x >= bpp else 0; b = prev[x]; c2 = prev[x - bpp] if x >= bpp else 0
            if f == 1: ln[x] = (ln[x] + a) & 255
            elif f == 2: ln[x] = (ln[x] + b) & 255
            elif f == 3: ln[x] = (ln[x] + ((a + b) >> 1)) & 255
            elif f == 4:
                pa, pb, pc = abs(b - c2), abs(a - c2), abs(a + b - 2 * c2)
                ln[x] = (ln[x] + (a if pa <= pb and pa <= pc else (b if pb <= pc else c2))) & 255
        out += ln; prev = ln
    return w, h, [tuple(out[(y * w + x) * 4:(y * w + x) * 4 + 4]) for y in range(h) for x in range(w)]

def hexc(s): return (int(s[1:3], 16), int(s[3:5], 16), int(s[5:7], 16), 255)

CLEAR = (0, 0, 0, 0)

def ecrire(dossier, nom, cadres, pal, fps, boucle, pivot, outline=None, miroir=True, fid=""):
    """cadres : liste de grilles (liste de chaînes de même largeur) ; pal : caractère -> '#rrggbb' ; pivot (x, y) en px depuis le haut gauche."""
    fh, fw = len(cadres[0]), len(cadres[0][0])
    grilles = []
    for g in cadres:
        px = [[pal[c] and hexc(pal[c]) or CLEAR if c != "." else CLEAR for c in row] for row in g]
        if outline:
            oc = hexc(outline)
            cp = [r[:] for r in px]
            for y in range(fh):
                for x in range(fw):
                    if px[y][x][3] == 0 and any(0 <= y + dy < fh and 0 <= x + dx < fw and px[y + dy][x + dx][3] for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                        cp[y][x] = oc
            px = cp
        grilles.append(px)
    ecrire_px(dossier, nom, grilles, fw, fh, fps, boucle, pivot, fid)
    if miroir:
        ecrire_px(dossier, nom + "_g", [[row[::-1] for row in g] for g in grilles], fw, fh, fps, boucle, (fw - pivot[0], pivot[1]), fid)

def ecrire_px(dossier, nom, grilles, fw, fh, fps, boucle, pivot, fid):
    n = len(grilles); cols = min(n, 8); rows = (n + cols - 1) // cols
    W, H = fw * cols, fh * rows
    sheet = [CLEAR] * (W * H)
    for i, g in enumerate(grilles):
        ox, oy = (i % cols) * fw, (i // cols) * fh
        for y in range(fh):
            for x in range(fw):
                sheet[(oy + y) * W + ox + x] = g[y][x]
    png(f"{dossier}/{nom}.png", W, H, sheet)
    fr = [{"filename": f"{nom} {i}", "frame": {"x": (i % cols) * fw, "y": (i // cols) * fh, "w": fw, "h": fh}, "rotated": False, "trimmed": False,
           "spriteSourceSize": {"x": 0, "y": 0, "w": fw, "h": fh}, "sourceSize": {"w": fw, "h": fh}, "duration": int(1000 / fps)} for i in range(n)]
    meta = {"app": "gen_critters.py (Hollowrim)", "version": "1", "image": f"{nom}.png", "format": "RGBA8888", "size": {"w": W, "h": H}, "scale": "1",
            "frameTags": [{"name": nom, "from": 0, "to": n - 1, "direction": "forward"}],
            "pixelfx": {"id": fid or "critters/" + nom, "name": nom, "fps": fps, "loop": boucle, "frames": n, "frameSize": [fw, fh], "pivot": list(pivot), "columns": cols, "licence": "original Hollowrim"}}
    json.dump({"frames": fr, "meta": meta}, open(f"{dossier}/{nom}.json", "w"), indent=1)

def compose(fw, fh, couches):
    """couches : [(x, y, [lignes])] ; '.' = transparent (n'efface pas)."""
    g = [["."] * fw for _ in range(fh)]
    for x0, y0, rows in couches:
        for j, r in enumerate(rows):
            for i, c in enumerate(r):
                if c != "." and 0 <= y0 + j < fh and 0 <= x0 + i < fw:
                    g[y0 + j][x0 + i] = c
    return ["".join(r) for r in g]

# ============================================================================================ CORBEAU POSÉ
PAL_CORBEAU = {"K": "#14171f", "G": "#252b3c", "H": "#3b4560", "E": "#aab8d4", "B": "#48403a", "b": "#2c2724", "L": "#463c36"}
CORBEAU_CORPS = [
    "..........KKKKKKK.....",
    "........KKGGGGGKKK....",
    "......KKKGGHHGGGKKK...",
    "....KKKKGGGGGGGGKKKK..",
    "..KKKKKKGGGGGGGKKKKK..",
    ".KKKKKKKKKGGGKKKKKKK..",
    "KKKKKKKKKKKKKKKKKKK...",
    "..KKKKKKKKKKKKKKKKK...",
    "....KKKKKKKKKKKKK.....",
    "........L.....L.......",
    ".......LLL...LLL......",
]
CORBEAU_TETE = [
    "..KKKK...",
    ".KKKGKK..",
    ".KKKKEKBB",
    ".KKKKKKBb",
    "..KKKKK..",
    "...KKKK..",
]
CORBEAU_TETE_BAS = [
    "..KKKK...",
    ".KKKGKK..",
    ".KKKKEKB.",
    ".KKKKKKBB",
    "..KKKKKBb",
]
def corbeau_pose():
    fw, fh = 24, 18
    cadres = []
    for tete, hx, hy, cou in [(CORBEAU_TETE, 14, 1, []), (CORBEAU_TETE, 14, 2, []), (CORBEAU_TETE, 15, 1, []),
                              (CORBEAU_TETE_BAS, 16, 6, [(16, 5, ["..KKK", "..KKK"])]), (CORBEAU_TETE_BAS, 17, 8, [(16, 5, ["..KKK", "..KKK", "..KKK"])]),
                              (CORBEAU_TETE_BAS, 16, 6, [(16, 5, ["..KKK", "..KKK"])]), (CORBEAU_TETE, 14, 1, []), (CORBEAU_TETE, 14, 1, [])]:
        cadres.append(compose(fw, fh, [(0, 5, CORBEAU_CORPS)] + cou + [(hx, hy, tete)]))
    return cadres, (12, 16)

# ============================================================================================ RAT
PAL_RAT = {"K": "#5a534a", "G": "#7a7062", "H": "#9a8e7c", "V": "#b8aa94", "E": "#d8c0a8", "N": "#b08c88", "T": "#7a625e", "L": "#2c2826", "O": "#a07c78"}
RAT_A = [   # corps allongé (foulée étirée)
    "..............O.......",
    ".............OKK......",
    "...GGGGGGGGGGKKKKK....",
    ".GGKKKKKKKKKKKKKEKKN..",
    "TKKKKKKKKKKKKKKKKKKKN.",
    ".TTKKKKKKKKKKKKKKKK...",
    "...TKKVVVVVVVKKKKK....",
    "....LL.....LL..LL.....",
]
RAT_B = [   # foulée ramassée
    "..............O.......",
    ".............OKK......",
    "....GGGGGGGGGKKKKK....",
    "..GGKKKKKKKKKKKKKEKKN.",
    ".TKKKKKKKKKKKKKKKKKKN.",
    "TT.KKKKKKKKKKKKKKKK...",
    "..TTKKKVVVVVVKKKKK....",
    "......LL.LL..LL.......",
]
RAT_POSE = [   # assis, renifle
    "..........O...........",
    ".........OKK..........",
    ".......GGGKKKK........",
    "......GKKKKKKEKKN.....",
    ".....GKKKKKKKKKKKN....",
    "....GKKKKKKKKKKKK.....",
    "...GKKKKVVVKKKKK......",
    "TTTKKKKKVVVVKKKK......",
    "..TTKKKKKKKKKKK.......",
    "....LL..LLLL..........",
]
RAT_POSE2 = [l for l in RAT_POSE]
RAT_POSE2[3] = "......GKKKKKKEKKNN...."
RAT_POSE2[4] = ".....GKKKKKKKKKKKNN..."
def rat_court():
    return [compose(22, 10, [(0, 2, RAT_A)]), compose(22, 10, [(0, 2, RAT_B)])], (11, 10)
def rat_pose():
    fw, fh = 22, 10
    return [compose(fw, fh, [(0, 0, RAT_POSE)]), compose(fw, fh, [(0, 0, RAT_POSE)]), compose(fw, fh, [(0, 0, RAT_POSE2)]), compose(fw, fh, [(0, 0, RAT_POSE)])], (11, 10)

# ============================================================================================ LIÈVRE (pelage d'hiver)
PAL_LIEVRE = {"W": "#e4ebf5", "w": "#c4d0e4", "s": "#9aaacb", "d": "#7486ac", "T": "#2c303e", "E": "#1c1f2a", "N": "#a88c94", "I": "#d3a8b0"}
LIEVRE_POSE = [
    ".......TT..TT.........",
    ".......TW..TW.........",
    ".......WI..WI.........",
    ".......WI..WI.........",
    ".......WI..WI.........",
    ".......WW..WW.........",
    "........WWWWW.........",
    "........WWEWWWN.......",
    ".......WWWWWWWWN......",
    ".......wWWWWWWW.......",
    "......wWWWWWWWw.......",
    ".....wWWWWWWWWWw......",
    "....wWWWWWWWWWWw......",
    "...wWWWWWWWWWWWWw.....",
    "..wWWWWWWWWWWWWWw.W...",
    "..WWWWWWWWWWWWWWw.wW..",
    "..WWWWWWWWWWWWWsww.W..",
    "..wWWWWWWWWWWWsswwWW..",
    "...wssswwwwwsswwwWWWW.",
    "....ddssssssssdddwwww.",
]
LIEVRE_COURSE_A = [
    "................................",
    "......................TT........",
    ".....................TTww.......",
    "....................wTWWw.......",
    ".........wwwww.....wWWWw........",
    ".......wwWWWWWWw...wWWWw........",
    ".....wwWWWWWWWWWWwwWWWWWw.......",
    "....wWWWWWWWWWWWWWWWWWWWWWw.....",
    "...wWWWsWWWWWWWWWWWWWWWWWWWWN...",
    "..wWWWWssWWWWWWWWWWWWWWWWEWWWN..",
    "..wWWWWWsssWWWWWWWWWWWWWWWWWWWN.",
    ".wWWWWWWssswwWWWWWWWWWWWwwWWWN..",
    "wWWWsssdddswwswwsssswwwwdwsss...",
    "TTswwsdd...wddddddd...wdd..TT...",
    "TTTT.......................TTTT.",
    "................................",
]
LIEVRE_COURSE_B = [
    "................................",
    "................................",
    "................................",
    "....................TT..........",
    "...................TTww.........",
    "..........wwwww...wTWWw.........",
    "........wwWWWWWWwwwwWWWw........",
    "......wwWWWWWWWWWWWWWWWWw.......",
    ".....wWWWWWWWWWWWWWWWWWWWw......",
    "....wWWWsWWWWWWWWWWWWWWWWWWN....",
    "....wWWWssWWWWWWWWWWWWWEWWWWN...",
    "....wWWWWsssWWWWWWWWWWWWWWWWN...",
    ".....wwWWWsssswwwwwWWWWwwwwN....",
    ".......TTwwsssdddsswwdddTT......",
    ".......TTTT..TTTTTTTTT.TTTT.....",
    "................................",
]
def lievre_pose():
    fw, fh = 22, 20
    return [compose(fw, fh, [(0, 0, LIEVRE_POSE)])] * 4, (11, 20)

# ============================================================================================ POISSON QUI SAUTE (3 angles)
PAL_POISSON = {"K": "#1c2438", "B": "#2c3c5c", "S": "#7e92b4", "W": "#c8d6ea", "F": "#3a4a6c", "E": "#e8eef8", "d": "#a8c8e0"}
def poisson_cadres():
    return [
        "......FF........",
        ".....FKKKKK.....",
        "...FKKBBBBBKK...",
        ".FFFKBBBBBBBBKK.",
        "FF.FKSSBBBBBBKEK",
        ".FFFKSSSSSSWWWKK",
        "...FKWWWWWWWKK..",
        ".....KKKKKK.....",
    ]
def pivoter(base, ang, fw, fh):
    """tourne la grille (plus proche voisin) autour de son centre, y vers le bas ; ang en degrés (positif = nez vers le haut)."""
    h, w = len(base), len(base[0]); a = math.radians(ang); ca, sa = math.cos(a), math.sin(a)
    cx, cy = (w - 1) / 2, (h - 1) / 2
    out = [["."] * fw for _ in range(fh)]
    for y in range(fh):
        for x in range(fw):
            dx, dy = x - (fw - 1) / 2, y - (fh - 1) / 2
            sx = dx * ca - dy * sa * -1 * -1 if False else dx * ca + dy * sa * -1
            sy = dx * sa * -1 * -1 + dy * ca if False else -dx * sa * -1 + dy * ca
            # rotation inverse : (sx, sy) = R(-a)(dx, dy) avec y vers le bas et angle positif = nez vers le haut
            sx = dx * ca - dy * sa
            sy = dx * sa + dy * ca
            ix, iy = round(sx + cx), round(sy + cy)
            if 0 <= ix < w and 0 <= iy < h:
                out[y][x] = base[iy][ix]
    return ["".join(r) for r in out]
def poisson_saut():
    fw, fh = 18, 18
    b = poisson_cadres()
    return [pivoter(b, 50, fw, fh), pivoter(b, 25, fw, fh), pivoter(b, 0, fw, fh), pivoter(b, -25, fw, fh), pivoter(b, -55, fw, fh)], (9, 9)

# ============================================================================================ PHALÈNE
PAL_PHALENE = {"K": "#2a2e40", "g": "#6a7494", "h": "#98a4c0", "W": "#d2dae8", "b": "#40476a"}
PHAL = [
    ["....K...K....", ".WW..K.K..WW.", "WWWWhKKKhWWWW", "WWWWWbKbWWWWW", ".WWWWbKbWWWW.", "..hhWWKWWhh..", "....hhKhh...."],
    ["....K...K....", ".....K.K.....", "..WWhKKKhWW..", ".hWWWbKbWWWh.", "..hWWbKbWWh..", "...hhWKWhh...", "....hhKhh...."],
    ["....K...K....", ".....K.K.....", ".....WKW.....", "....hWKWh....", "....hWKWh....", ".....hKh.....", "......K......"],
    ["....K...K....", ".....K.K.....", "..WWhKKKhWW..", ".hWWWbKbWWWh.", "..hWWbKbWWh..", "...hhWKWhh...", "....hhKhh...."],
]
def phalene():
    return [compose(13, 7, [(0, 0, f)]) for f in PHAL], (6, 3)

# ============================================================================================ CORBEAU EN VOL (pack, recoloré) : retourné + bec noirci
def corbeau_vol(dossier, src):
    w, h, px = lire_png(f"{src}/corbeau_vol.png")
    meta = json.load(open(f"{src}/corbeau_vol.json"))
    fs = meta["meta"]["pixelfx"]["frameSize"]; fw, fh = fs
    pv = meta["meta"]["pixelfx"]["pivot"]; n = len(meta["frames"]); fps = int(1000 / meta["frames"][0]["duration"])
    bec = hexc("#3a342e")
    grilles = []
    for i in range(n):
        fr = meta["frames"][i]["frame"]
        g = []
        for y in range(fh):
            row = []
            for x in range(fw):
                p = px[(fr["y"] + y) * w + fr["x"] + x]
                if p[3] and p[0] > 150 and p[0] > p[2] + 60:   # bec orangé du pack -> corne sombre
                    p = bec if p[0] > 200 else hexc("#24201c")
                row.append(p)
            g.append(row)
        grilles.append(g)
    ecrire_px(dossier, "corbeau_vol", grilles, fw, fh, fps, True, tuple(pv), "critters/bird")
    ecrire_px(dossier, "corbeau_vol_g", [[r[::-1] for r in g] for g in grilles], fw, fh, fps, True, (fw - pv[0], pv[1]), "critters/bird")

if __name__ == "__main__":
    d = sys.argv[1]
    os.makedirs(d, exist_ok=True)
    # cadence >= 10 i/s et durée 0,2-4 s (contrôle de test_pixel_fx) : les images lentes sont répétées
    c, pv = corbeau_pose();  ecrire(d, "corbeau_pose", c, PAL_CORBEAU, 10, True, pv)
    c, pv = rat_court();     ecrire(d, "rat_court", c * 2, PAL_RAT, 14, True, pv)
    c, pv = rat_pose();      ecrire(d, "rat_pose", [f for f in c for _ in range(3)], PAL_RAT, 10, True, pv)
    c, pv = lievre_pose();   ecrire(d, "lievre_pose", c * 3, PAL_LIEVRE, 10, True, pv, outline="#5a6c92")
    c = [compose(32, 16, [(0, 0, LIEVRE_COURSE_A)]), compose(32, 16, [(0, 0, LIEVRE_COURSE_B)])]
    ecrire(d, "lievre_court", [c[0], c[0], c[1], c[1]], PAL_LIEVRE, 10, True, (16, 14), outline="#5a6c92")
    c, pv = poisson_saut();  ecrire(d, "poisson_saut", c, PAL_POISSON, 10, False, pv)
    c, pv = phalene();       ecrire(d, "phalene", c, PAL_PHALENE, 14, True, pv)
    if len(sys.argv) > 2:
        corbeau_vol(d, sys.argv[2])
    print("ok")
