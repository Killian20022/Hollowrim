#!/usr/bin/env python3
"""Lot M (NEW-M1) : lecture mémoire d'un dossier de session longue (outils/session_longue_solo.sh), même en cours de session.

    python3 -I outils/lecture_memoire_session.py <dossier> [--tranche=1800]

Affiche :
  1. par tranche de temps (défaut 30 min) : plancher de MEMORY_STATIC (et objets à cet instant), médiane, max, corps_butin, orphelins ;
  2. pente 2e moitié de MEMORY_STATIC, régressions mémoire ~ temps / objets / corps_butin (R²) ;
  3. octets privés et working set de ram.csv (début, fin, pente 2e moitié) ;
  4. conteneurs GDScript qui ont le plus bougé (lignes « LT CONT » de --conteneurs : première → dernière valeur vue).
Aucune dépendance (pas de numpy).
"""
import csv
import os
import re
import sys
from collections import defaultdict


def resoudre(a, b):
    n = len(a)
    m = [ligne[:] + [b[i]] for i, ligne in enumerate(a)]
    for i in range(n):
        p = max(range(i, n), key=lambda k: abs(m[k][i]))
        m[i], m[p] = m[p], m[i]
        if abs(m[i][i]) < 1e-12:
            return None
        for k in range(n):
            if k != i:
                f = m[k][i] / m[i][i]
                for j in range(i, n + 1):
                    m[k][j] -= f * m[i][j]
    return [m[i][n] / m[i][i] for i in range(n)]


def regression(x, y):
    k = len(x[0])
    a = [[sum(r[i] * r[j] for r in x) for j in range(k)] for i in range(k)]
    b = [sum(r[i] * v for r, v in zip(x, y)) for i in range(k)]
    c = resoudre(a, b)
    if c is None:
        return None, 0.0
    pred = [sum(u * v for u, v in zip(r, c)) for r in x]
    my = sum(y) / len(y)
    sst = sum((v - my) ** 2 for v in y) or 1e-12
    return c, 1 - sum((v - p) ** 2 for v, p in zip(y, pred)) / sst


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 2
    d = sys.argv[1]
    tranche = 1800.0
    for a in sys.argv[2:]:
        if a.startswith("--tranche="):
            tranche = float(a.split("=", 1)[1])
    lignes = [r for r in csv.DictReader(open(os.path.join(d, "session.csv"), encoding="utf-8")) if r.get("action") != "fin"]
    if len(lignes) < 4:
        print("moins de 4 relevés")
        return 1
    print("== plancher de MEMORY_STATIC par tranche de %.0f s" % tranche)
    groupes = defaultdict(list)
    for r in lignes:
        groupes[int(float(r["t_s"]) // tranche)].append(r)
    for g in sorted(groupes):
        s = groupes[g]
        mem = [float(r["mem_statique_mo"]) for r in s]
        i = mem.index(min(mem))
        print("  %6.2f h  plancher %8.1f Mo (objets %s)  médiane %8.1f  max %8.1f  corps_butin %s  orphelins %s" % (
            g * tranche / 3600, min(mem), s[i]["objets"], sorted(mem)[len(mem) // 2], max(mem), s[-1]["corps_butin"], s[-1]["orphelins"]))
    h = lignes[len(lignes) // 2:]
    y = [float(r["mem_statique_mo"]) for r in h]
    print("== 2e moitié (%d relevés) : régressions de MEMORY_STATIC" % len(h))
    for cols in (["t"], ["objets"], ["t", "objets"], ["t", "objets", "corps_butin"]):
        x = [[1.0] + [float(r["t_s"]) / 3600 if c == "t" else float(r[c] or 0) for c in cols] for r in h]
        c, r2 = regression(x, y)
        if c is not None:
            print("  ~ %-28s coefficients %s  R² %.3f" % (" + ".join(cols), ["%.4g" % v for v in c[1:]], r2))
    ram = os.path.join(d, "ram.csv")
    if os.path.exists(ram):
        rr = list(csv.DictReader(open(ram, encoding="utf-8")))
        for col in ("prive_ko", "working_set_ko"):
            v = [(float(r["t_s"]), float(r[col])) for r in rr if r.get(col)]
            if len(v) >= 4:
                hv = v[len(v) // 2:]
                c, _ = regression([[1.0, t / 3600] for t, _ in hv], [k / 1024 for _, k in hv])
                print("== %s : début %.0f Mo, fin %.0f Mo, pente 2e moitié %+.1f Mo/h (%d relevés)" % (
                    col, v[0][1] / 1024, v[-1][1] / 1024, c[1] if c else 0.0, len(v)))
    log = os.path.join(d, "session.log")
    if os.path.exists(log):
        serie = defaultdict(dict)
        motif = re.compile(r"LT CONT t=(\d+) ([+-]\d+) (.*) \((\d+) → (\d+)\)")
        for l in open(log, encoding="utf-8", errors="replace"):
            m = motif.match(l.strip())
            if m:
                serie[m.group(3)][int(m.group(1))] = int(m.group(5))
        lst = []
        for k, v in serie.items():
            ts = sorted(v)
            if len(ts) >= 2:
                lst.append((v[ts[-1]] - v[ts[0]], k, ts[0], v[ts[0]], ts[-1], v[ts[-1]], len(ts)))
        if lst:
            print("== conteneurs (LT CONT) : variation entre première et dernière apparition")
            for e in sorted(lst, key=lambda e: -abs(e[0]))[:20]:
                print("  %+9d  %-48s t=%d : %d → t=%d : %d  (%d relevés)" % e)
    return 0


if __name__ == "__main__":
    sys.exit(main())
