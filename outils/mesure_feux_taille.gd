extends SceneTree
## MESURE de la taille MONDE des flammes PixelFX (fx/feux_v2) : un feu (camp par défaut) photographié à 2, 5 et 15 m, de profil, sprite visible puis caché
## (différence d'images = le sprite seul). Hauteur en mètres = hauteur en pixels de la différence x distance / focale.
##   godot --path . --resolution 1280x720 --script res://outils/mesure_feux_taille.gd -- --nouvelle --paisible --sans-gardes [--type=camp] [--images=<dossier>] [--distances=2,5,15]
## Sortie : « TAILLE type=camp d=2.0 h_m=1.23 base_m=0.05 larg_m=0.9 » (base = distance du pied du sprite au sol de la source, toujours >= 0).

const SCENE := preload("res://scenes/foret_test.tscn")
var m: Node3D
var cam: Camera3D

func _init() -> void:
	_go.call_deferred()

func _arg(nom: String, defaut := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + nom + "="):
			return a.substr(nom.length() + 3)
		if a == "--" + nom:
			return "1"
	return defaut

func _att(n: int) -> void:
	for i in n:
		await process_frame

func _shot() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_viewport().get_texture().get_image()

func _go() -> void:
	m = SCENE.instantiate()
	root.add_child(m)
	current_scene = m
	var t0 := Time.get_ticks_msec()
	while m.get("pret") != true and Time.get_ticks_msec() - t0 < 120000:
		await process_frame
	while not m.village.prets and Time.get_ticks_msec() - t0 < 150000:
		await process_frame
	await _att(150)
	var j: CharacterBody3D = m.joueur
	j.vie = 1.0e6
	for n in ["hud", "calque", "dialogue"]:
		var h: Variant = m.get(n)
		if h is CanvasItem:
			(h as CanvasItem).visible = false
	var ips := root.get_node_or_null("CompteurIps")
	if ips != null:
		ips.set_process(false)
	j.set_process(false)
	j.set_physics_process(false)
	m.cycle.process_mode = Node.PROCESS_MODE_DISABLED
	m.cycle.heure = 23.0
	m.cycle._process(0.0)
	cam = Camera3D.new()
	cam.fov = 72.0
	cam.near = 0.05
	cam.far = 300.0
	m.add_child(cam)
	var type := _arg("type", "camp")
	var src = null
	for s in PixelFxFeux._sources:
		if s.type == type and is_instance_valid(s.parent) and s.parent.is_inside_tree() and (_arg("multi") != "" or not (s.parent is MultiMeshInstance3D)):
			src = s
			break
	if src == null:
		print("PAS de source ", type)
		quit()
		return
	var pied: Vector3 = src.parent.global_transform * src.local
	j.global_position = pied + Vector3(0, 0.1, 6)
	await _att(60)
	var haut := float(root.get_viewport().get_visible_rect().size.y)
	var foc := haut * 0.5 / tan(deg_to_rad(cam.fov) * 0.5)
	print("VUE ", root.get_viewport().get_visible_rect().size)
	var dossier := _arg("images")
	if dossier != "":
		DirAccess.make_dir_recursive_absolute(dossier)
	for ds in _arg("distances", "2,5,15").split(","):
		var d := float(ds)
		var mil := pied + Vector3(0, 0.6, 0)
		var az := 0.0
		for k in 16:
			var a := float(k) * TAU / 16.0
			var q := PhysicsRayQueryParameters3D.create(mil, mil + Vector3(sin(a) * d, 0, cos(a) * d))
			if m.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				az = a
				break
		cam.global_position = mil + Vector3(sin(az) * d, 0, cos(az) * d)
		cam.look_at(mil + Vector3(0, 0.6, 0), Vector3.UP)
		cam.make_current()
		await _att(40)
		var hs: Array = []
		var bs: Array = []
		var ls: Array = []
		for essai in 8:
			await _att(7)
			var a1 := await _shot()
			var fx: PixelFx = src.fx
			if fx == null or not is_instance_valid(fx):
				print("pas de sprite à ", d, " m")
				break
			fx.visible = false
			await _att(1)
			var a2 := await _shot()
			fx.visible = true
			if dossier != "" and essai == 3:
				a1.save_png("%s/%s_%s_d%s.png" % [dossier, type, "apres", ds])
			var r := _bbox(a1, a2, _fenetre(pied))
			if r.size() == 4:
				hs.append((r[3] - r[1] + 1) * d / foc)
				bs.append((r[3] + 1 - haut * 0.5) * d / foc)    # bas de la différence, en m sous l'axe de visée
				ls.append((r[2] - r[0] + 1) * d / foc)
		hs.sort()
		bs.sort()
		ls.sort()
		if hs.is_empty():
			print("TAILLE type=%s d=%.1f AUCUNE DIFFERENCE" % [type, d])
		else:
			print("TAILLE type=%s d=%.1f h_m=%.2f bas_sous_axe_m=%.2f larg_m=%.2f" % [type, d, hs[hs.size() / 2], bs[bs.size() / 2], ls[ls.size() / 2]])
	quit()

## Rectangle écran (px) qui entoure la flamme : pied -0,3 m .. +3,5 m, +-1,3 m de côté (le reste de l'image bouge aussi : neige, braises du jeu).
func _fenetre(pied: Vector3) -> Rect2:
	var c := cam.global_transform.basis.x
	var pts := [pied - Vector3(0, 0.3, 0) + c * 1.3, pied - Vector3(0, 0.3, 0) - c * 1.3, pied + Vector3(0, 3.5, 0) + c * 1.3, pied + Vector3(0, 3.5, 0) - c * 1.3]
	var r := Rect2(cam.unproject_position(pts[0]), Vector2.ZERO)
	for q: Vector3 in pts:
		r = r.expand(cam.unproject_position(q))
	return r

func _bbox(a: Image, b: Image, fen: Rect2) -> Array:
	# pixels qui changent ET sont chauds (la neige / les braises du jeu bougent aussi entre deux images) ; bornes aux percentiles 3 % / 97 %
	var xs: Array = []
	var ys: Array = []
	for y in range(maxi(0, int(fen.position.y)), mini(a.get_height(), int(fen.end.y) + 1)):
		for x in range(maxi(0, int(fen.position.x)), mini(a.get_width(), int(fen.end.x) + 1)):
			var c := a.get_pixel(x, y)
			var e := b.get_pixel(x, y)
			if absf(c.r - e.r) + absf(c.g - e.g) + absf(c.b - e.b) > 0.25 and c.r - c.b > 0.25 and c.r > 0.6:
				xs.append(x)
				ys.append(y)
	if xs.size() < 12:
		return []
	xs.sort()
	ys.sort()
	var n := xs.size()
	return [xs[int(n * 0.03)], ys[int(n * 0.03)], xs[int(n * 0.97)], ys[int(n * 0.97)]]
