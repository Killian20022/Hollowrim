#!/usr/bin/env python3
# Agent D : résume un dossier de banc_fps_exe.sh (JSON par lancement) en tableau markdown, moyenne des répétitions [min-max].
import json, sys, glob, os, collections
d = sys.argv[1]
rows = collections.defaultdict(list)
for f in sorted(glob.glob(os.path.join(d, '*.json'))):
    try: r = json.load(open(f))
    except Exception: continue
    if 'fps_moy' not in r: continue
    rows[(r['lieu'], int(r['heure']))].append(r)
K = [('fps_moy','FPS moy'),('fps_1pc_bas','1 % bas'),('dt_p99','p99 ms'),('sup_33','>33 ms'),('dt_max','max ms'),('cpu_scripts_process_med','scripts process ms'),
     ('cpu_scripts_physics_med','scripts phys ms'),('rendu_cpu_med','rendu CPU ms'),('gpu_med','GPU ms'),('appels','appels'),('prims','prims (k)'),('noeuds','nœuds'),('memoire_video_mo','VRAM Mo'),('chargement_ms','charg. s')]
print('| lieu h | n | ' + ' | '.join(k[1] for k in K) + ' |')
print('|' + '---|' * (len(K) + 2))
ordre = ['temoin','place','foret','halle','crypte','grotte','combat']
for (l, h) in sorted(rows, key=lambda x: (ordre.index(x[0]) if x[0] in ordre else 9, x[1])):
    rs = rows[(l, h)]
    cells = []
    for k, _ in K:
        v = [float(r.get(k, 0)) for r in rs]
        if k == 'prims': v = [x / 1000 for x in v]
        if k == 'chargement_ms': v = [x / 1000 for x in v]
        m = sum(v) / len(v)
        fmt = '%.0f' if m >= 100 else '%.1f'
        cells.append((fmt % m) + ((' [' + fmt % min(v) + '-' + fmt % max(v) + ']') if len(v) > 1 and k in ('fps_moy','fps_1pc_bas','dt_p99','sup_33') else ''))
    print('| %s %d h | %d | %s |' % (l, h, len(rs), ' | '.join(cells)))
