#!/usr/bin/env bash
# Film du ragdoll d'un joueur projeté : 2 Godot en RENDU RÉEL hors écran (godot_slot ajoute --hors-ecran), l'hôte projette l'invité.
# Images PNG 1280x720 à 30 i/s de la vue de l'hôte (lanceur) et de l'invité (victime), puis ffmpeg -> mp4.
# Usage : bash outils/film_ragdoll_joueurs.sh <dossier_sortie>   (GODOT, PORT [au hasard])
set -u
G="${GODOT:-/mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe}"
ICI="$(cd "$(dirname "$0")/.." && pwd)"
P="$(wslpath -w "$ICI")"
OUT="${1:?dossier de sortie}"; mkdir -p "$OUT"
OUTW="$(wslpath -w "$OUT")"
PORT="${PORT:-$((20000 + RANDOM % 20000))}"
SLOT=/tmp/godot_slot.sh
LOG="${TMPDIR:-/tmp}/film_ragdoll_joueurs"; mkdir -p "$LOG"
lance() {  # role
	GODOT_MAX="${GODOT_MAX:-4}" GODOT_TIMEOUT=600 bash "$SLOT" "$G" --fixed-fps 30 --resolution 1280x720 --path "$P" res://outils/test_ragdoll_joueurs.tscn -- --role="$1" --port="$PORT" --film="$OUTW" > "$LOG/$1.log" 2>&1
}
rm -f "$OUT"/*.png "$LOG"/*.log
lance hote & H=$!
for _ in $(seq 1 90); do grep -aq HOTE_PRET "$LOG/hote.log" 2>/dev/null && break; kill -0 $H 2>/dev/null || break; sleep 1; done
sleep 1
lance invite & I=$!
wait "$I"; wait "$H"
for r in hote invite; do
	ffmpeg -y -loglevel error -framerate 30 -i "$OUT/projection_hote_${r}_%04d.png" -c:v libx264 -pix_fmt yuv420p -crf 20 "$OUT/film_$( [[ $r = hote ]] && echo vue_lanceur || echo vue_victime ).mp4"
done
grep -a "TEST_RAGDOLL" "$LOG"/*.log
ls "$OUT" | head -3; ls "$OUT"/*.png | wc -l
