extends SceneTree
## FILM / PLANCHE / MESURE des FEUX PixelFX (fx/feux_pixel, scripts/fx/pixel_fx_feux.gd) dans la VRAIE foret_test :
##   plans : camp_jour, camp_nuit, village_brasero (nuit), torche_main (1re personne, nuit, arrêt puis marche), bougies (intérieur, nuit), torche_murale et crypte (brasero).
## FILM (hors écran, godot_slot.sh) : AVANT = --sans-pixelfx-feux, APRES = défaut ; les deux films sont assemblés côte à côte par ffmpeg (hstack).
##   godot --path . --write-movie f.avi --fixed-fps 30 --resolution 1280x720 --script res://outils/film_feux_pixel.gd -- --nouvelle --paisible --sans-gardes
##         [--plans=camp_jour,...] [--images=<dossier>] [--sans-pixelfx-feux] [--duree=6]
## MESURE FPS : --mesure[=passes] (sans --write-movie, avec --disable-vsync) : village de nuit, 25 s par état, « MESURE etat=... fps=... », A/B alternés.
##   -- --mesure=3 (AVANT / APRES alternés dans la même séance : la charge du PC ne fausse pas l'écart)
##   -- --mesure=5 --lieu=halle|crypte|village [--contre=rien] : avec --contre=rien, « avant » = AUCUNE flamme (anciennes masquées, aucun sprite : coût total des feux PixelFX)

const SCENE := preload("res://scenes/foret_test.tscn")
var m: Node3D
var j: CharacterBody3D
var cam: Camera3D
var etiq: Label
var _images := ""
var _duree := 6.0
var _apres := true

func _init() -> void:
	_go.call_deferred()

func _arg(nom: String, defaut := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + nom + "="):
			return a.substr(nom.length() + 3)
		if a == "--" + nom:
			return "1"
	return defaut

func _att(sec: float) -> void:
	for i in maxi(1, roundi(sec * 30.0)):
		await process_frame

func _heure(h: float) -> void:
	m.cycle.process_mode = Node.PROCESS_MODE_DISABLED
	m.cycle.heure = h
	m.cycle._process(0.0)
	var vie: Variant = m.get("vie")
	if vie != null:
		vie._heure_prec = -1.0
		vie.tick()

func _snap(nom: String) -> void:
	if _images == "":
		return
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(_images.path_join("%s_%s.png" % [nom, "apres" if _apres else "avant"]))

func _txt(t: String) -> void:
	etiq.text = ("APRES  " if _apres else "AVANT  ") + t

## Caméra fixe à `d` m de `c` (azimut `az` rad), `h` m au-dessus, regard sur c + (0, 0.5, 0). Dégage la vue (le premier azimut libre).
func _cam(c: Vector3, d: float, h: float, az: float) -> void:
	var espace := m.get_world_3d().direct_space_state
	var meilleur := az
	for k in 12:
		var a := az + float(k) * 0.5236 * (1.0 if k % 2 == 0 else -1.0) * ceilf(float(k) / 2.0) / 6.0
		var dep := c + Vector3(0, 1.0, 0)
		var fin := c + Vector3(sin(a) * d, h, cos(a) * d)
		var q := PhysicsRayQueryParameters3D.create(dep, fin)
		if espace.intersect_ray(q).is_empty():
			meilleur = a
			break
	cam.global_position = c + Vector3(sin(meilleur) * d, h, cos(meilleur) * d)
	cam.look_at(c + Vector3(0, 0.5, 0), Vector3.UP)
	cam.make_current()

func _sources(type: String, filtre: Callable = Callable()) -> Array:
	var r: Array = []
	for s in PixelFxFeux._sources:
		if s.type == type and is_instance_valid(s.parent) and s.parent.is_inside_tree():
			var p: Vector3 = s.parent.global_transform * s.local
			if not filtre.is_valid() or filtre.call(s, p):
				r.append([s, p])
	return r

