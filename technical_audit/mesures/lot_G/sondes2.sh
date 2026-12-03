#!/usr/bin/env bash
# Lot G : sondes d'échelle en headless (--fixed-fps 60 : un pas de physique par image), extras à >= 150 m du témoin, A/B entrelacés.
#   bash sondes.sh <dossier> "<paliers>" <reps> [duree]
set -u
ICI=/mnt/c/Users/lopezk19/Jeux/nordique_lotG
OUT="${1:?}"; mkdir -p "$OUT"; OW="$(wslpath -w "$OUT")"; OW="${OW//\\//}"
PALIERS="${2:-0 5 20 45 200}"; REPS="${3:-1}"; DUREE="${4:-20}"
G=/mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe
P="$(wslpath -w "$ICI")"; P="${P//\\//}"
for r in $(seq ${R0:-1} "$REPS"); do
  for n in $PALIERS; do
    for cfg in ${CFGS:-sans avec}; do
      x=""; [[ $cfg == sans ]] && x="--sans-gel-distance"
      base="d${n}_${cfg}_r${r}"; t0=$(date +%s)
      ng=$(ps aux | grep -i "Godot_v4" | grep -v grep | wc -l)
      GODOT_TIMEOUT=900 bash /tmp/godot_slot.sh "$G" --headless --fixed-fps 60 --path "$P" --script res://technical_audit/outils/sonde_echelle.gd -- --nouvelle --paisible \
        --extra-draugrs="$n" --extra-dist-min=150 --extra-etendue=115 --duree="$DUREE" --sortie="$OW/$base.json" $x > "$OUT/$base.log" 2>&1
      echo "$base rc=$? $(( $(date +%s) - t0 )) s autres_godot_au_depart=$ng" | tee -a "$OUT/runs.txt"
    done
  done
done
echo FIN >> "$OUT/runs.txt"
