#!/usr/bin/env bash
# Planches / films / FPS des essais d'environnement (chantier env/essais_environnement). Un lancement de Godot = un lot de vues du jeu
# (--captures, voir monde.gd _lot_captures), fenêtre hors écran, verrou court.
#   bash outils/env_essais.sh <dossier de sortie> <fichier de poses> [options du jeu : --env-neige=vent --env-vent=0.9 ...]
# FPS : ajouter --env-fps (lignes ENVFPS dans <dossier>/lot.log) ; mesurer SANS --fixed-fps, vsync coupé.
# Film : un fichier de poses avec UNE vue de grande attente (attente=600) + FILM=<f.avi> (--write-movie, 30 images/s).
G="${GODOT:-/mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe}"
ICI="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:?dossier}"; POSES="${2:?poses}"; shift 2
mkdir -p "$OUT"
EXTRA=()
[[ -n "$FILM" ]] && EXTRA+=(--write-movie "$(wslpath -w "$FILM")" --fixed-fps 30)
flock /tmp/hollowrim_rendu.lock env GODOT_MAX=2 GODOT_TIMEOUT="${DELAI:-600}" bash /tmp/godot_slot.sh "$G" --path "$(wslpath -w "$ICI")" --disable-vsync "${EXTRA[@]}" -- \
  --captures="$(wslpath -w "$POSES")" --sortie="$(wslpath -w "$OUT")" --nouvelle --paisible --attente="${ATTENTE:-150}" "$@" > "$OUT/lot.log" 2>&1
grep -E "^LOT|ENVFPS|SCRIPT ERROR|ERROR" "$OUT/lot.log" | head -${LIGNES:-12}