func _go() -> void:
	_images = _arg("images")
	if _images != "":
		DirAccess.make_dir_recursive_absolute(_images)
	_duree = float(_arg("duree", "6"))
	_apres = PixelFxFeux.actif() and FeuBuches.actif      # fx/feux_buches : AVANT = --feu-buches-ancien (bûches Quaternius)
	m = SCENE.instantiate()
	root.add_child(m)
	current_scene = m
	var t0 := Time.get_ticks_msec()
	while m.get("pret") != true and Time.get_ticks_msec() - t0 < 120000:
		await process_frame
	while not m.village.prets and Time.get_ticks_msec() - t0 < 150000:
		await process_frame
	var tt := Time.get_ticks_msec()
	while not m.tertre._donjon_pret() and Time.get_ticks_msec() - tt < 60000:
		await process_frame
	for i in 150:
		await process_frame
	j = m.joueur
	j.vie = 1.0e6
	for n in ["hud", "calque", "dialogue"]:
		var h: Variant = m.get(n)
		if h is CanvasItem:
			(h as CanvasItem).visible = false
	var ips := root.get_node_or_null("CompteurIps")
	if ips != null:
		ips.set_process(false)
		if _arg("sans-hud") != "":      # fx/feux_buches : film propre (ni compteur ni étiquette)
			ips.set("visible", false)
			for c in ips.find_children("*", "CanvasItem", true, false):
				(c as CanvasItem).visible = false
	cam = Camera3D.new()
	cam.fov = 60.0
	cam.near = 0.05
	cam.far = 300.0
	m.add_child(cam)
	var cl := CanvasLayer.new()
	cl.layer = 100
	etiq = Label.new()
	etiq.position = Vector2(14, 8)
	etiq.add_theme_font_size_override("font_size", 22)
	etiq.add_theme_color_override("font_outline_color", Color.BLACK)
	etiq.add_theme_constant_override("outline_size", 6)
	cl.add_child(etiq)
	cl.visible = _arg("sans-hud") == ""
	root.add_child(cl)
	j.set_process(false)           # plans à caméra fixe : le joueur ne reprend pas la caméra (plan torche_main : rallumé)
	j.set_physics_process(false)
	print("ETAT feux PixelFX = ", "ACTIF" if _apres else "COUPE", "  sources=", PixelFxFeux.stats())
	if _arg("mesure") != "":
		await _mesure(int(_arg("mesure", "3")))
		quit()
		return
	var plans := _arg("plans", "camp_jour,camp_nuit,village_brasero,torche_main,bougies,torche_murale,crypte").split(",")
	print("DEBUT_SEQUENCE")
	for p in plans:
		await call("_plan_" + p)
		print("PLAN ", p, " ", PixelFxFeux.stats())
	print("FILM_FEUX OK")
	quit()

# ------------------------------------------------------------------ plans

func _plan_camp(jour: bool) -> void:
	_heure(12.0 if jour else 23.0)
	var c := Vector3(0, m.hauteur(0, 0) + 0.1, 0)
	j.global_position = c + Vector3(30, 0, 30)
	_txt("Feu de camp, " + ("jour" if jour else "nuit"))
	for k in int(_duree * 30):
		var f := float(k) / (_duree * 30.0)
		_cam(c, lerpf(7.5, 3.2, f), 1.7, 0.9 + f * 0.6)
		await process_frame
		if k == int(_duree * 15):
			await _snap("camp_jour" if jour else "camp_nuit")

func _plan_camp_jour() -> void:
	await _plan_camp(true)

func _plan_camp_nuit() -> void:
	await _plan_camp(false)

