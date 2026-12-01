extends SceneTree
## Captures AVANT/APRÈS de PixelFX monde (fx/pixelfx_monde) : le vrai monde (foret_test), joueur posé par --pose, puis une suite d'effets
## déclenchés par les VRAIS appels du jeu (EffetsSol.atterrissage/saut, CasseObjets.effets, PixelFxEau.gerber...) et une image tous les `--pas` images.
##   godot --path . --fixed-fps 60 --script res://outils/capture_pixelfx_monde.gd -- --nouvelle --paisible --pose=2.5,8.5,16,4 \
##       --scenario=neige|casse|eau|pierre --heure=12 --sortie=<dossier> [--pas=3] [--images=90] [--pixelfx]
const SCENE := preload("res://scenes/foret_test.tscn")
var m: Node3D
var j: CharacterBody3D

func _init() -> void:
	_go.call_deferred()

func _arg(nom: String, defaut := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a == "--" + nom:
			return "1"
		if a.begins_with("--" + nom + "="):
			return a.substr(nom.length() + 3)
	return defaut

## Point du sol à `d` m devant le joueur (rayon vers le bas ; hauteur du joueur à défaut).
func _devant(d: float) -> Vector3:
	var f := Vector3(-sin(j.rotation.y), 0, -cos(j.rotation.y))
	var p := j.global_position + f * d
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 3, 0), p + Vector3(0, -6, 0))
	var h := j.get_world_3d().direct_space_state.intersect_ray(q)
	return h["position"] if not h.is_empty() else p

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
	j.tete.rotation.x = deg_to_rad(float(_arg("pitch", "-22")))
	m.cycle.heure = float(_arg("heure", "12"))
	m.cycle._process(0.0)
	m.cycle.process_mode = Node.PROCESS_MODE_DISABLED
	for k in 150:   # stabilisation (mise au point des shaders, neige)
		await process_frame
	if sc_eau():
		_viser_eau()
	var dossier := _arg("sortie", "user://pfx")
	DirAccess.make_dir_recursive_absolute(dossier)
	var pas := int(_arg("pas", "3"))
	var n := int(_arg("images", "90"))
	var sc := _arg("scenario", "neige")
	for i in n:
		_evenements(sc, i)
		await process_frame
		if i % pas == 0:
			await RenderingServer.frame_post_draw
			var im := root.get_viewport().get_texture().get_image()
			im.convert(Image.FORMAT_RGB8)
			im.save_png("%s/%s_%03d.png" % [dossier, sc, i / pas])
	print("CAPTURES_OK %s %d images, pixelfx=%s" % [sc, n / pas, PixelFxLoin.actif()])
	quit()

func sc_eau() -> bool:
	return _arg("scenario") == "eau"

var _pt_eau := Vector3.ZERO
var _cam_pos := Vector3.ZERO

## Cherche le point d'eau libre le plus proche (3 à 14 m, tout autour) et tourne le joueur vers lui.
func _viser_eau() -> void:
	var e: PixelFxEau = m.get_node_or_null("PixelFxEau")
	var p := j.global_position
	var meilleur := 1e9
	for a in 72:
		var ang := a * TAU / 72.0
		for d: float in [3.0, 4.0, 5.0, 6.0, 8.0, 10.0, 12.0, 14.0]:
			var q: Vector3 = p + Vector3(cos(ang), 0, sin(ang)) * d
			var y := NAN
			if e != null:
				y = e.surface.call(q.x, q.z)
			if not is_nan(y) and d < meilleur:
				meilleur = d
				_pt_eau = Vector3(q.x, y, q.z)
	# vue en surplomb (3 m au-dessus, 4 m en retrait vers le joueur) : la palisade du quai ne masque plus l'eau ; le joueur est tenu en l'air (pas de chute)
	var recul: Vector3 = (p - _pt_eau)
	recul.y = 0.0
	_cam_pos = _pt_eau + recul.normalized() * 4.0 + Vector3(0, 3.0, 0)
	j.global_position = _cam_pos
	var v: Vector3 = _pt_eau - j.camera.global_position
	j.rotation.y = atan2(-v.x, -v.z)
	print("EAU point=%s distance=%.1f" % [_pt_eau, meilleur])

func _evenements(sc: String, i: int) -> void:
	match sc:
		"neige":
			j.velocity = Vector3.ZERO
			if i == 5:
				var p := j.global_position
				j.global_position = _devant(2.6)
				EffetsSol.atterrissage(j, 10.0)
				j.global_position = p
			if i == 35:
				var p2 := j.global_position
				j.global_position = _devant(2.2)
				EffetsSol.saut(j)
				j.global_position = p2
			if i >= 55 and i % 9 == 0 and i < 85:   # foulées de course
				var p3 := j.global_position
				j.global_position = _devant(2.0 + float(i - 55) * 0.05)
				EffetsSol.pas(j, Vector2(0, -5.5), (i / 9) % 2 == 0, true)
				j.global_position = p3
		"casse":
			var sol := _devant(2.4)
			if i == 5:
				CasseObjets.effets(m, sol + Vector3(0, 0.5, 0), sol, sol + Vector3(2, 1, 0), "poterie", 0.8)
			if i == 35:
				CasseObjets.effets(m, _devant(3.0) + Vector3(0, 0.5, 0), _devant(3.0), _devant(3.0) + Vector3(-2, 1, 0), "tonneau", 1.0)
		"pierre":
			if i == 5:
				PixelFxMonde.pierre(_devant(2.8) + Vector3(0, 0.2, 0), 1.6)
				GerbePixels.emettre(m, _devant(2.8) + Vector3(0, 0.2, 0), Vector3.UP, "pierre", 3.0)
				GerbePixels.emettre(m, _devant(2.8) + Vector3(0, 0.6, 0), Vector3.UP, "poussiere", 2.0)
		"eau":
			var e: PixelFxEau = m.get_node_or_null("PixelFxEau")
			j.velocity = Vector3.ZERO
			j.global_position = _cam_pos
			var pt := _pt_eau
			if i == 5:
				if e != null:
					e.gerber(pt, 1.2)
				else:
					print("PAS DE PixelFxEau (lancer avec --pixelfx)")
			if i == 40 and e != null:
				e.gerber(pt + Vector3(-2, 0, -1), 0.8)
