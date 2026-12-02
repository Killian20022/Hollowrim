extends SceneTree
## fx/feux_buches : captures de TOUS les foyers maison (FeuBuches) présents dans la foret_test après chargement : pour chacun, œil de
## joueur à 3 m et 8 m (premier azimut dégagé), de nuit puis de jour. Contrôle que chaque feu de camp du jeu a bien le nouveau tas.
##   godot_slot.sh <godot> --path . --resolution 1280x720 --script res://outils/capture_feux_buches.gd -- --nouvelle --paisible --sans-gardes --images=<dossier>
const SCENE := preload("res://scenes/foret_test.tscn")
var m: Node3D
var cam: Camera3D
var _images := ""

func _init() -> void:
	_go.call_deferred()

func _arg(nom: String, defaut := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + nom + "="):
			return a.substr(nom.length() + 3)
	return defaut

func _heure(h: float) -> void:
	m.cycle.process_mode = Node.PROCESS_MODE_DISABLED
	m.cycle.heure = h
	m.cycle._process(0.0)

func _go() -> void:
	_images = _arg("images", "C:/Users/lopezk19/Jeux/rendus/feux_buches_2026-12-02/tous")
	DirAccess.make_dir_recursive_absolute(_images)
	m = SCENE.instantiate()
	root.add_child(m)
	current_scene = m
	var t0 := Time.get_ticks_msec()
	while m.get("pret") != true and Time.get_ticks_msec() - t0 < 120000:
		await process_frame
	while not m.village.prets and Time.get_ticks_msec() - t0 < 150000:
		await process_frame
	for i in 240:
		await process_frame
	var j: Node3D = m.joueur
	j.set_process(false)
	j.set_physics_process(false)
	for n in ["hud", "calque", "dialogue"]:
		var h: Variant = m.get(n)
		if h is CanvasItem:
			(h as CanvasItem).visible = false
	var ips := root.get_node_or_null("CompteurIps")
	if ips != null:
		ips.set_process(false)
		ips.set("visible", false)
		for c in ips.find_children("*", "CanvasItem", true, false):
			(c as CanvasItem).visible = false
	cam = Camera3D.new()
	cam.fov = 60.0
	cam.near = 0.05
	cam.far = 300.0
	m.add_child(cam)
	var grotte := _arg("foyer-grotte") != ""      # --foyer-grotte=1 : le feu du camp de la grotte (--pos=x,y,z pour l'AVANT, sans foyer maison)
	if grotte:
		m._aller_grotte("4,0,0,0")
		for i in 90:
			await process_frame
	var centres: Array = []
	if _arg("pos") != "":
		var v := _arg("pos").split_floats(",")
		centres.append(Vector3(v[0], v[1], v[2]))
	else:
		for f: FeuBuches in root.find_children("*", "FeuBuches", true, false):
			if not grotte or m.grotte.is_ancestor_of(f):
				centres.append(f.global_position)
				print("  foyer : %s allume=%s (%s)" % [str(f.global_position), str(f.allume), str(f.get_path())])
	print("FOYERS : ", centres.size())
	var espace := m.get_world_3d().direct_space_state
	var k := 0
	for c: Vector3 in centres:
		print("  POS %.3f,%.3f,%.3f" % [c.x, c.y, c.z])
		j.global_position = c + Vector3(30, 0, 30)
		for h: float in ([23.0] if grotte else [23.0, 12.0]):
			if not grotte:
				_heure(h)
			for d: float in [3.0, 8.0]:
				var az := 0.0
				for q in 16:
					var a := q * TAU / 16.0
					var oeil := c + Vector3(sin(a) * d, 1.65, cos(a) * d)
					if grotte and espace.intersect_ray(PhysicsRayQueryParameters3D.create(c + Vector3(0, 1.65, 0), oeil)).size() > 0:
						continue
					if espace.intersect_ray(PhysicsRayQueryParameters3D.create(oeil, c + Vector3(0, 0.4, 0))).is_empty():
						az = a
						break
				cam.global_position = c + Vector3(sin(az) * d, 1.65, cos(az) * d)
				cam.look_at(c + Vector3(0, 0.3, 0), Vector3.UP)
				cam.make_current()
				for i in 20:
					await process_frame
				await RenderingServer.frame_post_draw
				root.get_viewport().get_texture().get_image().save_png(_images.path_join("%s%d_%dm_%s.png" % ["grotte" if grotte else "foyer", k, int(d), "nuit" if h > 20.0 else "jour"]))
		k += 1
	print("CAPTURE_FEUX_BUCHES OK")
	quit()
