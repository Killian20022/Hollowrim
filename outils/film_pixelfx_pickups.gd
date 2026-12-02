extends SceneTree
## FILM / TEST / MESURE PixelFX PICKUPS (scripts/fx/pixel_fx_pickups.gd) : coffres, butin d'ennemis, ramassage en 1re personne.
## FILM (hors écran, via godot_slot.sh) : godot --path . --write-movie f.avi --fixed-fps 30 --resolution 1280x720 --script res://outils/film_pixelfx_pickups.gd \
##        -- [--lieu=dehors|crypte] [--heure=12|0] [--sans-pixelfx-pickups] [--images=<dossier>] [--pics=<dossier>] [--plans=butin,ramassage,coffres]
## (« avant » = --sans-pixelfx-pickups ; « après » = sans le drapeau ; mêmes plans, mêmes graines.)
## MESURE FPS : -- --mesure [--sans-pixelfx-pickups]  : 5 corps lumineux + coffres rouverts + ramassages en continu, A/B ALTERNÉ (blocs de 180 images).

const DT := 1.0 / 30.0
var m: Node
var j: CharacterBody3D
var obs: Camera3D
var l: Label
var _dossier := ""
var _pics := ""
var _n := 0
var _k := 0
var _crypte := false
var _base := Vector3.ZERO
var _etat := ""

func _init() -> void:
	_go.call_deferred()

func _arg(nom: String, defaut := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + nom + "="):
			return a.substr(nom.length() + 3)
		if a == "--" + nom:
			return "1"
	return defaut

func _img() -> void:
	if j != null:
		j.vie = j.vie_max
	if m != null and m.hud != null:        # passe 2 : plus d'encart « Commandes » parasite (il revient à l'arrivée en crypte)
		m.hud.aide_t = 0.0
		m.hud.aide_forcee = false
	await process_frame
	if _dossier != "" and _k % 6 == 0:
		_n += 1
		root.get_viewport().get_texture().get_image().save_png(_dossier.path_join("i%04d.png" % _n))
	_k += 1

func _att(sec: float) -> void:
	for i in maxi(1, roundi(sec / DT)):
		await _img()

func _snap(nom: String) -> void:
	if _pics == "":
		return
	await process_frame
	root.get_viewport().get_texture().get_image().save_png(_pics.path_join(nom + ".png"))

func _txt(t: String) -> void:
	if l != null:
		l.text = t + "   -   " + _etat

func _sol(x: float, z: float) -> Vector3:
	if _crypte:
		return _base + Vector3(x, 0.05, z)
	return Vector3(x, m.hauteur(x, z) + 0.05, z)

func _cam(c: Vector3, d: float, h: float, cote := 0.0, haut := 0.9) -> void:
	obs.global_position = c + Vector3(cote, h, d)
	obs.look_at(c + Vector3(0, haut, 0), Vector3.UP)
	obs.make_current()

## Un corps d'ennemi (draugr tué) avec son butin : `objets` {id: n} ; les pièces jaillissent aussi si `pieces` > 0.
func _corps(x: float, z: float, objets: Dictionary, pieces := 0) -> Node3D:
	var d: CharacterBody3D = m.creer_draugr("guerrier", _sol(x, z), PI, false, {"vie_imposee": 10.0})
	await _att(0.4)
	d.recevoir_coup(500.0, d.global_position + Vector3(-1.8, 0, 0.6), true, {})
	var b := Node3D.new()
	b.set_script(load("res://scripts/butin.gd"))
	b.joueur = j
	b.hud = m.hud
	var c := objets.duplicate()
	if pieces > 0:
		c["pieces"] = pieces
	b.contenu = c
	b.nom_corps = "Draugr"
	m.add_child(b)
	b.global_position = _sol(x + 0.6, z)
	return b

