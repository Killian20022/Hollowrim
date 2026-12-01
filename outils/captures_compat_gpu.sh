#!/usr/bin/env bash
# Rendus comparés des pilotes graphiques (docs/COMPAT_GPU.md) : mêmes vues avec Vulkan, Direct3D 12 et OpenGL 3.3 (compatibilité).
# Fenêtre HORS ÉCRAN via /tmp/godot_slot.sh (jamais devant l'utilisateur), un lancement à la fois.
#   bash outils/captures_compat_gpu.sh <vulkan|d3d12|opengl3> <dossier_sortie> [monde|magie|fps|tout]
#   monde : outils/poses_compat_gpu.txt (village jour/nuit, camp, crypte) ; magie : galerie de la magie (aura, jet, explosion de chaque école,
#   rendu rétro : seul niveau commun aux trois pilotes) ; fps : banc FPS de l'éditeur (temoin place crypte combat, 1 répétition).
#   Les journaux (lot.log, magie.log) contiennent les « SHADER ERROR » éventuels : ils sont comptés à la fin.
set -u
DRV="${1:?pilote : vulkan | d3d12 | opengl3}"; OUT="${2:?dossier}"; QUOI="${3:-tout}"
ICI="$(cd "$(dirname "$0")/.." && pwd)"
G="${GODOT:-/mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe}"
mkdir -p "$ICI/$OUT" 2>/dev/null || mkdir -p "$OUT"
[[ "$OUT" = /* ]] && DOSSIER="$OUT" || DOSSIER="$ICI/$OUT"
MOTEUR=(--rendering-method mobile --rendering-driver "$DRV")   # sans --rendering-method le moteur prendrait Forward+
[[ "$DRV" == opengl3 ]] && MOTEUR=(--rendering-method gl_compatibility --rendering-driver opengl3)
SLOT=/tmp/godot_slot.sh
P="$(wslpath -w "$ICI")"
verrou() { flock /tmp/hollowrim_rendu.lock env GODOT_MAX=2 GODOT_TIMEOUT="${GODOT_TIMEOUT:-900}" bash "$SLOT" "$@"; }
if [[ "$QUOI" == monde || "$QUOI" == tout ]]; then
	mkdir -p "$DOSSIER/monde"
	verrou "$G" "${MOTEUR[@]}" --path "$P" --disable-vsync -- --captures="$(wslpath -w "$ICI/outils/poses_compat_gpu.txt")" --sortie="$(wslpath -w "$DOSSIER/monde")" \
		--nouvelle --paisible --attente=120 > "$DOSSIER/monde.log" 2>&1 || echo "échec monde ($DRV), voir monde.log"
fi
if [[ "$QUOI" == magie || "$QUOI" == tout ]]; then
	mkdir -p "$DOSSIER/magie"
	verrou "$G" "${MOTEUR[@]}" --path "$P" --disable-vsync res://scenes/galerie_magie.tscn -- --lieu=crypte --vue=fps --detail-sorts=retro \
		--plans=vide,aura_feu,jet_feu,explosion_feu,aura_glace,nova_gelee,arc_electrique,chaine_eclairs,aura_tenebres,explosion_obscure,soin,statuts \
		--captures="$(wslpath -w "$DOSSIER/magie")" > "$DOSSIER/magie.log" 2>&1 || echo "échec magie ($DRV), voir magie.log"
fi
if [[ "$QUOI" == fps || "$QUOI" == tout ]]; then
	BANC_REPS="${BANC_REPS:-1}" BANC_LIEUX="${BANC_LIEUX:-temoin place crypte combat}" BANC_MOTEUR="${MOTEUR[*]}" \
		bash "$ICI/outils/banc_fps_exe.sh" editeur "$DOSSIER/fps" > "$DOSSIER/fps.log" 2>&1 || echo "échec fps ($DRV)"
fi
echo "== $DRV : $(ls "$DOSSIER/monde" 2>/dev/null | grep -c png) vues monde, $(ls "$DOSSIER/magie" 2>/dev/null | grep -c png) vues magie"
echo "== erreurs de shader : $(cat "$DOSSIER"/*.log 2>/dev/null | grep -ci 'SHADER ERROR\|shader.*error\|Fragment shader failed\|Vertex shader failed\|compile.*failed')"
