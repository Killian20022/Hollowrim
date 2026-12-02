#!/usr/bin/env python3
"""Sons procéduraux du sort « Arrêt du temps » (Python pur, sans dépendance) -> assets/sons/arret_temps/*.wav
   python3 outils/gen_sons_arret_temps.py
   lancement : montée inversée + coup grave + cloche ; bourdon : 5 s de bourdon + tic-tac (la durée de l'arrêt) ; reprise : craquement + cloche
   cri_arret_temps_provisoire : voix de synthèse, REMPLACÉE dès que assets/sons/arret_temps/cri_arret_temps.ogg|wav existe (voir LISEZMOI.txt)."""
import math, random, struct, wave, os
SR = 22050
random.seed(7)
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "sons", "arret_temps")
os.makedirs(OUT, exist_ok=True)

def ecrire(nom, x, gain=0.8):
    m = max(1e-9, max(abs(v) for v in x))
    with wave.open(os.path.join(OUT, nom), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, v / m * gain)) * 32767)) for v in x))

def sil(d): return [0.0] * int(SR * d)
def mix(a, b, off=0.0, g=1.0):
    o = int(off * SR)
    if len(a) < o + len(b): a.extend([0.0] * (o + len(b) - len(a)))
    for i, v in enumerate(b): a[o + i] += v * g
    return a
def bruit_bas(n, k):  # bruit filtré passe-bas
    y, o = 0.0, []
    for _ in range(n):
        y += k * (random.uniform(-1, 1) - y); o.append(y)
    return o

def lancement():
    x = sil(1.9)
    n = int(SR * 0.55)
    mont = [bruit_bas(1, 0.2)[0] for _ in range(0)]
    r = bruit_bas(n, 0.12)
    mix(x, [r[i] * (i / n) ** 2.2 * 1.6 * math.sin(2 * math.pi * (300 + 900 * (i / n) ** 2) * i / SR) * 0.5 + r[i] * (i / n) ** 2 for i in range(n)], 0.0)
    t0 = 0.55
    boum = [math.sin(2 * math.pi * (38 + 40 * math.exp(-i / SR * 6)) * i / SR) * math.exp(-i / SR * 2.2) for i in range(int(SR * 1.3))]
    mix(x, boum, t0, 1.6)
    for k, f in enumerate([523, 785, 1318, 1760]):
        c = [math.sin(2 * math.pi * f * i / SR) * math.exp(-i / SR * (2.5 + k)) for i in range(int(SR * 1.2))]
        mix(x, c, t0, 0.35 / (k + 1))
    ecrire("lancement.wav", x)

def bourdon():
    n = int(SR * 5.0)
    x = [0.0] * n
    for i in range(n):
        t = i / SR
        env = min(1.0, t / 0.45) * min(1.0, (5.0 - t) / 0.7)
        d = math.sin(2 * math.pi * 55 * t) + 0.6 * math.sin(2 * math.pi * 82.4 * t + 1) + 0.35 * math.sin(2 * math.pi * 110.5 * t) * (0.6 + 0.4 * math.sin(2 * math.pi * 0.7 * t))
        sh = 0.05 * math.sin(2 * math.pi * 1760 * t) * math.sin(2 * math.pi * 0.35 * t) ** 2
        x[i] = (d * 0.55 + sh) * env
    for k in range(10):   # tic-tac : un coup toutes les 0,5 s (tic aigu, tac plus grave)
        t = 0.45 + k * 0.5
        f = 2900 if k % 2 == 0 else 1900
        c = [math.sin(2 * math.pi * f * i / SR) * math.exp(-i / SR * 380) + 0.6 * random.uniform(-1, 1) * math.exp(-i / SR * 900) for i in range(int(SR * 0.05))]
        mix(x, c, t, 0.9)
    ecrire("bourdon.wav", x, 0.75)

def reprise():
    x = sil(1.2)
    c = [random.uniform(-1, 1) * math.exp(-i / SR * 70) for i in range(int(SR * 0.12))]
    mix(x, c, 0.0, 1.0)
    for k, f in enumerate([1318, 1975, 2637]):
        b = [math.sin(2 * math.pi * f * i / SR) * math.exp(-i / SR * (5 + 2 * k)) for i in range(int(SR * 0.9))]
        mix(x, b, 0.02, 0.5 / (k + 1))
    r = bruit_bas(int(SR * 0.5), 0.3)
    mix(x, [r[i] * math.sin(math.pi * i / len(r)) * 1.5 for i in range(len(r))], 0.0, 0.5)
    mix(x, [math.sin(2 * math.pi * (180 - 100 * i / (SR * 0.5)) * i / SR) * math.exp(-i / SR * 6) for i in range(int(SR * 0.5))], 0.0, 0.7)
    ecrire("reprise.wav", x)

def formant(x, f, q):
    w0 = 2 * math.pi * f / SR; al = math.sin(w0) / (2 * q)
    b0, b2, a0, a1, a2 = al, -al, 1 + al, -2 * math.cos(w0), 1 - al
    x1 = x2 = y1 = y2 = 0.0; o = []
    for v in x:
        y = (b0 * v + b2 * x2 - a1 * y1 - a2 * y2) / a0
        x2, x1, y2, y1 = x1, v, y1, y; o.append(y)
    return o

def cri():
    d = 1.5; n = int(SR * d)
    src = []; ph = 0.0
    for i in range(n):
        t = i / SR
        f0 = (230 - 90 * (t / d) ** 0.7) * (1 + 0.025 * math.sin(2 * math.pi * 5.5 * t))
        ph = (ph + f0 / SR) % 1.0
        src.append((2 * ph - 1) + 0.15 * random.uniform(-1, 1))
    voix = [0.0] * n
    for f, q, g in [(780, 7, 1.0), (1220, 9, 0.7), (2600, 12, 0.4), (3400, 14, 0.2)]:
        for i, v in enumerate(formant(src, f, q)): voix[i] += v * g
    out = []
    for i, v in enumerate(voix):
        t = i / SR
        env = min(1.0, t / 0.04) * (1.0 if t < 1.15 else max(0.0, (d - t) / (d - 1.15)))
        out.append(math.tanh(v * 0.12 * env * 3.0))
    ecrire("cri_arret_temps_provisoire.wav", out, 0.9)

lancement(); bourdon(); reprise(); cri()
print("ok", os.listdir(OUT))
