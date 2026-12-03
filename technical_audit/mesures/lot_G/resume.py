import json,glob,os,sys
d=sys.argv[1]
rows={}
for f in sorted(glob.glob(d+'/*.json')):
    b=os.path.basename(f)[:-5]; n,cfg,r=b.split('_'); n=int(n[1:])
    j=json.load(open(f)); rows[(n,cfg,r)]=j
print("| draugrs en plus (≥150 m) | config | poses | gelés fin | scripts physique méd ms | p95 | scripts process méd ms | time_physics méd ms | FPS (CPU, headless) | dt méd ms | nœuds |")
print("|---|---|---|---|---|---|---|---|---|---|---|")
for k in sorted(rows):
    j=rows[k]
    print("| %d | %s%s | %d | %d | %.2f | %.2f | %.2f | %.2f | %.1f | %.2f | %d |"%(k[0],'sans gel' if k[1]=='sans' else 'gel',' '+k[2] if k[2]!='r1' else '',j.get('extras_poses',0),j.get('extras_geles_fin',0),j['scripts_physics_med'],j['scripts_physics_p95'],j['scripts_process_med'],j['time_physics_med'],j['fps_moy'],j['dt_med'],j['noeuds']))
