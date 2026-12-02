extends SceneTree
## SOBRIÉTÉ des effets PixelFX (fx/sobriete_1202) : scènes de jeu ordinaires en VUE JOUEUR (1re personne), avec les VRAIS appels du jeu.
## Sert à juger effet par effet (aide-t-il le joueur ou est-ce du bruit ?) et à faire le film / la planche avant-après.
## Lancer le même script dans la base (avant) et dans la branche (après) : mêmes plans, mêmes positions.
##   godot --path . --fixed-fps 30 --resolution 1280x720 --script res://outils/capture_sobriete.gd -- --lieu=dehors|crypte --images=<dossier>
##   plans dehors : betes (loups qui chargent + course du joueur sur la neige), casse (poterie, tonneau), butin (corps rare + pièces qui jaillissent)
##   plan mort (dehors) : un loup puis un draugr tués d'un coup devant le joueur (poussière de chute gardée, effets pixel de mort coupés)
##   plans crypte : draugr (pas sur la pierre, réveil, mort), coffre (ouverture d'un coffre)
## Une image PNG par image de jeu (30 i/s) dans <images>/<plan>/NNNN.png.

const DT := 1.0 / 30.0
var m: Node
var j: CharacterBody3D
var _dossier := ""
var _plan := ""
var _n := 0
var _crypte := false
var _base := Vector3.ZERO

func _init() -> void:
	_go.call_deferred()

func _arg(nom: String, defaut := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + nom + "="):
			return a.substr(nom.length() + 3)
		if a == "--" + nom:
			return "1"
	return defaut

func _sol(x: float, z: float) -> Vector3:
	if _crypte:
		return _base + Vector3(x, 0.05, z)
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 400, z), Vector3(x, -400, z))
	q.collision_mask = 1
	var h := j.get_world_3d().direct_space_state.intersect_ray(q)
	return (h["position"] as Vector3) if not h.is_empty() else Vector3(x, m.hauteur(x, z), z)

func _avant(d: float, lat := 0.0) -> Vector3:
	var f := Vector3(-sin(j.rotation.y), 0, -cos(j.rotation.y))
	var c := Vector3(f.z, 0, -f.x)
	var p := j.global_position + f * d + c * lat
	if _crypte:
		return Vector3(p.x, _base.y + 0.05, p.z)
	return _sol(p.x, p.z)

func _img() -> void:
	if j != null:
		j.vie = j.vie_max
		j.velocity = Vector3.ZERO
	if m != null and m.hud != null:
		m.hud.aide_t = 0.0
		m.hud.aide_forcee = false
	await process_frame
	if _dossier != "" and _plan != "":
		_n += 1
		var im := root.get_viewport().get_texture().get_image()
		im.convert(Image.FORMAT_RGB8)
		im.save_png(_dossier.path_join(_plan).path_join("%04d.png" % _n))

func _att(sec: float) -> void:
	for i in maxi(1, roundi(sec / DT)):
		await _img()

func _debut(nom: String) -> void:
	_plan = nom
	_n = 0
	DirAccess.make_dir_recursive_absolute(_dossier.path_join(nom))
	print("PLAN ", nom)

func _go() -> void:
	_dossier = _arg("images", "user://sobriete")
	_crypte = _arg("lieu", "dehors") == "crypte"
	m = (load("res://scenes/foret_test.tscn") as PackedScene).instantiate()
	root.add_child(m)
	current_scene = m
	for i in 12:
		await process_frame
	j = m.joueur
	if _crypte:
		m.tertre._passer(true)
		for i in 90:
			await process_frame
		m.tertre.attendre_donjon()
		await process_frame
		_base = j.global_position
	else:
		m.cycle.heure = 12.0
		m.cycle._process(0.0)
		m.cycle.process_mode = Node.PROCESS_MODE_DISABLED
	for c in root.get_children():       # compteur d'IPS : masqué
		if c is CanvasLayer and c.get_script() != null and String((c.get_script() as Script).resource_path).ends_with("compteur_ips.gd"):
			c.process_mode = Node.PROCESS_MODE_DISABLED
			c.visible = false
	for n in ["hud", "calque"]:
		var h: Variant = m.get(n)
		if h is CanvasItem:
			(h as CanvasItem).visible = false
	j.camera.make_current()
	PixelFx.prechauffer()
	print("ETAT pixelfx=%s creatures=%s pickups=%s monde=%s" % [PixelFxLoin.actif(), PixelFxCreatures.actif(), PixelFxPickups.actif(), PixelFxMonde.actif()])
	var plans := _arg("plans", "draugr,coffre" if _crypte else "betes,casse,butin").split(",")
	for p in plans:
		match p:
			"betes": await _plan_betes()
			"casse": await _plan_casse()
			"butin": await _plan_butin()
			"draugr": await _plan_draugr()
			"coffre": await _plan_coffre()
			"mort": await _plan_mort()
	print("CAPTURE_SOBRIETE OK")
	quit()

func _poser(x: float, z: float, lacet: float, tangage: float) -> void:
	j.global_position = _sol(x, z) + Vector3(0, 0.1, 0)
	j.rotation.y = deg_to_rad(lacet)
	j.tete.rotation.x = deg_to_rad(tangage)

# ------------------------------------------------------------------ dehors

