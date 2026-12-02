extends SceneTree
## Aperçu RAPIDE du foyer maison (scripts/feu_buches.gd), hors du jeu : sol neutre, lumière du jour + lueur du feu, 4 vues
## (2 m face, 2 m biais, 1 m dessus, 5 m) du foyer allumé et du foyer éteint. Sert à régler la forme ; le contrôle final se fait en jeu
## (outils/film_feux_pixel.gd, plan vues).
##   godot_slot.sh <godot> --path . --resolution 960x540 --script res://outils/apercu_feu_buches.gd -- --images=<dossier> [--nuit]
var _images := ""

func _init() -> void:
	_go.call_deferred()

func _arg(nom: String, defaut := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + nom + "="):
			return a.substr(nom.length() + 3)
		if a == "--" + nom:
			return "1"
	return defaut

func _go() -> void:
	_images = _arg("images", "C:/Users/lopezk19/Jeux/rendus/feux_buches_2026-12-02/apercu")
	DirAccess.make_dir_recursive_absolute(_images)
	var nuit := _arg("nuit") != ""
	var s := Node3D.new()
	root.add_child(s)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.05, 0.06, 0.1) if nuit else Color(0.55, 0.62, 0.72)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.18, 0.22, 0.35) if nuit else Color(0.6, 0.64, 0.72)
	env.environment.ambient_light_energy = 0.5 if nuit else 0.8
	s.add_child(env)
	var sol := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(12, 12)
	sol.mesh = pm
	var ms := StandardMaterial3D.new()
	ms.albedo_color = Color(0.62, 0.64, 0.7) if not nuit else Color(0.35, 0.37, 0.45)
	sol.material_override = ms
	s.add_child(sol)
	var dl := DirectionalLight3D.new()
	dl.rotation_degrees = Vector3(-50, 30, 0)
	dl.light_energy = 0.15 if nuit else 1.0
	dl.shadow_enabled = true
	s.add_child(dl)
	var om := OmniLight3D.new()
	om.light_color = Color(1.0, 0.6, 0.3)
	om.light_energy = 2.2 if nuit else 0.8
	om.omni_range = 7.0
	om.position = Vector3(0, 0.9, 0)
	s.add_child(om)
	var allume := FeuBuches.noeud(true, true)
	s.add_child(allume)
	var eteint := FeuBuches.noeud(false, true, 23)
	eteint.position = Vector3(4.0, 0, 0)
	s.add_child(eteint)
	print("TRIS foyer=", FeuBuches.nb_triangles(true), " sans couronne=", FeuBuches.nb_triangles(false))
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.near = 0.05
	s.add_child(cam)
	cam.make_current()
	var vues := [["a_2m_face", Vector3(0, 1.65, 2.0), Vector3(0, 0.25, 0)], ["a_2m_biais", Vector3(1.6, 1.65, 1.2), Vector3(0, 0.25, 0)],
		["a_1m_dessus", Vector3(0.3, 1.5, 0.6), Vector3(0, 0.2, 0)], ["a_5m", Vector3(-2.0, 1.65, 4.6), Vector3(0, 0.3, 0)],
		["e_2m_face", Vector3(4.0, 1.65, 2.0), Vector3(4.0, 0.25, 0)], ["e_1m_dessus", Vector3(4.3, 1.5, 0.6), Vector3(4.0, 0.2, 0)]]
	for v: Array in vues:
		cam.global_position = v[1]
		cam.look_at(v[2], Vector3.UP)
		for i in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png(_images.path_join("%s%s.png" % [v[0], "_nuit" if nuit else ""]))
	print("APERCU OK")
	quit()
