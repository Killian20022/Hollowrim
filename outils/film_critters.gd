extends SceneTree
## FILM / MESURE des PETITES BÊTES (scripts/fx/pixel_critters.gd) dans la VRAIE scène (foret_test), vue du joueur (1re personne), 4 plans de ~10 s :
##   foret (jour : un corbeau se pose, un lièvre blanc détale), village (nuit : phalènes autour du feu du camp), crypte (rats), lac (poissons qui sautent).
## Même parcours, mêmes graines : à lancer deux fois (AVANT = --sans-critters, APRES = --critters) puis à coller côte à côte (voir outils/film_critters.sh).
##   godot --path . --write-movie f.avi --fixed-fps 30 --resolution 1280x720 --script res://outils/film_critters.gd -- --nouvelle (--sans-critters | --critters)
##         [--plans=foret,village,crypte,lac] [--images=<dossier>] (une image PNG toutes les 8 images : planches)
## MESURE FPS (sans --write-movie, --disable-vsync) : -- --mesure [--critters | --sans-critters] : « MESURE fps_moyen=… » sur un plan chargé (3 passes alternées dans le même lancement
##   se font avec outils/perf_critters.sh : ici une seule passe par lancement, bêtes en continu grâce à --critters-densite).

const DT := 1.0 / 30.0
var m: Node3D
var j: CharacterBody3D
var l: Label
var _dossier := ""
var _n_cap := 0
var _fps_img := 0
var _t_plan := 0.0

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
	await process_frame
	if _dossier != "" and _fps_img % 8 == 0:
		_n_cap += 1
		root.get_viewport().get_texture().get_image().save_png(_dossier.path_join("i%04d.png" % _n_cap))
	_fps_img += 1

func _attendre(s: float) -> void:
	for i in maxi(1, roundi(s / DT)):
		await _img()

func _txt(t: String) -> void:
	l.text = t

func _sol(x: float, z: float) -> Vector3:
	return Vector3(x, m.hauteur(x, z), z)

func _cap() -> PixelCritters:
	return PixelCritters.instance

func _regard(yaw_deg: float, pitch_deg: float) -> void:
	j.rotation.y = deg_to_rad(yaw_deg)
	j.tete.rotation.x = deg_to_rad(pitch_deg)

func _avant(yaw_deg: float) -> Vector3:
	var a := deg_to_rad(yaw_deg)
	return Vector3(-sin(a), 0, -cos(a))

func _droite(yaw_deg: float) -> Vector3:
	var a := deg_to_rad(yaw_deg)
	return Vector3(cos(a), 0, -sin(a))

## Déplace le joueur de `v` m/s dans la direction du regard pendant `s` secondes (y laissé à la physique, ou au relief si `relief`), en lançant `evts` (liste [t, Callable]).
func _marche(yaw: float, pitch: float, v: float, s: float, evts: Array, relief := true) -> void:
	var t := 0.0
	var f := _avant(yaw)
	var k := 0
	evts.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	while t < s:
		while k < evts.size() and float(evts[k][0]) <= t:
			(evts[k][1] as Callable).call()
			k += 1
		var p := j.global_position + f * v * DT
		if relief:
			p.y = m.hauteur(p.x, p.z) + 0.1
		j.global_position = p
		j.velocity = Vector3.ZERO
		_regard(yaw, pitch)
		t += DT
		if _arg("debug") != "" and _cap() != null and int(t / DT) % 15 == 0:
			for b in _cap().betes:
				var cam := root.get_viewport().get_camera_3d()
				print("BETE t=%.1f %s %s pos=%s op=%.2f d=%.1f fx=%s vis=%s ecran=%s derriere=%s" % [t, b.esp, b.etat, b.pos, b.op, b.pos.distance_to(j.global_position), b.nom_fx, b.fx.visible if b.fx != null else "-", cam.unproject_position(b.pos), cam.is_position_behind(b.pos)])
				if b.fx != null:
					print("   fx teinte=%s cadre=%s geom=%s m_px=%s layers=%d vis_arbre=%s scale=%s mat=%s eclat=%s" % [b.fx.get_instance_shader_parameter("teinte"), b.fx.get_instance_shader_parameter("cadre"), b.fx.get_instance_shader_parameter("geom"), b.fx.get_instance_shader_parameter("m_par_px"), b.fx.layers, b.fx.is_visible_in_tree(), b.fx.scale, b.fx.material_override, b.fx.material_override.get_shader_parameter("eclat")])
		await _img()