## fx/feux_v2 : approche du feu de camp de 15 m à 2 m (un œil de joueur), de nuit : la flamme garde la même taille en mètres.
func _plan_approche() -> void:
	_heure(23.0)
	var c := Vector3(0, m.hauteur(0, 0) + 0.1, 0)
	j.global_position = c + Vector3(30, 0, 30)
	_txt("Approche du feu de camp, 15 m -> 2 m")
	var az := _azimut_oeil(c + Vector3(0, 0.6, 0), 15.0)   # dégagé dès 15 m (un sapin masquait le début)
	if is_nan(az):
		az = _azimut_oeil(c + Vector3(0, 0.6, 0), 8.0)
	if is_nan(az):
		az = 0.9
	if _arg("az") != "":      # fx/feux_buches : azimut imposé (degrés)
		az = deg_to_rad(float(_arg("az")))
	for k in int(_duree * 30):
		var f := float(k) / (_duree * 30.0)
		var d := lerpf(15.0, 2.0, f)
		cam.global_position = _oeil(c, az, d)
		cam.look_at(c + Vector3(0, 0.9, 0), Vector3.UP)
		cam.make_current()
		await process_frame
		if k == int(_duree * 15):
			await _snap("approche")

## fx/feux_v2 : planche de contrôle « vue joueur » du feu de camp : œil à 1,65 m, à 2, 5 et 12 m, de face (azimut libre) et de biais (+55°),
## de nuit ; chaque vue avec la flamme puis SANS sprite (le bois seul, pour juger si la flamme épouse le tas). Images : <images>/vue_<d>m_<face|biais>_<avec|bois>.png
func _plan_vues() -> void:
	var hv := float(_arg("heure", "23"))      # fx/feux_buches : --heure=12 pour la planche de jour (images suffixées _jour)
	var sfx := "_jour" if hv > 7.0 and hv < 18.0 else ""
	_heure(hv)
	var c := Vector3(0, m.hauteur(0, 0) + 0.1, 0)
	j.global_position = c + Vector3(30, 0, 30)
	var az := _azimut_oeil(c + Vector3(0, 0.6, 0), 8.0)
	if is_nan(az):
		az = 0.9
	for i in 30:
		await process_frame
	for d: float in [2.0, 5.0, 12.0]:
		var azd := _azimut_oeil(c + Vector3(0, 0.6, 0), d)
		if is_nan(azd):
			azd = az
		if _arg("az") != "":      # fx/feux_buches : azimut imposé (degrés) : les branches des sapins n'ont pas de collision
			azd = deg_to_rad(float(_arg("az")))
		print("  vue %d m : azimut %.0f deg" % [int(d), rad_to_deg(azd)])
		for cote: String in ["face", "biais"]:
			var a := azd
			if cote == "biais":
				for dec: float in [0.96, -0.96, 0.7, -0.7, 1.25, -1.25]:
					if _oeil_libre(c + Vector3(0, 0.6, 0), azd + dec, d):
						a = azd + dec
						break
			cam.global_position = _oeil(c, a, d)
			cam.look_at(c + Vector3(0, 0.55 if d < 3.0 else 0.8, 0), Vector3.UP)
			cam.make_current()
			_txt("Feu de camp %d m, %s" % [int(d), cote])
			for i in 12:
				await process_frame
			await _snap("vue_%02dm_%s_avec%s" % [int(d), cote, sfx])
			var caches: Array = []
			for fx: PixelFx in root.find_children("*", "PixelFx", true, false):
				if fx.visible and fx.en_cours():
					fx.visible = false
					caches.append(fx)
			await process_frame
			await _snap("vue_%02dm_%s_bois%s" % [int(d), cote, sfx])
			for fx in caches:
				if is_instance_valid(fx):
					fx.visible = true

