extends SceneTree
## Audit lot S : robustesse des sauvegardes (technical_audit/lots/LOT_S.md). Un seul processus, sans fenêtre :
##   godot --headless --path . --script res://outils/test_sauvegarde_robuste.gd -- robuste
## (PAS --nouvelle : le monde doit relire le fichier de TEST, comme « Continuer »). Ne touche QUE les fichiers de test du worktree
## (Sauvegardes.fichier_test, dossier personnages_test_*), jamais user://sauvegarde.json (vérifié avant tout), effacés à la fin.
##   A. fichiers seuls : écriture sûre (.bak/.bak2, temporaire unique), T-S1 écriture interrompue simulée (temporaire orphelin,
##      cible tronquée), T-S2 JSON tronqué / abîmé -> .bak, T-S3 schéma (types faux), T-S6 écritures concurrentes, E-10 version
##      future, E-13 NaN ;
##   B. vrai monde (foret_test) : ancienne sauvegarde v1 qui se charge, T-S7 fermeture pendant le chargement, T-S4 aller-retour,
##      T-S3 types faux / clés manquantes dans le monde (refus propre, rien de réécrit), .bak chargé à la place d'une cible abîmée,
##      version future en lecture seule, E-08 autosauvegarde en fil + sauvegarde immédiate, E-13 NaN, T-S9 invité sans réponse.
## Verdict : « ECHECS : 0 » et « RESULTAT : OK ».

const SCENE := preload("res://scenes/foret_test.tscn")
const V1_REELLE := "res://outils/donnees_test/sauvegarde_v1_reelle.json"
const NOM_INVITE := "Testeur lot S"

var _echecs := 0
var _n := 0

func _init() -> void:
	_tester.call_deferred()

func _v(cond: bool, msg: String) -> void:
	_n += 1
	print(("OK     " if cond else "ECHEC  ") + msg)
	if not cond:
		_echecs += 1

func _fin() -> void:
	_nettoyer()
	print("ECHECS : %d  (%d vérifications)" % [_echecs, _n])
	print("RESULTAT : ", "OK" if _echecs == 0 else "ECHEC")
	quit(0 if _echecs == 0 else 1)

func _nettoyer() -> void:
	for e: int in Sauvegardes.tous():
		var f := Sauvegardes.fichier(e)
		Sauvegardes.effacer(f)
		for s in [".corrompue", ".tmp"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f + s))
	var x := _fichier_x()
	Sauvegardes.effacer(x)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(x + ".corrompue"))
	SauvegardeMulti.effacer_personnage(NOM_INVITE)
	Sauvegardes.actif = 1

## Fichier de travail des tests « fichiers seuls » (à côté du fichier de test, même règle de nom).
func _fichier_x() -> String:
	return Sauvegardes.fichier_test().get_basename() + "_robuste.json"

func _ecrire_brut(chemin: String, texte: String) -> void:
	var f := FileAccess.open(chemin, FileAccess.WRITE)
	f.store_string(texte)
	f.close()

func _ecrire_octets(chemin: String, o: PackedByteArray) -> void:
	var f := FileAccess.open(chemin, FileAccess.WRITE)
	f.store_buffer(o)
	f.close()

func _pieces(chemin: String) -> int:
	var d: Variant = Sauvegardes.lire_dict(chemin)
	if d == null or not (d as Dictionary).get("inventaire") is Dictionary:
		return -1
	return int(d["inventaire"].get("pieces", -1))

func _partie(pieces: int) -> String:
	return JSON.stringify({"version": 2, "heure": 8.0, "jour": 2, "inventaire": {"pieces": pieces, "objets": {}}, "draugrs_morts": []}, "\t")

func _temporaires(chemin: String) -> int:
	var n := 0
	for f in DirAccess.get_files_at(chemin.get_base_dir()):
		if f.begins_with(chemin.get_file() + ".") and f.ends_with(".tmp"):
			n += 1
	return n

func _tester() -> void:
	if Sauvegardes.fichier(1) == Sauvegardes.SAUVEGARDE_REELLE or not Sauvegardes.fichier(1).contains("test"):
		_v(false, "le jeu viserait la vraie sauvegarde (%s) : test annulé" % Sauvegardes.fichier(1))
		_fin()
		return
	_nettoyer()
	_fichiers_seuls()
	await _monde()
	_fin()

# ================================================================================================ A. fichiers seuls