func _go() -> void:
	_dossier = _arg("images")
	if _dossier != "":
		DirAccess.make_dir_recursive_absolute(_dossier)
	var scene := load("res://scenes/foret_test.tscn") as PackedScene
	m = scene.instantiate()
	root.add_child(m)
	current_scene = m
	for i in 12:
		await process_frame
	j = m.joueur
	var tt := Time.get_ticks_msec()
	while not m.tertre._donjon_pret() and Time.get_ticks_msec() - tt < 60000:
		await process_frame
	for i in 150:   # préchauffage du monde comme en partie
		await process_frame
	var cl := CanvasLayer.new()
	cl.layer = 100
	l = Label.new()
	l.position = Vector2(24, 18)
	l.add_theme_font_size_override("font_size", 30)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 7)
	cl.add_child(l)
	root.add_child(cl)
	for n in ["hud", "calque"]:
		var h: Variant = m.get(n)
		if h is CanvasItem:
			(h as CanvasItem).visible = false
	var apres := _cap() != null
	var etat := "APRES : petites bêtes" if apres else "AVANT"
	print("ETAT ", etat)
	if _arg("mesure") != "":
		await _mesure()
		quit()
		return
	var plans := _arg("plans", "foret,village,crypte,lac").split(",")
	print("DEBUT_SEQUENCE")
	if plans.has("carte"):   # relevé de l'eau libre autour du lac (x 0..40, z 44..80), une ligne par 2 m
		var surf: Callable = PixelFxEau.instance.surface
		for z in range(44, 82, 2):
			var ligne := ""
			for x in range(0, 42, 2):
				ligne += "~" if not is_nan(float(surf.call(float(x), float(z)))) else "."
			print("CARTE z=%02d %s" % [z, ligne])
	if plans.has("demo"):
		await _plan_demo(etat)
	if plans.has("foret"):
		await _plan_foret(etat)
	if plans.has("village"):
		await _plan_village(etat)
	if plans.has("lac"):
		await _plan_lac(etat)
	if plans.has("crypte"):   # en dernier : on ne ressort pas du sous-sol
		await _plan_crypte(etat)
	print("FIN_SEQUENCE")
	quit()

func _heure(h: float) -> void:
	m.cycle.heure = h
	m.cycle._process(0.0)

# ------------------------------------------------------------------------------------------------ plans

func _plan_foret(etat: String) -> void:
	_heure(12.0)
	var yaw := 45.0
	var depart := _sol(-10, 10)
	j.global_position = depart + Vector3(0, 0.1, 0)
	_regard(yaw, -3.0)
	_txt(etat + " : forêt, jour")
	var f := _avant(yaw)
	var d := _droite(yaw)
	await _attendre(1.0)
	var c := _cap()
	var evts := []
	if c != null:
		var site_c := depart + f * 11.5 - d * 2.0
		site_c.y = m.hauteur(site_c.x, site_c.z)
		var site_c2 := depart + f * 17.0 + d * 3.0
		site_c2.y = m.hauteur(site_c2.x, site_c2.z)
		evts.append([0.0, func() -> void: c.forcer("corbeau", site_c, "arrive", d)])
		evts.append([1.0, func() -> void: c.forcer("corbeau", site_c2, "arrive", -d)])
	await _marche(yaw, -3.0, 0.8, 9.0, evts)

func _plan_demo(etat: String) -> void:
	_heure(_arg("heure", "12").to_float())
	var yaw := 45.0
	var depart := _sol(-10, 10)
	j.global_position = depart + Vector3(0, 0.1, 0)
	_regard(yaw, -8.0)
	_txt(etat + " : demo")
	var f := _avant(yaw)
	var d := _droite(yaw)
	var c := _cap()
	if c != null:
		for e: Array in [["lievre", 7.0, 1.2], ["corbeau", 6.0, -1.5], ["lievre", 11.0, -3.0], ["corbeau", 10.0, 3.0]]:
			var p := depart + f * float(e[1]) + d * float(e[2])
			p.y = m.hauteur(p.x, p.z)
			var b := c.forcer(String(e[0]), p)
			b.fige = true
	await _attendre(3.0)

