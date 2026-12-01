extends SceneTree
## Captures AVANT/APRÈS de PixelFX monde, passe 2 (fx/pixelfx_monde) : UNE session du vrai monde (foret_test) enchaîne les scénarios, chacun avec les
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
	for sc in _arg("scenarios", "neige_jour,neige_nuit,eau_jour,eau_nuit,casse_jour,casse_nuit,pierre_jour,crypte").split(","):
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
		"neige_jour", "neige_nuit":
			_poser(2.5, 8.5, 16, 4)
			n = 160
		"casse_jour", "casse_nuit", "pierre_jour":
			_poser(2.5, 8.5, 16, -24)
			n = 120
		"eau_jour", "eau_nuit":
			if not _viser_eau():
				print("PAS D'EAU TROUVEE")
				return
			n = 330
		"crypte":
			m.tertre._passer(true)
			await create_timer(1.3).timeout
			# salle des piliers, face au levier (mur est) : repère de la crypte
			j.global_position = m.tertre.crypte.to_global(Vector3(2.6, 0.1, -26.0))
			j.rotation.y = m.tertre.crypte.global_rotation.y + deg_to_rad(-62.0)
			j.tete.rotation.x = deg_to_rad(-8.0)
			j.velocity = Vector3.ZERO
			n = 330
		"fps":
			await _fps()
			return
	await _stabiliser(120 if sc != "crypte" else 100)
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

func _pt_eau(t: float, lat := 0.0) -> Vector3:
	var lateral := Vector3(-_dir_eau.z, 0, _dir_eau.x)
	var p := _s_eau + _dir_eau * t + lateral * lat
	return _sol(p.x, p.z, p.y + 4.0)

func _eau_evenements(i: int) -> void:
	var e: PixelFxEau = m.get_node_or_null("PixelFxEau")
	j.velocity = Vector3.ZERO
	if i == 0 and _balle == null:
		_balle = RigidBody3D.new()
		var cs := CollisionShape3D.new()
		cs.shape = SphereShape3D.new()
		(cs.shape as SphereShape3D).radius = 0.25
		_balle.add_child(cs)
		_balle.add_to_group("telekinesable")
		m.add_child(_balle)
		_balle.global_position = Vector3(0, -50, 0)
		_balle.freeze = true
		_pnj = Node3D.new()
		_pnj.add_to_group("ennemis")
		m.add_child(_pnj)
		_pnj.global_position = _pt_eau(1.0, 3.0)
	if i == 10:   # un caillou tombe dans l'eau (2,5 m de haut, 5 m devant)
		_balle.freeze = false
		_balle.linear_velocity = Vector3.ZERO
		_balle.global_position = _pt_eau(4.2, -0.4) + Vector3(0, 2.6, 0)
	if i == 70:   # une pierre plus grosse, plus loin
		_balle.global_position = _pt_eau(5.4, 1.4) + Vector3(0, 3.4, 0)
		_balle.linear_velocity = Vector3.ZERO
	# un ennemi traverse l'eau (de la berge vers le large puis retour) : gouttes de pas, puis sortie
	if i >= 100 and i < 230:
		var u := float(i - 100) / 130.0
		var t := lerpf(0.5, 6.0, 1.0 - absf(1.0 - 2.0 * u))
		_pnj.global_position = _pt_eau(t, 3.2 - 4.0 * u)
	elif i >= 230:
		_pnj.global_position = Vector3(0, -80, 0)
	# les pas du joueur (le vrai appel du jeu), à 3,5 m devant la berge, en marchant puis en courant
	if i in [140, 160, 180] or (i >= 250 and i % 14 == 0 and i < 330):
		var p := j.global_position
		var ou := _pt_eau(3.4 + float(i - 140) * 0.01, -0.6 if (i / 14) % 2 == 0 else 0.6)
		j.global_position = ou
		MateriauSol.pas(j, MateriauSol.EAU, i >= 250)
		j.global_position = p
	if i == 200:   # réception d'un saut dans l'eau
		var p2 := j.global_position
		j.global_position = _pt_eau(4.2, 0.2)
		MateriauSol.atterrissage(j, MateriauSol.EAU, 8.0)
		j.global_position = p2
	if e != null and i == 0:
		print("PixelFxEau ok, gerbes=%d" % e.gerbes)
	if e != null and i == 329:
		print("EAU_COMPTEURS gerbes=%d sorties=%d pas_eau=%d" % [e.gerbes, e.sorties, e.pas_eau])

# ------------------------------------------------------------------ scénarios