func _fichiers_seuls() -> void:
	var x := _fichier_x()
	# --- écriture sûre, rotation des copies de secours ---
	_v(Sauvegardes.ecrire(x, _partie(1)) == OK and _pieces(x) == 1 and not FileAccess.file_exists(Sauvegardes.chemin_bak(x)), "1re écriture : cible écrite, pas encore de .bak")
	_v(Sauvegardes.ecrire(x, _partie(2)) == OK and _pieces(x) == 2 and _pieces(Sauvegardes.chemin_bak(x)) == 1, "2e écriture : l'ancienne gardée en .bak")
	_v(Sauvegardes.ecrire(x, _partie(3)) == OK and _pieces(x) == 3 and _pieces(Sauvegardes.chemin_bak(x)) == 2 and _pieces(Sauvegardes.chemin_bak(x, 2)) == 1, "3e écriture : .bak = 2, .bak2 = 1 (deux générations)")
	_v(Sauvegardes.ecrire(x, _partie(4)) == OK and _pieces(Sauvegardes.chemin_bak(x, 2)) == 2 and _temporaires(x) == 0, "4e écriture : la plus ancienne disparaît, aucun temporaire qui traîne")
	_v(Sauvegardes.ecrire(x, "{ pas du json") == ERR_FILE_CORRUPT and _pieces(x) == 4 and _pieces(Sauvegardes.chemin_bak(x)) == 3 and _temporaires(x) == 0, "contenu illisible refusé : cible ET copies intactes, pas de temporaire")

	# --- T-S1 écriture interrompue (simulation déterministe des états qu'une coupure peut laisser) ---
	# coupure après « cible -> .bak » et avant « temporaire -> cible » : cible absente, temporaire complet, .bak
	DirAccess.rename_absolute(ProjectSettings.globalize_path(x), ProjectSettings.globalize_path(Sauvegardes.chemin_bak(x)))
	_ecrire_brut(x + ".4242_7.tmp", _partie(5))
	_v(not FileAccess.file_exists(x), "T-S1 : état simulé « cible absente + temporaire complet »")
	_v(bool(Sauvegardes.lire_partie(x)["ok"]) and _pieces(x) == 5 and _temporaires(x) == 0, "T-S1 : le temporaire complet est promu (pièces 5), plus de temporaire")
	# coupure PENDANT l'écriture du temporaire : temporaire tronqué, cible intacte -> la cible reste, le temporaire est jeté
	_ecrire_brut(x + ".4242_8.tmp", _partie(6).left(20))
	_v(bool(Sauvegardes.lire_partie(x)["ok"]) and _pieces(x) == 5 and _temporaires(x) == 0, "T-S1 : temporaire tronqué jeté, la cible saine reste")
	# ancien nom de temporaire (avant le lot S) : récupéré aussi
	DirAccess.remove_absolute(ProjectSettings.globalize_path(x))
	_ecrire_brut(x + ".tmp", _partie(7))
	_v(bool(Sauvegardes.lire_partie(x)["ok"]) and _pieces(x) == 7, "T-S1 : ancien <cible>.tmp orphelin récupéré")
	# cible absente SANS temporaire : jamais « ressuscitée » depuis le .bak (effacement voulu)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(x))
	_v(not Sauvegardes.partie_valide(x) and not FileAccess.file_exists(x), "cible effacée exprès : pas ressuscitée depuis le .bak")
	# cible tronquée (coupure de courant après le renommage, E-04) + .bak sain
	Sauvegardes.effacer(x)
	Sauvegardes.ecrire(x, _partie(10))
	Sauvegardes.ecrire(x, _partie(11))
	var texte := FileAccess.get_file_as_string(x)
	_ecrire_brut(x, texte.left(texte.length() / 2))
	var lu := Sauvegardes.lire_partie(x)
	_v(bool(lu["ok"]) and int(lu["donnees"]["inventaire"]["pieces"]) == 10 and _pieces(x) == 10 and FileAccess.file_exists(x + ".corrompue"),
		"T-S1 : cible tronquée -> .bak relu (pièces 10), remis en place, l'abîmé gardé en .corrompue (%s)" % Sauvegardes.derniere_recuperation)
	_lot_s2_fichiers()

	# --- T-S2 JSON tronqué / abîmé ---
	var bon := _partie(20)
	var cas := {
		"tronqué à 10 %": bon.left(bon.length() / 10).to_utf8_buffer(),
		"tronqué à 50 %": bon.left(bon.length() / 2).to_utf8_buffer(),
		"tronqué à 90 %": bon.left(bon.length() * 9 / 10).to_utf8_buffer(),
		"vide": PackedByteArray(),
		"zéros (coupure de courant)": _zeros(bon.length()),
		"octets aléatoires": _aleatoires(512),
		"encodé en UTF-16 (octets UTF-8 invalides)": _utf16(bon),
		"tableau JSON au lieu d'un objet": "[1, 2, 3]".to_utf8_buffer(),
	}
	for nom: String in cas:
		Sauvegardes.effacer(x)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(x + ".corrompue"))
		_ecrire_octets(x, cas[nom])
		var seul := not Sauvegardes.partie_valide(x) and not bool(Sauvegardes.lire_partie(x)["ok"]) and FileAccess.file_exists(x)
		# même fichier abîmé, mais une copie .bak saine à côté
		_ecrire_brut(Sauvegardes.chemin_bak(x), _partie(21))
		var avec_bak := Sauvegardes.partie_valide(x) and bool(Sauvegardes.lire_partie(x)["ok"]) and _pieces(x) == 21
		_v(seul and avec_bak, "T-S2 %s : refusé seul (fichier laissé tel quel), relu depuis le .bak sinon" % nom)

	# octets UTF-8 invalides DANS une chaîne : Godot les remplace par U+FFFD, l'objet reste lisible (pas d'erreur de script)
	Sauvegardes.effacer(x)
	var o := _partie(22).to_utf8_buffer()
	var i_guillemet := _partie(22).find("\"inventaire\"")
	o[i_guillemet + 1] = 0xff
	_ecrire_octets(x, o)
	_v(Sauvegardes.lire_dict(x) != null, "T-S2 octets UTF-8 invalides dans une clé : remplacés par U+FFFD, fichier relu sans erreur de script")

	# --- T-S3 schéma : types faux des clés principales ---
	var refus := 0
	var essais := 0
	var faux := {"joueur": [null, [], "x", 0], "inventaire": [null, [], 3], "quetes": ["x", []], "faune": [[], 1], "draugrs_morts": [{}, "x"],
		"heure": ["midi", {}, []], "jour": ["3"], "herse": ["oui"], "progression": [[]], "objets_vivants": ["x"], "version": ["2"]}
	for k: String in faux:
		for val: Variant in faux[k]:
			essais += 1
			var d := {"version": 2, "heure": 8.0, "inventaire": {"pieces": 1}}
			d[k] = val
			if Sauvegardes.valider_partie(d) != "":
				refus += 1
			else:
				print("   accepté à tort : %s = %s" % [k, str(val)])
	_v(refus == essais, "T-S3 : %d/%d sauvegardes aux clés de type faux refusées avant tout import" % [refus, essais])
	_v(Sauvegardes.valider_partie({"heure": null, "herse": null, "joueur": {"position": [null, 1, 2], "vie": null}}) == "", "T-S3 / E-13 : un null (ancien NaN) n'invalide pas la partie (valeur par défaut à l'import)")
	_v(Sauvegardes.valider_partie({}) == "" and Sauvegardes.valider_partie({"version": 2, "heure": 5, "inconnue": "x"}) == "", "T-S3 : clés manquantes ou inconnues permises (anciennes / futures sauvegardes)")
	var v1: Variant = Sauvegardes.lire_dict(V1_REELLE)
	_v(v1 != null and Sauvegardes.valider_partie(v1) == "" and Sauvegardes.valider_partie(Migration.migrer(v1)) == "", "T-S10 : la vraie sauvegarde v1 archivée passe la validation (avant et après migration)")

	# --- T-S6 écritures concurrentes (fil + fil principal, même fichier) ---
	Sauvegardes.effacer(x)
	var textes_fil: Array[String] = []
	for i in 40:
		textes_fil.append(_partie(1000 + i))
	var ecrire_fil := func() -> void:
		for t in textes_fil:
			Sauvegardes.ecrire(x, t)
	var tache := WorkerThreadPool.add_task(ecrire_fil, false, "test_robuste")
	var erreurs := 0
	for i in 40:
		if Sauvegardes.ecrire(x, _partie(2000 + i)) != OK:
			erreurs += 1
	WorkerThreadPool.wait_for_task_completion(tache)
	_v(erreurs == 0 and Sauvegardes.partie_valide(x) and _pieces(x) >= 1000 and _temporaires(x) == 0 and Sauvegardes.lire_dict(Sauvegardes.chemin_bak(x)) != null,
		"T-S6 : 80 écritures croisées (fil + principal) : aucune erreur, cible et .bak lisibles, aucun temporaire (pièces %d)" % _pieces(x))

	# --- E-10 version future : jamais écrasée ---
	Sauvegardes.effacer(x)
	_ecrire_brut(x, JSON.stringify({"version": 99, "inventaire": {"pieces": 99}}))
	var md5 := FileAccess.get_md5(x)
	_v(Sauvegardes.ecrire(x, _partie(1), Migration.VERSION) == ERR_UNAVAILABLE and FileAccess.get_md5(x) == md5, "E-10 : une sauvegarde de version 99 n'est pas écrasée (ERR_UNAVAILABLE, fichier identique)")
	_v(bool(Sauvegardes.lire_partie(x)["version_future"]), "E-10 : version future signalée à la lecture")

	# --- E-13 NaN / INF : comportement réel du moteur ---
	var t_nan := JSON.stringify({"a": NAN, "b": INF})
	var j_nan := JSON.new()
	var nan_relu := j_nan.parse(t_nan) == OK
	print("   JSON.stringify({a: NAN, b: INF}) = %s ; relu par JSON : %s -> %s" % [t_nan.replace("\n", " "), "oui" if nan_relu else "NON", str(j_nan.data)])
	_v(nan_relu and j_nan.data["a"] == null, "E-13 (constat moteur) : NaN est écrit en null (fichier lisible, mais nombre perdu) : d'où assainir() avant l'écriture")
	var propre: Dictionary = Sauvegardes.assainir({"p": [NAN, 1.5, -INF], "q": {"r": INF}, "s": "x"})
	_v(JSON.new().parse(JSON.stringify(propre)) == OK and float(propre["p"][1]) == 1.5 and float(propre["p"][0]) == 0.0, "E-13 : assainir() remplace NaN/INF par 0 et garde le reste")
	Sauvegardes.effacer(x)