func _plan_village(etat: String) -> void:
	_heure(23.0)
	var yaw := 50.0   # vers le feu du camp, à l'origine (depuis (6,5) : cap -x,-z)
	var depart := _sol(6.5, 5.5)
	j.global_position = depart + Vector3(0, 0.1, 0)
	_regard(yaw, -6.0)
	_txt(etat + " : camp du village, nuit")
	await _attendre(1.0)
	var c := _cap()
	if c != null:
		for i in 3:
			c.forcer("phalene", Vector3.ZERO)
	await _marche(yaw, -6.0, 0.35, 10.0, [])

func _plan_lac(etat: String) -> void:
	_heure(12.0)
	var yaw := 0.0
	var depart := _sol(13.0, 73.5)
	j.global_position = depart + Vector3(0, 0.1, 0)
	_regard(yaw, -5.0)
	_txt(etat + " : bord du lac")
	await _attendre(1.0)
	var c := _cap()
	var evts := []
	if c != null:
		var f := _avant(yaw)
		var d := _droite(yaw)
		var s1 := depart + f * 9.0 - d * 2.5
		var s2 := depart + f * 13.0 + d * 4.0
		s1.y = m.hauteur(s1.x, s1.z)
		s2.y = m.hauteur(s2.x, s2.z)
		evts.append([0.0, func() -> void: c.forcer("corbeau", s1, "arrive", d)])
		evts.append([1.5, func() -> void: c.forcer("corbeau", s2, "arrive", -d)])
	await _marche(yaw, -5.0, 0.7, 9.0, evts)

func _plan_crypte(etat: String) -> void:
	m.tertre._basculer(true)
	m._sous_terre(true)
	for i in 40:
		await process_frame
	_txt(etat + " : crypte")
	# direction la plus dégagée à hauteur d'épaule
	var base := j.global_position
	var meilleur := 0.0
	var yaw := 0.0
	var esp := j.get_world_3d().direct_space_state
	for a in range(0, 360, 15):
		var q := PhysicsRayQueryParameters3D.create(base + Vector3(0, 1.0, 0), base + Vector3(0, 1.0, 0) + _avant(float(a)) * 14.0)
		q.exclude = [j.get_rid()]
		var h := esp.intersect_ray(q)
		var dist := 14.0 if h.is_empty() else base.distance_to(h["position"])
		if dist > meilleur + 0.01:
			meilleur = dist
			yaw = float(a)
	print("CRYPTE cap ", yaw, " dégagement ", meilleur)
	_regard(yaw, -5.0)
	await _attendre(1.0)
	var c := _cap()
	var evts := []
	if c != null:
		var f := _avant(yaw)
		var d := _droite(yaw)
		evts.append([0.0, func() -> void: c.forcer("rat", base + f * 5.0 + d * 0.4)])
		evts.append([0.0, func() -> void: c.forcer("rat", base + f * 6.5 - d * 0.9)])
		evts.append([0.3, func() -> void: c.forcer("rat", base + f * 8.0)])
	await _marche(yaw, -5.0, 0.6, 9.0, evts, false)

# ------------------------------------------------------------------------------------------------ mesure

## Mesure : le joueur reste au camp (jour), densité x10 : les bêtes apparaissent en continu ; fps moyen sur N images.
func _mesure() -> void:
	_heure(12.0)
	var depart := _sol(-10, 10)
	j.global_position = depart + Vector3(0, 0.1, 0)
	_regard(45.0, -3.0)
	await _attendre(3.0)
	var n := int(_arg("images-n", "900"))
	var fps: Array[float] = []
	var vus := 0
	for i in n:
		await process_frame
		fps.append(Engine.get_frames_per_second())
		if _cap() != null:
			vus += _cap().betes.size()
	fps.sort()
	var somme := 0.0
	for f in fps:
		somme += f
	print("MESURE fps_moyen=%.1f fps_median=%.1f bêtes_moy=%.1f %s" % [somme / fps.size(), fps[fps.size() / 2], float(vus) / n, "APRES" if _cap() != null else "AVANT"])