## Deux loups chargent le joueur sur la neige, un cerf détale ; le joueur court (vrais pas EffetsSol / MateriauSol).
func _plan_betes() -> void:
	_poser(2.5, 8.5, 16, -6)
	await _att(1.5)
	var bq := load("res://scripts/bete_quat.gd")
	var betes: Array[Node] = []
	betes.append(m.creer_ennemi(bq, _avant(13.0, -3.0), 0.0, {"espece": "loup", "ident": "loup_sob1"}))
	betes.append(m.creer_ennemi(bq, _avant(15.0, 2.5), 0.0, {"espece": "loup", "ident": "loup_sob2"}))
	betes.append(m.creer_ennemi(bq, _avant(9.0, 5.0), 0.0, {"espece": "cerf", "ident": "cerf_sob"}))
	await _att(0.2)
	_debut("betes")
	for i in 105:
		if i % 10 == 0:   # pas de course du joueur (vrai appel) : empreinte + gerbe du jeu + bouffée PixelFX
			EffetsSol.pas(j, Vector2(0, -5.5), (i / 10) % 2 == 0, true)
		await _img()
	for b in betes:
		if is_instance_valid(b):
			b.queue_free()

## Une poterie puis un tonneau se brisent devant le joueur (vrai appel CasseObjets.effets, comme une casse en jeu).
func _plan_casse() -> void:
	_poser(2.5, 8.5, 16, -24)
	await _att(1.0)
	_debut("casse")
	for i in 75:
		if i == 6:
			var s := _avant(2.6, -0.4)
			CasseObjets.effets(m, s + Vector3(0, 0.5, 0), s, s + Vector3(2, 1, 0), "poterie", 0.9)
		if i == 40:
			var s2 := _avant(3.2, 0.5)
			CasseObjets.effets(m, s2 + Vector3(0, 0.5, 0), s2, s2 + Vector3(-2, 1, 0), "tonneau", 1.1)
		await _img()

## Un draugr tombe devant le joueur avec un objet rare (lueur) ; son butin jaillit (pièces).
func _plan_butin() -> void:
	_poser(2.5, 8.5, 16, -22)
	await _att(0.6)
	var p := _avant(3.2)
	var d: CharacterBody3D = m.creer_draugr("guerrier", p, j.rotation.y, false, {"vie_imposee": 10.0})
	await _att(0.3)
	_debut("butin")
	d.recevoir_coup(500.0, d.global_position + Vector3(-1.8, 0, 0.6), true, {})
	for i in 75:
		if i == 18:
			var b := Node3D.new()
			b.set_script(load("res://scripts/butin.gd"))
			b.joueur = j
			b.hud = m.hud
			b.contenu = {"epee_or": 1, "pieces": 40}
			b.nom_corps = "Draugr"
			m.add_child(b)
			b.global_position = _avant(3.0, 0.5)
		await _img()

# ------------------------------------------------------------------ crypte

## Le joueur avance dans la crypte (pas sur la pierre), un draugr couché se réveille à 7 m puis tombe sous un coup.
func _plan_draugr() -> void:
	await _att(0.5)
	j.tete.rotation.x = deg_to_rad(-10)
	var d: CharacterBody3D = m.creer_draugr("guerrier", _avant(7.0), j.rotation.y + PI, true, {"vie_imposee": 10.0})
	await _att(0.3)
	_debut("draugr")
	for i in 130:
		if i % 11 == 0 and i < 66:   # pas sur la pierre (vrai appel) : son + poussière de crypte
			MateriauSol.pas(j, MateriauSol.PIERRE, i > 30)
		if i == 20 and is_instance_valid(d) and d.has_method("_reveiller"):
			d._reveiller()
		if i == 78 and is_instance_valid(d):
			d.recevoir_coup(500.0, d.global_position - (-j.global_transform.basis.z) * 1.5, true, {})
		await _img()

## Le joueur ouvre un coffre (vrai interacteur du tertre) en 1re personne.
func _plan_coffre() -> void:
	var t: Node3D = m.tertre
	var cv: Dictionary = t._couvercles
	var id := "cof_g1" if cv.has("cof_g1") else (String(cv.keys()[0]) if not cv.is_empty() else "")
	if id == "":
		print("PAS DE COFFRE")
		return
	var c: CoffreCouvercle = cv[id]
	var pt: Vector3 = (c.get_parent() as Node3D).to_global(c.lueur_pos)
	var cote: Vector3 = c.global_transform.basis.z
	j.global_position = pt + cote * 1.7 + Vector3(0, -0.5, 0)
	j.rotation.y = atan2(cote.x, cote.z)
	j.tete.rotation.x = -0.4
	await _att(0.6)
	_debut("coffre")
	for i in 75:
		if i == 8:
			c.rarete = "rare"
			(t._inter[id] as Node3D).parler()
		if i == 10 and m.fenetre_butin != null and m.fenetre_butin.ouvert:
			m.fenetre_butin.fermer()   # la fenêtre de butin met le jeu en pause : fermée pour voir le coffre
		await _img()

## Deux morts devant le joueur : un loup puis un draugr, tués d'un coup (vrai recevoir_coup : impact, mort, chute, poussière).
func _plan_mort() -> void:
	_poser(2.5, 8.5, 16, -18)
	await _att(0.6)
	var bq := load("res://scripts/bete_quat.gd")
	var loup: Node = m.creer_ennemi(bq, _avant(3.4, -0.3), j.rotation.y + PI, {"espece": "loup", "ident": "loup_mort"})
	loup.set("vie", 5.0)
	await _att(0.4)
	_debut("mort")
	for i in 70:
		if i == 6 and is_instance_valid(loup):
			loup.recevoir_coup(500.0, j.global_position + Vector3(0, 1.0, 0), true, {})
		await _img()
	var d: CharacterBody3D = m.creer_draugr("guerrier", _avant(3.4, 0.6), j.rotation.y + PI, false, {"vie_imposee": 10.0})
	await _att(0.3)
	for i in 80:
		if i == 6 and is_instance_valid(d):
			d.recevoir_coup(500.0, j.global_position + Vector3(0, 1.0, 0), true, {})
		await _img()