# ------------------------------------------------------------------------------------------------ LOT_S2 (audit contradictoire)

func _abs(p: String) -> String:
	return ProjectSettings.globalize_path(p)

func _effacer_tout(chemin: String) -> void:
	Sauvegardes.effacer(chemin)
	DirAccess.remove_absolute(_abs(chemin + ".corrompue"))

## Constats P1 2, 3, 4 et P2 6 de technical_audit/contradictoire/SAUVEGARDES_TESTS.md, côté fichiers (technical_audit/lots/LOT_S2.md).
func _lot_s2_fichiers() -> void:
	var x := _fichier_x()
	var bak := Sauvegardes.chemin_bak(x)
	var bak2 := Sauvegardes.chemin_bak(x, 2)
	# --- S2-1 (P1 n°2) : une lecture de VÉRIFICATION (écran titre) ne répare rien ; le chargement répare et le signale ---
	_effacer_tout(x)
	_ecrire_brut(bak, _partie(40))
	_ecrire_brut(x, "{ abîmé")
	var md5 := FileAccess.get_md5(x)
	_v(Sauvegardes.partie_valide(x) and FileAccess.get_md5(x) == md5 and not FileAccess.file_exists(x + ".corrompue"),
		"S2-1 : vérification (écran titre) : partie vue valide grâce au .bak, mais RIEN réparé sur le disque")
	var lu := Sauvegardes.lire_partie(x)
	_v(bool(lu["ok"]) and _pieces(x) == 40 and String(lu.get("recuperation", "")) != "",
		"S2-1 : le chargement répare ET signale la récupération (« %s »)" % String(lu.get("recuperation", "")))

	# --- S2-2 (P1 n°3) : « Continuer » : l'emplacement ancien et abîmé ne devient pas « le plus récent » ---
	for e: int in Sauvegardes.tous():
		_effacer_tout(Sauvegardes.fichier(e))
	var f1 := Sauvegardes.fichier(1)
	var f2 := Sauvegardes.fichier(2)
	_ecrire_brut(Sauvegardes.chemin_bak(f1), _partie(50))
	_ecrire_brut(f1, "{ abîmé")   # emplacement 1 : joué « hier », abîmé, .bak sain
	OS.delay_msec(2100)
	_ecrire_brut(f2, _partie(51))   # emplacement 2 : joué ensuite, sain
	OS.delay_msec(1100)   # une réparation faite maintenant daterait l'emplacement 1 d'après l'emplacement 2
	var recent := Sauvegardes.plus_recent()
	var r1 := Sauvegardes.resume(1)
	_v(recent == 2 and int(r1["pieces"]) == 50 and FileAccess.get_file_as_string(f1) == "{ abîmé",
		"S2-2 : plus_recent() = %d (attendu 2, l'emplacement joué en dernier) ; emplacement 1 listé depuis son .bak (%d pièces), pas réparé" % [recent, int(r1["pieces"])])
	for e: int in Sauvegardes.tous():
		_effacer_tout(Sauvegardes.fichier(e))

	# --- S2-3 (P1 n°4) : renommage « temporaire -> cible » refusé (Windows) : le temporaire complet PLUS RÉCENT est adopté ---
	_effacer_tout(x)
	for p in [28, 29, 30]:
		Sauvegardes.ecrire(x, _partie(p))   # cible 30, .bak 29, .bak2 28
	# état exact laissé par _ecrire quand « cible -> .bak » puis « temporaire -> cible » sont refusés : .bak -> .bak2 fait, cible COPIÉE
	# en .bak, temporaire complet resté sur le disque
	DirAccess.remove_absolute(_abs(bak2))
	DirAccess.rename_absolute(_abs(bak), _abs(bak2))
	DirAccess.copy_absolute(_abs(x), _abs(bak))
	OS.delay_msec(1100)
	_ecrire_brut(x + ".4242_9.tmp", _partie(31))
	md5 = FileAccess.get_md5(x)
	_v(Sauvegardes.partie_valide(x) and FileAccess.get_md5(x) == md5 and _temporaires(x) == 1, "S2-3 : vérification : temporaire plus récent gardé, rien touché")
	lu = Sauvegardes.lire_partie(x)
	_v(bool(lu["ok"]) and int(lu["donnees"]["inventaire"]["pieces"]) == 31 and _pieces(x) == 31 and _temporaires(x) == 0 and _pieces(bak) == 30 and _pieces(bak2) == 29,
		"S2-3 : temporaire complet plus récent ADOPTÉ (lu %s, cible %d) ; .bak %d, .bak2 %d (attendus 30 et 29 : aucune génération perdue)"
		% [str(lu["donnees"].get("inventaire", {}).get("pieces", "?")) if bool(lu["ok"]) else "rien", _pieces(x), _pieces(bak), _pieces(bak2)])
	# temporaire complet PLUS ANCIEN que la cible (écriture dépassée par une suivante réussie) : jeté
	_ecrire_brut(x + ".4242_10.tmp", _partie(27))
	OS.delay_msec(1100)
	Sauvegardes.ecrire(x, _partie(32))
	lu = Sauvegardes.lire_partie(x)
	_v(bool(lu["ok"]) and _pieces(x) == 32 and _temporaires(x) == 0, "S2-3 : temporaire complet plus ANCIEN que la cible jeté, la cible (32) reste")
	# verrou réel : la cible ouverte en lecture pendant l'écriture (antivirus, indexeur)
	OS.delay_msec(1100)
	var verrou := FileAccess.open(x, FileAccess.READ)
	var e_verrou := Sauvegardes.ecrire(x, _partie(33))
	verrou.close()
	verrou = null
	print("   verrou de lecture sur la cible pendant ecrire() : %s, temporaires restants %d, cible %d" % [error_string(e_verrou), _temporaires(x), _pieces(x)])
	if e_verrou != OK:
		lu = Sauvegardes.lire_partie(x)
		_v(bool(lu["ok"]) and _pieces(x) == 33 and _temporaires(x) == 0, "S2-3 : verrou réel (renommage refusé) : la sauvegarde 33 restée en temporaire est adoptée au chargement (cible %d)" % _pieces(x))
	else:
		_v(_pieces(x) == 33, "S2-3 : verrou réel sans effet sur ce système : écriture faite (cas couvert par la simulation)")

	# --- S2-6 (P2 n°6) : coupure entre « cible -> .bak » et « temporaire -> cible », temporaire vide : le .bak est relu ---
	_effacer_tout(x)
	Sauvegardes.ecrire(x, _partie(60))
	Sauvegardes.ecrire(x, _partie(61))   # cible 61, .bak 60
	DirAccess.remove_absolute(_abs(bak2))
	DirAccess.rename_absolute(_abs(bak), _abs(bak2))
	DirAccess.rename_absolute(_abs(x), _abs(bak))   # cible -> .bak fait (61)
	_ecrire_brut(x + ".4242_11.tmp", "")   # temporaire vide (flush n'est pas fsync)
	lu = Sauvegardes.lire_partie(x)
	_v(bool(lu["ok"]) and int(lu["donnees"].get("inventaire", {}).get("pieces", -1)) == 61 and _pieces(x) == 61 and _temporaires(x) == 0,
		"S2-6 : cible absente + temporaire vide + .bak sain : le .bak (61) est relu et remis en place, pas une partie neuve")
	_effacer_tout(x)

