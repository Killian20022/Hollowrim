extends SceneTree
## Banc minimal des effets de pluie et d'éclair (fx/meteo_v2) SANS le monde : sol plat, un lac, un toit, des rochers, un ciel sombre. Démarre en 2 s.
##   godot --path . --fixed-fps 60 --script res://outils/capture_fx_meteo.gd -- --cas=eau|toit|rocher|flaques|eclair|eclair_proche --sortie=<dossier> [--n=60] [--pas=3]
## Le sol y est à y=0 ; l'eau libre occupe x > 0 ; la caméra est à 1,7 m.
var cam: Camera3D
var rf: PixelFxRuisseau
var maison: Node3D

func _arg(nom: String, defaut := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + nom + "="):
			return a.substr(nom.length() + 3)
	return defaut

func _init() -> void:
	_go.call_deferred()

func _go() -> void:
	var cas := _arg("cas", "eau")
	var rep := _arg("sortie", "user://fxm") + "/" + cas
	DirAccess.make_dir_recursive_absolute(rep)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.10, 0.12, 0.18)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.55, 0.7)
	env.ambient_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sol := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	sol.mesh = pm
	var ms := StandardMaterial3D.new()
	ms.albedo_color = Color(0.62, 0.64, 0.72)
	sol.material_override = ms
	root.add_child(sol)
	var lac := MeshInstance3D.new()
	var pl := PlaneMesh.new()
	pl.size = Vector2(100, 200)
	lac.mesh = pl
	var ml := StandardMaterial3D.new()
	ml.albedo_color = Color(0.10, 0.16, 0.26)
	lac.material_override = ml
	lac.position = Vector3(50, 0.15, 0)
	root.add_child(lac)
	maison = Node3D.new()
	maison.position = Vector3(-6, 0, -10)
	maison.set_meta("egouts", [[Vector3(-4, 3.0, 3.2), Vector3(4, 3.0, 3.2), 1.0], [Vector3(-4, 3.0, -3.2), Vector3(4, 3.0, -3.2), -1.0]])
	maison.add_to_group("egouts_toit")
	var corps := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(8, 3, 6)
	corps.mesh = bm
	corps.position = Vector3(0, 1.5, 0)
	var mb := StandardMaterial3D.new()
	mb.albedo_color = Color(0.35, 0.28, 0.24)
	corps.material_override = mb
	maison.add_child(corps)
	root.add_child(maison)
	var roches: Array[Vector4] = []
	for i in 5:
		var r := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.9
		sm.height = 1.5
		r.mesh = sm
		r.position = Vector3(-3.0 + i * 2.6, 0.55, -4.0 - i)
		r.material_override = mb
		root.add_child(r)
		roches.append(Vector4(r.position.x, r.position.z, 1.3, 0.8))
	root.set_meta("rochers_pluie", roches)
	cam = Camera3D.new()
	cam.fov = 75.0
	cam.current = true
	root.add_child(cam)
	var hauteur := func(_x: float, _z: float) -> float: return 0.0
	var niveau := func(x: float, _z: float) -> float: return 0.15 if x > 0.0 else NAN
	rf = PixelFxRuisseau.creer(root, hauteur, niveau)
	rf.monde = root
	var eclair_t := -1.0
	match cas:
		"eau":
			cam.position = Vector3(-1.5, 1.7, 0)
			cam.rotation_degrees = Vector3(-14, -90, 0)
		"eau_loin":
			cam.position = Vector3(-1.5, 1.7, 0)
			cam.rotation_degrees = Vector3(-5, -90, 0)
		"toit":
			cam.position = Vector3(-6, 1.7, -3.0)
			cam.rotation_degrees = Vector3(8, 0, 0)
			rf.tremper(1.0)
		"rocher":
			cam.position = Vector3(0.0, 1.7, 1.0)
			cam.rotation_degrees = Vector3(-8, 0, 0)
			rf.tremper(1.0)
		"flaques":
			cam.position = Vector3(-3, 1.7, 6)
			cam.rotation_degrees = Vector3(-22, 0, 0)
			rf.tremper(1.0)
		"eclair", "eclair_proche":
			cam.position = Vector3(0, 1.7, 0)
			cam.rotation_degrees = Vector3(14, 0, 0)
			eclair_t = 8.0
	var n := int(_arg("n", "60"))
	var pas := int(_arg("pas", "3"))
	var flash_max := 0.0
	for i in n:
		rf.regler(0.0 if (cas.begins_with("eclair") or cas == "rien") else 1.0, 0.3, cam.global_position, Vector3(1, 0, 0) if cas.begins_with("eau") else Vector3(0, 0, -1))
		if i == 5 and cas.begins_with("eclair"):
			var d := 70.0 if cas == "eclair" else 32.0
			PixelFxEclair.lancer(root, cam.global_position, 0.0, d, 4242, cam.global_position)
		await process_frame
		for e in root.get_children():
			if e is PixelFxEclair:
				flash_max = maxf(flash_max, e.flash)
		if i % pas == 0:
			await RenderingServer.frame_post_draw
			var im := root.get_viewport().get_texture().get_image()
			im.convert(Image.FORMAT_RGB8)
			im.save_png("%s/%03d.png" % [rep, i / pas])
	print("FXM_OK ", cas, " eau=", rf.nb_eau, " gouttes=", rf.nb_gouttes, " roches=", rf.nb_roches, " flaques=", rf.nb_flaques, " mouille=", rf.mouille, " flash_max=", flash_max)
	quit()
