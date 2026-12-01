#!/usr/bin/env bash
# Planche des repères des alliés (vue joueur, VRAI monde) : hôte + invité en rendu réel, fenêtres HORS ÉCRAN (godot_slot.sh).
# Usage : PORT=<port libre> bash outils/captures_reperes.sh <dossier_sortie>      |      bash outils/captures_reperes.sh --bench
set -u
G="${GODOT:-/mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe}"
ICI="$(cd "$(dirname "$0")/.." && pwd)"; P="$(wslpath -m "$ICI")"
SLOT=/tmp/godot_slot.sh
LOG=${TMPDIR:-/tmp}/captures_reperes; mkdir -p "$LOG"; rm -f "$LOG"/*.log
if [[ "${1:-}" = "--solo" ]]; then   # planche en un seul processus : bash outils/captures_reperes.sh --solo <dossier> [--bench]
	OUT=${2:-/tmp/reperes_captures}; mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd)
	GODOT_MAX=4 GODOT_TIMEOUT=1200 bash $SLOT "$G" --path "$P" --resolution 960x540 --script res://outils/captures_reperes.gd -- --nouvelle --sans-aide ${HEURE:+--heure=$HEURE} --solo ${3:-} ${FILM:+--film=$FILM} --sortie="$(wslpath -m "$OUT")" > "$LOG/solo.log" 2>&1
	grep -a "CAPTURE\|BENCH\|SCRIPT ERROR\|Parse" "$LOG/solo.log" | cut -c1-200; exit 0
fi
if [[ "${1:-}" = "--bench" ]]; then
	GODOT_MAX=4 GODOT_TIMEOUT=900 bash $SLOT "$G" --path "$P" --resolution 960x540 --script res://outils/captures_reperes.gd -- --nouvelle --bench > "$LOG/bench.log" 2>&1
	grep -a "BENCH\|SCRIPT ERROR\|Parse" "$LOG/bench.log"; exit 0
fi
OUT=${1:-/tmp/reperes_captures}; mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd)
PORT="${PORT:-$((20000 + RANDOM % 20000))}"
lance() {  # role
	GODOT_MAX=4 GODOT_TIMEOUT=1500 bash $SLOT "$G" --path "$P" --resolution 960x540 --script res://outils/captures_reperes.gd -- --nouvelle --sans-aide ${HEURE:+--heure=$HEURE} --role="$1" --port=$PORT --sortie="$(wslpath -m "$OUT")" > "$LOG/$1.log" 2>&1
}
lance hote & H=$!
for _ in $(seq 1 400); do grep -aq HOTE_PRET "$LOG/hote.log" 2>/dev/null && break; kill -0 $H 2>/dev/null || break; sleep 1; done
lance invite & I=$!
wait "$I"; wait "$H"
grep -a "CAPTURE\|SCRIPT ERROR\|Parse" "$LOG"/hote.log "$LOG"/invite.log | cut -c1-200
ls "$OUT"/*.png
