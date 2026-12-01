extends Node3D
## CHANTIER net/anims_attaques_distantes : l'OBSERVATEUR voit-il, en temps réel, les coups d'épée et les sorts de l'AUTRE joueur ?
## UNE instance (hôte ou invité), lancée deux fois par outils/test_anims_distantes.sh (headless) ; les deux jouent le même scénario en
## lockstep : phase 1 l'hôte agit et l'invité observe, phase 2 l'invité agit et l'hôte observe. Chaque phase mesure, sur l'AVATAR de
## l'autre (jamais sur son propre joueur) : bras / main qui bougent vraiment (os du squelette), état d'incantation répliqué, aura de paume,
## jet, rayon noir, orbe de télékinésie, projectile, traînée de lame. `--lag=<ms>` : lag simulé (outils/simulateur_reseau.gd).
## Imprime « TEST ok / ECHEC … » puis « TEST_ANIMS <role> OK|ECHEC ».
##   godot --path . res://outils/test_anims_distantes.tscn -- --role=hote|invite --port=24831 [--lag=120] [--captures=<dossier>]

const JOUEUR := preload("res://scripts/joueur.gd")
const MOI := {
	"hote": {"nom": "Eirik", "apparence": "homme", "pos": Vector3(0, 0, 0), "lacet": 0.0},
	"invite": {"nom": "Astrid", "apparence": "femme", "pos": Vector3(0, 0, -4.0), "lacet": PI},
}

var _role := "hote"
var _port := 24831
var _lag := 0
var _dossier := ""
var _ok := true
var _res: Node
var _joueur: CharacterBody3D
var _ac: AvatarsCoop
var _autre := 0
var _vus := {}
var _cam: Camera3D
var _capture := false          # rendu réel + --captures : images de l'observateur pour la planche
var _planches := {}            # "epee" / "feu" -> Array d'images (6 instants), pour la direction courante

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="):
			_role = a.substr(7)
		elif a.begins_with("--port="):
			_port = int(a.substr(7))
		elif a.begins_with("--sim-latence="):
			_lag = int(a.substr(14))   # lu par SimulateurReseau (les deux processus doivent le passer)
		elif a.begins_with("--captures="):
			_dossier = a.substr(11)
	if _dossier != "":
		DirAccess.make_dir_recursive_absolute(_dossier)
	_capture = _dossier != "" and DisplayServer.get_name() != "headless"
	_decor()
	_lancer.call_deferred()

func _verif(cond: bool, msg: String) -> void:
	print(("TEST ok     " if cond else "TEST ECHEC  ") + "[" + _role + "] " + msg)
	if not cond:
		_ok = false

func _attendre(cond: Callable, delai: float) -> bool:
	var t := 0.0
	while not cond.call() and t < delai:
		await get_tree().create_timer(0.05).timeout
		t += 0.05
	return cond.call()

func _barriere(nom: String, donnees: Variant = null) -> Variant:
	_res.envoyer_evenement("sync", nom, donnees)
	if not await _attendre(func() -> bool: return _vus.has(nom), 90.0):
		_verif(false, "barrière « %s » jamais atteinte" % nom)
		get_tree().quit(1)
		await get_tree().create_timer(5.0).timeout
	return _vus.get(nom)

func _decor() -> void:
	var sol := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 80)
	col.shape = box
	sol.add_child(col)
	sol.position = Vector3(0, -0.5, 0)
	add_child(sol)
	var mesh := MeshInstance3D.new()
	var plan := PlaneMesh.new()
	plan.size = Vector2(80, 80)
	mesh.mesh = plan
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.36, 0.38, 0.33)
	mesh.material_override = mat
	add_child(mesh)
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-50, 35, 0)
	add_child(soleil)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.52, 0.6, 0.68)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.72, 0.78)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	_cam = Camera3D.new()
	_cam.fov = 55.0
	add_child(_cam)

func _physics_process(_dt: float) -> void:
	if _joueur == null:
		return
	_joueur.velocity = Vector3(0, -1.0, 0)
	_joueur.move_and_slide()

