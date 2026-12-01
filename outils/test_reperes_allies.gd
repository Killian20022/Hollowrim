extends Node3D
## REPÈRES DES ALLIÉS : UNE instance (hôte ou invité), lancée deux fois par outils/test_reperes_allies.sh (headless) :
##   godot --headless --path . res://outils/test_reperes_allies.tscn -- --role=hote|invite --port=<port> [--sim-latence=<ms>]
## Les deux instances déroulent le même scénario en lockstep ; chacune joue SON joueur et vérifie ce que SON repère affiche de l'AUTRE
## (ReperesAllies.derniers) : proche / 50 m / 150 m / derrière un mur / hors champ / derrière soi / à terre (clignote, jamais masqué) / option.
## Imprime « TEST ok / ECHEC … » puis « TEST_REPERES <role> OK|ECHEC ».

const JOUEUR := preload("res://scripts/joueur.gd")

var _role := "hote"
var _port := 24990
var _ok := true
var _res: Node
var _joueur: CharacterBody3D
var _ac: AvatarsCoop
var _rep: ReperesAllies
var _couche: CanvasLayer
var _autre := 0
var _vus := {}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="):
			_role = a.substr(7)
		elif a.begins_with("--port="):
			_port = int(a.substr(7))
	_decor()
	_lancer.call_deferred()

func _verif(cond: bool, msg: String) -> void:
	print(("TEST ok     " if cond else "TEST ECHEC  ") + "[" + _role + "] " + msg)
	if not cond:
		_ok = false

func _attendre(cond: Callable, delai: float) -> bool:
	var t := 0.0
	while not cond.call() and t < delai:
		await get_tree().create_timer(0.05).timeout
		t += 0.05
	return cond.call()

func _barriere(nom: String) -> void:
	_res.envoyer_evenement("sync", nom, null)
	if not await _attendre(func() -> bool: return _vus.has(nom), 90.0):
		_verif(false, "barrière « %s » jamais atteinte" % nom)
		get_tree().quit(1)
		await get_tree().create_timer(5.0).timeout

func _decor() -> void:
	var sol := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(600, 1, 600)
	col.shape = box
	sol.add_child(col)
	sol.position = Vector3(0, -0.5, 0)
	add_child(sol)
	var mur := StaticBody3D.new()   # mur en travers de l'axe z (phase « derrière un mur »)
	mur.name = "Mur"
	var cm := CollisionShape3D.new()
	var bm := BoxShape3D.new()
	bm.size = Vector3(14, 8, 1)
	cm.shape = bm
	mur.add_child(cm)
	mur.position = Vector3(0, 4, -15)
	add_child(mur)

func _physics_process(_dt: float) -> void:
	if _joueur == null:
		return
	_joueur.velocity = Vector3(0, -1.0, 0)
	_joueur.move_and_slide()

func _poser(p: Vector3, lacet: float) -> void:
	_joueur.global_position = p
	_joueur.rotation.y = lacet
	_joueur.velocity = Vector3.ZERO

func _entree() -> Dictionary:
	for e: Dictionary in _rep.derniers:
		if int(e["id"]) == _autre:
			return e
	return {}

func _echantillon(delai := 1.2) -> Dictionary:
	await get_tree().create_timer(delai).timeout
	await _attendre(func() -> bool: return not _entree().is_empty(), 5.0)
	for _i in 20:   # l'avatar de l'autre finit d'arriver (interpolation, charge machine) : on attend que la distance soit stable
		var d0: float = float(_entree().get("dist", -1.0))
		await get_tree().create_timer(0.3).timeout
		if absf(float(_entree().get("dist", -1.0)) - d0) < 0.2:
			break
	return _entree()

## Même scénario des deux côtés : positions / lacets imposés, puis l'observateur contrôle SON repère de l'autre.
func _phase(nom: String, pos_h: Vector3, pos_i: Vector3, lac_h: float, lac_i: float) -> Dictionary:
	_poser(pos_h if _role == "hote" else pos_i, lac_h if _role == "hote" else lac_i)
	await _barriere(nom + "_pose")
	var e := await _echantillon()
	return e

