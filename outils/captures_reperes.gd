extends SceneTree
## Planche « vue joueur » des repères des alliés, dans le VRAI monde (foret_test.tscn, vrai HUD, vrais avatars) : hôte + invité en RENDU RÉEL,
## fenêtres HORS ÉCRAN (godot_slot.sh). Les deux placent leur joueur selon la phase et photographient SA vue (hote_<phase>.png, invite_<phase>.png).
##   godot --path . --script res://outils/captures_reperes.gd -- --nouvelle --role=hote|invite --port=N --sortie=<dossier> [--heure=12]
## Phases : proche (7 m), m50, m150, mur (mur de pierre posé pour l'occasion), cote (hors champ à droite), derriere, a_terre.
## Mode --bench : UN seul processus (sans réseau), 3 faux alliés autour du joueur ; mesure le coût du repère (µs / image) et les FPS
## repères activés / désactivés (BENCH ...).

const SCENE := preload("res://scenes/foret_test.tscn")
const BASE := Vector3(40, 0, 40)
# phase -> [position de l'invité relative à BASE (x, z), lacet de l'invité (null = vers l'hôte), l'invité tombe]
const PHASES := [
	["proche", Vector2(2, -7), null, false],
	["m50", Vector2(0, -50), null, false],
	["m150", Vector2(0, -150), null, false],
	["mur", Vector2(0, -28), null, false],
	["cote", Vector2(32, 0), null, false],
	["derriere", Vector2(0, 26), PI, false],
	["a_terre", Vector2(0, -22), null, true],
]

var _role := "hote"
var _port := 25977
var _sortie := ""
var _bench := false
var _film := ""           # dossier des images du film « à terre » (10 s, une image / 100 ms) ; vide : pas de film
var _solo := false          # planche en UN processus : l'allié est simulé (états injectés), sans réseau
var _R: Node
var _m: Node3D
var _j: CharacterBody3D
var _vus := {}
var _mur: StaticBody3D

func _init() -> void:
	_principal.call_deferred()

func _attendre(cond: Callable, delai: float) -> bool:
	var t := 0.0
	while not cond.call() and t < delai:
		await create_timer(0.1).timeout
		t += 0.1
	return cond.call()

func _principal() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="):
			_role = a.substr(7)
		elif a.begins_with("--port="):
			_port = int(a.substr(7))
		elif a.begins_with("--sortie="):
			_sortie = a.substr(9)
		elif a == "--bench":
			_bench = true
		elif a == "--solo":
			_solo = true
		elif a.begins_with("--film="):
			_film = a.substr(7)
	if _sortie != "":
		DirAccess.make_dir_recursive_absolute(_sortie)
	ReperesAllies.clignote_fixe = true   # planche : « à terre » photographié en phase claire
	_R = root.get_node("/root/Reseau")
	_R.nom_joueur = "Eirik" if _role == "hote" else "Astrid"
	if _bench or _solo:
		await _construire()
		if _solo:
			await _planche_solo()
		if _film != "":
			await _film_a_terre()
		if _bench:
			await _bench_cout()
		quit(0)
		return
	_R.abonner("rp_phase", func(_e: int, id: Variant, _d: Variant) -> void: _sur_phase(int(id)))
	_R.abonner("rp_fait", func(_e: int, id: Variant, _d: Variant) -> void: _vus[int(id)] = true)
	if _role == "hote":
		_R.heberger(_port)
		await _construire()
		print("HOTE_PRET")
		await _attendre(func() -> bool: return _R.joueurs().size() > 1, 900.0)
		await _attendre(func() -> bool: return _vus.has(98), 600.0)   # l'invité a fini de charger son monde
		await _attendre(func() -> bool: return _m.get_node_or_null("AvatarsCoop") != null and not _m.get_node("AvatarsCoop").avatars.is_empty(), 60.0)
		await create_timer(3.0).timeout
		for i in PHASES.size():
			_R.envoyer_evenement("rp_phase", i, null)
			await _sur_phase(i)
			await _attendre(func() -> bool: return _vus.has(100 + i), 120.0)
		_R.envoyer_evenement("rp_phase", 99, null)
		await create_timer(2.0).timeout
		print("CAPTURES_REPERES fin")
		quit(0)
	else:
		await _construire()   # d'abord le monde (14 s d'images bloquées : connecté, l'hôte nous croirait « muet » et nous déconnecterait)
		_R.rejoindre("127.0.0.1", _port)
		await _attendre(func() -> bool: return _R.joueurs().size() > 1 and _R.mon_id() > 1, 120.0)
		_m._installer_avatars_coop()   # le monde ne le fait qu'à sa construction, en ligne
		print("INVITE_PRET")
		_R.envoyer_evenement("rp_fait", 98, null)
		await _attendre(func() -> bool: return _vus.has(99), 900.0)
		quit(0)

