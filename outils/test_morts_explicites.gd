extends SceneTree
## Étape 2 de l'agrandissement (P-1, P-2) : ensemble EXPLICITE des morts et identifiants de données, dans le vrai monde.
##   godot --headless --path . --script res://outils/test_morts_explicites.gd -- --nouvelle
## Vérifie :
##   1. les draugrs du cercle portent les identifiants écrits dans monde.DRAUGRS_SURFACE (données), les mêmes qu'avant l'étape 2 ;
##   2. un ennemi VIVANT libéré (morceau déchargé, lieu rendu dormant) quitte le registre mais n'est PAS mort dans la sauvegarde
##      (avant l'étape 2 : « libéré = mort », ce contrôle échoue à la base a0843e99) ;
##   3. un ennemi tué est mort, et le reste après la libération de son corps (déchargement du morceau) ;
##   4. « rechargement » du morceau : le chargeur demande monde.est_mort(id) -> le tué n'est pas recréé, le vivant l'est ;
##   5. aller-retour de sauvegarde (exporter -> JSON -> Migration -> importer dans un ensemble vidé) : mêmes morts ;
##   6. une bête sauvage de la faune (méta « faune_territoire ») tuée n'est pas morte pour toujours (le territoire se repeuple) ;
##   7. oublier_mort (mort du joueur sous terre : le gardien tué depuis la sauvegarde revient) ;
##   8. un ennemi créé sans identifiant reçoit un identifiant d'ordre (tests seulement), distinct des autres.
## Les contrôles qui appellent l'API de l'étape 2 (est_mort, oublier_mort, ennemis_morts) échouent proprement à la base (ECHEC, pas
## d'erreur de script) : le test sert de preuve « échoue sans / passe avec ».
const SCENE := preload("res://scenes/foret_test.tscn")
const ATTENDUS := ["guerrier_0", "sbire_1", "sbire_2", "guerrier_3", "sbire_4"]

var m: Node3D
var _echecs := 0
var _n := 0

func _init() -> void:
	_tester.call_deferred()

func _verif(ok: bool, msg: String) -> void:
	_n += 1
	print(("OK    " if ok else "ECHEC ") + msg)
	if not ok:
		_echecs += 1

func _images(n: int) -> void:
	for i in n:
		await process_frame

## Point au sol à `d` m du joueur (loin de tout : les ennemis d'essai n'interfèrent pas avec le reste).
func _point(d: float, decal := 0.0) -> Vector3:
	var p: Vector3 = m.joueur.global_position + Vector3(d, 0.0, decal)
	p.y = m.hauteur(p.x, p.z) + 0.05
	return p

func _morts_sauves() -> Array:
	return m.exporter_monde()["draugrs_morts"] as Array

func _api() -> bool:
	return m.has_method("est_mort") and m.has_method("oublier_mort") and m.get("ennemis_morts") is Dictionary

## Tue `e` (coup énorme) et attend que sa mort soit constatée (au plus 120 images).
func _tuer(e: Node) -> bool:
	e.recevoir_coup(99999.0, m.joueur.global_position, true)
	for i in 120:
		if not e.vivant():
			return true
		await process_frame
	return not e.vivant()

