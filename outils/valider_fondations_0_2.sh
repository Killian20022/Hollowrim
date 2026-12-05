#!/usr/bin/env bash
# Validation des étapes 0, 1 et 2 de l'agrandissement (branche carte/fondations_0_2, technical_audit/lots/LOT_FOND_0_2.md).
#   bash outils/valider_fondations_0_2.sh            (depuis n'importe où ; ~45-75 min sur machine calme)
# Variables : GODOT (exécutable), GODOT_MAX (slots, défaut 3), BASE (worktree de la base, créé au besoin), BASE_SHA (a0843e99),
#   SOURCE_GODOT (dossier .godot à recopier si un worktree n'en a pas), SORTIE (dossier des résultats), FORCER=1 (ignore l'heure),
#   SANS_IMPORT=1 (saute les --import), SANS_TESTS=1 / SANS_EMPREINTES=1 (une partie seulement).
# Étapes :
#   1. prépare le worktree de la base (git worktree add --detach) et les .godot (copie puis --import : nouvelles class_name) ;
#   2. tests ciblés sur la branche (outils/tous_les_tests.sh : les 3 nouveaux + non-régression sauvegarde / crypte / grotte / carte…) ;
#   3. « échoue sans » : test_morts_explicites lancé sur la base doit ÉCHOUER ;
#   4. empreintes : outils/empreinte_systemes.gd (par système) et outils/empreinte_monde.gd (globale, lot L), 2 processus sur la
#      base et 2 sur la branche ; attendu : base = base, branche = branche (déterminisme), base = branche (monde inchangé).
# Tous les Godot passent par /tmp/godot_slot.sh (au plus GODOT_MAX simultanés sur la machine), sans fenêtre (--headless).
# Code de sortie : nombre de contrôles en échec.
set -u
GODOT="${GODOT:-/mnt/c/Users/lopezk19/Outils/godot/Godot_v4.7.2-stable_win64_console.exe}"
ICI="$(cd "$(dirname "$0")/.." && pwd)"
P="$(wslpath -w "$ICI")"
BASE_SHA="${BASE_SHA:-a0843e99}"
BASE="${BASE:-/mnt/c/Users/lopezk19/Jeux/nordique_fond02_base}"
SOURCE_GODOT="${SOURCE_GODOT:-/mnt/c/Users/lopezk19/Jeux/nordique_corrFusion/.godot}"
OUT="${SORTIE:-$ICI/captures/fondations_0_2}"
SLOT=/tmp/godot_slot.sh
mkdir -p "$OUT"
JOURNAL="$OUT/resume.txt"; : > "$JOURNAL"
ECHECS=0
note() { echo "$*" | tee -a "$JOURNAL"; }
controle() {   # $1 = 0 (OK) ou autre (ÉCHEC), $2 = libellé
	if [[ "$1" == "0" ]]; then note "OK     $2"; else note "ÉCHEC  $2"; ECHECS=$((ECHECS + 1)); fi
}
lancer() {     # $1 = délai (s), puis les arguments de Godot
	local delai="$1"; shift
	GODOT_MAX="${GODOT_MAX:-3}" GODOT_TIMEOUT="$delai" bash "$SLOT" "$GODOT" "$@"
}

# --- garde-fou : une session de validation de 8 h occupe la machine jusqu'à 22h10 le 2026-12-05
if [[ -z "${FORCER:-}" && "$(date +%Y%m%d%H%M)" < "202612052210" ]]; then
	echo "Avant le 2026-12-05 22h10 (session de 8 h en cours) : rien n'est lancé. FORCER=1 pour passer outre."
	exit 99
fi
[[ -f "$SLOT" ]] || cp /mnt/c/Users/lopezk19/Jeux/godot_slot.sh "$SLOT"
note "Validation fondations 0-2 : branche $(git -C "$ICI" rev-parse --short HEAD) contre base $BASE_SHA — $(date '+%Y-%m-%d %H:%M')"

# --- 1. worktrees et imports
if [[ ! -d "$BASE" ]]; then
	git -C "$ICI" worktree add --detach "$BASE" "$BASE_SHA" > /dev/null 2>&1 || { note "ÉCHEC  création du worktree de base $BASE"; exit 98; }