func _construire() -> void:
	Jeu.chargement_etale = true
	paused = true
	_m = SCENE.instantiate()
	root.add_child(_m)
	await _attendre(func() -> bool: return _m.pret, 400.0)
	paused = false
	Jeu.chargement_etale = false
	_j = _m.joueur
	_j.vie_max = 1.0e6
	_j.vie = 1.0e6
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_m.hud.aide_t = 0.0   # le cartouche des touches (60 premières secondes) couvrirait le bord droit de l'écran
	_m.hud.aide_forcee = false
	await create_timer(2.0).timeout

func _poser(p: Vector2, lacet: float) -> void:
	_j.global_position = Vector3(BASE.x + p.x, _m.hauteur(BASE.x + p.x, BASE.z + p.y) + 0.6, BASE.z + p.y)
	_j.velocity = Vector3.ZERO
	_j.rotation.y = lacet
	_j.tete.rotation.x = 0.0

func _sur_phase(i: int) -> void:
	if _j == null:
		return
	if i == 99:
		_vus[99] = true
		return
	var ph: Array = PHASES[i]
	var nom: String = ph[0]
	var rel: Vector2 = ph[1]
	if nom == "mur":   # mur de pierre sur l'axe, à 11 m devant l'hôte
		_poser_mur(Vector2(0, -11))
	if _role == "hote":
		_poser(Vector2.ZERO, 0.0)
	else:
		var lac: float = float(ph[2]) if ph[2] != null else atan2(rel.x, rel.y)   # vers l'hôte : direction (-rel) -> lacet atan2(-dx, -dz) avec d = -rel
		_poser(rel, lac)
	await create_timer(2.0).timeout
	if ph[3] and _role == "invite":
		ATerre.de(_j).etats[1] = false
		ATerre.tomber(_j)
	await create_timer(3.5).timeout
	if _sortie != "":
		await _capturer("%s_%s" % [_role, nom])
	if ph[3] and _role == "invite":
		ATerre.de(_j)._releve()
		await create_timer(2.5).timeout
	if _mur != null:
		_mur.queue_free()
		_mur = null
	_R.envoyer_evenement("rp_fait", 100 + i, null)

func _poser_mur(p: Vector2) -> void:
	_mur = StaticBody3D.new()
	var x := BASE.x + p.x
	var z := BASE.z + p.y
	var y: float = _m.hauteur(x, z)
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(14, 7, 1.6)
	cs.shape = bx
	_mur.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = bx.size
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.42, 0.40, 0.37)
	mat.roughness = 1.0
	mi.material_override = mat
	_mur.add_child(mi)
	_m.add_child(_mur)
	_mur.global_position = Vector3(x, y + 2.8, z)

func _capturer(nom: String) -> void:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var f := "%s/%s.png" % [_sortie, nom]
	print("CAPTURE ", f, " ", img.get_size(), " ", error_string(img.save_png(f)))

# ------------------------------------------------------------------------------------------------ bench (un seul processus)