## Salle de la halle (jour) : bougies et braseros de l'intérieur.
func _plan_halle() -> void:
	_heure(12.0)
	var ip0: Interieur = m.village.interieur("halle")
	if not ip0.construit:
		m.village.construire_interieur_maintenant(ip0)
	for i in 30:
		await process_frame
	var l := _sources("bougie", func(s, _p) -> bool: return ip0.is_ancestor_of(s.parent))
	l.append_array(_sources("brasero", func(s, _p) -> bool: return ip0.is_ancestor_of(s.parent)))
	l.append_array(_sources("torche", func(s, _p) -> bool: return ip0.is_ancestor_of(s.parent)))
	if l.is_empty():
		print("PAS de flamme dans la halle")
		return
	var p: Vector3 = l[0][1]
	j.global_position = p + Vector3(0, 0.1, 1.0)
	j.mains.visible = false
	ip0.basculer(true, false)
	for i in 60:
		await process_frame
	_txt("Halle, jour")
	for k in int(_duree * 30):
		var f := float(k) / (_duree * 30.0)
		_cam(p - Vector3(0, 0.5, 0), lerpf(5.0, 2.6, f), 1.0, 0.4 + f * 0.8)
		await process_frame
		if k == int(_duree * 15):
			await _snap("halle")

## Vrai si, à `d` m de `c` et `h` m plus haut, un azimut dégagé existe (la caméra ne voit pas l'intérieur d'un toit).
func _azimut_libre(c: Vector3, d: float, h: float) -> float:
	var espace := m.get_world_3d().direct_space_state
	for k in 16:
		var a := float(k) * TAU / 16.0
		var fin := c + Vector3(sin(a) * d, h, cos(a) * d)
		var q := PhysicsRayQueryParameters3D.create(c + Vector3(0, 0.2, 0), fin)
		if espace.intersect_ray(q).is_empty():
			return a
	return NAN

## L'œil d'un joueur (1,65 m au-dessus du terrain) à `d` m de `c` selon l'azimut `a`.
func _oeil(c: Vector3, a: float, d: float) -> Vector3:
	var x := c.x + sin(a) * d
	var z := c.z + cos(a) * d
	return Vector3(x, m.hauteur(x, z) + 1.65, z)

func _oeil_libre(c: Vector3, a: float, d: float) -> bool:
	var espace := m.get_world_3d().direct_space_state
	var oeil := _oeil(c, a, d)
	for dec: float in [-0.8, 0.0, 0.8]:
		var cote := Vector3(cos(a), 0, -sin(a)) * dec
		if not espace.intersect_ray(PhysicsRayQueryParameters3D.create(oeil + cote, c + cote * 0.2)).is_empty():
			return false
	return true

## Premier azimut où l'œil voit la flamme sans rien devant (collisions) et ne touche rien (3 rayons de côté).
func _azimut_oeil(c: Vector3, d: float) -> float:
	var espace := m.get_world_3d().direct_space_state
	for k in 24:
		var a := float(k) * TAU / 24.0
		var oeil := _oeil(c, a, d)
		var libre := true
		for dec: float in [-0.8, 0.0, 0.8]:
			var cote := Vector3(cos(a), 0, -sin(a)) * dec
			var q := PhysicsRayQueryParameters3D.create(oeil + cote, c + cote * 0.2)
			if not espace.intersect_ray(q).is_empty():
				libre = false
				break
		if libre:
			return a
	return NAN

## Brasier de la rue du village, de nuit (vu d'un œil de joueur, l'azimut est choisi par rayons) : flamme, braises, lumière sur les pavés.
func _plan_village_brasero() -> void:
	_heure(22.5)
	var v: Vector3 = m.VILLAGE
	var l := _sources("brasero", func(s, p: Vector3) -> bool: return not (s.parent is MultiMeshInstance3D) and p.distance_to(Vector3(v.x, p.y, v.z)) < 60.0)
	l.sort_custom(func(a, b) -> bool: return (a[1] as Vector3).distance_to(v) < (b[1] as Vector3).distance_to(v))
	print("  brasiers de la rue : ", l.size())
	var p := Vector3.ZERO
	var az := NAN
	for e in l:
		p = e[1]
		az = _azimut_oeil(p, 6.0)
		if is_nan(az):
			az = _azimut_libre(p, 6.0, 1.2)   # repli : un seul rayon
		if not is_nan(az):
			break
	if is_nan(az):
		print("PAS de brasier dégagé au village")
		return
	j.global_position = p + Vector3(20, 0, 20)
	for i in 30:
		await process_frame
	_txt("Brasier de la rue, village de nuit")
	for k in int(_duree * 30):
		var f := float(k) / (_duree * 30.0)
		cam.global_position = _oeil(p, az + f * 0.4, lerpf(6.0, 3.6, f)) + Vector3(0, -0.3, 0)
		cam.look_at(p + Vector3(0, 0.2, 0), Vector3.UP)
		cam.make_current()
		await process_frame
		if k == int(_duree * 15):
			await _snap("village_brasero")

