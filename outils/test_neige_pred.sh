#!/usr/bin/env bash
# Chantier net/neige_prediction : 2 Godot HEADLESS (hôte + invité, ENet local). Mesure les délais (images à 60 /s) entre une action et son effet sur la neige,
# chez l'acteur et chez l'observateur. Usage : bash outils/test_neige_pred.sh [LATENCE_MS_RTT] [--sans-prediction]   (GODOT, PORT)
set -u
G="${GODOT:-/mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe}"
ICI="$(cd "$(dirname "$0")/.." && pwd)"
P="$(wslpath -m "$ICI")"
PORT="${PORT:-24821}"
LAT="${1:-0}"; EXTRA="${2:-}"
SLOT=/tmp/godot_slot.sh
[[ -f "$SLOT" ]] || cp "$ICI/../godot_slot.sh" "$SLOT" 2>/dev/null
LOG="${TMPDIR:-/tmp}/test_neige_pred"; mkdir -p "$LOG"
lance() {
	GODOT_MAX="${GODOT_MAX:-4}" GODOT_TIMEOUT=500 bash "$SLOT" "$G" --headless --fixed-fps 60 --path "$P" res://outils/test_neige_pred.tscn -- --role="$1" --port="$PORT" --sim-latence="$LAT" $EXTRA > "$LOG/$1.log" 2>&1
}
rm -f "$LOG"/*.log
lance hote & H=$!
for _ in $(seq 1 120); do grep -aq HOTE_PRET "$LOG/hote.log" 2>/dev/null && break; sleep 1; done
sleep 1
lance invite & I=$!
wait "$I"; ri=$?; wait "$H"; rh=$?
echo "--- hôte (rc=$rh) ---"; grep -a "TEST\|ERROR\|SCRIPT" "$LOG/hote.log"
echo "--- invité (rc=$ri) ---"; grep -a "TEST\|ERROR\|SCRIPT" "$LOG/invite.log"
# Synthèse : le délai observateur est recalculé depuis le t0 de l'ACTEUR (les deux processus partagent l'horloge système) ; médiane et min sur les répétitions.
python3 -I - "$LOG/hote.log" "$LOG/invite.log" <<'PY'
import re, sys, statistics
mes = []
for f in sys.argv[1:]:
    for l in open(f, encoding="utf-8", errors="replace"):
        if l.startswith("MESURE"):
            d = dict(re.findall(r"(\w+)=(\S+)", l)); d["scenario"] = l.split()[1]; mes.append(d)
# t0 de l'acteur, dans l'ordre des répétitions
t0 = {}
for d in mes:
    if d["acteur"] == d["vu_par"]:
        t0.setdefault((d["scenario"], d["acteur"]), []).append(float(d["t0_abs"]))
res = {}
for d in mes:
    cle = (d["scenario"], d["acteur"], "acteur" if d["acteur"] == d["vu_par"] else "observateur")
    res.setdefault(cle, [])
for cle in res:
    sc, ac, role = cle
    lst = [d for d in mes if (d["scenario"], d["acteur"], d["acteur"] == d["vu_par"]) == (sc, ac, role == "acteur")]
    vals = []
    for k, d in enumerate(lst):
        if d["delai_ms"] == "JAMAIS":
            vals.append(None); continue
        ref = t0[(sc, ac)][k] if role == "observateur" and k < len(t0.get((sc, ac), [])) else float(d["t0_abs"])
        vals.append((float(d["t_abs"]) - ref) * 1000.0)
    ok = [v for v in vals if v is not None]
    if not ok:
        print("SYNTHESE %-5s acteur=%-6s vu chez %-12s : JAMAIS (0/%d)" % (sc, ac, role, len(vals)))
    else:
        print("SYNTHESE %-5s acteur=%-6s vu chez %-12s : mediane %.0f ms (%.1f img) ; min %.0f ms (%.1f img) ; %d/%d" % (sc, ac, role, statistics.median(ok), statistics.median(ok) * 0.06, min(ok), min(ok) * 0.06, len(ok), len(vals)))
PY
if [[ $rh = 0 && $ri = 0 ]] && grep -aq "TEST_NEIGE_PRED hote OK" "$LOG/hote.log" && grep -aq "TEST_NEIGE_PRED invite OK" "$LOG/invite.log"; then
	echo "TEST NEIGE PRED : OK"; exit 0
fi
echo "TEST NEIGE PRED : ÉCHEC"; exit 1
