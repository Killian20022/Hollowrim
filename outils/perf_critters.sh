#!/usr/bin/env bash
# FPS A/B des petites bêtes : N passes alternées (avant = --sans-critters, apres = --critters à densité x6, bêtes en continu), 900 images chacune, vsync coupé.
#   bash outils/perf_critters.sh <dossier de sortie> [passes=3]
G="${GODOT:-/mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe}"
ICI="$(cd "$(dirname "$0")/.." && pwd)"; OUT="${1:?dossier}"; N="${2:-3}"; mkdir -p "$OUT"
for i in $(seq 1 "$N"); do
  for mode in avant apres; do
    if [[ "$mode" == apres ]]; then FLAG=(--critters --critters-graine=$i --critters-densite=6); else FLAG=(--sans-critters); fi
    flock /tmp/hollowrim_rendu.lock env GODOT_MAX=2 GODOT_TIMEOUT=600 bash /tmp/godot_slot.sh "$G" --path "$(wslpath -w "$ICI")" --disable-vsync \
      --script res://outils/film_critters.gd -- --nouvelle --sans-hud "${FLAG[@]}" --mesure > "$OUT/perf_${mode}_$i.log" 2>&1
    echo "passe $i $mode : $(grep MESURE "$OUT/perf_${mode}_$i.log")"
  done
done
