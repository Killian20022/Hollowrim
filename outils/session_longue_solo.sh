#!/usr/bin/env bash
# LOT T — lanceur de la SESSION LONGUE SOLO (outils/session_longue_solo.gd). Usage :
#   bash outils/session_longue_solo.sh [--duree=1800] [--graine=1] [--fenetre] [--config-joueur] [--meteo=neige] [--dossier=<dir>]
#        [--strict] [--sans=crypte,grotte] [--avec-f9] [--periode=60] [--] [autres options du jeu]
# Durées de la campagne : 1800 (30 min), 3600 (1 h), 14400 (4 h), 28800 (8 h). Délai du slot = durée + 20 min (chargement + bilan).
# --fenetre : Godot à fenêtre HORS ÉCRAN (godot_slot.sh) : VRAM, appels de dessin et FPS réels ; sinon --headless (RAM, nœuds,
#   erreurs, logique ; VIDEO = 0, FPS = cadence de la boucle limitée à 60 par --max-fps).
# --config-joueur : --env-maison --critters --meteo=auto (+ changement de météo toutes les 5 min par le bot) = systèmes du joueur
#   que le mode outil coupe (constat C-12) ; --meteo=<état> fige un état à la place.
# Sorties dans --dossier (défaut captures/session_longue/<horodatage>) : session.log (sortie), moteur.log (--log-file dédié),
#   session.csv (relevé par période), ram.csv (working set du processus Windows, toutes les 60 s, tasklist), resume.txt.
# Code de sortie : 0 = verdict OK, 1 = ÉCHEC, autre = plantage / délai (le résumé le dit).
set -u
G="${GODOT:-/mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe}"
ICI="$(cd "$(dirname "$0")/.." && pwd)"; P="$(wslpath -m "$ICI")"
DUREE=1800; GRAINE=1; FENETRE=0; CJ=0; METEO=""; DOSSIER=""; EXTRA=()
for a in "$@"; do case "$a" in
	--duree=*) DUREE=${a#*=};; --graine=*) GRAINE=${a#*=};; --fenetre) FENETRE=1;; --config-joueur) CJ=1;;
	--meteo=*) METEO=${a#*=};; --dossier=*) DOSSIER=${a#*=};; --) ;; *) EXTRA+=("$a");; esac; done
[[ -z "$DOSSIER" ]] && DOSSIER="$ICI/captures/session_longue/$(date +%Y%m%d_%H%M%S)_d${DUREE}_g${GRAINE}$([[ $CJ = 1 ]] && echo _joueur)$([[ $FENETRE = 1 ]] && echo _fenetre)"
mkdir -p "$DOSSIER"; W="$(wslpath -m "$DOSSIER")"
OPTS=(--nouvelle --test-butin --duree="$DUREE" --graine="$GRAINE" --csv="$W/session.csv" --pid="$W/pid.txt")
if [[ $CJ = 1 ]]; then OPTS+=(--config-joueur --env-maison --critters); [[ -z "$METEO" ]] && METEO=auto; fi
[[ -n "$METEO" ]] && OPTS+=(--meteo="$METEO")
OPTS+=("${EXTRA[@]}")
MOTEUR=(--path "$P" --log-file "$W/moteur.log")
if [[ $FENETRE = 1 ]]; then MOTEUR+=(--disable-vsync); else MOTEUR=(--headless --max-fps 60 "${MOTEUR[@]}"); fi
rm -f "$DOSSIER/pid.txt"
echo "LT lanceur : durée $DUREE s, graine $GRAINE, fenêtre $FENETRE, config joueur $CJ, dossier $DOSSIER"
# relevé de la RAM du processus Windows (MEMORY_STATIC = 0 dans un exe release ; utile aussi en éditeur : RAM totale, VRAM partagée de l'iGPU comprise)
(
	for _ in $(seq 1 600); do [[ -s "$DOSSIER/pid.txt" ]] && break; sleep 1; done
	PID=$(tr -dc '0-9' < "$DOSSIER/pid.txt" 2>/dev/null); [[ -z "$PID" ]] && exit 0
	echo "t_s,working_set_ko" > "$DOSSIER/ram.csv"; t0=$SECONDS
	while true; do
		l=$(tasklist.exe /FI "PID eq $PID" /FO CSV /NH 2>/dev/null | tr -d '\r' | grep -a "\"$PID\"") || break
		[[ -z "$l" ]] && break
		ko=$(echo "$l" | awk -F'","' '{print $NF}' | tr -dc '0-9')
		echo "$((SECONDS-t0)),$ko" >> "$DOSSIER/ram.csv"; sleep 60
	done
) & PRAM=$!
# charge de la machine : Godot déjà lancés (les vrais processus Windows, pas les _console.exe) — FPS / images longues ne valent que machine calme
AUTRES=$(tasklist.exe /FO CSV /NH 2>/dev/null | grep -a '"Godot_v4' | awk -F'","' '{gsub(/[^0-9]/,"",$NF); if ($NF+0 > 100000) n++} END{print n+0}')
t_debut=$SECONDS
GODOT_TIMEOUT=$((DUREE + 1200)) bash /tmp/godot_slot.sh "$G" "${MOTEUR[@]}" --script res://outils/session_longue_solo.gd -- "${OPTS[@]}" > "$DOSSIER/session.log" 2>&1
RC=$?
kill $PRAM 2>/dev/null; wait $PRAM 2>/dev/null
{
	echo "== session_longue_solo : rc=$RC, $((SECONDS-t_debut)) s réels, dossier $DOSSIER, autres Godot lourds au départ : $AUTRES$([[ $AUTRES -gt 0 ]] && echo ' (machine CHARGÉE : FPS et images longues non significatifs)')"
	grep -a "^LT \(SESSION\|monde\|REFERENCE\|BILAN\|ECHEC\|VERDICT\|ANOMALIE\)" "$DOSSIER/session.log" | head -80
	grep -a "^LT ERREUR" "$DOSSIER/session.log" | head -25
	J="$DOSSIER/moteur.log"; [[ -f "$J" ]] || J="$DOSSIER/session.log"
	echo "== journal moteur ($J) : SCRIPT ERROR $(grep -ac 'SCRIPT ERROR' "$J")  ERROR: $(grep -ac '^ERROR:' "$J")  WARNING: $(grep -ac '^WARNING:' "$J")  ObjectDB leaked $(grep -ac 'ObjectDB instances leaked' "$J")  RID leaked $(grep -ac 'RID allocations of type' "$J")  orphelins (sortie) $(grep -aci 'orphan' "$J")"
	if [[ -s "$DOSSIER/ram.csv" ]] && [[ $(wc -l < "$DOSSIER/ram.csv") -gt 3 ]]; then
		awk -F, 'NR>1{n++; t[n]=$1; y[n]=$2; if($2>mx)mx=$2} END{h=int(n/2)+1; for(i=h;i<=n;i++){k++; sx+=t[i]; sy+=y[i]}; ax=sx/k; ay=sy/k; for(i=h;i<=n;i++){nu+=(t[i]-ax)*(y[i]-ay); de+=(t[i]-ax)^2}; p=(de>0)?nu/de*3600/1024:0; printf "== RAM processus : début %.0f Mo, max %.0f Mo, fin %.0f Mo, pente 2e moitié %+.1f Mo/h (%d relevés ; critère C §5.5 : < 5 Mo/h)\n", y[1]/1024, mx/1024, y[n]/1024, p, n}' "$DOSSIER/ram.csv"
	fi
	# garde-fous (incident 2026-12-03) : un rc 0 sans « LT VERDICT OK » = processus relancé ou quitté par le jeu (session tronquée) ;
	# pente RAM du processus au-delà du critère C §5.5 (5 Mo/h) sur au moins 10 relevés = ÉCHEC
	if [[ $RC = 0 ]] && ! grep -aq "^LT VERDICT OK" "$DOSSIER/session.log"; then
		echo "== session TRONQUÉE : pas de « LT VERDICT OK » dans le journal (relance ou fermeture par le jeu ?)"; RC=4
	fi
	if [[ $RC = 0 ]] && [[ -s "$DOSSIER/ram.csv" ]] && [[ $(wc -l < "$DOSSIER/ram.csv") -gt 10 ]]; then
		PENTE_OK=$(awk -F, 'NR>1{n++; t[n]=$1; y[n]=$2} END{h=int(n/2)+1; for(i=h;i<=n;i++){k++; sx+=t[i]; sy+=y[i]}; ax=sx/k; ay=sy/k; for(i=h;i<=n;i++){nu+=(t[i]-ax)*(y[i]-ay); de+=(t[i]-ax)^2}; p=(de>0)?nu/de*3600/1024:0; print (p<5)?1:0}' "$DOSSIER/ram.csv")
		[[ $PENTE_OK = 1 ]] || { echo "== pente RAM au-delà de 5 Mo/h"; RC=5; }
	fi
	case $RC in 0) echo "== VERDICT OK";; 4) echo "== VERDICT ÉCHEC : session tronquée";; 5) echo "== VERDICT ÉCHEC : RAM en hausse (critère C §5.5)";; 1) echo "== VERDICT ÉCHEC (critères ci-dessus)";; 3) echo "== VERDICT ÉCHEC : monde non prêt";;
		124|137) echo "== VERDICT ÉCHEC : délai dépassé (Godot tué par godot_slot)";; *) echo "== VERDICT ÉCHEC : plantage (rc=$RC) ; fin du journal :"; tail -30 "$DOSSIER/session.log";; esac
} | tee "$DOSSIER/resume.txt"
exit $RC