func _plan_torche_main() -> void:
	_heure(23.0)
	var c := Vector3(0, m.hauteur(0, 0), 0)
	var ou := c + Vector3(-9.0, 0, 5.0)
	j.global_position = Vector3(ou.x, m.hauteur(ou.x, ou.z) + 0.1, ou.z)
	j.rotation.y = atan2(-(0.0 - ou.x), -(0.0 - ou.z)) + PI   # regard vers le camp (-Z local)
	j.rotation.y = atan2(ou.x - c.x, ou.z - c.z)
	j.tete.rotation.x = -0.12
	j.set_process(true)
	j.set_physics_process(true)
	j.mains.visible = true
	j.mains.torche_sortie = true
	j.camera.make_current()
	for i in 60:
		await process_frame
	_txt("Torche en main, 1re personne")
	var n := int(_duree * 30)
	for k in n:
		var f := float(k) / float(n)
		Input.action_release("course")
		if f > 0.3 and f < 0.75:
			Input.action_press("avant")
		else:
			Input.action_release("avant")
		if f > 0.75:
			j.rotate_y(-0.012)
		await physics_frame
		if k == n / 4:
			await _snap("torche_main")
	Input.action_release("avant")
	j.mains.torche_sortie = false
	j.mains.visible = false
	j.set_process(false)
	j.set_physics_process(false)
	cam.make_current()

func _plan_bougies() -> void:
	_heure(22.0)
	var meilleur = null
	var mn := 0
	for id in ["sigrun", "halle", "h2", "chasseurs"]:   # intérieurs bâtis à la demande : on les construit ici (fil principal)
		var ip0: Interieur = m.village.interieur(id)
		if ip0 != null and not ip0.construit:
			m.village.construire_interieur_maintenant(ip0)
	for i in 30:
		await process_frame
	for ip in m.village.interieurs:
		var tous := PixelFxFeux._sources.filter(func(s) -> bool: return is_instance_valid(s.parent) and ip.is_ancestor_of(s.parent))
		if not tous.is_empty():
			print("  interieur ", ip.id, " sources=", tous.size(), " types=", tous.map(func(s) -> String: return s.type))
		var l := _sources("bougie", func(s, _p) -> bool: return ip.is_ancestor_of(s.parent))
		if l.size() > mn:
			mn = l.size()
			meilleur = [ip, l]
	if meilleur == null:
		print("PAS de bougie en intérieur")
		return
	var ip: Interieur = meilleur[0]
	var l: Array = meilleur[1]
	print("  intérieur ", ip.id, " : ", l.size(), " bougies")
	var p: Vector3 = l[0][1]
	j.global_position = p + Vector3(0, 0.1, 1.0)
	j.mains.visible = false
	ip.basculer(true, false)
	for i in 60:
		await process_frame
	_txt("Bougies en intérieur, nuit")
	for k in int(_duree * 30):
		var f := float(k) / (_duree * 30.0)
		_cam(p - Vector3(0, 0.1, 0), lerpf(2.2, 1.0, f), 0.35, 0.4 + f * 0.7)
		await process_frame
		if k == int(_duree * 15):
			await _snap("bougies")
			if _arg("diag") != "":
				for s in PixelFxFeux._sources:
					if s.fx != null and is_instance_valid(s.fx) and s.fx.cle == s.id and s.fx.en_cours():
						print("  DIAG ", s.type, " ratio=%.2f d=%.2f" % [s.ratio, sqrt(s.d2)], " parent=", s.parent.name, " local=", s.local)