func _go() -> void:
	_dossier = _arg("images")
	_pics = _arg("pics")
	_crypte = _arg("lieu", "dehors") == "crypte"
	for d in [_dossier, _pics]:
		if d != "":
			DirAccess.make_dir_recursive_absolute(d)
	m = (load("res://scenes/foret_test.tscn") as PackedScene).instantiate()
	root.add_child(m)
	for i in 12:
		await process_frame
	j = m.joueur
	if _crypte:
		m.tertre._passer(true)
		for i in 90:
			await process_frame
		m.tertre.attendre_donjon()
		await process_frame
	for c in root.get_children():       # compteur d'IPS (autoload, option du joueur) : masqué dans le film
		if c is CanvasLayer and c.get_script() != null and String((c.get_script() as Script).resource_path).ends_with("compteur_ips.gd"):
			c.process_mode = Node.PROCESS_MODE_DISABLED
			c.visible = false
	for n in ["hud", "calque"]:
		var h: Variant = m.get(n)
		if h is CanvasItem:
			(h as CanvasItem).visible = false
	obs = Camera3D.new()
	obs.fov = 55
	m.add_child(obs)
	var cl := CanvasLayer.new()
	cl.layer = 100
	l = Label.new()
	l.position = Vector2(24, 18)
	l.add_theme_font_size_override("font_size", 26)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	cl.add_child(l)
	root.add_child(cl)
	PixelFx.prechauffer()
	_etat = "PixelFX pickups " + ("ACTIF" if PixelFxPickups.actif() else "coupé")
	print("ETAT ", _etat)
	var plans := _arg("plans", "coffres,butin,ramassage").split(",")
	if _crypte:
		_base = j.global_position
		# crypte : le joueur reste à l'écart des coffres ; plans de coffres uniquement (+ butin d'ennemi en crypte)
	if _arg("mesure") != "":
		await _mesure()
		quit()
		return
	print("DEBUT_SEQUENCE image=", Engine.get_frames_drawn())   # le film est rogné de ce point (ffmpeg -ss image/30) : pas de fondu d'arrivée en crypte
	if _arg("v2") != "":
		await _att(0.2)
	if plans.has("coffres") and _crypte:
		await _plan_coffres()
	if plans.has("butin"):
		await _plan_butin()
	if plans.has("ramassage"):
		await _plan_ramassage()
	print("FILM_PIXELFX_PICKUPS OK")
	quit()

# ------------------------------------------------------------------ plans

func _plan_coffres() -> void:
	var t: Node3D = m.tertre
	var cv: Dictionary = t._couvercles
	# coffre commun (butin sans objet notable) puis coffre rare / royal
	for p in [["cof_g1", "Coffre commun"], ["cof_tresor3", "Grand coffre (royal, contenu rare)"]]:
		var id: String = p[0]
		if not cv.has(id):
			print("COFFRE ABSENT ", id)
			continue
		var c: CoffreCouvercle = cv[id]
		var pt: Vector3 = (c.get_parent() as Node3D).to_global(c.lueur_pos)
		var face := -c.global_transform.basis.z
		var cote: Vector3 = c.global_transform.basis.z
		print("COFFRE ", id, " rarete=", c.rarete, " pt=", pt)
		j.global_position = pt + cote * 1.7 + Vector3(0, -0.5, 0)
		j.rotation.y = atan2(cote.x, cote.z)
		j.tete.rotation.x = -0.4
		j.velocity = Vector3.ZERO
		j.camera.make_current()
		await _att(0.5)
		_txt(String(p[1]) + " : " + c.rarete)
		await _snap(id + "_a")
		Engine.time_scale = 0.5      # ralenti x0,5 sur l'ouverture
		(t._inter[id] as Node3D).parler()
		await _att(0.2)
		if m.fenetre_butin != null and m.fenetre_butin.ouvert:
			m.fenetre_butin.fermer()
		for k in 6:
			await _att(0.5)
			await _snap("%s_%d" % [id, k])
		await _att(1.5)
		Engine.time_scale = 1.0

