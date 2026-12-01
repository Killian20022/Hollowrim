extends SceneTree
## FILM / TEST PixelFX v3 CRÉATURES (scripts/fx/pixel_fx_creatures.gd), scène foret_test, caméra fixe de côté :
##   plans : morts (draugr, squelette, feu, glace), reveil, betes (cerf au repos, loup qui court), respawn, butin, dragon (nuage).
## FILM (via godot_slot.sh, hors écran) :
##   godot --path . --write-movie f.avi --fixed-fps 30 --resolution 1280x720 --script res://outils/film_pixelfx_creatures.gd -- [--pixelfx|--sans-pixelfx]
##         [--plans=morts,reveil,betes,respawn,butin] [--images=<dossier>]  (une image PNG toutes les 0,25 s : planches)
## TEST (sans fenêtre) : godot --headless --fixed-fps 60 --path . --script res://outils/film_pixelfx_creatures.gd -- --test --pixelfx
## MESURE FPS (sans --write-movie, --disable-vsync) : -- --mesure --pixelfx : 8 ennemis qui meurent en boucle + 2 bêtes ; « MESURE fps_moyen=… ».

const DT := 1.0 / 30.0
var m: Node
var j: CharacterBody3D
var obs: Camera3D
var l: Label
var _dossier := ""
var _n_cap := 0
var _test := false
var _ok := true
var _fps_img := 0

func _init() -> void:
	_go.call_deferred()

func _arg(nom: String, defaut := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + nom + "="):
			return a.substr(nom.length() + 3)
		if a == "--" + nom:
			return "1"
	return defaut

func _v(cond: bool, msg: String) -> void:
	print(("OK     " if cond else "ECHEC  ") + msg)
	if not cond:
		_ok = false

func _img() -> void:
	if j != null:
		j.vie = j.vie_max
	await process_frame
	if _dossier != "" and _fps_img % 8 == 0:
		_n_cap += 1
		root.get_viewport().get_texture().get_image().save_png(_dossier.path_join("i%04d.png" % _n_cap))
	_fps_img += 1

func _att(sec: float) -> void:
	for i in maxi(1, roundi(sec / DT)):
		await _img()

func _txt(t: String) -> void:
	if l != null:
		l.text = t

## Caméra fixe : à `d` m du point `c`, côté +Z, hauteur h, regard sur c.
func _cam(c: Vector3, d: float, h: float, cote := 0.0) -> void:
	obs.global_position = c + Vector3(cote, h, d)
	obs.look_at(c + Vector3(0, 0.9, 0), Vector3.UP)
	obs.make_current()

func _sol(x: float, z: float) -> Vector3:
	return Vector3(x, m.hauteur(x, z) + 0.05, z)

func _draugr(type: String, x: float, z: float, dort := false, opts := {}) -> CharacterBody3D:
	var o := {"vie_imposee": 10.0}
	o.merge(opts)
	var d: CharacterBody3D = m.creer_draugr(type, _sol(x, z), PI * 0.0, dort, o)
	return d

func _tue(d: CharacterBody3D, ecole := "", puissant := true) -> void:
	var info := {}
	if ecole != "":
		info = {"ecole": ecole, "type": ecole, "attaque": "sort"}
	d.recevoir_coup(500.0, d.global_position + Vector3(-1.8, 0, 0.6), puissant, info)

func _go() -> void:
	_test = _arg("test") != ""
	_dossier = _arg("images")
	if _dossier != "":
		DirAccess.make_dir_recursive_absolute(_dossier)
	var scene := load("res://scenes/foret_test.tscn") as PackedScene
	m = scene.instantiate()
	root.add_child(m)
	for i in 12:
		await process_frame
	j = m.joueur
	j.global_position = _sol(60, 60) + Vector3(0, 1, 0)   # loin : les ennemis restent calmes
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
	var etat := "PixelFX " + ("ACTIF" if PixelFxCreatures.actif() else "coupé (effets du jeu seuls)")
	print("ETAT ", etat)
	if _arg("mesure") != "":
		await _mesure()
		quit()
		return
	var plans := _arg("plans", "morts,reveil,betes,respawn,butin,dragon").split(",")
	print("DEBUT_SEQUENCE")
	if plans.has("morts"):
		await _plan_morts(etat)
	if plans.has("reveil"):
		await _plan_reveil(etat)
	if plans.has("betes"):
		await _plan_betes(etat)
	if plans.has("respawn"):
		await _plan_respawn(etat)
	if plans.has("butin"):
		await _plan_butin(etat)
	if plans.has("dragon"):
		_plan_dragon()
	print("FILM_PIXELFX_CREATURES ", "OK" if _ok else "ECHEC")
	quit()

# ------------------------------------------------------------------ plans

func _plan_morts(etat: String) -> void:
	var o := Vector3(0, m.hauteur(0, 0), 0)
	var cibles: Array[CharacterBody3D] = []
	var xs := [-0.4, 1.2, 2.8, 4.4]
	var types := ["guerrier", "squelette_guerrier", "guerrier", "guerrier"]
	for k in 4:
		var d := _draugr(types[k], xs[k], -2.0, false)
		d.rotation.y = 0.0
		cibles.append(d)
	_cam(_sol(2, -2), 5.5, 1.5, 2.0)
	_txt("Morts : draugr, squelette, feu, glace   -   " + etat)
	await _att(1.2)
	var a0 := int(PixelFx.stats()["crees"])
	_tue(cibles[0], "")
	await _att(1.0)
	_tue(cibles[1], "")
	await _att(1.0)
	_tue(cibles[2], "feu")
	await _att(1.0)
	_tue(cibles[3], "glace")
	await _att(0.6)
	if _test:
		_v(PixelFxCreatures.actif() == (_arg("sans-pixelfx") == ""), "interrupteur PixelFX respecté (actif=%s)" % PixelFxCreatures.actif())
	await _att(3.0)

