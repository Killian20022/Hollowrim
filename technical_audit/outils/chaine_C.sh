#!/usr/bin/env bash
# Agent D : mesures « propres » (sonde_echelle : attente de monde.pret + fonds), A/B rendu en fil séparé, échelle, chargement.
cd /mnt/c/Users/lopezk19/Jeux/nordique_audit
M=technical_audit/mesures/propres; mkdir -p $M; MW="C:/Users/lopezk19/Jeux/nordique_audit/$M"
EXE=/mnt/c/Users/lopezk19/Desktop/Hollowrim.exe
G=/mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe
P=C:/Users/lopezk19/Jeux/nordique_audit
SC="$P/technical_audit/outils/sonde_echelle.gd"
JOUEUR="--env-maison --critters --meteo=neige_forte --meteo-net"
# run <exe|editeur> <nom> <moteur> <args jeu...>
run() {
  local qui=$1 nom=$2 mot=$3; shift 3
  local cmd
  if [[ $qui == exe ]]; then cmd=("$EXE" --disable-vsync $mot --script "$SC"); else cmd=("$G" --path "$P" --disable-vsync $mot --script res://technical_audit/outils/sonde_echelle.gd); fi
  local t0=$(date +%s)
  GODOT_TIMEOUT=600 bash /tmp/godot_slot.sh "${cmd[@]}" -- --nouvelle --paisible --detail-sorts=eleve --sortie="$MW/$nom.json" "$@" > "$M/$nom.log" 2>&1
  local rc=$?
  if [[ -s $M/$nom.json ]]; then
    python3 -I -c 'import json,sys;r=json.load(open(sys.argv[1]));print(sys.argv[2], "fps=%.1f 1%%=%.1f p99=%.1f >33=%d max=%.0f scrP=%.2f scrPh=%.2f rcpu=%.2f gpu=%.2f appels=%.0f fonds=%s" % (r["fps_moy"],r["fps_1pc_bas"],r["dt_p99"],r["sup_33"],r["dt_max"],r["scripts_process_med"],r["scripts_physics_med"],r["rendu_cpu_med"],r["gpu_med"],r["appels"],r.get("fonds_prets_ms")))' "$M/$nom.json" "$nom"
  else echo "$nom rc=$rc PAS DE JSON ($(( $(date +%s)-t0 )) s)"; fi
}
QUI=exe
run exe test_exe_script "" --lieu=temoin --duree=5 --stab=3
[[ -s $M/test_exe_script.json ]] || { echo "exe refuse --script : sondes propres sur l'éditeur"; QUI=editeur; }
for lieu in temoin place; do
  run $QUI propre_${lieu}_12_outil "" --lieu=$lieu --duree=20
  run $QUI propre_${lieu}_12_joueur "" --lieu=$lieu --duree=20 $JOUEUR
done
for r in 1 2; do
  run $QUI ab_place_defaut_r$r "" --lieu=place --duree=20
  run $QUI ab_place_separe_r$r "--render-thread separate" --lieu=place --duree=20
done
for n in 0 5 20 45 200; do run editeur echelle_d$n "" --lieu=temoin --duree=20 --extra-draugrs=$n --inventaire; done
run editeur route_300s "" --duree=300 --route --inventaire
bash technical_audit/outils/mesure_chargement_exe.sh "$EXE" technical_audit/mesures/chargement 3
echo CHAINE_C_FINIE