func _lancer() -> void:
	_res = get_node("/root/Reseau")
	_res.abonner("sync", func(_e: int, id: Variant, _d: Variant) -> void: _vus[String(id)] = true)
	_joueur = JOUEUR.new()
	_joueur.name = "Joueur"
	_joueur.position = Vector3(0, 0, 0) if _role == "hote" else Vector3(0, 0, -6)
	add_child(_joueur)
	_joueur.set_physics_process(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_joueur.camera.current = true
	_couche = CanvasLayer.new()
	add_child(_couche)
	_rep = ReperesAllies.new()
	_rep.name = "ReperesAllies"
	_rep.joueur = _joueur
	_couche.add_child(_rep)
	# SOLO : aucun avatar, aucun repère
	await get_tree().create_timer(0.4).timeout
	_verif(_rep.avatars().is_empty() and _rep.dessines == 0 and _rep.derniers.is_empty(), "solo : aucun repère")
	if _role == "hote":
		_verif(_res.heberger(_port) == OK, "heberger() OK")
		print("HOTE_PRET")
		await _attendre(func() -> bool: return _res.joueurs().size() > 1, 240.0)
	else:
		_verif(_res.rejoindre("127.0.0.1", _port) == OK, "rejoindre() OK")
		await _attendre(func() -> bool: return _res.joueurs().size() > 1 and _res.mon_id() > 1, 90.0)
	_verif(_res.joueurs().size() == 2, "2 joueurs en ligne")
	_autre = 1 if _role != "hote" else int(_res.joueurs()[1])
	_ac = AvatarsCoop.installer(self, _joueur, "Eirik" if _role == "hote" else "Astrid")
	await _attendre(func() -> bool: return _ac.avatars.has(_autre), 20.0)
	await _barriere("connectes")
	var nom_autre := "Astrid" if _role == "hote" else "Eirik"
	var e: Dictionary

	# 1. proche (6 m, devant) : sur l'écran, plein, le nom flottant suffit (pas de nom écrit dans le repère)
	e = await _phase("proche", Vector3.ZERO, Vector3(0, 0, -6), 0.0, PI)
	_verif(not e.is_empty() and not e["hors_champ"] and absf(e["dist"] - 6.0) < 1.0, "proche : repère à l'écran, distance %.1f m (attendu ~6)" % e.get("dist", -1.0))
	_verif(not e.is_empty() and not e["masque"] and e["alpha"] > 0.95 and e["etat"] == "debout", "proche : plein (alpha %.2f), état debout" % e.get("alpha", -1.0))
	_verif(not e.is_empty() and absf(e["pos"].x - _rep.size.x * 0.5) < _rep.size.x * 0.1, "proche : centré horizontalement (x %.0f / %.0f)" % [e["pos"].x, _rep.size.x])
	_verif(_ac.avatars[_autre].nom == nom_autre, "nom de l'allié : %s" % nom_autre)
	var taille_proche := _rep.size
	await _barriere("proche_vu")

	# 2. 50 m puis 150 m : toujours visible (de loin), même taille de dessin
	e = await _phase("m50", Vector3.ZERO, Vector3(0, 0, -50), 0.0, PI)
	_verif(not e.is_empty() and absf(e["dist"] - 50.0) < 1.5 and e["masque"], "50 m : distance %.1f m ; masqué par le mur (z=-15, 14x8) : %s" % [e.get("dist", -1.0), e.get("masque")])
	await _barriere("m50_vu")
	e = await _phase("m150", Vector3(40, 0, 0), Vector3(40, 0, -150), 0.0, PI)
	_verif(not e.is_empty() and absf(e["dist"] - 150.0) < 2.0 and not e["hors_champ"] and not e["masque"], "150 m (hors du mur) : visible à l'écran, distance %.1f m" % e.get("dist", -1.0))
	_verif(_rep.size == taille_proche, "taille d'écran inchangée (repère 2D, indépendant de la distance)")
	await _barriere("m150_vu")

	# 3. derrière un mur : masqué (creux, atténué) ; sans mur : plein
	e = await _phase("mur", Vector3.ZERO, Vector3(0, 0, -30), 0.0, PI)
	_verif(not e.is_empty() and e["masque"] and e["alpha"] < 0.85 and not e["hors_champ"], "derrière le mur : masqué (alpha %.2f), toujours à l'écran" % e.get("alpha", -1.0))
	await _barriere("mur_vu")
	e = await _phase("sans_mur", Vector3(30, 0, 0), Vector3(30, 0, -30), 0.0, PI)
	_verif(not e.is_empty() and not e["masque"] and e["alpha"] > 0.95, "même distance sans mur : plein (alpha %.2f)" % e.get("alpha", -1.0))
	await _barriere("sans_mur_vu")

	# 4. hors champ (à droite : flèche au bord) et derrière soi
	e = await _phase("cote", Vector3.ZERO, Vector3(40, 0, 0), 0.0, -PI * 0.5)
	var m := ReperesAllies.MARGE
	var bord := false
	if not e.is_empty():
		var p: Vector2 = e["pos"]
		bord = absf(p.x - (_rep.size.x - m)) < 1.5 or absf(p.x - m) < 1.5 or absf(p.y - ReperesAllies.MARGE_HAUT) < 1.5 or absf(p.y - (_rep.size.y - ReperesAllies.MARGE_BAS)) < 1.5
	_verif(not e.is_empty() and e["hors_champ"] and bord, "hors champ : collé au bord (%s)" % str(e.get("pos")))
	_verif(not e.is_empty() and e["alpha"] > 0.95, "hors champ : plein")
	if _role == "hote":   # l'allié est à +x de l'hôte (qui regarde -z) : à DROITE
		_verif(not e.is_empty() and e["pos"].x > _rep.size.x * 0.5, "hôte regarde -z, allié à +x : repère à droite (%.0f)" % e["pos"].x)
	await _barriere("cote_vu")
	e = await _phase("derriere", Vector3.ZERO, Vector3(0, 0, 25), 0.0, PI)
	_verif(not e.is_empty() and e["hors_champ"] and e["derriere"], "derrière soi : hors champ + derrière")
	if _role == "hote":
		_verif(e["pos"].y > _rep.size.y * 0.5, "pile derrière : repère en bas de l'écran (y %.0f / %.0f)" % [e["pos"].y, _rep.size.y])
	await _barriere("derriere_vu")

	# 5. à terre : rouge, clignote, jamais atténué par un mur ; l'autre sens ensuite
	for tombe in ["hote", "invite"]:
		var je_tombe: bool = _role == tombe
		_poser(Vector3.ZERO if _role == "hote" else Vector3(0, 0, -30), 0.0 if _role == "hote" else PI)   # mur entre les deux
		await _barriere("terre_pose_" + tombe)
		if je_tombe:
			ATerre.de(_joueur).etats[_autre] = false
			ATerre.tomber(_joueur)
		await get_tree().create_timer(1.5).timeout
		if not je_tombe:
			await _attendre(func() -> bool: return not _entree().is_empty() and _entree()["etat"] == "terre", 8.0)
			var alphas := []
			for _i in 30:
				await get_tree().create_timer(0.05).timeout
				if not _entree().is_empty():
					alphas.append(float(_entree()["alpha"]))
			e = _entree()
			_verif(not e.is_empty() and e["etat"] == "terre", "allié à terre : état « terre »")
			_verif(alphas.size() > 10 and alphas.max() > 0.75 and alphas.min() < 0.45, "à terre : clignote (alpha %.2f .. %.2f)" % [alphas.min() if alphas.size() else -1.0, alphas.max() if alphas.size() else -1.0])
			_verif(e["masque"] and alphas.max() > 0.75, "à terre derrière le mur : reste lisible (masqué=%s, max %.2f)" % [e["masque"], alphas.max()])
		await _barriere("terre_vu_" + tombe)
		if je_tombe:
			ATerre.de(_joueur)._releve()
		await get_tree().create_timer(2.5).timeout
		if not je_tombe:
			await _attendre(func() -> bool: return not _entree().is_empty() and _entree()["etat"] == "debout", 8.0)
			_verif(_entree().get("etat", "") == "debout", "allié relevé : repère redevient or (debout)")
		await _barriere("releve_vu_" + tombe)

	# 6. option : masqué = rien dessiné
	Jeu.regler("jeu", "reperes_allies", false, false)
	await get_tree().create_timer(0.4).timeout
	_verif(_rep.derniers.is_empty(), "option désactivée : aucun repère")
	Jeu.regler("jeu", "reperes_allies", true, false)
	await _barriere("fin")

	print("TEST_REPERES %s %s" % [_role, "OK" if _ok else "ECHEC"])
	await get_tree().create_timer(1.5 if _role == "hote" else 0.5).timeout   # l'hôte part le dernier : ses paquets (lag simulé) doivent être partis
	if _role == "invite":
		_res.deconnecter()
	get_tree().quit(0 if _ok else 1)