func _utf16(t: String) -> PackedByteArray:
	var o := PackedByteArray([0xff, 0xfe])
	o.append_array(t.to_utf16_buffer())
	return o

func _zeros(n: int) -> PackedByteArray:
	var o := PackedByteArray()
	o.resize(n)
	o.fill(0)
	return o

func _aleatoires(n: int) -> PackedByteArray:
	var r := RandomNumberGenerator.new()
	r.seed = 4242
	var o := PackedByteArray()
	for i in n:
		o.append(r.randi_range(0, 255))
	return o

# ================================================================================================ B. vrai monde

func _attendre_pret(m: Node, secondes := 200.0) -> bool:
	var t := 0.0
	while not m.pret and t < secondes:
		await process_frame
		t += 1.0 / 60.0
	return m.pret

func _monde() -> void:
	var f1 := Sauvegardes.fichier(1)
	Sauvegardes.actif = 1
	# ancienne sauvegarde (v1 réelle) posée dans l'emplacement 1 : elle doit se charger
	_ecrire_brut(f1, FileAccess.get_file_as_string(V1_REELLE))
	var reelle: Dictionary = Sauvegardes.lire_dict(V1_REELLE)
	var md5_v1 := FileAccess.get_md5(f1)
	var m: Node = SCENE.instantiate()
	root.add_child(m)
	# T-S7 : fermeture de la fenêtre à chaque image du chargement, tant que la partie n'est pas relue
	var fermetures_avant := 0
	var intact := true
	var t := 0.0
	while not m.pret and t < 200.0:
		if not m.partie_relue:
			m.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
			fermetures_avant += 1
			intact = intact and FileAccess.get_md5(f1) == md5_v1
		await process_frame
		t += 1.0 / 60.0
	_v(m.pret, "le monde se charge (%.0f s simulées)" % t)
	_v(intact, "T-S7 : %d fermeture(s) pendant le chargement avant la relecture : emplacement intact" % fermetures_avant)
	# la fenêtre où ça écrasait (monde bâti, état NEUF, avant charger()) : rejouée à la main sur le monde prêt
	m.partie_relue = false
	m.joueur.inventaire.pieces = 1
	m.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_v(FileAccess.get_md5(f1) == md5_v1 and not m.sauvegarder() and not m.autosauvegarder(), "T-S7 : partie pas encore relue -> fermeture, F5 et autosauvegarde n'écrivent rien (fichier identique)")
	m.partie_relue = true
	m.charger()   # l'état (pièces = 1 ci-dessus) est remis à celui du fichier

	# --- T-S10 ancienne version (v1) relue ---
	var j = m.joueur
	var sac_ok: bool = j.inventaire.pieces == int(reelle["inventaire"]["pieces"])
	for id in reelle["inventaire"]["objets"]:
		sac_ok = sac_ok and j.inventaire.nombre(id) == int(reelle["inventaire"]["objets"][id])
	_v(sac_ok and m.sauvegarde_bloquee == "", "T-S10 : sauvegarde v1 réelle chargée (sac %s), écriture permise" % str(j.inventaire.exporter()))
	_v(not m.draugrs.has("sbire_4") and absf(m.cycle.heure - float(reelle["heure"])) < 0.05, "T-S10 : morts et heure relus (%s)" % m.cycle.texte_heure())

	# --- T-S4 aller-retour sauvegarde -> chargement -> sauvegarde ---
	j.inventaire.ajouter("potion_soin", 2)
	ButinTables.piller("test:urne_lot_s")
	Marchand.avancer(5.0)
	_v(m.sauvegarder(1), "sauvegarde (format courant)")
	var a: Dictionary = Sauvegardes.lire_dict(f1)
	_v(Migration.version_de(a) == Migration.VERSION and _pieces(Sauvegardes.chemin_bak(f1)) == int(reelle["inventaire"]["pieces"]), "fichier réécrit en v%d, la v1 d'origine gardée en .bak" % Migration.VERSION)
	j.inventaire.pieces = 3
	ButinTables.reinitialiser()
	_v(m.charger() == true, "rechargement")
	_v(m.sauvegarder(1), "nouvelle sauvegarde après rechargement")
	var b: Dictionary = Sauvegardes.lire_dict(f1)
	var diff := _differences(a, b)
	_v(diff.is_empty(), "T-S4 : sauvegarde -> chargement -> sauvegarde identique (hors position, recalée au sol)%s" % ("" if diff.is_empty() else " ; écarts : " + ", ".join(diff)))
	var pa: Array = a["joueur"]["position"]
	var pb: Array = b["joueur"]["position"]
	_v(Vector3(pa[0], pa[1], pa[2]).distance_to(Vector3(pb[0], pb[1], pb[2])) < 1.0, "T-S4 : position du joueur conservée (< 1 m)")

	# --- T-S3 dans le monde : types faux en profondeur = relecture tolérante ---
	var profond := a.duplicate(true)
	profond["faune"] = {"temps": 3.0, "tues": []}
	profond["quetes"] = {"etat": [], "vus": 5, "echecs": "x"}
	profond["marchands"] = {"heures": 2.0, "etats": []}
	profond["progression"] = {"niveau": 3, "attributs": [], "perks": "x", "competences": {"niveaux": [], "experience": "y"}}
	profond["objets_vivants"] = {"halle:q_tonneau:0": "pris", "x:y:1": {"p": [1, 2]}}
	profond["magie"] = {"enchantement": "rien"}
	_ecrire_brut(f1, JSON.stringify(profond, "\t"))
	_v(m.charger() == true and m.sauvegarde_bloquee == "" and m.faune.tues.is_empty() and j.progression.niveau == 3, "T-S3 : types faux EN PROFONDEUR (faune, quêtes, marchands, progression, objets vivants, magie) : relus au mieux, sans erreur de script")

	# --- T-S3 : types faux des clés principales -> refus propre, rien d'importé, rien de réécrit ---
	_v(m.sauvegarder(1), "remise d'une sauvegarde saine")
	var cles_fausses := [["joueur", null], ["inventaire", []], ["quetes", "x"], ["heure", "midi"], ["draugrs_morts", {}]]
	for cv: Array in cles_fausses:
		var sain: Dictionary = Sauvegardes.lire_dict(f1)
		Sauvegardes.effacer(f1)   # aucune copie de secours : on veut le refus pur
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f1 + ".corrompue"))
		var mauvais := sain.duplicate(true)
		mauvais[cv[0]] = cv[1]
		_ecrire_brut(f1, JSON.stringify(mauvais, "\t"))
		var md5 := FileAccess.get_md5(f1)
		j.inventaire.pieces = 4321
		var relu: bool = m.charger()
		var refus_propre: bool = not relu and m.sauvegarde_bloquee != "" and j.inventaire.pieces == 4321 and m.partie_relue
		var rien_ecrit: bool = not m.sauvegarder() and not m.autosauvegarder()
		m.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
		_v(refus_propre and rien_ecrit and FileAccess.get_md5(f1) == md5, "T-S3 : « %s » = %s -> chargement refusé (%s), rien d'importé, F5/autosauvegarde/fermeture n'écrivent rien" % [cv[0], str(cv[1]), m.sauvegarde_bloquee])
		m.sauvegarde_bloquee = ""
		_ecrire_brut(f1, JSON.stringify(sain, "\t"))
	_v(m.charger() == true and m.sauvegarde_bloquee == "", "partie saine relue")

	# --- cible abîmée + .bak sain : la copie de secours est chargée ---
	_v(m.sauvegarder(1) and m.sauvegarder(1), "deux sauvegardes (cible + .bak)")
	var md5_bak := FileAccess.get_md5(Sauvegardes.chemin_bak(f1))
	var txt := FileAccess.get_file_as_string(f1)
	_ecrire_brut(f1, txt.left(txt.length() / 3))
	_v(m.charger() == true and m.sauvegarde_bloquee == "" and FileAccess.get_md5(f1) == md5_bak and FileAccess.file_exists(f1 + ".corrompue"),
		"T-S2 : cible tronquée -> .bak chargé et remis en place, l'abîmé gardé en .corrompue")
	_v(Jeu.sauvegarde_valide(f1) and Sauvegardes.valide(1), "« Continuer » / « Charger » voient l'emplacement comme valide")
	await _lot_s2_monde(m, f1)

	# --- E-10 : version future = lecture seule ---
	var futur: Dictionary = Sauvegardes.lire_dict(f1)
	futur["version"] = Migration.VERSION + 1
	futur["cle_du_futur"] = {"x": 1}
	_ecrire_brut(f1, JSON.stringify(futur, "\t"))
	var md5_f := FileAccess.get_md5(f1)
	m.charger()
	_v(m.sauvegarde_bloquee != "" and not m.sauvegarder() and FileAccess.get_md5(f1) == md5_f, "E-10 : sauvegarde v%d chargée au mieux en LECTURE SEULE (%s), jamais réécrite en v%d" % [Migration.VERSION + 1, m.sauvegarde_bloquee, Migration.VERSION])
	m.sauvegarde_bloquee = ""
	Sauvegardes.effacer(f1)
	_v(m.sauvegarder(1), "emplacement 1 repris au format courant")

	# --- E-08 : autosauvegarde en fil puis sauvegarde immédiate du même emplacement ---
	var fa := Sauvegardes.fichier(Sauvegardes.AUTO)
	j.inventaire.pieces = 111
	_v(m.autosauvegarder(true), "autosauvegarde en fil lancée")
	j.inventaire.pieces = 222
	_v(m.sauvegarder(Sauvegardes.AUTO), "sauvegarde synchrone du même emplacement (fermeture sur l'automatique)")
	for i in 5:
		await process_frame
	_v(_pieces(fa) == 222 and _pieces(Sauvegardes.chemin_bak(fa)) == 111 and _temporaires(fa) == 0, "E-08 : la sauvegarde la plus récente gagne (222), l'autosauvegarde (111) en .bak, aucun temporaire")

	# --- E-13 : NaN dans la partie ---
	var brut: Dictionary = SauvegardeMulti.fusionner(m.exporter_monde(), m.exporter_personnage())
	var t0 := Time.get_ticks_usec()
	for i in 10:
		Sauvegardes.assainir(brut)
	var t1 := Time.get_ticks_usec()
	for i in 10:
		JSON.stringify(brut, "\t")
	print("   coût mesuré (moyenne de 10) : assainir() %.2f ms, JSON.stringify %.2f ms" % [(t1 - t0) / 10000.0, (Time.get_ticks_usec() - t1) / 10000.0])
	var lacet: float = j.rotation.y
	j.rotation.y = NAN
	var ok_nan: bool = m.sauvegarder(2)
	j.rotation.y = lacet
	var d_nan: Variant = Sauvegardes.lire_dict(Sauvegardes.fichier(2))
	_v(ok_nan and d_nan != null and Sauvegardes.nombre_fini(d_nan["joueur"].get("lacet")), "E-13 : lacet NaN -> sauvegarde écrite avec un lacet fini (0), pas null (%s)" % str(d_nan["joueur"].get("lacet") if d_nan != null else "?"))
	# fichier d'avant le correctif : null à la place de nombres -> chargé, valeurs par défaut, aucune erreur de script
	Sauvegardes.actif = 1
	var ancien_nan: Dictionary = Sauvegardes.lire_dict(f1)
	ancien_nan["joueur"]["lacet"] = null
	ancien_nan["joueur"]["vie"] = null
	ancien_nan["joueur"]["position"] = [null, 2.0, 3.0]
	ancien_nan["heure"] = null
	_ecrire_brut(f1, JSON.stringify(ancien_nan, "\t"))
	_v(m.charger() == true and m.sauvegarde_bloquee == "" and is_finite(j.rotation.y) and is_finite(j.vie) and is_finite(m.cycle.heure), "E-13 : ancienne sauvegarde avec des null (NaN) relue, valeurs par défaut, écriture permise")
	_v(m.sauvegarder(1), "emplacement 1 réécrit proprement")
	Sauvegardes.actif = 1

	# --- T-S9 : invité sans réponse / refusé : son vrai personnage n'est jamais écrasé ---
	await _invite(m)
	m.queue_free()
	await process_frame