fi
[[ "$(git -C "$BASE" rev-parse --short=8 HEAD)" == "${BASE_SHA:0:8}" ]] || note "AVERTISSEMENT : $BASE n'est pas à $BASE_SHA"
BP="$(wslpath -w "$BASE")"
for w in "$ICI" "$BASE"; do
	if [[ ! -d "$w/.godot" ]]; then
		[[ -d "$SOURCE_GODOT" ]] || { note "ÉCHEC  pas de .godot dans $w ni de source $SOURCE_GODOT"; exit 97; }
		note "copie de $SOURCE_GODOT -> $w/.godot"
		cp -a "$SOURCE_GODOT" "$w/.godot"
	fi
done
# outils compatibles avec la base (n'utilisent que ce qui existe à a0843e99) : copiés dans le worktree de base (fichiers non suivis)
cp -f "$ICI/outils/empreinte_systemes.gd" "$BASE/outils/empreinte_systemes.gd"
cp -f "$ICI/outils/test_morts_explicites.gd" "$BASE/outils/test_morts_explicites.gd"
if [[ -z "${SANS_IMPORT:-}" ]]; then
	for w in "$P" "$BP"; do
		note "import : $w"
		lancer 1800 --headless --path "$w" --import > "$OUT/import_$(basename "$(wslpath -u "$w")").log" 2>&1
	done
	# la classe EtendueMonde / IdsMonde doit être connue (cache des class_name) : sinon tous les scripts qui la nomment échouent
	grep -q '"EtendueMonde"' "$ICI/.godot/global_script_class_cache.cfg" 2>/dev/null && grep -q '"IdsMonde"' "$ICI/.godot/global_script_class_cache.cfg" 2>/dev/null
	controle $? "cache des class_name à jour (EtendueMonde, IdsMonde)"
fi

# --- 2. tests ciblés (branche) : verdict de outils/tous_les_tests.sh, Godot via le slot
if [[ -z "${SANS_TESTS:-}" ]]; then
	ENVELOPPE="$(mktemp /tmp/godot_fond02_XXXX.sh)"
	printf '#!/bin/bash\nexec env GODOT_MAX="%s" GODOT_TIMEOUT="%s" bash "%s" "%s" "$@"\n' "${GODOT_MAX:-3}" 900 "$SLOT" "$GODOT" > "$ENVELOPPE"
	chmod +x "$ENVELOPPE"
	MOTIFS=(contrat_coordonnees ids_migration morts_explicites depouilles migration_v2 test_sauvegarde squelette grotte_acces
		test_crypte onglet_carte determinisme_monde mage_ia troll_ia ennemis_nordiques vegetation_biome chemin_biome collisions_biome
		terrain_sans_discard shaders_sans_discard)
	for mo in "${MOTIFS[@]}"; do
		SUITE=etendue GODOT="$ENVELOPPE" JOURNAUX="$OUT/tests" TEMPS_MAX=600 bash "$ICI/outils/tous_les_tests.sh" "$mo" > "$OUT/suite_$mo.txt" 2>&1
		rc=$?
		n_lances=$(grep -acE "^(OK|ÉCHEC) +test_" "$OUT/suite_$mo.txt")
		[[ $n_lances -eq 0 ]] && rc=1   # motif sans test : à signaler, pas un succès
		grep -aE "^(OK|ÉCHEC) " "$OUT/suite_$mo.txt" | sed 's/^/        /' | tee -a "$JOURNAL"
		controle "$rc" "suite « $mo » : $n_lances test(s) (outils/tous_les_tests.sh, journaux : $OUT/tests)"
	done
	rm -f "$ENVELOPPE"

	# --- 3. « échoue sans » : le test de l'étape 2 sur la base
	lancer 900 --headless --path "$BP" --script res://outils/test_morts_explicites.gd -- --nouvelle > "$OUT/base_test_morts_explicites.log" 2>&1
	rc=$?
	if [[ $rc -ne 0 ]] && grep -qa "^ECHEC" "$OUT/base_test_morts_explicites.log"; then r=0; else r=1; fi
	grep -aE "^(OK|ECHEC) " "$OUT/base_test_morts_explicites.log" | sed 's/^/        base : /' | tee -a "$JOURNAL"
	controle "$r" "test_morts_explicites ÉCHOUE sur la base $BASE_SHA (rc=$rc) : la règle « libéré = mort » y est bien détectée"
