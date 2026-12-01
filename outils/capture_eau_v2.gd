extends SceneTree
## Captures AVANT/APRÈS de l'EAU v2 (fx/eau_v2) : UNE session du vrai monde enchaîne les scénarios avec les VRAIS appels du jeu (touches du joueur
## par Input.action_press : pas, saut, chute, sortie ; objets qui tombent ; corps qui traverse). AVANT = --sans-pixelfx-eau (même build, ancienne eau).
##   godot --path . --fixed-fps 60 --script res://outils/capture_eau_v2.gd -- --nouvelle --paisible --pixelfx --sortie=<dossier> [--sans-pixelfx-eau]
##       [--scenarios=calme_jour,calme_nuit,action_jour,action_nuit,fps,gros] [--pas=2]
## (d'après capture_pixelfx_monde_v2.gd, passe 2 de fx/pixelfx_monde) : UNE session du vrai monde (foret_test) enchaîne les scénarios, chacun avec les
## VRAIS appels du jeu, une image tous les `--pas` images (60 IPS fixes) dans <sortie>/<scénario>/NNN.png.
##   godot --path . --fixed-fps 60 --script res://outils/capture_pixelfx_monde_v2.gd -- --nouvelle --paisible --sortie=<dossier> \
##       [--scenarios=neige_jour,neige_nuit,eau_jour,eau_nuit,casse_jour,casse_nuit,pierre_jour,crypte] [--pas=2] [--pixelfx|--sans-pixelfx]
##   FPS (fenêtre hors écran, SANS --fixed-fps, --disable-vsync) : --scenarios=fps --duree=12   (flocons + gerbes en continu, imprime FPS_RESULTAT)
const SCENE := preload("res://scenes/foret_test.tscn")
var m: Node3D
var j: CharacterBody3D
var dossier := ""
var pas := 2
var eau_v: Node
var _libre := {}

func _init() -> void:
	_go.call_deferred()

func _arg(nom: String, defaut := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a == "--" + nom:
			return "1"
		if a.begins_with("--" + nom + "="):
			return a.substr(nom.length() + 3)
	return defaut

func _sol(x: float, z: float, y0 := 400.0) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, y0, z), Vector3(x, -400, z))
	q.collision_mask = 1
	var h := j.get_world_3d().direct_space_state.intersect_ray(q)
	return h["position"] if not h.is_empty() else Vector3(x, m.hauteur(x, z), z)

## Sol marchable sous (x, z), en partant de y_haut (évite les toits).
func _sol_bas(x: float, z: float, y_haut: float) -> Vector3:
	return _sol(x, z, y_haut)

func _devant(d: float) -> Vector3:
	var f := Vector3(-sin(j.rotation.y), 0, -cos(j.rotation.y))
	var p := j.global_position + f * d
	return _sol(p.x, p.z, j.global_position.y + 3.0)

func _poser(x: float, z: float, lacet: float, tangage: float) -> void:
	var s := _sol(x, z, m.hauteur(x, z) + 4.0)
	j.velocity = Vector3.ZERO
	j.global_position = s + Vector3(0, 0.1, 0)
	j.rotation.y = deg_to_rad(lacet)
	j.tete.rotation.x = deg_to_rad(tangage)

func _surface(x: float, z: float) -> float:
	if eau_v == null:
		return NAN
	if eau_v.eau_libre(x, z):
		return eau_v.LAC_NIVEAU
	for e in [eau_v.riviere, eau_v.ruisseau]:
		if e != null and e.contient(x, z):
			return eau_v.niveau_riviere(x, z)
	return NAN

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
	dossier = _arg("sortie", "user://pfx2")
	pas = int(_arg("pas", "2"))
	for sc in _arg("scenarios", "calme_jour,calme_nuit,action_jour,action_nuit").split(","):
		await _scenario(sc)
	print("CAPTURES_OK pixelfx=%s" % PixelFxLoin.actif())
	quit()

func _heure(h: float) -> void:
	m.cycle.heure = h
	m.cycle._process(0.0)

