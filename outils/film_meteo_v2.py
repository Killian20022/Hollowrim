"""Film + planches de fx/meteo_v2 (pluie pixel sur l'eau, ruissellement, éclairs) depuis les captures de outils/capture_meteo.gd.
   uv run --with pillow python outils/film_meteo_v2.py <captures_apres> <captures_avant> <sortie> [suffixe]
   <captures_*>/<cas>/NNN.png (640x360, 30 ips) ; produit film_meteo_v2.mp4 (1280x720, 30 ips), planche_16.png, planche_avant_apres.png."""
import os, sys, glob, shutil, subprocess
from PIL import Image, ImageDraw, ImageFont

apres, avant, out = sys.argv[1], sys.argv[2], sys.argv[3]
V = sys.argv[4] if len(sys.argv) > 4 else "v2"   # suffixe des livrables (v2, v3...)
os.makedirs(out, exist_ok=True)
FONT = ImageFont.truetype("/mnt/c/Windows/Fonts/consola.ttf", 26)
FONT_P = ImageFont.truetype("/mnt/c/Windows/Fonts/consola.ttf", 16)
SEQ = [("riviere_averse", "AVERSE - impacts sur la riviere"),
       ("cascade_orage_nuit", "ORAGE DE NUIT - eau libre"),
       ("toit_averse", "AVERSE - rideau de gouttes du toit"),
       ("rocher_averse", "AVERSE - pluie sur les rochers"),
       ("orage_eclairs", "ORAGE DE NUIT - eclairs")]

def liste(src, cas):
    return sorted(glob.glob(f"{src}/{cas}/*.png"))

def label(im, texte, font=FONT):
    d = ImageDraw.Draw(im, "RGBA")
    w = d.textlength(texte, font=font)
    d.rectangle([0, 0, w + 18, font.size + 14], fill=(0, 0, 0, 170))
    d.text((9, 6), texte, font=font, fill=(235, 240, 250))

def grand(f, texte=None):
    im = Image.open(f).convert("RGB").resize((1280, 720), Image.NEAREST)
    if texte:
        label(im, texte)
    return im

tmp = f"{out}/_frames"
shutil.rmtree(tmp, ignore_errors=True)
os.makedirs(tmp)
n = 0
def pousse(im):
    global n
    im.save(f"{tmp}/{n:05d}.png")
    n += 1

for cas, titre in SEQ:
    for f in liste(apres, cas):
        pousse(grand(f, titre))
# moment clé ralenti x4 : le premier éclair
fe = liste(apres, "orage_eclairs")
for f in fe[8:24]:
    im = grand(f, "ECLAIR - ralenti x4")
    for _ in range(4):
        pousse(im)

# détail x2 (vue joueur recadrée, pixels intacts) : rideau du toit au ralenti, pluie sur le rocher
def zoom(f, box, texte):
    im = Image.open(f).convert("RGB").crop(box).resize((1280, 720), Image.NEAREST)
    label(im, texte)
    return im
ft = liste(apres, "toit_averse")
for f in ft[30:60]:
    im = zoom(f, (150, 110, 470, 290), "DETAIL x2 - rideau sous l'avant-toit, ralenti x2")
    pousse(im); pousse(im)
fr = liste(apres, "rocher_averse")
for f in fr[30:90]:
    pousse(zoom(f, (160, 90, 480, 270), "DETAIL x2 - la pluie rebondit sur le rocher"))
subprocess.run([os.path.expanduser("~/bin/ffmpeg"), "-loglevel", "error", "-y", "-framerate", "30", "-i", f"{tmp}/%05d.png",
                "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "16", f"{out}/film_meteo_{V}.mp4"], check=True)
shutil.rmtree(tmp)

# planche de 16 images (4x4, 640x360 chacune -> 2560x1440)
cells = []
for cas, titre in SEQ:
    fs = liste(apres, cas)
    k = 4 if cas != "orage_eclairs" else 0
    pick = [fs[int(i * (len(fs) - 1) / 3)] for i in range(4)] if cas != "orage_eclairs" else [fs[i] for i in (10, 12, 56, 96)]
    for f in pick[: (4 if len(cells) < 12 else 16 - len(cells))]:
        if len(cells) < 16:
            im = Image.open(f).convert("RGB")
            label(im, titre.split(" - ")[1], FONT_P)
            cells.append(im)
pl = Image.new("RGB", (2560, 1440))
for i, im in enumerate(cells[:16]):
    pl.paste(im, ((i % 4) * 640, (i // 4) * 360))
pl.save(f"{out}/planche_16_{V}.png")

# avant / après : même vue, même image
lignes = []
for cas, titre in SEQ:
    a, b = liste(avant, cas), liste(apres, cas)
    if not a or not b:
        continue
    i = min(len(a), len(b)) // 2 if cas != "orage_eclairs" else 56
    ia = Image.open(a[min(i, len(a) - 1)]).convert("RGB"); label(ia, "AVANT - " + titre.split(" - ")[1], FONT_P)
    ib = Image.open(b[min(i, len(b) - 1)]).convert("RGB"); label(ib, "APRES - " + titre.split(" - ")[1], FONT_P)
    lignes.append((ia, ib))
pa = Image.new("RGB", (1280, 360 * len(lignes)))
for k, (ia, ib) in enumerate(lignes):
    pa.paste(ia, (0, 360 * k)); pa.paste(ib, (640, 360 * k))
pa.save(f"{out}/planche_avant_apres_{V}.png")
print("OK", n, "images,", len(cells), "cases,", len(lignes), "lignes")
