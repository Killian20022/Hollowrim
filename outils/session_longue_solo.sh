#!/usr/bin/env bash
# LOT T — lanceur de la SESSION LONGUE SOLO (outils/session_longue_solo.gd). Usage :
#   bash outils/session_longue_solo.sh [--duree=1800] [--graine=1] [--fenetre] [--config-joueur] [--meteo=neige] [--dossier=<dir>]
#        [--strict] [--sans=crypte,grotte] [--avec-f9] [--periode=60] [--sans-test-butin] [--] [autres options du jeu]
# --sans-test-butin : partie normale (sans le sac plein d'armures, tomes et pièces de --test-butin, ajouté par défaut).
# Durées de la campagne : 1800 (30 min), 3600 (1 h), 14400 (4 h), 28800 (8 h). Délai du slot = durée + 20 min (chargement + bilan).
# --fenetre : Godot à fenêtre HORS ÉCRAN (godot_slot.sh) : VRAM, appels de dessin et FPS réels ; sinon --headless (RAM, nœuds,
#   erreurs, logique ; VIDEO = 0, FPS = cadence de la boucle limitée à 60 par --max-fps).
# --config-joueur : --env-maison --critters --meteo=auto (+ changement de météo toutes les 5 min par le bot) = systèmes du joueur
#   que le mode outil coupe (constat C-12) ; --meteo=<état> fige un état à la place.
# Sorties dans --dossier (défaut captures/session_longue/<horodatage>) : session.log (sortie), moteur.log (--log-file dédié),
#   session.csv (relevé par période), ram.csv (mémoire du processus Windows toutes les 60 s : working set ET octets privés
#   engagés, PowerShell Get-Process), resume.txt.
# Critère RAM (lot M, 2026-12-05) : pente 2e moitié des OCTETS PRIVÉS ENGAGÉS (PrivateMemorySize64 = « Private Bytes », commit
#   du processus) < 5 Mo/h. Le working set n'est plus jugé : Windows en retire des pages (mise en veille, pression mémoire) et
#   il BAISSE pendant qu'une fuite grossit (session s8h_f12de1b3). MEMORY_STATIC reste jugé par le .gd (« LT ECHEC mem »).
# Code de sortie : 0 = verdict OK, 1 = ÉCHEC, autre = plantage / délai (le résumé le dit).
set -u
G="${GODOT:-/mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe}"
ICI="$(cd "$(dirname "$0")/.." && pwd)"; P="$(wslpath -m "$ICI")"
DUREE=1800; GRAINE=1; FENETRE=0; CJ=0; METEO=""; DOSSIER=""; EXTRA=(); TB=1
for a in "$@"; do case "$a" in
	--duree=*) DUREE=${a#*=};; --graine=*) GRAINE=${a#*=};; --fenetre) FENETRE=1;; --config-joueur) CJ=1;;
	--meteo=*) METEO=${a#*=};; --dossier=*) DOSSIER=${a#*=};; --sans-test-butin) TB=0;; --) ;; *) EXTRA+=("$a");; esac; done
[[ -z "$DOSSIER" ]] && DOSSIER="$ICI/captures/session_longue/$(date +%Y%m%d_%H%M%S)_d${DUREE}_g${GRAINE}$([[ $CJ = 1 ]] && echo _joueur)$([[ $FENETRE = 1 ]] && echo _fenetre)"
mkdir -p "$DOSSIER"; W="$(wslpath -m "$DOSSIER")"
OPTS=(--nouvelle --duree="$DUREE" --graine="$GRAINE" --csv="$W/session.csv" --pid="$W/pid.txt")
[[ $TB = 1 ]] && OPTS+=(--test-butin)
if [[ $CJ = 1 ]]; then OPTS+=(--config-joueur --env-maison --critters); [[ -z "$METEO" ]] && METEO=auto; fi
[[ -n "$METEO" ]] && OPTS+=(--meteo="$METEO")
OPTS+=("${EXTRA[@]}")
MOTEUR=(--path "$P" --log-file "$W/moteur.log")
if [[ $FENETRE = 1 ]]; then MOTEUR+=(--disable-vsync); else MOTEUR=(--headless --max-fps 60 "${MOTEUR[@]}"); fi
rm -f "$DOSSIER/pid.txt"
echo "LT lanceur : durée $DUREE s, graine $GRAINE, fenêtre $FENETRE, config joueur $CJ, dossier $DOSSIER"
# relevé de la RAM du processus Windows (MEMORY_STATIC = 0 dans un exe release ; utile aussi en éditeur : RAM totale, VRAM partagée de l'iGPU comprise)
# colonnes : working set (info seulement, retiré par Windows) et octets privés engagés (critère) ; ~2 s par appel PowerShell
(
	for _ in $(seq 1 600); do [[ -s "$DOSSIER/pid.txt" ]] && break; sleep 1; done
	PID=$(tr -dc '0-9' < "$DOSSIER/pid.txt" 2>/dev/null); [[ -z "$PID" ]] && exit 0
	echo "t_s,working_set_ko,prive_ko" > "$DOSSIER/ram.csv"; t0=$SECONDS
	while true; do
		l=$(powershell.exe -NoProfile -Command "\$p=Get-Process -Id $PID -ErrorAction SilentlyContinue; if(\$p){'{0},{1}' -f [int64](\$p.WorkingSet64/1024),[int64](\$p.PrivateMemorySize64/1024)}" 2>/dev/null | tr -d '\r' | grep -a '^[0-9]*,[0-9]*$')
		[[ -z "$l" ]] && break
		echo "$((SECONDS-t0)),$l" >> "$DOSSIER/ram.csv"; sleep 60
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
	# pente 2e moitié (Mo/h) de la colonne $1 de ram.csv (2 = working set, 3 = octets privés), régression linéaire
	# (lot M2) relevés de ram.csv SANS ceux de la sortie du processus : le dernier appel PowerShell tombe parfois pendant quit() (monde
	# libéré : 1 727 → 559 Mo, « pente −344 Mo/h » sur la mesure finale du lot M2) ; on retire les relevés de queue sous 70 % du maximum.
	ram_lu() { awk -F, 'NR==1{print; next} {n++; l[n]=$0; v[n]=$3; if($3>mx)mx=$3} END{while(n>1 && v[n]<0.7*mx) n--; for(i=1;i<=n;i++) print l[i]}' "$DOSSIER/ram.csv"; }
	pente_ram() { ram_lu | awk -F, -v c="$1" 'NR>1 && $c!=""{n++; t[n]=$1; y[n]=$c} END{if(n<2){print 0; exit}; h=int(n/2)+1; for(i=h;i<=n;i++){k++; sx+=t[i]; sy+=y[i]}; ax=sx/k; ay=sy/k; for(i=h;i<=n;i++){nu+=(t[i]-ax)*(y[i]-ay); de+=(t[i]-ax)^2}; printf "%.2f", (de>0)?nu/de*3600/1024:0}'; }
	if [[ -s "$DOSSIER/ram.csv" ]] && [[ $(wc -l < "$DOSSIER/ram.csv") -gt 3 ]]; then
		awk -F, -v pp="$(pente_ram 3)" -v pw="$(pente_ram 2)" 'NR>1{n++; w[n]=$2; v[n]=$3; if($3>mx)mx=$3} END{printf "== RAM processus (octets privés engagés) : début %.0f Mo, max %.0f Mo, fin %.0f Mo, pente 2e moitié %+.1f Mo/h (%d relevés ; critère C §5.5 : < 5 Mo/h)\n== working set (info, non jugé : pages retirées par Windows) : début %.0f Mo, fin %.0f Mo, pente 2e moitié %+.1f Mo/h\n", v[1]/1024, mx/1024, v[n]/1024, pp, n, w[1]/1024, w[n]/1024, pw}' <(ram_lu)
	fi
	# garde-fous (incident 2026-12-03) : un rc 0 sans « LT VERDICT OK » = processus relancé ou quitté par le jeu (session tronquée) ;
	# pente des octets privés au-delà du critère C §5.5 (5 Mo/h) sur au moins 10 relevés = ÉCHEC
	if [[ $RC = 0 ]] && ! grep -aq "^LT VERDICT OK" "$DOSSIER/session.log"; then
		echo "== session TRONQUÉE : pas de « LT VERDICT OK » dans le journal (relance ou fermeture par le jeu ?)"; RC=4
	fi
	if [[ $RC = 0 ]] && [[ -s "$DOSSIER/ram.csv" ]] && [[ $(wc -l < "$DOSSIER/ram.csv") -gt 10 ]]; then
		PENTE_OK=$(awk -v p="$(pente_ram 3)" 'BEGIN{print (p<5)?1:0}')
		[[ $PENTE_OK = 1 ]] || { echo "== pente des octets privés au-delà de 5 Mo/h"; RC=5; }
	fi
	case $RC in 0) echo "== VERDICT OK";; 4) echo "== VERDICT ÉCHEC : session tronquée";; 5) echo "== VERDICT ÉCHEC : octets privés en hausse (critère C §5.5)";; 1) echo "== VERDICT ÉCHEC (critères ci-dessus)";; 3) echo "== VERDICT ÉCHEC : monde non prêt";;
		124|137) echo "== VERDICT ÉCHEC : délai dépassé (Godot tué par godot_slot)";; *) echo "== VERDICT ÉCHEC : plantage (rc=$RC) ; fin du journal :"; tail -30 "$DOSSIER/session.log";; esac
} | tee "$DOSSIER/resume.txt"
exit $RC