var _dans_crypte := false

func _entrer_crypte() -> void:
	if _dans_crypte:
		return
	_dans_crypte = true
	m.tertre._basculer(true)
	m._sous_terre(true)
	for i in 60:
		await process_frame

## Torche murale (applique) de la crypte, de près puis qui s'éloigne.
func _plan_torche_murale() -> void:
	await _entrer_crypte()
	var cr: Node3D = m.tertre.crypte
	var l := _sources("torche", func(s, _p) -> bool: return cr.is_ancestor_of(s.parent))
	print("  crypte : ", l.size(), " torches murales")
	for e in l:
		var p: Vector3 = e[1]
		var az := _azimut_libre(p, 3.2, 0.1)
		if is_nan(az):
			continue
		j.global_position = p + Vector3(0, -1.2, 3.0)
		for i in 40:
			await process_frame
		_txt("Torche murale (crypte)")
		for k in int(_duree * 30):
			var f := float(k) / (_duree * 30.0)
			var d := lerpf(4.0, 2.2, f)
			cam.global_position = p + Vector3(sin(az + f * 0.4) * d, 0.0, cos(az + f * 0.4) * d)
			cam.look_at(p + Vector3(0, 0.1, 0), Vector3.UP)
			cam.make_current()
			await process_frame
			if k == int(_duree * 15):
				await _snap("torche_murale")
		return
	print("PAS de torche murale dégagée dans la crypte")

func _plan_crypte() -> void:
	await _entrer_crypte()
	var cr: Node3D = m.tertre.crypte
	var b := _sources("brasero", func(s, _p) -> bool: return cr.is_ancestor_of(s.parent))
	print("  crypte : ", b.size(), " braseros")
	if b.is_empty():
		print("PAS de brasero dans la crypte")
		return
	var p: Vector3 = b[0][1]
	j.global_position = p + Vector3(0, -1.2, 3.5)
	for i in 40:
		await process_frame
	_txt("Brasero (crypte)")
	for k in int(_duree * 30):
		var f := float(k) / (_duree * 30.0)
		_cam(p - Vector3(0, 0.6, 0), lerpf(5.0, 2.6, f), 0.6, 0.2 + f * 0.8)
		await process_frame
		if k == int(_duree * 15):
			await _snap("crypte")

# ------------------------------------------------------------------ mesure FPS (village de nuit)

var _seg := 8000