func _av() -> CharacterBody3D:
	var a: AvatarDistant = _ac.avatars.get(_autre)
	return a.noeud if a != null and is_instance_valid(a.noeud) else null

# ------------------------------------------------------------------------------------------------ mesures (observateur)

## Position (repère de l'avatar) d'un os du corps de l'avatar.
func _os(av: CharacterBody3D, nom: String) -> Vector3:
	var sq: Skeleton3D = av.corps.modele.find_child("Skeleton3D", true, false)
	var i := sq.find_bone(nom)
	if i < 0:
		return Vector3.ZERO
	return av.global_transform.affine_inverse() * (sq.global_transform * sq.get_bone_global_pose(i)).origin

## Rotations des os du bras `m` (pose finale du squelette, modificateurs compris).
func _pose_bras(av: CharacterBody3D, m: String) -> Array:
	var sq: Skeleton3D = av.corps.modele.find_child("Skeleton3D", true, false)
	var suf := "_r" if m == "droite" else "_l"
	var res: Array = []
	for n in ["clavicle", "upperarm", "lowerarm", "hand"]:
		var i := sq.find_bone(n + suf)
		res.append(sq.get_bone_pose_rotation(i) if i >= 0 else Quaternion())
	return res

## Écart cumulé (degrés) entre deux poses du bras.
func _delta_bras(a: Array, b: Array) -> float:
	var tot := 0.0
	for k in a.size():
		tot += rad_to_deg((a[k] as Quaternion).angle_to(b[k]))
	return tot

func _amp_dbg(av: CharacterBody3D) -> float:
	return _pose_bras(av, "droite")[3].get_angle() * 57.3

func _nb_effets_paume(av: CharacterBody3D, m: String) -> int:
	var p: Node3D = av.corps.mains_tps.paume[m]
	return p.get_child_count() if p != null else 0

## Compte les nœuds du sous-arbre de l'avatar dont la classe / le nom contient `motif`.
func _compter(racine: Node, motif: String) -> int:
	var n := 0
	for c in racine.find_children("*", "", true, false):
		if String(c.name).findn(motif) >= 0 or (c.get_script() != null and String(c.get_script().get_global_name()).findn(motif) >= 0):
			n += 1
	return n

