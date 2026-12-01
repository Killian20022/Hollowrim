#!/usr/bin/env bash
# Planche comparative Vulkan | Direct3D 12 | OpenGL (docs/COMPAT_GPU.md) : une ligne par vue, trois colonnes de 640 px.
#   bash outils/planche_compat_gpu.sh <dossier_rendus> <sous-dossier d'images : monde|magie> <sortie.png> vue1 vue2 ...
# Attend <dossier>/{vk,d3d12,gl}/<sous-dossier>/<vue>.png (outils/captures_compat_gpu.sh). Une colonne absente est ignorée.
set -eu
D="${1:?dossier}"; SUB="${2:?monde|magie}"; OUT="${3:?sortie.png}"; shift 3
VUES=("$@")
COLS=(); NOMS=()
for c in "vk:Vulkan (Mobile)" "d3d12:Direct3D 12" "gl:OpenGL 3.3 (Compatibility)"; do
	dir="${c%%:*}"; [[ -d "$D/$dir/$SUB" ]] && { COLS+=("$dir"); NOMS+=("${c#*:}"); }
done
n=${#COLS[@]}; [[ $n -ge 1 ]] || { echo "aucune colonne dans $D" >&2; exit 1; }
TMP="$(mktemp -d)"; ins=(); fc=""; i=0; rangs=0
for v in "${VUES[@]}"; do
	for d in "${COLS[@]}"; do
		f="$D/$d/$SUB/$v.png"; [[ -f "$f" ]] || f="$TMP/noir.png"
		[[ -f "$TMP/noir.png" ]] || ffmpeg -loglevel error -f lavfi -i color=c=black:s=1280x720 -frames:v 1 "$TMP/noir.png"
		ins+=(-i "$f"); fc+="[$i:v]scale=640:360:flags=neighbor[s$i];"; i=$((i+1))
	done
	rangs=$((rangs+1))
done
r=0; ligs=""
for v in "${VUES[@]}"; do
	row=""; for k in $(seq 0 $((n-1))); do row+="[s$((r*n+k))]"; done
	fc+="${row}hstack=inputs=$n[r$r];"; ligs+="[r$r]"; r=$((r+1))
done
fc+="${ligs}vstack=inputs=$rangs[p]"
# étiquettes (filtre ass : ce ffmpeg n'a pas drawtext), une fois sur la planche entière
ASS="$TMP/e.ass"
{
	printf '[Script Info]\nScriptType: v4.00+\nPlayResX: %d\nPlayResY: %d\n[V4+ Styles]\n' $((640*n)) $((360*rangs))
	printf 'Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding\n'
	printf 'Style: D,Arial,20,&H00FFFFFF,&H00FFFFFF,&H30000000,&H30000000,1,0,0,0,100,100,0,0,3,4,0,7,0,0,0,1\n[Events]\n'
	printf 'Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n'
	r=0; for v in "${VUES[@]}"; do
		for k in $(seq 0 $((n-1))); do
			printf 'Dialogue: 0,0:00:00.00,9:00:00.00,D,,0,0,0,,{\\pos(%d,%d)}%s : %s\n' $((k*640+6)) $((r*360+6)) "$v" "${NOMS[$k]}"
		done; r=$((r+1))
	done
} > "$ASS"
ffmpeg -loglevel error -y "${ins[@]}" -filter_complex "$fc" -map "[p]" -frames:v 1 "$TMP/p.png"
ffmpeg -loglevel error -y -i "$TMP/p.png" -vf "ass=$ASS" -frames:v 1 "$OUT"
echo "planche : $OUT ($n colonnes, $rangs lignes)"
rm -rf "$TMP"