func _stabiliser(n := 90) -> void:
	for k in n:
		await process_frame

func _scenario(sc: String) -> void:
	var jour := not sc.ends_with("_nuit")
	var n := 150
	if m._sous_terre_actif == false:
		_heure(12.0 if jour else 23.0)
	match sc:
		"calme_jour", "calme_nuit":
			if not _viser_eau():
				print("PAS D'EAU TROUVEE")
				return
			j.tete.rotation.x = deg_to_rad(-14.0)
			n = 200
		"action_jour", "action_nuit":
			if not _viser_gue() and not _viser_eau():
				print("PAS D'EAU TROUVEE")
				return
			j.tete.rotation.x = deg_to_rad(-24.0)
			n = 520
		"gros":   # plans fixes d'une grosse chute et d'un objet lourd, vus de la berge
			if not _viser_eau():
				return
			j.tete.rotation.x = deg_to_rad(-16.0)
			n = 150
		"fps":
			await _fps()
			return
		"sites":
			await _sites()
			return
		"cascade", "cascade_clip":
			await _cascade(sc == "cascade_clip")
			return
		"fps_cascade":
			await _fps_cascade()
			return
		"cascade_info":
			_cascade_info()
			return
	await _stabiliser(120)
	var rep := "%s/%s" % [dossier, sc]
	DirAccess.make_dir_recursive_absolute(rep)
	for i in n:
		_evenements(sc, i)
		await process_frame
		if i % pas == 0:
			await RenderingServer.frame_post_draw
			var im := root.get_viewport().get_texture().get_image()
			im.convert(Image.FORMAT_RGB8)
			im.save_png("%s/%03d.png" % [rep, i / pas])
	for a in ["avant", "arriere", "saut", "gauche", "droite"]:
		Input.action_release(a)
	print("SCENARIO_OK ", sc)

# ------------------------------------------------------------------ eau

var _s_eau := Vector3.ZERO     # joueur sur la berge
var _dir_eau := Vector3.ZERO   # direction berge -> eau (horizontale)
var _pnj: Node3D
var _balle: RigidBody3D

func _viser_eau() -> bool:
	if eau_v == null:
		return false
	var c := Vector2(eau_v.LAC_ARRIVEE)
	var meilleur := 1e9
	for a in 24:
		var ang := a * TAU / 24.0
		var d := Vector3(cos(ang), 0, sin(ang))
		for r: float in [11.5, 12.5, 13.5]:
			var s := Vector2(c) - Vector2(d.x, d.z) * r
			if not is_nan(_surface(s.x, s.y)):
				continue
			var g := _sol(s.x, s.y, m.hauteur(s.x, s.y) + 4.0)
			# on veut la berge basse (proche du niveau du lac) et de l'eau libre franche devant
			var ok := 0
			for t: float in [3.0, 5.0, 7.0]:
				var q := s + Vector2(d.x, d.z) * t
				if not is_nan(_surface(q.x, q.y)):
					ok += 1
			var haut := absf(g.y - eau_v.LAC_NIVEAU)
			if ok == 3 and haut < meilleur:
				meilleur = haut
				_s_eau = g
				_dir_eau = d
	print("EAU berge=%s dir=%s ecart_niveau=%.2f" % [_s_eau, _dir_eau, meilleur])
	if meilleur > 1e8:
		return false
	_poser(_s_eau.x, _s_eau.z, rad_to_deg(atan2(-_dir_eau.x, -_dir_eau.z)), -20.0)
	return true

## Cherche un gué : berge sèche puis eau libre peu profonde (0,2 à 0,8 m) sur au moins 6 m, où le joueur et les corps marchent vraiment dans l'eau.
func _profondeur(x: float, z: float) -> float:
	var y := _surface(x, z)
	if is_nan(y):
		return -1.0
	return y - (eau_v.fond_lac(x, z) if eau_v.eau_libre(x, z) else eau_v.fond_riviere(x, z))

