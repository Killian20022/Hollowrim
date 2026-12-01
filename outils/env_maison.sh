#!/usr/bin/env bash
# Planches / films / FPS de l'environnement v2 (chantier env/maison_v2). Un lancement de Godot = un lot de vues du jeu (--captures),
# fenêtre hors écran, verrou court, 30 images/s FIXES (la nuée et les rafales sont alors reproductibles d'un lancement à l'autre).
#   bash outils/env_maison.sh <dossier de sortie> <fichier de poses> [options : --env-maison --env-vent=0.9 --env-qualite=haut ...]
# Film : FILM=<f.avi> (écrit par --write-movie, 30 images/s). FPS : ajouter --env-fps et FPS=1 (pas de --fixed-fps, vsync coupé).
G="${GODOT:-/mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe}"
ICI="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:?dossier}"; POSES="${2:?poses}"; shift 2
mkdir -p "$OUT"
EXTRA=()
if [[ -n "$FILM" ]]; then EXTRA+=(--write-movie "$(wslpath -w "$FILM")" --fixed-fps 30 --resolution 1280x720)
elif [[ -z "$FPS" ]]; then EXTRA+=(--fixed-fps 30); fi
flock /tmp/hollowrim_rendu.lock env GODOT_MAX=2 GODOT_TIMEOUT="${DELAI:-600}" bash /tmp/godot_slot.sh "$G" --path "$(wslpath -w "$ICI")" --disable-vsync "${EXTRA[@]}" -- \
  --captures="$(wslpath -w "$POSES")" --sortie="$(wslpath -w "$OUT")" --nouvelle --paisible --attente="${ATTENTE:-150}" "$@" > "$OUT/lot.log" 2>&1
grep -E "^LOT|ENVFPS|ENVNUEE|ENVFILM|ENVMAISON|SCRIPT ERROR|Parse Error" "$OUT/lot.log" | head -${LIGNES:-20}