func _plan_butin() -> void:
	var o: Vector3
	if _crypte:
		o = Vector3(0, 0, 0)
		j.global_position = _base + Vector3(0, 0.2, 14)
	else:
		j.global_position = _sol(60, 60) + Vector3(0, 1, 0)
	var xs := [-1.5, -0.5, 0.5, 1.5]
	var contenus := [{"arc_chasseur": 1}, {"casque_os": 1}, {"epee_or": 1}, {"epee_skarnholt": 1}]
	var noms := ["commun", "peu commun", "rare", "unique"]
	var bs: Array[Node3D] = []
	var cx := 2.0 if not _crypte else 0.0
	_cam(_sol(cx, -2), 3.0, 1.0, 0.0, 0.3)
	for i in 4:
		var b: Node3D = await _corps(cx + xs[i], -2.0, contenus[i], 0)
		bs.append(b)
	_txt("Butin au sol : commun, peu commun, rare, unique")
	await _att(0.6)
	await _snap("butin_a")
	await _att(2.0)
	await _snap("butin_b")
	await _att(0.8)
	await _snap("butin_c")
	# fouille du rare : la lueur s'éteint
	var b3: Node3D = bs[2]
	b3.objets.clear()
	b3._apres_fouille()
	_txt("Le corps rare est fouillé : sa lueur s'éteint")
	await _att(1.4)
	await _snap("butin_d")
	for b in bs:
		if is_instance_valid(b):
			b.queue_free()

func _plan_ramassage() -> void:
	# 1re personne, à terre : l'objet pris file vers le joueur
	var cx := 2.0
	if _crypte:
		j.global_position = _base + Vector3(0, 0.2, 0)
	else:
		j.global_position = _sol(cx, 1.0) + Vector3(0, 0.2, 0)
	j.rotation.y = 0.0
	j.camera.make_current()
	_txt("Ramassage en 1re personne : peu commun, rare, unique")
	await _att(0.6)
	for p in [["casque_os", "peu_commun"], ["epee_or", "rare"], ["epee_skarnholt", "unique"]]:
		Engine.time_scale = 0.5      # ralenti x0,5 sur le ramassage
		ButinTables.prendre(j.inventaire, [{"id": p[0], "n": 1, "rarete": p[1]}])
		for k in 4:
			await _att(0.2)
			await _snap("ramassage_%s_%d" % [p[1], k])
		await _att(1.0)
		Engine.time_scale = 1.0

# ------------------------------------------------------------------ mesure

func _mesure() -> void:
	_cam(_sol(2, -2), 4.6, 1.3, 0.0)
	j.global_position = _sol(2, 2) + Vector3(0, 0.2, 0)
	var corps: Array[Node3D] = []
	for i in 5:
		var b := Node3D.new()
		b.set_script(load("res://scripts/butin.gd"))
		b.joueur = j
		b.hud = m.hud
		b.contenu = {"epee_or": 1} if i % 2 == 0 else {"epee_skarnholt": 1}
		m.add_child(b)
		b.global_position = _sol(-2.4 + i * 1.2, -2.0)
		corps.append(b)
	await _att(2.0)
	var somme := {true: 0.0, false: 0.0}
	var nb := {true: 0, false: 0}
	var dc := {true: 0.0, false: 0.0}
	var prec := Time.get_ticks_usec()
	var n_img := 0
	for bloc in 12:
		var on := bloc % 2 == 0
		PixelFxPickups.pour_mesure = on
		for b in corps:
			b._maj_lueur()
		for f in 180:
			if n_img % 90 == 0:
				PixelFxPickups._dernier_coffre["t"] = -10.0
				PixelFxPickups.coffre(_sol(2, -3) + Vector3(0, 0.5, 0), "rare" if (n_img / 90) % 2 == 0 else "unique", false)
			if n_img % 60 == 30:
				PixelFxPickups._dernier_ramassage = -10.0
				PixelFxPickups.ramassage([{"id": "epee_or", "n": 1, "rarete": "rare"}])
			n_img += 1
			await process_frame
			var t := Time.get_ticks_usec()
			if f > 10:
				somme[on] += float(t - prec)
				nb[on] += 1
				dc[on] += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			prec = t
	for on in [true, false]:
		print("MESURE pickups=%s fps_moyen=%.1f draw_calls=%.0f (images %d)" % ["ON" if on else "OFF", 1e6 / (somme[on] / maxf(nb[on], 1)), dc[on] / maxf(nb[on], 1), nb[on]])
	for b in corps:
		b.queue_free()