## Observe `duree` s l'avatar de l'autre ; renvoie les mesures.
func _observer(duree: float, mains_obs: Array) -> Dictionary:
	var r := {"pilote": false, "etats": {}, "os_min": {}, "os_max": {}, "effets_paume": 0, "jet": 0, "rayon": 0, "orbe": 0, "trainee": 0, "clips": {}, "projectiles": 0}
	var t0 := Time.get_ticks_msec()
	var av := _av()
	var frames: Array = []
	var t_evt := -1
	if _capture:
		var b := av.global_transform.basis
		_cam.global_position = av.global_position + (-b.z * 3.2) + (b.x * 1.3) + Vector3(0, 1.55, 0)
		_cam.look_at(av.global_position + Vector3(0, 1.15, 0))
		_cam.make_current()
		_joueur.visible = false   # mon propre joueur ne masque pas la prise de vue
	var ap0: Dictionary = EffetsMagie.appels.duplicate()
	while Time.get_ticks_msec() - t0 < int(duree * 1000.0):
		av = _av()
		if av == null:
			break
		if av.corps.coups_tps.pilote():
			r["pilote"] = true
		r["clips"][String(av.mains.anim.clip)] = true
		if OS.get_cmdline_user_args().has("--debug") and Engine.get_physics_frames() % 6 == 0:
			var cc: CorpsCoupsTps = av.corps.coups_tps
			print("  dbg t=%d clip=%s t=%.2f pilote=%s poids=%.2f ecart=%.1f" % [Time.get_ticks_msec() - t0, av.mains.anim.clip, av.mains.anim.t, cc.pilote(), cc.poids_geste(), _amp_dbg(av)])
		for m in ["gauche", "droite"]:
			var i: Incantation = av.mains.magie.inc[m]
			r["etats"][m + ":" + i.nom()] = true
			var pose := _pose_bras(av, m)
			if r["os_min"].has(m):
				r["os_max"][m] = float(r["os_max"][m]) + _delta_bras(r["os_min"][m + "_p"], pose)   # trajet cumulé (degrés)
			else:
				r["os_max"][m] = 0.0
			r["os_min"][m] = 0.0
			r["os_min"][m + "_p"] = pose
		var rn = av.mains.magie._runes["droite"]
		if rn != null and is_instance_valid(rn):
			r["runes"] = true
		var tl: TraineeLame = _ac.avatars[_autre].get("trainee")
		if tl != null:
			r["trainee"] = maxi(int(r["trainee"]), tl._ech.size())   # échantillons de ruban chez l'observateur (la traînée FPS des mains n'existe que chez le propriétaire)
		await get_tree().create_timer(0.016).timeout
		if _capture:
			var actif: bool = av.corps.coups_tps.pilote() and String(av.mains.anim.clip) != "repos"
			for mm in ["gauche", "droite"]:
				actif = actif or (av.mains.magie.inc[mm] as Incantation).etat != Incantation.REPOS
			if actif and t_evt < 0:
				t_evt = Time.get_ticks_msec()
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			img.resize(400, 225, Image.INTERPOLATE_BILINEAR)
			frames.append([Time.get_ticks_msec(), img])
	if _capture:
		_joueur.visible = true
	r["frames"] = frames
	r["t_evt"] = t_evt
	for k in ["aura_main", "jet", "rayon_noir", "projectile_visuel", "impact"]:
		r[k] = int(EffetsMagie.appels.get(k, 0)) - int(ap0.get(k, 0))
	r["effets_paume"] = int(r["aura_main"]) + (1 if r.get("runes", false) else 0)
	r["rayon"] = int(r["rayon_noir"])
	r["projectiles"] = int(r["projectile_visuel"])
	return r

## 6 images de `r["frames"]` aux instants `decalages` (s) après le début du geste (r["t_evt"]).
func _six_instants(r: Dictionary, decalages: Array) -> Array:
	var res: Array = []
	var frames: Array = r.get("frames", [])
	if frames.is_empty() or int(r.get("t_evt", -1)) < 0:
		return res
	for d: float in decalages:
		var cible := int(r["t_evt"]) + int(d * 1000.0)
		var best: Array = frames[0]
		for f: Array in frames:
			if absi(int(f[0]) - cible) < absi(int(best[0]) - cible):
				best = f
		res.append(best[1])
	return res

func _ecrire_planche(nom_fichier: String) -> void:
	if not _capture or _planches.is_empty():
		return
	var lignes: Array = []
	for k in ["epee", "feu"]:
		if _planches.has(k) and (_planches[k] as Array).size() == 6:
			lignes.append(_planches[k])
	if lignes.is_empty():
		return
	var planche := Image.create(6 * 400, lignes.size() * 225, false, Image.FORMAT_RGBA8)
	for y in lignes.size():
		for x in 6:
			planche.blit_rect(lignes[y][x], Rect2i(0, 0, 400, 225), Vector2i(x * 400, y * 225))
	var f := "%s/%s.png" % [_dossier, nom_fichier]
	print("CAPTURE ", f, " ", planche.get_size(), " ", error_string(planche.save_png(f)))

func _amplitude(r: Dictionary, m: String) -> float:
	return float(r["os_max"].get(m, 0.0))

# ------------------------------------------------------------------------------------------------ scénario