func _viser_gue() -> bool:
	if eau_v == null:
		return false
	var meilleur := -1.0
	var centres: Array = [Vector2(eau_v.LAC_ARRIVEE), Vector2(eau_v.GUE)]
	for c: Vector2 in centres:
		for ix in range(-34, 35, 2):
			for iz in range(-34, 35, 2):
				var s := c + Vector2(ix, iz)
				if not is_nan(_surface(s.x, s.y)):
					continue
				var gs: float = m.hauteur(s.x, s.y)
				for a in 16:
					var ang := a * TAU / 16.0
					var d := Vector2(cos(ang), sin(ang))
					var bon := 0
					var prof := 0.0
					var niv := NAN
					for t: float in [1.5, 2.5, 3.5, 4.5, 5.5, 6.5, 7.5]:
						var q := s + d * t
						var pr := _profondeur(q.x, q.y)
						if pr < 0.2 or pr > 0.8:
							break
						niv = _surface(q.x, q.y)
						bon += 1
						prof += pr
					if bon < 6 or absf(gs - niv) > 0.8:
						continue
					var note := float(bon) * 10.0 + prof
					if note > meilleur:
						meilleur = note
						_s_eau = _sol(s.x, s.y, gs + 4.0)
						_dir_eau = Vector3(d.x, 0, d.y)
	print("GUE berge=%s dir=%s note=%.1f" % [_s_eau, _dir_eau, meilleur])
	if meilleur < 0.0:
		return false
	_poser(_s_eau.x, _s_eau.z, rad_to_deg(atan2(-_dir_eau.x, -_dir_eau.z)), -20.0)
	return true

func _pt_eau(t: float, lat := 0.0) -> Vector3:
	var lateral := Vector3(-_dir_eau.z, 0, _dir_eau.x)
	var p := _s_eau + _dir_eau * t + lateral * lat
	return _sol(p.x, p.z, p.y + 4.0)


var _pierre: RigidBody3D
var _caisse: RigidBody3D
var _homme: Node3D

func _corps(masse: float, cote: float, groupe: String) -> RigidBody3D:
	var b := RigidBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	(cs.shape as BoxShape3D).size = Vector3.ONE * cote
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * cote
	mi.mesh = bm
	var mt := StandardMaterial3D.new()
	mt.albedo_color = Color(0.36, 0.26, 0.17)
	bm.material = mt
	b.add_child(mi)
	b.mass = masse
	b.add_to_group(groupe)
	m.add_child(b)
	b.global_position = Vector3(0, -60, 0)
	b.freeze = true
	return b

func _lacher(b: RigidBody3D, p: Vector3) -> void:
	b.freeze = false
	b.linear_velocity = Vector3.ZERO
	b.angular_velocity = Vector3.ZERO
	b.global_position = p