## Constats P1 2 et 5 dans le vrai monde (technical_audit/lots/LOT_S2.md).
func _lot_s2_monde(m: Node, f1: String) -> void:
	var j = m.joueur
	# --- S2-1 (P1 n°2) : retour sur le .bak2 (cible ET .bak abîmés) jamais silencieux : écran titre puis « Continuer » ---
	for p in [701, 702, 703]:
		j.inventaire.pieces = p
		m.sauvegarder(1)   # cible 703, .bak 702, .bak2 701
	DirAccess.remove_absolute(_abs(f1 + ".corrompue"))
	var md5_bak2 := FileAccess.get_md5(Sauvegardes.chemin_bak(f1, 2))
	for c in [f1, Sauvegardes.chemin_bak(f1)]:
		var tx := FileAccess.get_file_as_string(c)
		_ecrire_brut(c, tx.left(tx.length() / 3))
	var md5_titre := FileAccess.get_md5(f1)
	# ce que lit l'écran titre avant « Continuer » : _ready (plus_recent), menu (sauvegarde_valide), panneau Charger (resume, valide)
	var recent := Sauvegardes.plus_recent()
	var titre_ok := Jeu.sauvegarde_valide() and Sauvegardes.valide(1) and int(Sauvegardes.resume(1)["pieces"]) == 701
	_v(titre_ok and FileAccess.get_md5(f1) == md5_titre and not FileAccess.file_exists(f1 + ".corrompue"),
		"S2-1 : l'écran titre voit la partie (.bak2, 701 pièces ; plus récent : %d) sans rien réparer (fichier abîmé laissé tel quel jusqu'au chargement)" % recent)
	m.hud._avis.clear()
	var relu: bool = m.charger()
	var avis := false
	for a: Array in m.hud._avis:
		avis = avis or String(a[0]) == "Sauvegarde abîmée : copie de secours chargée"
	_v(relu and j.inventaire.pieces == 701 and FileAccess.get_md5(f1) == md5_bak2 and avis,
		"S2-1 : « Continuer » charge le .bak2 (%d pièces) ET l'avis « Sauvegarde abîmée : copie de secours chargée » est affiché (%s)" % [j.inventaire.pieces, "oui" if avis else "NON"])

	# --- S2-4 (P1 n°5) : erreur de script DANS un importeur imbriqué (quetes.importer) : refus, rien de réécrit ---
	_v(m.sauvegarder(1), "remise d'une sauvegarde saine")
	var sain: Dictionary = Sauvegardes.lire_dict(f1)
	var imbrique := sain.duplicate(true)
	var q: Dictionary = imbrique["quetes"]
	q["dates"] = {"bienvenue": [[1], 2.0]}   # bon type au 1er niveau, mauvais dedans : int([1]) interrompt quetes.importer
	_ecrire_brut(f1, JSON.stringify(imbrique, "\t"))
	var md5 := FileAccess.get_md5(f1)
	print("ERREURS DE SCRIPT ATTENDUES : 1   (S2-4 : int([1]) volontaire dans quetes.importer, voir tous_les_tests.sh)")
	var relu4: bool = m.charger()
	var errs: Variant = m.get("erreurs_chargement")
	var bloque: String = m.sauvegarde_bloquee
	var rien_ecrit: bool = not m.sauvegarder() and not m.autosauvegarder()
	m.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_v(not relu4 and bloque != "" and rien_ecrit and FileAccess.get_md5(f1) == md5,
		"S2-4 : erreur dans un importeur imbriqué -> chargement refusé (« %s »), F5/autosauvegarde/fermeture n'écrivent rien (fichier identique)" % bloque)
	_v(errs is Array and (errs as Array).size() == 1 and String(errs[0]).contains("quetes.gd"), "S2-4 : l'erreur relevée est celle de quetes.gd (%s)" % str(errs))
	m.sauvegarde_bloquee = ""
	_ecrire_brut(f1, JSON.stringify(sain, "\t"))
	_v(m.charger() == true and m.sauvegarde_bloquee == "", "S2-4 : partie saine relue ensuite, écriture permise")