## Une phase : `acteur` joue `action` pendant que l'autre observe `duree` s ; `verifs` est appelée chez l'observateur avec les mesures.
func _phase(nom: String, acteur: String, duree: float, action: Callable, verifs: Callable, mains_obs := ["droite"]) -> void:
	await _barriere(nom + "_debut")
	var j_agit := _role == acteur
	if j_agit:
		action.call()
		if OS.get_cmdline_user_args().has("--debug") and nom.begins_with("epee"):
			var t1 := Time.get_ticks_msec()
			_joueur.basculer_vue(true)
			while Time.get_ticks_msec() - t1 < int(duree * 1000.0):
				if Engine.get_physics_frames() % 6 == 0:
					print("  ctl t=%d clip=%s pilote=%s ecart=%.1f" % [Time.get_ticks_msec() - t1, _joueur.mains.anim.clip, _joueur.corps.coups_tps.pilote(), _amp_dbg(_joueur)])
				await get_tree().create_timer(0.016).timeout
		await get_tree().create_timer(duree).timeout
		_arreter()
	else:
		var r: Dictionary = await _observer(duree, mains_obs)
		verifs.call(r)
	await get_tree().create_timer(0.6).timeout
	await _barriere(nom + "_fin")

func _arreter() -> void:
	var mg = _joueur.mains.magie
	mg.relacher("droite")
	mg.relacher("gauche")
	if mg.tk != null:
		pass

func _vide_les_mains() -> void:
	var eq: EquipementMains = _joueur.mains.magie.eq
	eq.equiper("gauche", "vide")
	eq.equiper("droite", "vide")

func _sort(main: String, id: String) -> void:
	var eq: EquipementMains = _joueur.mains.magie.eq
	var refus := eq.equiper(main, id)
	if refus != "":
		print("  (equiper %s -> %s refusé : %s)" % [main, id, refus])
	_joueur.mains.magie.inc[main].sort = eq.sort(main)