func _evenements(sc: String, i: int) -> void:
	var e: PixelFxEau = m.get_node_or_null("PixelFxEau")
	if sc.begins_with("calme"):
		j.velocity = Vector3.ZERO
		return
	if sc == "gros":
		j.velocity = Vector3.ZERO
		if i == 0:
			_pierre = _corps(0.4, 0.2, "telekinesable")
			_caisse = _corps(60.0, 0.7, "telekinesable")
		if i == 10:
			_lacher(_pierre, _pt_eau(5.0, -0.8) + Vector3(0, 2.2, 0))
		if i == 45:
			_lacher(_caisse, _pt_eau(5.6, 0.6) + Vector3(0, 4.2, 0))
		if i == 100:   # le joueur lui-même, d'assez haut
			pass
		return
	# --- action : touches réelles du joueur ---
	if i == 0:
		_pierre = _corps(0.4, 0.2, "telekinesable")
		_caisse = _corps(60.0, 0.7, "telekinesable")
		_homme = Node3D.new()
		_homme.add_to_group("ennemis")
		var mi := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.radius = 0.28
		cm.height = 1.75
		var mt := StandardMaterial3D.new()
		mt.albedo_color = Color(0.30, 0.24, 0.20)
		cm.material = mt
		mi.mesh = cm
		mi.position = Vector3(0, 0.88, 0)
		_homme.add_child(mi)
		m.add_child(_homme)
		_homme.global_position = Vector3(0, -80, 0)
	if i == 40:
		Input.action_press("avant")
	if i == 118:
		Input.action_release("avant")
	if i == 130:
		Input.action_press("saut")
	if i == 133:
		Input.action_release("saut")
	if i == 175:
		_lacher(_pierre, j.global_position + _dir_vue() * 3.0 + Vector3(0, 2.4, 0))
	if i == 215:
		_lacher(_caisse, j.global_position + _dir_vue() * 3.6 + Vector3(0.6, 3.6, 0))
	if i == 275:   # le joueur tombe de haut dans l'eau
		j.global_position += Vector3(0, 3.8, 0)
		j.velocity = Vector3.ZERO
	if i == 292:   # le joueur sort du gué et regarde l'homme qui en sort à son tour, à ses côtés
		var q := _pt_eau(-3.6, 0.0)
		_poser(q.x, q.z, rad_to_deg(atan2(-_dir_eau.x, -_dir_eau.z)), -16.0)
	# un homme sort de l'eau devant la berge (corps : pas dans l'eau, puis sortie) pendant que le joueur recule vers la rive
	if i >= 300 and i < 440:
		var u := float(i - 300) / 140.0
		var t := lerpf(7.0, 0.2, u)
		_homme.global_position = _pt_eau(t, 0.9)
		_homme.look_at(_homme.global_position + (_s_eau - _homme.global_position).slide(Vector3.UP).normalized(), Vector3.UP)
	elif i >= 440:
		_homme.global_position = Vector3(0, -80, 0)
	if e != null and i == 519:
		print("EAU_COMPTEURS gerbes=%d sorties=%d pas_eau=%d lancees=%d" % [e.gerbes, e.sorties, e.pas_eau, PixelFxEclaboussure.lancees])

func _dir_vue() -> Vector3:
	return Vector3(-sin(j.rotation.y), 0, -cos(j.rotation.y))

# ------------------------------------------------------------------ FPS A/B (même session, alternance de l'ancienne eau et de la nouvelle)

func _mesure(duree: float, rafales: bool) -> float:
	var t := 0.0
	var k := 0
	var dernier := Time.get_ticks_usec()
	var dts: Array = []
	while t < duree:
		await process_frame
		var now := Time.get_ticks_usec()
		var dt := float(now - dernier) / 1e6
		dernier = now
		t += dt
		k += 1
		if t > 1.0:
			dts.append(dt)
		if rafales and k % 18 == 0:
			var q := (k / 18) % 4
			var p := _pt_eau(2.5 + float(k % 7) * 0.5, float((k / 18) % 5) - 2.0)
			if q == 0:
				PixelFxMonde.eau_plouf(p, 2.0)
			elif q == 1:
				PixelFxMonde.eau_pas(p, 1.0)
			elif q == 2:
				PixelFxMonde.eau_plouf(p + Vector3(1.5, 0, 0), 1.0)
			else:
				PixelFxMonde.eau_sortie(p)
			PixelFxEclaboussure.derniere = {}
	var s := 0.0
	for d in dts:
		s += float(d)
	return float(dts.size()) / s

func _fps() -> void:
	if not _viser_eau():
		return
	j.tete.rotation.x = deg_to_rad(-12.0)
	_heure(12.0)
	await _stabiliser(200)
	var duree := float(_arg("duree", "8"))
	var passes := int(_arg("passes", "3"))
	for mode in ["surface", "rafales"]:
		var ancienne: Array = []
		var nouvelle: Array = []
		for p in passes:
			for ancien in ([true, false] if p % 2 == 0 else [false, true]):   # alternance A B / B A
				PixelFxLoin.eau_ancienne = ancien
				await _stabiliser(40)
				var f: float = await _mesure(duree, mode == "rafales")
				(ancienne if ancien else nouvelle).append(f)
				print("FPS_PASSE mode=%s eau=%s %.1f ips" % [mode, "ancienne" if ancien else "nouvelle", f])
		var ma := 0.0
		var mn := 0.0
		for f in ancienne:
			ma += float(f)
		for f in nouvelle:
			mn += float(f)
		ma /= ancienne.size()
		mn /= nouvelle.size()
		print("FPS_RESULTAT mode=%s ancienne=%.1f nouvelle=%.1f perte=%.1f%%" % [mode, ma, mn, (1.0 - mn / ma) * 100.0])