func _invite(m: Node) -> void:
	var R: Node = root.get_node("Reseau")
	var nom_avant: String = R.nom_joueur
	R.nom_joueur = NOM_INVITE
	var app: ApportPersonnage = m.get_node("ApportPersonnage")
	var chemin := SauvegardeMulti.chemin_personnage(NOM_INVITE)
	SauvegardeMulti.effacer_personnage(NOM_INVITE)
	var vrai := {"inventaire": {"pieces": 4242, "objets": {"potion_soin": 7}}, "progression": {"niveau": 12}}
	_v(SauvegardeMulti.ecrire_personnage(NOM_INVITE, vrai) == OK, "vrai personnage de l'invité écrit (niveau 12, 4242 pièces)")
	var md5 := FileAccess.get_md5(chemin)
	m.joueur.inventaire.pieces = 5   # personnage NEUF joué faute de réponse de l'hôte
	# état d'ApportPersonnage après _envoyer() sans réponse (le délai de 12 s écoulé) : simulé, sans réseau
	app._fait = true
	app.fichier_existait = true
	for etat in ["attente", "sans_reponse", "refuse"]:
		app.etat = etat
		var ecrit: bool = m.sauvegarder_personnage()
		app._sur_hote_perdu("test")
		app._sur_deconnecte(1)
		_v(not ecrit and FileAccess.get_md5(chemin) == md5 and int(SauvegardeMulti.lire_personnage(NOM_INVITE)["inventaire"]["pieces"]) == 4242,
			"T-S9 : état « %s » : sauvegarde, hôte perdu, déconnexion -> fichier personnage intact (4242 pièces)" % etat)
	var nouveau: Variant = Sauvegardes.lire_dict(SauvegardeMulti.chemin_personnage(NOM_INVITE, true))
	_v(nouveau != null and int(nouveau["personnage"]["inventaire"]["pieces"]) == 5, "T-S9 : le personnage neuf joué en attendant est gardé à part (<nom>.nouveau.json)")
	app.etat = "ok"
	_v(m.sauvegarder_personnage() and int(SauvegardeMulti.lire_personnage(NOM_INVITE)["inventaire"]["pieces"]) == 5
		and int(Sauvegardes.lire_dict(Sauvegardes.chemin_bak(chemin))["personnage"]["inventaire"]["pieces"]) == 4242,
		"T-S9 : hôte qui accepte (« ok ») -> écriture permise, l'ancien gardé en .bak")
	# aucun fichier au départ : l'invité sans réponse peut écrire (rien à perdre)
	SauvegardeMulti.effacer_personnage(NOM_INVITE)
	app.etat = "sans_reponse"
	app.fichier_existait = false
	_v(m.sauvegarder_personnage() and SauvegardeMulti.personnage_existe(NOM_INVITE), "T-S9 : sans fichier existant, le personnage neuf s'écrit normalement")
	# fichier personnage abîmé : relu depuis le .bak
	app.etat = "ok"
	m.sauvegarder_personnage()
	var tx := FileAccess.get_file_as_string(chemin)
	_ecrire_brut(chemin, tx.left(tx.length() / 2))
	_v(not SauvegardeMulti.lire_personnage(NOM_INVITE).is_empty(), "fichier personnage tronqué : relu depuis son .bak")
	# version future du fichier personnage : jamais écrasée
	_ecrire_brut(chemin, JSON.stringify({"format": "personnage", "version": SauvegardeMulti.VERSION_PERSONNAGE + 1, "nom": NOM_INVITE, "personnage": {"inventaire": {"pieces": 9}}}))
	var md5_f := FileAccess.get_md5(chemin)
	_v(not m.sauvegarder_personnage() and FileAccess.get_md5(chemin) == md5_f, "E-10 : fichier personnage d'une version plus récente jamais écrasé")
	app.etat = ""
	app._fait = false
	R.nom_joueur = nom_avant
	SauvegardeMulti.effacer_personnage(NOM_INVITE)