func _evenements(sc: String, i: int) -> void:
	j.velocity = Vector3.ZERO if sc != "fps" else j.velocity
	match sc:
		"neige_jour", "neige_nuit":
			pass   # météo seule (pas de coups) ; pas de la course vers la fin pour la bouffée
			if i >= 90 and i % 12 == 0 and i < 150:
				var p3 := j.global_position
				j.global_position = _devant(1.8 + float(i - 90) * 0.04)
				EffetsSol.pas(j, Vector2(0, -5.5), (i / 12) % 2 == 0, true)
				j.global_position = p3
		"casse_jour", "casse_nuit":
			if i == 5:
				var sol := _devant(2.8)
				CasseObjets.effets(m, sol + Vector3(0, 0.5, 0), sol, sol + Vector3(2, 1, 0), "poterie", 0.9)
			if i == 55:
				var s2 := _devant(3.4)
				CasseObjets.effets(m, s2 + Vector3(0, 0.5, 0), s2, s2 + Vector3(-2, 1, 0), "tonneau", 1.1)
		"pierre_jour":
			if i == 5:
				var s3 := _devant(3.0)
				PixelFxMonde.pierre(s3 + Vector3(0, 0.2, 0), 1.6)
				GerbePixels.emettre(m, s3 + Vector3(0, 0.2, 0), Vector3.UP, "pierre", 3.0)
				GerbePixels.emettre(m, s3 + Vector3(0, 0.6, 0), Vector3.UP, "poussiere", 2.0)
			if i == 60:
				var s4 := _devant(2.6)
				PixelFxMonde.pierre(s4 + Vector3(0, 0.2, 0), 1.2)
				GerbePixels.emettre(m, s4 + Vector3(0, 0.2, 0), Vector3.UP, "pierre", 2.4)
		"eau_jour", "eau_nuit":
			_eau_evenements(i)
		"crypte":
			# pas de course (vrai appel), réception, puis le levier de la herse (vrai appel)
			if i in [10, 24, 38, 52]:
				var p := j.global_position
				j.global_position = p + Vector3(-sin(j.rotation.y), 0, -cos(j.rotation.y)) * 0.0
				MateriauSol.pas(j, MateriauSol.PIERRE, true)
			if i == 70:
				MateriauSol.atterrissage(j, MateriauSol.PIERRE, 8.0)
			if i == 120:
				m.tertre._tirer_levier()
			if i >= 118 and i < 170:   # la vue se tourne vers la herse (visée réelle) : poussière qui tombe pendant qu'elle monte
				var u := smoothstep(118.0, 150.0, float(i))
				var v: Vector3 = (m.tertre.herse.global_position + Vector3(0, 1.4, 0)) - j.camera.global_position
				var cible_y := atan2(-v.x, -v.z)
				var depart_y: float = m.tertre.crypte.global_rotation.y + deg_to_rad(-62.0)
				j.rotation.y = lerp_angle(depart_y, cible_y, u)
				j.tete.rotation.x = lerpf(deg_to_rad(-8.0), atan2(v.y, Vector2(v.x, v.z).length()), u)

# ------------------------------------------------------------------ FPS

func _fps() -> void:
	_poser(2.5, 8.5, 16, 4)
	_heure(12.0)
	await _stabiliser(240)
	var duree := float(_arg("duree", "12"))
	var dts: Array = []
	var t := 0.0
	var k := 0
	var dernier := Time.get_ticks_usec()
	while t < duree:
		await process_frame
		var now := Time.get_ticks_usec()
		var dt := float(now - dernier) / 1e6
		dernier = now
		t += dt
		k += 1
		if t > 1.0:
			dts.append(dt)
		# émission continue : une gerbe de neige, une casse, un plouf, un nuage de gravats toutes les 0,25 s
		if k % 15 == 0:
			var s := _devant(2.6 + float(k % 45) * 0.03)
			match (k / 15) % 4:
				0: CasseObjets.effets(m, s + Vector3(0, 0.5, 0), s, s + Vector3(2, 1, 0), "poterie", 0.9)
				1:
					var p := j.global_position
					j.global_position = s
					EffetsSol.atterrissage(j, 9.0)
					j.global_position = p
				2:
					PixelFxMonde.pierre(s + Vector3(0, 0.2, 0), 1.4)
					GerbePixels.emettre(m, s + Vector3(0, 0.2, 0), Vector3.UP, "pierre", 3.0)
				3:
					PixelFxMonde.eau_plouf(s, 1.2)
					GerbePixels.emettre(m, s + Vector3(0, 0.1, 0), Vector3.UP, "neige", 2.4)
	var somme := 0.0
	for d in dts:
		somme += float(d)
	dts.sort()
	var pires := dts.slice(int(dts.size() * 0.99))
	var sp := 0.0
	for d in pires:
		sp += float(d)
	print("FPS_RESULTAT pixelfx=%s images=%d moyenne=%.1f ips p1_bas=%.1f ips" % [PixelFxLoin.actif(), dts.size(), dts.size() / somme, pires.size() / maxf(sp, 0.0001)])