# ------------------------------------------------------------------ sites : plans fixes ancienne / nouvelle eau dans la MÊME session

func _vers(x: float, z: float, dx: float, dz: float, pitch: float) -> void:
	_poser(x, z, rad_to_deg(atan2(-dx, -dz)), pitch)

func _sites() -> void:
	var zr := func(x: float) -> float: return eau_v.z_axe(x)
	var prof := ""
	for xx in range(2, 26, 2):
		prof += " x%d:%.2f%s" % [xx, eau_v.lac.profondeur_en(float(xx), 61.0), "L" if eau_v.eau_libre(float(xx), 61.0) else "-"]
	print("PROFONDEURS z=61 ", prof)
	var sites := {
		"lac_eau": [Vector2(8.5, 55.0), Vector2(0.55, 0.83), -16.0],
		"lac_eau_bas": [Vector2(9.5, 56.0), Vector2(0.5, 0.86), -34.0],
		"lac": [Vector2(5.04, 55.25), Vector2(0.866, 0.5), -14.0],
		"lac_pres": [Vector2(7.5, 57.0), Vector2(0.9, 0.43), -38.0],
	}
	var heures := {"jour": 12.0, "nuit": 23.0}
	DirAccess.make_dir_recursive_absolute(dossier)
	for h in heures:
		_heure(heures[h])
		for nom in sites:
			var st: Array = sites[nom]
			_vers(st[0].x, st[0].y, st[1].x, st[1].y, st[2])
			for ancien in [true, false]:
				PixelFxLoin.eau_ancienne = ancien
				await _stabiliser(70)
				await RenderingServer.frame_post_draw
				var im := root.get_viewport().get_texture().get_image()
				im.convert(Image.FORMAT_RGB8)
				im.save_png("%s/%s_%s_%s.png" % [dossier, nom, h, "avant" if ancien else "apres"])
	PixelFxLoin.eau_ancienne = false
	print("SCENARIO_OK sites")


## Cascade du moulin : près (4-5 m) et loin (~12 m), jour et nuit, ancienne (--avant) ou nouvelle. Une image fixe par vue, ou un clip de 100 images (--scenarios=cascade_clip).
func _cascade(clip: bool) -> void:
	var vues := {
		"pres": [Vector2(15.2, 61.0), Vector2(1.0, 0.0), 6.0],
		"pres_bas": [Vector2(15.6, 60.2), Vector2(1.0, 0.12), -8.0],
		"loin": [Vector2(8.0, 59.0), Vector2(1.0, 0.17), 3.0],
		"cote": [Vector2(16.5, 57.0), Vector2(0.3, 1.0), 2.0],
	}
	var ancien := OS.get_cmdline_user_args().has("--sans-pixelfx-eau")
	PixelFxLoin.eau_ancienne = ancien
	DirAccess.make_dir_recursive_absolute(dossier)
	var seul := _arg("vue", "")
	# vues libres : --cam=nom:x,y,z,lacet°,tangage;nom2:... (y absolu) ; remplacent les vues par défaut
	if _arg("cam", "") != "":
		vues = {}
		for e in _arg("cam").split(";"):
			var nv := e.split(":")
			var c := nv[1].split(",")
			vues[nv[0]] = [Vector2.ZERO, Vector2.ZERO, 0.0]
			_libre[nv[0]] = [float(c[0]), float(c[1]), float(c[2]), float(c[3]), float(c[4])]
	for h in {"jour": 12.0, "nuit": 23.0}:
		if _arg("heure", "") != "" and _arg("heure") != h:
			continue
		_heure(12.0 if h == "jour" else 23.0)
		for nom in vues:
			if seul != "" and seul != nom:
				continue
			var st: Array = vues[nom]
			if _libre.has(nom):
				var L: Array = _libre[nom]
				j.velocity = Vector3.ZERO
				j.global_position = Vector3(L[0], L[1], L[2])
				j.rotation.y = deg_to_rad(L[3])
				j.tete.rotation.x = deg_to_rad(L[4])
			else:
				_vers(st[0].x, st[0].y, st[1].x, st[1].y, st[2])
			await _stabiliser(90)
			if not clip:
				await RenderingServer.frame_post_draw
				var im := root.get_viewport().get_texture().get_image()
				im.convert(Image.FORMAT_RGB8)
				im.save_png("%s/%s_%s.png" % [dossier, nom, h])
			else:
				var rep := "%s/%s_%s" % [dossier, nom, h]
				DirAccess.make_dir_recursive_absolute(rep)
				for i in 100:
					await process_frame
					if i % pas == 0:
						await RenderingServer.frame_post_draw
						var im2 := root.get_viewport().get_texture().get_image()
						im2.convert(Image.FORMAT_RGB8)
						im2.save_png("%s/%03d.png" % [rep, i / pas])
	print("SCENARIO_OK cascade")