## Clés (chemins) qui diffèrent entre deux sauvegardes, hors joueur.position (recalée au sol par position_sure au chargement).
func _differences(a: Variant, b: Variant, chemin := "") -> PackedStringArray:
	var r := PackedStringArray()
	if chemin == "joueur/position":
		return r
	if a is Dictionary and b is Dictionary:
		for k in a:
			if not (b as Dictionary).has(k):
				r.append(chemin + "/" + str(k) + " (absente)")
			else:
				r.append_array(_differences(a[k], b[k], (chemin + "/" if chemin != "" else "") + str(k)))
		for k in b:
			if not (a as Dictionary).has(k):
				r.append(chemin + "/" + str(k) + " (en trop)")
		return r
	if a is Array and b is Array:
		if (a as Array).size() != (b as Array).size():
			r.append(chemin + " (taille %d != %d)" % [(a as Array).size(), (b as Array).size()])
			return r
		for i in (a as Array).size():
			r.append_array(_differences(a[i], b[i], chemin + "[%d]" % i))
		return r
	if (a is float or a is int) and (b is float or b is int):
		if absf(float(a) - float(b)) > 0.0001:
			r.append("%s (%s != %s)" % [chemin, str(a), str(b)])
		return r
	if a != b:
		r.append("%s (%s != %s)" % [chemin, str(a), str(b)])
	return r