func _plan_reveil(etat: String) -> void:
	_txt("Réveil du draugr   -   " + etat)
	var d := _draugr("guerrier", 0.0, -2.0, true)
	d.rotation.y = PI
	_cam(_sol(0, -2), 6.0, 1.3, 2.0)
	await _att(0.8)
	var n0 := int(PixelFx.stats()["actifs"])
	j.global_position = _sol(0, 5) + Vector3(0, 0.2, 0)   # à 7 m : sous REVEIL_DISTANCE (10 m), il se réveille
	await _att(0.5)
	await _att(3.2)
	_v(d.etat != d.DORT, "le draugr s'est réveillé (état %d)" % d.etat)
	j.global_position = _sol(60, 60) + Vector3(0, 1, 0)
	d.queue_free()

func _plan_betes(etat: String) -> void:
	_txt("Bêtes : souffle froid, poussière de course   -   " + etat)
	var bq := load("res://scripts/bete_quat.gd")
	var cerf: CharacterBody3D = m.creer_ennemi(bq, _sol(-1.5, -2.0), 0.0, {"espece": "cerf", "ident": "cerf_pfx"})
	var loup: CharacterBody3D = m.creer_ennemi(bq, _sol(3.0, -8.0), 0.0, {"espece": "loup", "ident": "loup_pfx"})
	_cam(_sol(1, -2), 6.0, 1.3, 2.0)
	j.global_position = _sol(-9, 3) + Vector3(0, 0.2, 0)   # le loup court sur le joueur, de la droite vers la gauche
	await _att(6.0)
	if _test:
		_v(cerf.has_meta("_pfxc") == PixelFxCreatures.actif(), "bête suivie par PixelFxCreatures.bete (actif=%s)" % PixelFxCreatures.actif())
	j.global_position = _sol(60, 60) + Vector3(0, 1, 0)
	cerf.queue_free()
	loup.queue_free()

func _plan_respawn(etat: String) -> void:
	_txt("Respawn du joueur   -   " + etat)
	var lieu := _sol(2, -2)
	_cam(lieu, 5.0, 1.4, 1.5)
	await _att(0.4)
	j.ressusciter(lieu, 0.0)
	var n := int(PixelFx.stats()["actifs"])
	await _att(0.5)
	if _test and PixelFxCreatures.actif():
		_v(int(PixelFx.stats()["actifs"]) > 0, "pilier de respawn en cours")
	await _att(2.2)
	j.global_position = _sol(60, 60) + Vector3(0, 1, 0)

func _plan_butin(etat: String) -> void:
	_txt("Butin : éclat à l'ouverture   -   " + etat)
	var d := _draugr("guerrier", 1.0, -2.0, false)
	j.global_position = _sol(0, 1)
	_cam(_sol(1, -2), 4.5, 1.3, 1.5)
	await _att(0.5)
	_tue(d, "", false)
	await _att(2.5)
	var b: Node3D = d.get("_butin")
	if b != null and is_instance_valid(b) and b.has_method("fouiller"):
		b.fouiller()
	await _att(2.5)
	j.global_position = _sol(60, 60) + Vector3(0, 1, 0)

func _plan_dragon() -> void:
	if _test:
		var avant := int(PixelFx.stats()["actifs"])
		var ok := PixelFxCreatures.poudre(_sol(0, 0), 60)
		_v(ok == PixelFxCreatures.actif(), "nuage du dragon : sprite si actif")

# ------------------------------------------------------------------ mesure

func _mesure() -> void:
	var bq := load("res://scripts/bete_quat.gd")
	var betes: Array = []
	for k in 2:
		betes.append(m.creer_ennemi(bq, _sol(-6 + k * 4, -2), 0.0, {"espece": "loup", "ident": "loup_m%d" % k}))
	_cam(_sol(0, 0), 8.0, 1.5)
	j.global_position = _sol(0, 6) + Vector3(0, 0.2, 0)
	await _att(2.0)
	var temps: Array[float] = []
	var t_fin := Time.get_ticks_msec() + 16000
	var vague := 0
	var n_img := 0
	var t0 := Time.get_ticks_usec()
	var prec := t0
	while Time.get_ticks_msec() < t_fin:
		if n_img % 120 == 0:
			for k in 8:
				var d := _draugr("guerrier" if k % 3 != 0 else "squelette_guerrier", -6.0 + k * 1.7, -4.0 - (k % 2) * 1.5, false)
				d.rotation.y = 0.0
				get_root().get_tree().create_timer(0.3 + 0.12 * k, true, false, true).timeout.connect(_tue.bind(d, "feu" if k == 2 else ("glace" if k == 5 else ""), true))
			vague += 1
		j.vie = j.vie_max
		await process_frame
		var t := Time.get_ticks_usec()
		temps.append(float(t - prec))
		prec = t
		n_img += 1
	temps.sort()
	var tot := 0.0
	for x in temps:
		tot += x
	var moy := tot / temps.size()
	var p1 := temps[int(temps.size() * 0.99) - 1]
	print("MESURE fps_moyen=%.1f p1_bas=%.1f images=%d vagues=%d pixelfx=%s" % [1e6 / moy, 1e6 / p1, n_img, vague, PixelFxCreatures.actif()])
