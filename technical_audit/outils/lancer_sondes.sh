#!/usr/bin/env bash
# Agent D (audit 2026-12-03) : série de sondes CPU/mémoire/échelle (technical_audit/outils/sonde_echelle.gd), éditeur, fenêtre hors écran.
#   bash technical_audit/outils/lancer_sondes.sh <dossier_sortie> "<extras draugrs...>" [reps] [duree] [args en plus]
set -u
ICI="$(cd "$(dirname "$0")/../.." && pwd)"
OUT="${1:?dossier}"; mkdir -p "$OUT"; OW="$(wslpath -w "$OUT")"; OW="${OW//\\//}"
EXTRAS="${2:-0}"; REPS="${3:-1}"; DUREE="${4:-30}"; EXTRA_ARGS="${5:-}"
G=/mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe
P="$(wslpath -w "$ICI")"; P="${P//\\//}"
for r in $(seq 1 "$REPS"); do
  for n in $EXTRAS; do
    base="sonde_d${n}_r${r}${SUFFIXE:-}"
    t0=$(date +%s)
    GODOT_TIMEOUT=900 bash /tmp/godot_slot.sh "$G" --path "$P" --disable-vsync --script res://technical_audit/outils/sonde_echelle.gd -- --nouvelle --paisible \
      --extra-draugrs="$n" --duree="$DUREE" --inventaire --sortie="$OW/$base.json" $EXTRA_ARGS > "$OUT/$base.log" 2>&1
    echo "$base rc=$? $(( $(date +%s) - t0 )) s : $(grep -o 'SONDE prête[^,]*' "$OUT/$base.log" | head -1)"
  done
done