func _lancer() -> void:
	_res = get_node("/root/Reseau")
	_res.abonner("sync", func(_e: int, id: Variant, d: Variant) -> void: _vus[String(id)] = d if d != null else true)
	var moi: Dictionary = MOI[_role]
	_joueur = JOUEUR.new()
	_joueur.name = "Joueur"
	_joueur.position = moi["pos"]
	add_child(_joueur)
	_joueur.definir_apparence(moi["apparence"])
	_joueur.set_physics_process(false)
	_joueur.rotation.y = moi["lacet"]
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_cam.current = true
	if _role == "hote":
		_verif(_res.heberger(_port) == OK, "heberger() OK")
		print("HOTE_PRET")
		await _attendre(func() -> bool: return _res.joueurs().size() > 1, 240.0)
	else:
		_verif(_res.rejoindre("127.0.0.1", _port) == OK, "rejoindre() OK")
		await _attendre(func() -> bool: return _res.joueurs().size() > 1 and _res.mon_id() > 1, 90.0)
	_verif(_res.joueurs().size() == 2, "2 joueurs en ligne")
	_autre = 1 if _role != "hote" else int(_res.joueurs()[1])
	_ac = AvatarsCoop.installer(self, _joueur, moi["nom"])
	if _lag > 0:
		print("lag simulé : %d ms (RTT)" % _lag)
	var eq: EquipementMains = _joueur.mains.magie.eq
	eq.apprendre_tout()
	eq.equiper("droite", "epee")
	await _attendre(func() -> bool: return _av() != null, 20.0)
	_verif(_av() != null, "l'avatar de l'autre existe")
	await get_tree().create_timer(1.5).timeout
	await _barriere("connectes")

	for acteur in ["hote", "invite"]:
		var observe := "invite" if acteur == "hote" else "hote"
		var T := "(%s vu par %s)" % [acteur, observe]
		# ===== 1. coups d'épée =====
		await _phase("epee_" + acteur, acteur, 2.4, func() -> void:
			var seq := func() -> void:
				for k in 3:
					_joueur.mains.attaquer()
					await get_tree().create_timer(0.62).timeout
			seq.call(),
			func(r: Dictionary) -> void:
				_planches["epee"] = _six_instants(r, [0.0, 0.07, 0.14, 0.21, 0.28, 0.40])
				_verif(bool(r["pilote"]), "épée %s : le corps de l'avatar rejoue le coup" % T)
				var amp := _amplitude(r, "droite")
				_verif(amp > 60.0, "épée %s : la main droite de l'avatar bouge sur %.0f° cumulés (> 60°)" % [T, amp])
				_verif(int(r["trainee"]) > 0, "épée %s : traînée de lame chez l'observateur (%d échantillons)" % [T, int(r["trainee"])]))
		# ===== 2. sort de feu (projectile, incantation, charge, lancer) =====
		await _phase("feu_" + acteur, acteur, 2.6, func() -> void:
			_vide_les_mains()
			_sort("droite", "boule_feu")
			_joueur.mains.magie.appuyer("droite")
			get_tree().create_timer(1.2).timeout.connect(func() -> void: _joueur.mains.magie.relacher("droite")),
			func(r: Dictionary) -> void:
				_planches["feu"] = _six_instants(r, [0.10, 0.45, 0.85, 1.25, 1.45, 1.80])
				var avec_charge: bool = r["etats"].has("droite:incante") or r["etats"].has("droite:charge")
				_verif(avec_charge, "feu %s : incantation / charge répliquée (états vus : %s)" % [T, str(r["etats"].keys())])
				_verif(r["etats"].has("droite:recuperation"), "feu %s : lancer répliqué" % T)
				var amp := _amplitude(r, "droite")
				_verif(amp > 60.0, "feu %s : le bras droit de l'avatar bouge (%.0f° cumulés, > 60°)" % [T, amp])
				_verif(int(r["effets_paume"]) > 0, "feu %s : aura / flamme dans la paume (%d nœuds)" % [T, int(r["effets_paume"])])
				_verif(int(r["projectiles"]) > 0, "feu %s : boule de feu en vol chez l'observateur" % T))
		_vide_chez_acteur(acteur)
		if _role != acteur:
			_ecrire_planche("planche_%s_vu_par_%s" % [acteur, observe] + ("_avant" if OS.get_cmdline_user_args().has("--sans-anims-distantes") else ""))
		# ===== 3. jet de flammes (canalisé) =====
		await _phase("jet_" + acteur, acteur, 2.2, func() -> void:
			_sort("droite", "jet_flammes")
			_joueur.mains.magie.appuyer("droite"),
			func(r: Dictionary) -> void:
				_verif(r["etats"].has("droite:canalise"), "jet %s : canalisation répliquée" % T)
				_verif(int(r["jet"]) > 0, "jet %s : jet de flammes visible chez l'observateur (%d)" % [T, int(r["jet"])]))
		# ===== 4. rayon noir =====
		await _phase("noir_" + acteur, acteur, 2.2, func() -> void:
			_sort("droite", "rayon_noir")
			_joueur.mains.magie.appuyer("droite"),
			func(r: Dictionary) -> void:
				_verif(int(r["rayon"]) > 0, "rayon noir %s : rayon visible chez l'observateur (%d)" % [T, int(r["rayon"])]))
		# ===== 5. télékinésie =====
		await _phase("tk_" + acteur, acteur, 2.0, func() -> void:
			_sort("droite", "telekinesie")
			_joueur.mains.magie.appuyer("droite"),
			func(r: Dictionary) -> void:
				_verif(r["etats"].has("droite:canalise") or r["etats"].has("droite:incante"), "télékinésie %s : état de la main répliqué" % T)
				_verif(int(r["effets_paume"]) > 0, "télékinésie %s : orbe / aura dans la paume (%d)" % [T, int(r["effets_paume"])]))
		_vide_chez_acteur(acteur)
		if _role == acteur:
			_joueur.mains.magie.eq.equiper("droite", "epee")

	print("TEST_ANIMS %s %s" % [_role, "OK" if _ok else "ECHEC"])
	await get_tree().create_timer(1.0).timeout
	get_tree().quit(0 if _ok else 1)

func _vide_chez_acteur(acteur: String) -> void:
	if _role == acteur:
		_joueur.mains.magie.relacher("droite")
		_joueur.mains.magie.relacher("gauche")