fi

# --- 4. empreintes : 2 processus sur la base, 2 sur la branche
if [[ -z "${SANS_EMPREINTES:-}" ]]; then
	for cote in base branche; do
		chemin="$P"; [[ $cote == base ]] && chemin="$BP"
		for k in 1 2; do
			lancer 900 --headless --path "$chemin" --script res://outils/empreinte_systemes.gd -- --nouvelle \
				--sortie="$(wslpath -m "$OUT")/systemes_${cote}_$k.txt" > "$OUT/systemes_${cote}_$k.log" 2>&1
			lancer 900 --headless --path "$chemin" --script res://outils/empreinte_monde.gd -- --nouvelle \
				--sortie="$(wslpath -m "$OUT")/monde_${cote}_$k.txt" > "$OUT/monde_${cote}_$k.log" 2>&1
			grep -a '^SYSTEME' "$OUT/systemes_${cote}_$k.txt" > "$OUT/systemes_${cote}_$k.sys" 2>/dev/null
		done
	done
	for f in systemes_base_1 systemes_base_2 systemes_branche_1 systemes_branche_2; do
		[[ -s "$OUT/$f.sys" ]]; controle $? "empreinte par système produite : $f ($(wc -l < "$OUT/$f.sys" 2>/dev/null || echo 0) systèmes)"
	done
	grep -a "sans fichier source" "$OUT/systemes_branche_1.log" | sed 's/^/        /' | tee -a "$JOURNAL"
	diff -q "$OUT/systemes_base_1.sys" "$OUT/systemes_base_2.sys" > /dev/null; controle $? "déterminisme par système, base : 2 processus identiques"
	diff -q "$OUT/systemes_branche_1.sys" "$OUT/systemes_branche_2.sys" > /dev/null; controle $? "déterminisme par système, branche : 2 processus identiques"
	if diff "$OUT/systemes_base_1.sys" "$OUT/systemes_branche_1.sys" > "$OUT/systemes_diff.txt"; then
		controle 0 "monde inchangé : empreintes par système base = branche ($(wc -l < "$OUT/systemes_base_1.sys") systèmes)"
	else
		controle 1 "monde inchangé : empreintes par système base ≠ branche (voir $OUT/systemes_diff.txt ; détail : lignes « D <système> »)"
		sed 's/^/        /' "$OUT/systemes_diff.txt" | tee -a "$JOURNAL"
		# détail du premier système qui diffère (lignes D), pour savoir quoi regarder en premier
		sys=$(grep -a '^[<>] SYSTEME' "$OUT/systemes_diff.txt" | head -1 | awk '{print $3}')
		if [[ -n "$sys" ]]; then
			diff <(grep -a "^D $sys " "$OUT/systemes_base_1.txt") <(grep -a "^D $sys " "$OUT/systemes_branche_1.txt") | head -40 > "$OUT/systemes_diff_$sys.txt"
			note "        premières différences du système « $sys » : $OUT/systemes_diff_$sys.txt"
		fi
	fi
	m=(); for f in monde_base_1 monde_base_2 monde_branche_1 monde_branche_2; do m+=("$(md5sum < "$OUT/$f.txt" 2>/dev/null | cut -c1-32)"); done
	note "        empreinte globale (lot L) md5 : base ${m[0]} / ${m[1]} ; branche ${m[2]} / ${m[3]} (lot L, base d'origine : 7fdff0c7…)"
	[[ -n "${m[0]}" && "${m[0]}" == "${m[1]}" && "${m[2]}" == "${m[3]}" ]]; controle $? "empreinte globale (lot L) : déterministe sur 2 processus de chaque côté"
	[[ -n "${m[0]}" && "${m[0]}" == "${m[2]}" ]]; controle $? "empreinte globale (lot L) : base = branche (RNG, arbres, MultiMesh, ennemis id@position, PNJ, Node3D)"
fi

note "Fin : $ECHECS contrôle(s) en échec — résumé : $JOURNAL"
exit $ECHECS
