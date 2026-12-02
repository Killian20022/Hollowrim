#!/usr/bin/env bash
# Films / images / mesures des petites bêtes (fenêtre HORS ÉCRAN via godot_slot.sh, verrou court, 30 images/s fixes).
#   bash outils/film_critters.sh <dossier de sortie> <avant|apres> [plans=foret,village,crypte,lac] [film=1]
# `apres` = --critters (graine fixe) ; `avant` = --sans-critters. Images : <sortie>/<avant|apres>/i0001.png ... ; film : <sortie>/<avant|apres>.avi
G="${GODOT:-/mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe}"
ICI="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:?dossier}"; MODE="${2:?avant|apres}"; PLANS="${3:-foret,village,crypte,lac}"; FILM="${4:-}"
mkdir -p "$OUT/$MODE"
EXTRA=(--fixed-fps 30 --resolution 1280x720)
if [[ -n "$FILM" ]]; then EXTRA=(--write-movie "$(wslpath -w "$OUT/$MODE.avi")" --fixed-fps 30 --resolution 1280x720); fi
if [[ "$MODE" == "apres" ]]; then FLAG=(--critters --critters-graine=11 --critters-densite=2); else FLAG=(--sans-critters); fi
flock /tmp/hollowrim_rendu.lock env GODOT_MAX=2 GODOT_TIMEOUT="${DELAI:-900}" bash /tmp/godot_slot.sh "$G" --path "$(wslpath -w "$ICI")" --disable-vsync "${EXTRA[@]}" \
  --script res://outils/film_critters.gd -- --nouvelle --sans-hud "${FLAG[@]}" --plans="$PLANS" $EXTRA_ARGS --images="$(wslpath -w "$OUT/$MODE")" > "$OUT/$MODE.log" 2>&1
grep -E "^ETAT|^LAC|^CRYPTE|PIXELCRITTERS|SCRIPT ERROR|Parse Error|FIN_SEQUENCE" "$OUT/$MODE.log" | head -${LIGNES:-20}