func _cascade_info() -> void:
	for xx in [26.0, 22.0, 20.5, 19.9]:
		var l := ""
		for zi in range(110, 140):
			var z := float(zi) * 0.5
			l += "R" if eau_v.riviere.contient(xx, z) else "."
		print("INFO riviere x=%.1f z55..70 %s" % [xx, l])
	for xx in [19.5, 18.5, 17.0, 15.0, 12.0]:
		var l2 := ""
		for zi in range(110, 140):
			var z := float(zi) * 0.5
			l2 += "L" if (eau_v.eau_libre(xx, z) and eau_v.lac.contient(xx, z)) else "."
		print("INFO lac x=%.1f z55..70 %s" % [xx, l2])
	for n in ["Seuil_Taille", "Seuil_Roches"]:
		for mi in eau_v.find_children("*", "MeshInstance3D", true, false):
			if mi.name.begins_with(n):
				var a: AABB = mi.global_transform * mi.get_aabb()
				print("INFO %s aabb %s" % [mi.name, a])
	var cm: Node3D = eau_v.cascade_moulin
	print("INFO cascade xf %s ch %s" % [cm.global_transform, cm.chute.get_aabb()])
	for k in ["ROUE"]:
		print("INFO roue ", eau_v.ROUE)
	print("SCENARIO_OK info")


## FPS près du moulin (devant la chute, 4-5 m), A/B alterné sans vsync : « eau » = ancienne eau + ancienne cascade / eau pixel + rideau pixel,
## « cascade » = eau pixel dans les deux cas, ancienne cascade / rideau pixel. Imprime FPS_PASSE et FPS_RESULTAT.
func _fps_cascade() -> void:
	_heure(12.0)
	_poser(15.6, 60.2, -90.0, -6.0)
	var duree := float(_arg("duree", "8"))
	var passes := int(_arg("passes", "3"))
	await _stabiliser(200)
	for mode in ["eau", "cascade"]:
		var a: Array = []
		var b: Array = []
		for p in passes:
			for ancien in ([true, false] if p % 2 == 0 else [false, true]):
				PixelFxLoin.eau_ancienne = ancien if mode == "eau" else false
				Cascade.forcer_ancienne = ancien
				await _stabiliser(60)
				var f: float = await _mesure(duree, false)
				(a if ancien else b).append(f)
				print("FPS_PASSE mode=%s %s %.1f ips" % [mode, "ancien" if ancien else "nouveau", f])
		var ma := 0.0
		var mn := 0.0
		for f in a:
			ma += float(f)
		for f in b:
			mn += float(f)
		ma /= a.size()
		mn /= b.size()
		print("FPS_RESULTAT mode=%s ancien=%.1f nouveau=%.1f perte=%.1f%%" % [mode, ma, mn, (1.0 - mn / ma) * 100.0])
	PixelFxLoin.eau_ancienne = false
	Cascade.forcer_ancienne = false