func _mesure(passes: int) -> void:
	_seg = int(_arg("seg", "8000"))
	RenderingServer.viewport_set_measure_render_time(root.get_viewport().get_viewport_rid(), true)
	var lieu := _arg("lieu", "village")   # village (nuit) | crypte | halle (jour, intérieur)
	_heure(12.0 if lieu == "halle" else 23.0)
	var v: Vector3 = m.VILLAGE
	var p := Vector3(v.x - 6.0, m.hauteur(v.x - 6.0, v.z + 8.0) + 0.1, v.z + 8.0)
	j.global_position = p
	j.rotation.y = 0.0
	j.tete.rotation.x = -0.05
	if lieu == "crypte":
		await _entrer_crypte()
		var cr: Node3D = m.tertre.crypte
		var l := _sources("brasero", func(s, _p) -> bool: return cr.is_ancestor_of(s.parent))
		l.append_array(_sources("torche", func(s, _p) -> bool: return cr.is_ancestor_of(s.parent)))
		var c := Vector3.ZERO
		for e in l:
			c += e[1]
		c /= maxf(1.0, float(l.size()))
		j.global_position = c + Vector3(0, -1.2, 0.0)
		print("MESURE_LIEU crypte sources=", l.size())
	elif lieu == "halle":
		var ip0: Interieur = m.village.interieur("halle")
		if not ip0.construit:
			m.village.construire_interieur_maintenant(ip0)
		for i in 30:
			await process_frame
		var l := _sources("bougie", func(s, _p) -> bool: return ip0.is_ancestor_of(s.parent))
		l.append_array(_sources("torche", func(s, _p) -> bool: return ip0.is_ancestor_of(s.parent)))
		l.append_array(_sources("brasero", func(s, _p) -> bool: return ip0.is_ancestor_of(s.parent)))
		var c := Vector3.ZERO
		for e in l:
			c += e[1]
		c /= maxf(1.0, float(l.size()))
		j.global_position = c + Vector3(0, -1.0, 0)
		ip0.basculer(true, false)
		print("MESURE_LIEU halle sources=", l.size())
	j.camera.make_current()
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for i in 120:
		await process_frame
	var res := {"avant": [], "apres": []}
	var etat := ["apres", "avant"]
	for passe in passes:
		for e: String in etat:
			PixelFxFeux._coupe = 0 if e == "apres" or _arg("contre") == "rien" else 1   # interrupteur des feux seuls (rien n'est écrit dans les réglages du joueur)
			PixelFxFeux.sans_sprites = e == "avant" and _arg("contre") == "rien"     # --contre=rien : « avant » = AUCUNE flamme (ni sprite ni ancienne)
			for i in 90:
				await process_frame
			var dts: Array = []
			var gpu := 0.0
			var cpu := 0.0
			var ng := 0
			var tdebut := Time.get_ticks_msec()
			var sprites := 0
			while Time.get_ticks_msec() - tdebut < _seg:
				var t1 := Time.get_ticks_usec()
				j.rotate_y(0.004)            # le regard balaie le village (torches, camp, fenêtres)
				await process_frame
				dts.append(float(Time.get_ticks_usec() - t1) / 1.0e6)
				var vpid := root.get_viewport().get_viewport_rid()
				gpu += RenderingServer.viewport_get_measured_render_time_gpu(vpid)
				cpu += RenderingServer.viewport_get_measured_render_time_cpu(vpid)
				ng += 1
				sprites = int(PixelFxFeux.stats()["sprites"])
			var s := 0.0
			for d in dts:
				s += float(d)
			var fps := float(dts.size()) / s
			dts.sort()
			var bas := dts.slice(int(dts.size() * 0.99))
			var sb := 0.0
			for d in bas:
				sb += float(d)
			(res[e] as Array).append(fps)
			print("MESURE passe=%d etat=%s fps=%.1f p1_bas=%.1f images=%d sprites=%d sources=%d gpu_ms=%.2f rendu_cpu_ms=%.2f" % [passe + 1, e, fps, float(bas.size()) / maxf(sb, 0.0001), dts.size(), sprites, int(PixelFxFeux.stats()["sources"]), gpu / maxf(ng, 1), cpu / maxf(ng, 1)])
		etat.reverse()
	for e: String in ["avant", "apres"]:
		var a: Array = res[e]
		var moy := 0.0
		for q in range(1, a.size()):
			moy += float(a[q])
		print("MESURE_MOYENNE etat=%s fps=%.1f (sans la 1re passe)" % [e, moy / float(maxi(a.size() - 1, 1))])
	var ma := 0.0
	var mb := 0.0
	for q in range(1, (res["avant"] as Array).size()):
		ma += float(res["avant"][q])
		mb += float(res["apres"][q])
	ma /= float(maxi((res["avant"] as Array).size() - 1, 1))
	mb /= float(maxi((res["apres"] as Array).size() - 1, 1))
	print("MESURE_ECART apres_vs_avant=%.1f %%" % ((mb / ma - 1.0) * 100.0))