func _bench_cout() -> void:
	var ac: AvatarsCoop = _m.get_node_or_null("AvatarsCoop")
	if ac == null:
		ac = AvatarsCoop.installer(_m, _j, "Eirik")
	ac._sur_deconnecte(2)   # l'allié de la planche (--solo) part : le bench compte exactement 3 alliés
	var offs := [Vector2(8, -20), Vector2(-30, -45), Vector2(15, 60)]
	_poser(Vector2.ZERO, 0.0)
	await create_timer(1.5).timeout
	var pos := {}
	for k in 3:
		var id := 12 + k
		var a: AvatarDistant = ac.avatar(id)
		a.definir_nom(["Astrid", "Bjorn", "Sigrid"][k])
		pos[id] = Vector3(BASE.x + offs[k].x, _m.hauteur(BASE.x + offs[k].x, BASE.z + offs[k].y), BASE.z + offs[k].y)
	var hud: Control = _m.hud
	var rep: ReperesAllies = hud.get_node("ReperesAllies")
	for pass_i in 3:
		for actif in [true, false]:
			Jeu.regler("jeu", "reperes_allies", actif, false)
			rep.cout_us = 0
			rep.cout_rayons_us = 0
			rep.n_rayons = 0
			var n := 0
			var t0 := Time.get_ticks_usec()
			var dt_max := 0
			while n < 240:
				for id in pos:   # états frais à chaque image (l'interpolation lit en retard de 100 ms)
					(ac.avatars[id] as AvatarDistant).recevoir([pos[id], 0.0, 0.0, Vector3.ZERO, 0, 0, -1, 0.0])
				await process_frame
				n += 1
			var dt := (Time.get_ticks_usec() - t0) / 1.0e6
			print("BENCH repères=%s : %.1f FPS sur %d images ; coût repère %.1f µs/image (dont rayons %.1f µs, %d rayons) ; dessinés %d" % [actif, n / dt, n, rep.cout_us / float(n), rep.cout_rayons_us / float(n), rep.n_rayons, rep.dessines])

# ------------------------------------------------------------------------------------------------ planche en un seul processus

## Même planche, un seul monde chargé : l'allié « Astrid » est un vrai AvatarDistant dont on injecte l'état (20 Hz simulés par image).
## Le réseau est couvert à part par outils/test_reperes_allies.sh (2 Godot).
func _planche_solo() -> void:
	var ac: AvatarsCoop = _m.get_node_or_null("AvatarsCoop")
	if ac == null:
		ac = AvatarsCoop.installer(_m, _j, "Eirik")
	var a: AvatarDistant = ac.avatar(2)
	a.definir_nom("Astrid")
	for ph: Array in PHASES:
		var nom: String = ph[0]
		var rel: Vector2 = ph[1]
		if nom == "mur":
			_poser_mur(Vector2(0, -11))
		_poser(Vector2.ZERO, 0.0)
		var lac: float = float(ph[2]) if ph[2] != null else atan2(rel.x, rel.y)
		var pos := Vector3(BASE.x + rel.x, _m.hauteur(BASE.x + rel.x, BASE.z + rel.y), BASE.z + rel.y)
		var fl := AvatarDistant.F_A_TERRE if ph[3] else 0
		var t := 0.0
		while t < 5.0:   # laisse l'avatar se poser, le rayon d'occlusion et l'alpha se lisser
			a.recevoir([pos, lac, 0.0, Vector3.ZERO, fl | AvatarDistant.F_SOL, 0, -1, 0.0])
			await create_timer(0.05).timeout
			t += 0.05
		await _capturer("solo_%s" % nom)
		if _mur != null:
			_mur.queue_free()
			_mur = null

## Film du clignotement « à terre » : 100 images à 100 ms d'intervalle (10 s), phase de clignotement libre (pas figée). Assemblé par ffmpeg.
func _film_a_terre() -> void:
	ReperesAllies.clignote_fixe = false
	DirAccess.make_dir_recursive_absolute(_film)
	var ac: AvatarsCoop = _m.get_node_or_null("AvatarsCoop")
	if ac == null:
		ac = AvatarsCoop.installer(_m, _j, "Eirik")
	var a: AvatarDistant = ac.avatar(2)
	a.definir_nom("Astrid")
	_poser(Vector2.ZERO, 0.0)
	var pos := Vector3(BASE.x + 2, _m.hauteur(BASE.x + 2, BASE.z - 18), BASE.z - 18)
	var t := 0.0
	while t < 3.0:
		a.recevoir([pos, PI, 0.0, Vector3.ZERO, AvatarDistant.F_A_TERRE | AvatarDistant.F_SOL, 0, -1, 0.0])
		await create_timer(0.05).timeout
		t += 0.05
	for i in 100:
		var t0 := Time.get_ticks_msec()
		a.recevoir([pos, PI, 0.0, Vector3.ZERO, AvatarDistant.F_A_TERRE | AvatarDistant.F_SOL, 0, -1, 0.0])
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png("%s/%04d.png" % [_film, i])
		var reste := 100 - (Time.get_ticks_msec() - t0)
		if reste > 0:
			await create_timer(reste / 1000.0).timeout
	print("FILM ", _film)
