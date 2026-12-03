#!/usr/bin/env bash
# LOT T — lanceur commun de audit_memoire_cycles.gd et stress_charge.gd (journal moteur dédié, RAM du processus, délai, résumé).
#   bash outils/lot_t_outil.sh <audit_memoire_cycles|stress_charge> [--fenetre] [--delai=<s>] [--dossier=<dir>] [-- options de l'outil]
# Exemples :
#   bash outils/lot_t_outil.sh audit_memoire_cycles --delai=7200 -- --phases=combat --cycles-combat=12 --n=50
#   bash outils/lot_t_outil.sh stress_charge --fenetre --delai=3600
# Sorties dans --dossier (défaut captures/<outil>/<horodatage>) : sortie.log, moteur.log, <outil>.csv, ram.csv, resume.txt.
set -u
G="${GODOT:-/mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe}"
ICI="$(cd "$(dirname "$0")/.." && pwd)"; P="$(wslpath -m "$ICI")"
OUTIL="${1:?outil : audit_memoire_cycles | stress_charge}"; shift
FENETRE=0; DELAI=3600; DOSSIER=""; OPTS=()
while [[ $# -gt 0 ]]; do case "$1" in
	--fenetre) FENETRE=1;; --delai=*) DELAI=${1#*=};; --dossier=*) DOSSIER=${1#*=};; --) shift; OPTS+=("$@"); break;; *) OPTS+=("$1");; esac; shift; done
[[ -z "$DOSSIER" ]] && DOSSIER="$ICI/captures/$OUTIL/$(date +%Y%m%d_%H%M%S)$([[ $FENETRE = 1 ]] && echo _fenetre)"
mkdir -p "$DOSSIER"; W="$(wslpath -m "$DOSSIER")"; rm -f "$DOSSIER/pid.txt"
MOTEUR=(--path "$P" --log-file "$W/moteur.log")
if [[ $FENETRE = 1 ]]; then MOTEUR+=(--disable-vsync); else MOTEUR=(--headless "${MOTEUR[@]}"); fi
(
	for _ in $(seq 1 600); do [[ -s "$DOSSIER/pid.txt" ]] && break; sleep 1; done
	PID=$(tr -dc '0-9' < "$DOSSIER/pid.txt" 2>/dev/null); [[ -z "$PID" ]] && exit 0
	echo "t_s,working_set_ko" > "$DOSSIER/ram.csv"; t0=$SECONDS
	while l=$(tasklist.exe /FI "PID eq $PID" /FO CSV /NH 2>/dev/null | tr -d '\r' | grep -a "\"$PID\""); do
		echo "$((SECONDS-t0)),$(echo "$l" | awk -F'","' '{print $NF}' | tr -dc '0-9')" >> "$DOSSIER/ram.csv"; sleep 30
	done
) & PRAM=$!
# charge de la machine : Godot déjà lancés (les vrais processus Windows, pas les _console.exe) — FPS / images longues ne valent que machine calme
AUTRES=$(tasklist.exe /FO CSV /NH 2>/dev/null | grep -a '"Godot_v4' | awk -F'","' '{gsub(/[^0-9]/,"",$NF); if ($NF+0 > 100000) n++} END{print n+0}')
t_debut=$SECONDS
GODOT_TIMEOUT=$DELAI bash /tmp/godot_slot.sh "$G" "${MOTEUR[@]}" --script "res://outils/$OUTIL.gd" -- --nouvelle --test-butin --csv="$W/$OUTIL.csv" --pid="$W/pid.txt" "${OPTS[@]}" > "$DOSSIER/sortie.log" 2>&1
RC=$?
kill $PRAM 2>/dev/null; wait $PRAM 2>/dev/null
{
	echo "== $OUTIL : rc=$RC, $((SECONDS-t_debut)) s réels, dossier $DOSSIER, autres Godot lourds au départ : $AUTRES$([[ $AUTRES -gt 0 ]] && echo ' (machine CHARGÉE : FPS et images longues non significatifs)')"
	grep -a "^LT " "$DOSSIER/sortie.log" | grep -av "^LT ERREUR_PREMIERE" | tail -120
	J="$DOSSIER/moteur.log"; [[ -f "$J" ]] || J="$DOSSIER/sortie.log"
	echo "== journal moteur : SCRIPT ERROR $(grep -ac 'SCRIPT ERROR' "$J")  ERROR: $(grep -ac '^ERROR:' "$J")  WARNING: $(grep -ac '^WARNING:' "$J")  ObjectDB leaked $(grep -ac 'ObjectDB instances leaked' "$J")  RID leaked $(grep -ac 'RID allocations of type' "$J")"
	[[ -s "$DOSSIER/ram.csv" ]] && awk -F, 'NR==2{a=$2} NR>1{if($2>m)m=$2; z=$2} END{if(NR>1) printf "== RAM processus : début %.0f Mo, max %.0f Mo, fin %.0f Mo\n", a/1024, m/1024, z/1024}' "$DOSSIER/ram.csv"
	case $RC in 0) echo "== VERDICT OK";; 1) echo "== VERDICT ÉCHEC (critères ci-dessus)";; 3) echo "== VERDICT ÉCHEC : monde non prêt";;
		124|137) echo "== VERDICT ÉCHEC : délai dépassé";; *) echo "== VERDICT ÉCHEC : plantage (rc=$RC)"; tail -30 "$DOSSIER/sortie.log";; esac
} | tee "$DOSSIER/resume.txt"
exit $RC
