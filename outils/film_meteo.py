"""Montage du film et de la planche de la météo (fx/meteo) à partir des captures de outils/capture_meteo.gd.
   uv run --with pillow python outils/film_meteo.py <dossier_captures> <dossier_sortie>
   Produit film_meteo.mp4 (1280x720, 30 ips) et planche_meteo.png ; ffmpeg doit être dans le PATH."""
import os, sys, glob, shutil, subprocess
from PIL import Image, ImageDraw, ImageFont

src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
FONT = ImageFont.truetype("/mnt/c/Windows/Fonts/consola.ttf", 20)
FONT_P = ImageFont.truetype("/mnt/c/Windows/Fonts/consola.ttf", 13)
NOMS = {"clair": "CIEL CLAIR", "neige_legere": "NEIGE LEGERE", "neige_forte": "NEIGE FORTE", "blizzard": "BLIZZARD",
        "averse": "AVERSE", "orage": "ORAGE", "brume": "BRUME BASSE"}

def liste(cas):
    return sorted(glob.glob(f"{src}/{cas}/*.png"))

def label(im, texte, font=FONT):
    d = ImageDraw.Draw(im, "RGBA")
    w = d.textlength(texte, font=font)
    d.rectangle([0, 0, w + 14, font.size + 10], fill=(0, 0, 0, 170))
    d.text((7, 4), texte, font=font, fill=(235, 240, 250))

def cell(cas, t, fps, taille=(640, 360), texte=None):
    fichiers = liste(cas)
    i = min(int(t * fps), len(fichiers) - 1)
    im = Image.open(fichiers[i]).convert("RGB").resize(taille, Image.NEAREST)
    if texte:
        label(im, texte)
    return im

def etat_jn(e, jn):
    return f"{NOMS[e]} - {'JOUR' if jn == 'jour' else 'NUIT'}"

frames = []
tmp = f"{out}/_frames"
shutil.rmtree(tmp, ignore_errors=True)
os.makedirs(tmp)
n = 0
def pousse(im):
    global n
    im.save(f"{tmp}/{n:05d}.jpg", quality=94)
    n += 1

def slide_duree(d, composer):
    for k in range(int(d * 30)):
        pousse(composer(k / 30.0))

def grille(cellules):
    im = Image.new("RGB", (1280, 720))
    for (x, y), c in zip([(0, 0), (640, 0), (0, 360), (640, 360)], cellules):
        im.paste(c, (x, y))
    return im

paires = [("clair", "neige_legere"), ("neige_forte", "blizzard"), ("averse", "orage")]
for a, b in paires:
    slide_duree(2.5, lambda t, a=a, b=b: grille([cell(f"{a}_jour", t, 20, texte=etat_jn(a, "jour")), cell(f"{a}_nuit", t, 20, texte=etat_jn(a, "nuit")),
                                                 cell(f"{b}_jour", t, 20, texte=etat_jn(b, "jour")), cell(f"{b}_nuit", t, 20, texte=etat_jn(b, "nuit"))]))
# brume + pluie sur l'eau
slide_duree(3.3, lambda t: grille([cell("brume_jour", t, 20, texte=etat_jn("brume", "jour")), cell("brume_nuit", t, 20, texte=etat_jn("brume", "nuit")),
                                   cell("eau_averse", t, 30, texte="PLUIE SUR L'EAU - AVERSE"), cell("eau_orage", t, 30, texte="PLUIE SUR L'EAU - ORAGE")]))
# transition : clair -> blizzard -> averse -> orage -> clair (fondus accélérés x5)
suite = ["BLIZZARD", "AVERSE", "ORAGE", "CIEL CLAIR"]
nt = len(liste("transition"))
def trans(t):
    i = min(int(t * 20), nt - 1)
    im = Image.open(liste("transition")[i]).convert("RGB").resize((1280, 720), Image.NEAREST)
    label(im, "TRANSITION (fondus x5) -> " + suite[min(int(i * 3 / 170), 3)])
    return im
slide_duree(nt / 20.0, trans)
# orage : éclairs lointains (flash du ciel + trait pixel)
slide_duree(len(liste("orage_eclairs")) / 30.0, lambda t: (lambda im: (label(im, "ORAGE - ECLAIRS LOINTAINS + TONNERRE DECALE"), im)[1])(
    Image.open(liste("orage_eclairs")[min(int(t * 30), len(liste("orage_eclairs")) - 1)]).convert("RGB").resize((1280, 720), Image.NEAREST)))
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", "30", "-i", f"{tmp}/%05d.jpg", "-c:v", "libx264", "-crf", "17", "-pix_fmt", "yuv420p",
                f"{out}/film_meteo.mp4"], check=True)
shutil.rmtree(tmp, ignore_errors=True)

# planche : 7 états x (jour, nuit) + une ligne d'événements
W, H = 320, 180
etats = ["clair", "neige_legere", "neige_forte", "blizzard", "averse", "orage", "brume"]
planche = Image.new("RGB", (W * 7, H * 3), (10, 12, 18))
for c, e in enumerate(etats):
    for r, jn in enumerate(["jour", "nuit"]):
        fs = liste(f"{e}_{jn}")
        im = Image.open(fs[len(fs) * 3 // 4]).convert("RGB").resize((W, H), Image.NEAREST)
        label(im, f"{NOMS[e]} {jn.upper()}", FONT_P)
        planche.paste(im, (c * W, r * H))
extras = []
tf = liste("transition")
for k, txt in [(int(len(tf) * 0.18), "-> blizzard"), (int(len(tf) * 0.45), "-> averse"), (int(len(tf) * 0.72), "-> orage")]:
    extras.append((tf[k], "TRANSITION " + txt))
ef = liste("eau_averse")
extras.append((ef[len(ef) // 2], "PLUIE SUR L'EAU (averse)"))
eo = liste("eau_orage")
extras.append((eo[len(eo) * 2 // 3], "PLUIE SUR L'EAU (orage)"))
ec = liste("orage_eclairs")
# image la plus lumineuse = le flash
def lum(p):
    return sum(Image.open(p).convert("L").resize((16, 9)).getdata())
claires = sorted(ec, key=lum, reverse=True)
extras.append((claires[0], "ECLAIR : FLASH + TRAIT"))
extras.append((claires[len(claires) // 3] if len(claires) > 3 else claires[0], "ECLAIR (rappel)"))
for c, (p, txt) in enumerate(extras[:7]):
    im = Image.open(p).convert("RGB").resize((W, H), Image.NEAREST)
    label(im, txt, FONT_P)
    planche.paste(im, (c * W, 2 * H))
planche.save(f"{out}/planche_meteo.png")
print("FILM_OK", n, "images")