func _tester() -> void:
	ButinTables.reinitialiser()
	m = SCENE.instantiate()
	m.set_meta("test", true)
	root.add_child(m)
	var t0 := Time.get_ticks_msec()
	while not m.pret and Time.get_ticks_msec() - t0 < 300000:
		await process_frame
	_verif(m.pret, "monde prêt en %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	var api := _api()
	_verif(api, "API de l'étape 2 présente (est_mort, oublier_mort, ennemis_morts)")

	# --- 1. identifiants de données des draugrs du cercle
	var ds: Array = (load("res://scripts/monde.gd") as Script).get_script_constant_map().get("DRAUGRS_SURFACE", [])
	var ids_donnees: Array = []
	for r: Array in ds:
		ids_donnees.append(String(r[5]) if r.size() > 5 else "")
	_verif(ids_donnees == ATTENDUS, "DRAUGRS_SURFACE porte les identifiants (données) %s" % str(ids_donnees))
	var presents := ATTENDUS.filter(func(id: String) -> bool: return m.draugrs.has(id) and m.draugrs[id].ident == id)
	_verif(presents.size() == ATTENDUS.size(), "draugrs du cercle au registre sous ces identifiants (%d / %d)" % [presents.size(), ATTENDUS.size()])
	_verif(m.sbire != null and m.sbire.ident == "sbire_4", "le rôdeur (monde.sbire) reste « sbire_4 » (sauvegardes, tests)")

	# --- 2. vivant libéré : pas mort
	var id_vivant := "essai:morceau_a:0"
	var v: CharacterBody3D = m.creer_draugr("guerrier", _point(40.0), 0.0, false, {"ident": id_vivant})
	await _images(3)
	_verif(m.draugrs.get(id_vivant) == v and v.vivant(), "ennemi d'essai vivant enregistré")
	v.queue_free()
	await _images(3)
	_verif(not m.draugrs.has(id_vivant), "vivant libéré : retiré du registre (lot D)")
	_verif(not _morts_sauves().has(id_vivant), "vivant libéré (morceau déchargé) : PAS mort dans la sauvegarde")

	# --- 3. tué puis corps libéré : mort
	var id_tue := "essai:morceau_a:1"
	var k: CharacterBody3D = m.creer_draugr("sbire", _point(42.0, 3.0), 0.0, false, {"ident": id_tue})
	await _images(3)
	var tue := await _tuer(k)
	_verif(tue, "ennemi d'essai tué")
	_verif(_morts_sauves().has(id_tue), "tué : mort dans la sauvegarde")
	if is_instance_valid(k):
		k.queue_free()
	await _images(3)
	_verif(not m.draugrs.has(id_tue) and _morts_sauves().has(id_tue), "tué puis corps libéré (morceau déchargé) : toujours mort")

	# --- 4. rechargement du morceau : le chargeur consulte est_mort
	if api:
		_verif(m.est_mort(id_tue) and not m.est_mort(id_vivant), "rechargement : est_mort(tué) vrai -> pas recréé ; est_mort(vivant) faux -> recréé")
	else:
		_verif(false, "rechargement : est_mort indisponible (base d'avant l'étape 2)")

	# --- 5. aller-retour de sauvegarde
	var txt := JSON.stringify(m.exporter_monde())
	var relu: Variant = JSON.parse_string(txt)
	var ok_rt := false
	if api and relu is Dictionary:
		var d: Dictionary = Migration.migrer(relu)
		(m.get("ennemis_morts") as Dictionary).clear()
		m.importer_monde(d)
		ok_rt = m.est_mort(id_tue) and not m.est_mort(id_vivant)
		for id in (d.get("draugrs_morts", []) as Array):
			ok_rt = ok_rt and m.est_mort(String(id))
	_verif(ok_rt, "aller-retour exporter -> JSON -> Migration -> importer : mêmes morts")

	# --- 6. bête sauvage de la faune : pas morte pour toujours
	var id_faune := "faune_998_0"
	var b: CharacterBody3D = m.creer_draugr("sbire", _point(44.0, -3.0), 0.0, false, {"ident": id_faune})
	b.set_meta("faune_territoire", 998)
	await _images(2)
	await _tuer(b)
	_verif(not _morts_sauves().has(id_faune), "bête sauvage (faune_territoire) tuée : pas dans draugrs_morts (territoire repeuplé)")
	if is_instance_valid(b):
		b.queue_free()

	# --- 7. résurrection (mort du joueur sous terre)
	# Cas réel (tertre.gd, grotte_jeu.gd) : un ennemi tué DEPUIS la dernière sauvegarde revient. Un mort relu de la sauvegarde
	# (id_tue après l'étape 5) reste mort : il est dans morts_charges du donjon et de la grotte, et oublier_mort n'y touche pas.
	if api:
		var id_resu := "essai:morceau_a:2"
		var r: CharacterBody3D = m.creer_draugr("sbire", _point(43.0, -1.0), 0.0, false, {"ident": id_resu})
		await _images(2)
		await _tuer(r)
		var mort_avant: bool = m.est_mort(id_resu) and _morts_sauves().has(id_resu)
		if is_instance_valid(r):
			r.queue_free()
		await _images(2)
		m.oublier_mort(id_resu)
		_verif(mort_avant and not m.est_mort(id_resu) and not _morts_sauves().has(id_resu), "oublier_mort : le tué depuis la sauvegarde revient (plus dans la sauvegarde)")
		_verif(_morts_sauves().has(id_tue), "oublier_mort ne touche pas un mort relu de la sauvegarde (filet morts_charges)")
	else:
		_verif(false, "oublier_mort indisponible (base d'avant l'étape 2)")

	# --- 8. identifiant d'ordre (tests seulement)
	var a1: CharacterBody3D = m.creer_draugr("sbire", _point(46.0), 0.0, false)
	var a2: CharacterBody3D = m.creer_draugr("sbire", _point(47.0), 0.0, false)
	_verif(a1.ident != a2.ident and not (a1.ident in ATTENDUS) and not (a2.ident in ATTENDUS), "sans identifiant : identifiants d'ordre distincts, hors données (%s, %s)" % [a1.ident, a2.ident])
	a1.queue_free()
	a2.queue_free()
	await _images(2)

	print("ECHECS : %d  (%d vérifications)" % [_echecs, _n])
	print("RESULTAT : ", "OK" if _echecs == 0 else "ECHEC")
	m.queue_free()
	await _images(2)
	quit(0 if _echecs == 0 else 1)
