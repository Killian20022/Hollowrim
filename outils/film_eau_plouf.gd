extends "res://outils/capture_eau_v2.gd"
## Film court du PLOUF (fx/eau_plouf_1202) : le joueur SAUTE dans le gué (vraies touches : avant + saut), vu en 1re personne puis de côté,
## puis une caisse lourde qui tombe à l'eau (même gerbe : PixelFxEau.gerber). Même scénario pour la base (avant) et la branche (après).
##   godot --path . --fixed-fps 30 --resolution 640x360 --script res://outils/film_eau_plouf.gd -- --nouvelle --paisible --pixelfx --sans-hud \
##       --sortie=<dossier>      → <dossier>/<plan>/NNNN.png (a_1p, b_cote, c_caisse) + lignes PLOUF_MESURE (hauteur max des gouttes, fin de la gerbe)
var obs: Camera3D
var _h_max := 0.0
var _t_fin := 0.0
var _t0 := 0
var _nb_plouf := 0
var _vus := {}

func _go() -> void:
	m = SCENE.instantiate()
	root.add_child(m)
	current_scene = m
	j = m.joueur
	for k in 90:
		await process_frame
	for c in m.get_children():
		if c is CanvasLayer:
			c.visible = false
	var l: Array = m.find_children("*", "EauVillage", true, false)
	eau_v = l[0] if not l.is_empty() else null
	m.cycle.process_mode = Node.PROCESS_MODE_DISABLED
	dossier = _arg("sortie", "user://eau_plouf")
	_heure(float(_arg("heure", "12")))
	if not _viser_gue():
		print("PAS DE GUE")
		quit(1)
		return
	var berge := _s_eau
	var lacet := rad_to_deg(atan2(-_dir_eau.x, -_dir_eau.z))
	obs = Camera3D.new()
	obs.fov = 60
	m.add_child(obs)
	await _stabiliser(90)
	# A : 1re personne
	await _saut("a_1p", false)
	# B : même saut vu de côté
	_poser(berge.x, berge.z, lacet, -20.0)
	await _stabiliser(45)
	await _saut("b_cote", true)
	# C : caisse lourde qui tombe dans l'eau, vue de côté
	_poser(berge.x, berge.z, lacet, -20.0)
	await _stabiliser(30)
	await _plan_caisse("c_caisse")
	print("FILM_PLOUF_OK")
	quit()

func _cote() -> void:
	var lat := Vector3(-_dir_eau.z, 0, _dir_eau.x)
	var cible := _pt_eau(2.6, 0.0)
	obs.global_position = cible + lat * 4.6 + Vector3(0, 1.25, 0) - _dir_eau * 0.6
	obs.look_at(cible + Vector3(0, 0.55, 0), Vector3.UP)
	obs.make_current()

func _saut(nom: String, cote: bool) -> void:
	if cote:
		_cote()
	else:
		j.camera.make_current()
	var rep := dossier.path_join(nom)
	DirAccess.make_dir_recursive_absolute(rep)
	_h_max = 0.0
	_t_fin = 0.0
	_nb_plouf = 0
	_vus.clear()
	for i in 84:   # 2,8 s à 30 IPS
		if i == 4:
			Input.action_press("avant")
		if i == 13:
			Input.action_press("saut")
		if i == 16:
			Input.action_release("saut")
		if i == 30:
			Input.action_release("avant")
		await process_frame
		_mesurer(i)
		root.get_viewport().get_texture().get_image().save_png(rep.path_join("%04d.png" % i))
	j.velocity = Vector3.ZERO
	print("PLOUF_MESURE %s eclaboussures=%d h_max=%.2f m fin_gouttes=%.2f s apres le plouf" % [nom, _nb_plouf, _h_max, _t_fin])

func _plan_caisse(nom: String) -> void:
	_cote()
	var rep := dossier.path_join(nom)
	DirAccess.make_dir_recursive_absolute(rep)
	var b := _corps(60.0, 0.7, "telekinesable")
	_h_max = 0.0
	_t_fin = 0.0
	_nb_plouf = 0
	_vus.clear()
	for i in 66:   # 2,2 s
		j.velocity = Vector3.ZERO
		if i == 2:
			_lacher(b, _pt_eau(2.6, 0.0) + Vector3(0, 3.4, 0))
		await process_frame
		_mesurer(i)
		root.get_viewport().get_texture().get_image().save_png(rep.path_join("%04d.png" % i))
	print("PLOUF_MESURE %s eclaboussures=%d h_max=%.2f m fin_gouttes=%.2f s apres le plouf" % [nom, _nb_plouf, _h_max, _t_fin])

## Hauteur max des gouttes au-dessus de la surface, et dernier instant (âge de l'éclaboussure) où une goutte est encore en l'air.
func _mesurer(_i: int) -> void:
	for n: PixelFxEclaboussure in PixelFxEclaboussure._actifs:
		if n._type != "plouf":   # les gouttes de « sortie » partent du corps (jusqu'à 1,5 m) : hors mesure
			continue
		if not _vus.has(n.get_instance_id()) and n._age < 0.2:
			_vus[n.get_instance_id()] = true
			_nb_plouf += 1
		var en_l_air := false
		for g in n._gp.size():
			if n._gvie[g] >= 0.0 and n._age >= n._gdelai[g]:
				_h_max = maxf(_h_max, n._gp[g].y)
				en_l_air = true
		if en_l_air:
			_t_fin = maxf(_t_fin, n._age)
