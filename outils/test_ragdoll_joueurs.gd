extends Node3D
## Chantier net/ragdoll_joueurs : un joueur PROJETÉ par un autre subit le RAGDOLL (comme les ennemis), répliqué, puis se relève et reprend la main.
## UNE instance (hôte ou invité), lancée deux fois par outils/test_ragdoll_joueurs.sh (headless) :
##   godot --headless --path . res://outils/test_ragdoll_joueurs.tscn -- --role=hote|invite --port=24xxx [--sans-ragdoll-joueur] [--film=<dossier>]
## Tours (lockstep, barrières) : 1) l'hôte PROJETTE l'invité, 2) l'invité PROJETTE l'hôte, 3) l'hôte SOULÈVE l'invité (lévitation) puis le LÂCHE,
## 4) mort pendant une saisie puis réapparition (tenu / en_vol remis à zéro, contrôles rendus), chez chacun.
## Vérifié chez la VICTIME : ragdoll en vol, capsule = bassin, contrôles coupés, vue 3e personne, dégâts jamais mortels, relevé, contrôle rendu (marche).
## Vérifié chez l'OBSERVATEUR : ragdoll répliqué sur l'avatar (écart du bassin avec celui de la victime), même relevé, avatar debout au bon endroit.
## Avec --film=<dossier> (rendu réel, hors écran) : captures PNG régulières de la vue de CETTE instance (victime : sa caméra ; lanceur : caméra sur l'avatar).
## Imprime « TEST ok / ECHEC … » puis « TEST_RAGDOLL <role> OK|ECHEC ».

const JOUEUR := preload("res://scripts/joueur.gd")
const POS := {"hote": Vector3(0, 0.1, 0), "invite": Vector3(0, 0.1, -6)}

var _role := "hote"
var _port := 24821
var _film := ""
var _lag_ms := 0
var _ok := true
var _res: Node
var _j: CharacterBody3D
var _ac: AvatarsCoop
var _autre := 0
var _vus := {}
var _pel_recu := Vector3.ZERO
var _pel_ok := false
var _hist := []        # [t, bassin de la victime] reçus (comparaison avec 100 ms de retard : le délai d'interpolation des avatars)
var _tete_ref := 1.0   # hauteur de tête debout de CE joueur, mesurée avant toute projection
var _cam: Camera3D
var _n_img := 0
var _film_actif := false

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="):
			_role = a.substr(7)
		elif a.begins_with("--port="):
			_port = int(a.substr(7))
		elif a.begins_with("--film="):
			_film = a.substr(7)
	if _film != "":
		DirAccess.make_dir_recursive_absolute(_film)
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

func _pause(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _barriere(nom: String) -> void:
	_res.envoyer_evenement("sync", nom, null)
	if not await _attendre(func() -> bool: return _vus.has(nom), 90.0):
		_verif(false, "barrière « %s » jamais atteinte" % nom)
		print("TEST_RAGDOLL %s ECHEC" % _role)
		get_tree().quit(1)
		await get_tree().create_timer(5.0).timeout

func _decor() -> void:
	var sol := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(120, 1, 120)
	col.shape = box
	sol.add_child(col)
	sol.position = Vector3(0, -0.5, 0)
	add_child(sol)
	var mesh := MeshInstance3D.new()
	var plan := PlaneMesh.new()
	plan.size = Vector2(120, 120)
	mesh.mesh = plan
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.36, 0.38, 0.33)
	mat.roughness = 1.0
	mesh.material_override = mat
	add_child(mesh)
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-50, 35, 0)
	soleil.light_energy = 1.1
	add_child(soleil)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.52, 0.6, 0.68)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.72, 0.78)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	_cam = Camera3D.new()
	_cam.fov = 60.0
	add_child(_cam)

func _av() -> CharacterBody3D:
	var a: AvatarDistant = _ac.avatars.get(_autre)
	return a.noeud if a != null and is_instance_valid(a.noeud) else null

func _pelvis(n: Node) -> Vector3:
	var rj := RagdollJoueur.de(n)
	if rj != null and rj.rd != null and rj.rd.actif and rj.rd.os.has("pelvis"):
		return (rj.rd.os["pelvis"] as PhysicalBone3D).global_position
	var sq: Skeleton3D = n.corps.modele.find_child("Skeleton3D", true, false)
	return (sq.global_transform * sq.get_bone_global_pose(sq.find_bone("pelvis"))).origin

func _hauteur_tete(n: Node) -> float:
	var sq: Skeleton3D = n.corps.modele.find_child("Skeleton3D", true, false)
	return (sq.global_transform * sq.get_bone_global_pose(sq.find_bone("Head"))).origin.y - n.global_position.y

var _echant := []   # [écart observateur-victime]
var _suivi_pel := false

func _physics_process(_dt: float) -> void:
	if _j == null or _res == null or not _res.est_en_ligne():
		return
	# la victime envoie la position de son bassin à chaque image (ragdoll en vol) ; l'observateur compare avec son ragdoll répliqué
	if RagdollJoueur.en_vol(_j):
		_res.envoyer_evenement("test_pel", 0, _pelvis(_j))
	elif _autre != 0 and _av() != null and RagdollJoueur.en_vol(_av()) and _pel_ok:
		var t_ref := Time.get_ticks_msec() / 1000.0 - AvatarDistant.DELAI
		var ref: Vector3 = _pel_recu
		for h: Array in _hist:
			if float(h[0]) <= t_ref:
				ref = h[1]
		_echant.append(_pelvis(_av()).distance_to(ref))

func _process(_dt: float) -> void:
	if _film != "" and _film_actif:
		_capturer()

## Film : la vue de cette instance (victime : sa propre caméra, 1re puis 3e personne puis 1re ; lanceur : caméra posée à son épaule, qui garde l'avatar
## de la victime dans le champ).
func _capturer() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var av := _av()
	if _role_victime_courant != _role and av != null:
		_cam.global_position = _j.global_position + Vector3(0.9, 1.75, 0.2).rotated(Vector3.UP, _j.rotation.y)
		_cam.look_at(_pelvis(av) + Vector3(0, 0.3, 0))
		_cam.current = true
	_n_img += 1
	get_viewport().get_texture().get_image().save_png("%s/%s_%s_%04d.png" % [_film, _tour_nom, _role, _n_img])

var _role_victime_courant := ""
var _tour_nom := "t0"

# ------------------------------------------------------------------------------------------------ scénario

func _lancer() -> void:
	_res = get_node("/root/Reseau")
	_res.abonner("sync", func(_e: int, id: Variant, _d: Variant) -> void: _vus[String(id)] = true)
	_res.abonner("test_pel", func(_e: int, _id: Variant, d: Variant) -> void:
		_pel_recu = d
		_pel_ok = true
		_hist.append([Time.get_ticks_msec() / 1000.0, d])
		if _hist.size() > 90:
			_hist.pop_front())
	_j = JOUEUR.new()
	_j.name = "Joueur"
	_j.position = POS[_role]
	_j.rotation.y = 0.0 if _role == "hote" else PI
	add_child(_j)
	_j.set("est_local", true)
	_j.vie_max = 100.0
	_j.vie = 100.0
	_j.mana = _j.mana_max
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _pause(0.6)
	if _role == "hote":
		_verif(_res.heberger(_port) == OK, "heberger() OK")
		print("HOTE_PRET")
		await _attendre(func() -> bool: return _res.joueurs().size() > 1, 240.0)
	else:
		_verif(_res.rejoindre("127.0.0.1", _port) == OK, "rejoindre() OK")
		await _attendre(func() -> bool: return _res.joueurs().size() > 1 and _res.mon_id() > 1, 90.0)
	_verif(_res.joueurs().size() == 2, "2 joueurs en ligne")
	_autre = 1 if _role != "hote" else int(_res.joueurs()[1])
	_ac = AvatarsCoop.installer(self, _j, "Eirik" if _role == "hote" else "Astrid")
	ReseauProjectiles.installer()
	if _role == "hote":
		PvpCoop.definir(true, false)
	await _attendre(func() -> bool: return _av() != null, 20.0)
	_verif(_av() != null, "l'avatar de l'autre existe")
	await _barriere("connectes")
	await _pause(1.0)
	_verif(PvpCoop.actif(), "PvP actif")
	_film_actif = _film != ""
	await _pause(0.5)
	_tete_ref = _hauteur_tete(_j)
	print("TETE_REF %.3f" % _tete_ref)

	# ===== 1 et 2 : projection (hôte -> invité, puis invité -> hôte) =====
	for tour in ["hote", "invite"]:
		await _tour_projection(tour)
		if _film != "":   # prise de vue : un seul tour (l'hôte projette l'invité)
			print("TEST_RAGDOLL %s %s" % [_role, "OK" if _ok else "ECHEC"])
			get_tree().quit(0 if _ok else 1)
			return
	# ===== 3 : lévitation puis lâcher (hôte -> invité) =====
	await _tour_levitation()
	# ===== 4 : mort pendant une saisie, puis réapparition =====
	await _tour_mort_saisie()
	_film_actif = false
	print("TEST_RAGDOLL %s %s" % [_role, "OK" if _ok else "ECHEC"])
	await _pause(0.5)
	get_tree().quit(0 if _ok else 1)

func _remettre() -> void:
	_j.global_position = POS[_role]
	_j.rotation.y = 0.0 if _role == "hote" else PI
	_j.velocity = Vector3.ZERO
	_j.vie = 100.0
	_j.mana = _j.mana_max
	PvpVictime.pour(_j).journal.clear()
	_hist.clear()

func _tour_projection(attaquant: String) -> void:
	var nom := "projection_" + attaquant
	_tour_nom = nom
	_role_victime_courant = "invite" if attaquant == "hote" else "hote"
	_film_actif = _film != "" and attaquant == "hote"
	_remettre()
	_echant.clear()
	_pel_ok = false
	await _barriere(nom + "_0")
	await _pause(0.8)
	var victime := _role != attaquant
	if not victime:
		var av := _av()
		var dir := (av.global_position - _j.global_position)
		dir.y = 0.0
		dir = dir.normalized()
		PvpCoop.op(av, "projeter", {"v": dir * 7.0 + Vector3.UP * 5.0})
		# observateur : le ragdoll de la victime se voit chez le lanceur (avatar)
		var vu := await _attendre(func() -> bool: return RagdollJoueur.en_vol(_av()) or (RagdollJoueur.de(_av()) != null and RagdollJoueur.de(_av()).phase == "releve"), 4.0)
		_verif(vu, "%s : [observateur] l'avatar de la victime part en RAGDOLL (phase %s)" % [nom, RagdollJoueur.de(_av()).phase if RagdollJoueur.de(_av()) != null else "aucune"])
		var rjv := RagdollJoueur.de(_av())
		await _attendre(func() -> bool: return rjv != null and rjv.phase == "releve", 14.0)
		_verif(rjv != null and rjv.phase == "releve", "%s : [observateur] relevé répliqué (clip %s)" % [nom, rjv.journal.filter(func(e: Dictionary) -> bool: return e["op"] == "releve").map(func(e: Dictionary) -> String: return String(e["clip"])) if rjv != null else "-"])
		if not _echant.is_empty():
			var mx := 0.0
			var somme := 0.0
			for e: float in _echant:
				mx = maxf(mx, e)
				somme += e
			_verif(somme / _echant.size() < 0.7, "%s : [observateur] écart moyen du bassin avec celui de la victime (à 100 ms près) %.2f m (max %.2f m, %d mesures)" % [nom, somme / _echant.size(), mx, _echant.size()])
		else:
			_verif(false, "%s : [observateur] aucune mesure d'écart (ragdoll pas vu en vol)" % nom)
		await _attendre(func() -> bool: return rjv != null and rjv.phase == "", 6.0)
		_verif(rjv != null and rjv.phase == "", "%s : [observateur] avatar relevé (fin du ragdoll)" % nom)
		await _pause(1.2)
		var av2 := _av()
		_verif(_hauteur_tete(av2) > _tete_ref * 0.9, "%s : [observateur] avatar debout (tête à %.2f m)" % [nom, _hauteur_tete(av2)])
	else:
		var v := PvpVictime.pour(_j)
		var rj: RagdollJoueur = null
		var ok := await _attendre(func() -> bool: return v.journal.has("ragdoll"), 6.0)
		_verif(ok, "%s : [victime] le joueur projeté passe en ragdoll (journal %s)" % [nom, v.journal])
		rj = RagdollJoueur.de(_j)
		if rj == null:
			_verif(false, "%s : [victime] pas de nœud RagdollJoueur (comportement d'avant : vol balistique)" % nom)
		else:
			_verif(rj.phase == "vol" and RagdollJoueur.en_vol(_j), "%s : [victime] phase de vol (%s)" % [nom, rj.phase])
			_verif(_j.en_dialogue, "%s : [victime] contrôles coupés pendant la chute" % nom)
			await _pause(0.3)
			_verif(_j.troisieme, "%s : [victime] caméra à la 3e personne pendant la chute" % nom)
			var ecart := _j.global_position.distance_to(_pelvis(_j) - Vector3(0, RagdollJoueur.BASSIN_SOUS_TETE, 0))
			_verif(ecart < 0.15, "%s : [victime] capsule/caméra suivent le bassin (écart %.3f m)" % [nom, ecart])
			var depart: Vector3 = POS[_role]
			var loin := 0.0
			for k in 30:
				await get_tree().physics_frame
				loin = maxf(loin, Vector2(_j.global_position.x - depart.x, _j.global_position.z - depart.z).length())
			_verif(loin > 0.8, "%s : [victime] le corps est emporté (%.1f m)" % [nom, loin])
			var vie_min: float = _j.vie
			await _attendre(func() -> bool: return rj.phase == "releve", 14.0)
			vie_min = minf(vie_min, _j.vie)
			_verif(rj.phase == "releve", "%s : [victime] relevé déclenché (%.1f s de vol)" % [nom, float(rj.journal.back().get("t_vol", 0.0)) if rj.phase == "releve" else -1.0])
			_verif(_j.en_dialogue, "%s : [victime] toujours sans contrôle pendant le relevé" % nom)
			await _attendre(func() -> bool: return rj.phase == "" and not v.occupe(), 8.0)
			_verif(rj.phase == "" and not v.occupe(), "%s : [victime] relevée (fin du ragdoll)" % nom)
		_verif(not _j.en_dialogue, "%s : [victime] CONTRÔLE RENDU (en_dialogue faux)" % nom)
		_verif(not _j.troisieme, "%s : [victime] vue d'avant rendue (1re personne)" % nom)
		_verif(not _j.mort and not _j.a_terre and _j.vie >= 1.0, "%s : [victime] jamais mortel (vie %.1f / %.0f)" % [nom, _j.vie, _j.vie_max])
		_verif(_j.collision_mask != 0, "%s : [victime] capsule solide de nouveau (masque %d)" % [nom, _j.collision_mask])
		await _pause(0.5)
		var p0 := _j.global_position
		var cap := Vector3.ZERO
		Input.action_press("avant")
		await _pause(0.7)
		Input.action_release("avant")
		var d := Vector2(_j.global_position.x - p0.x, _j.global_position.z - p0.z).length()
		_verif(d > 0.5, "%s : [victime] le joueur marche après le relevé (%.2f m)" % [nom, d])
		_verif(_j.is_on_floor() or absf(_j.global_position.y) < 0.3, "%s : [victime] debout au sol (y=%.2f)" % [nom, _j.global_position.y])
		_verif(_hauteur_tete(_j) > _tete_ref * 0.9, "%s : [victime] corps debout (tête à %.2f m)" % [nom, _hauteur_tete(_j)])
	await _barriere(nom + "_1")
	await _pause(0.3)
	if _film_actif:
		_film_actif = false
		_j.camera.current = true   # le lanceur rend sa caméra après la prise de vue
		if _film != "":
			await _pause(0.2)

func _tour_levitation() -> void:
	var nom := "levitation_lache"
	_tour_nom = nom
	_role_victime_courant = "invite"
	_remettre()
	await _barriere(nom + "_0")
	await _pause(0.6)
	if _role == "hote":
		var av := _av()
		for k in 24:   # saisie : « tenir » à 10 Hz sur un point au-dessus de lui
			PvpCoop.op(av, "tenir", {"p": av.global_position + Vector3(0, 2.5, 0)})
			await _pause(0.1)
		PvpCoop.op(av, "lacher", {"v": Vector3.ZERO})
		var rjv := RagdollJoueur.de(av)
		var ok := await _attendre(func() -> bool: return RagdollJoueur.de(_av()) != null and (RagdollJoueur.en_vol(_av()) or RagdollJoueur.de(_av()).phase == "releve"), 5.0)
		_verif(ok, "%s : [observateur] la victime lâchée de haut part en ragdoll chez le lanceur" % nom)
		rjv = RagdollJoueur.de(_av())
		await _attendre(func() -> bool: return rjv != null and rjv.phase == "", 16.0)
		_verif(rjv != null and rjv.phase == "", "%s : [observateur] relevée" % nom)
	else:
		var v := PvpVictime.pour(_j)
		var ok := await _attendre(func() -> bool: return v.tenu, 6.0)
		_verif(ok, "%s : [victime] saisie par la lévitation" % nom)
		await _attendre(func() -> bool: return v.journal.has("ragdoll"), 8.0)
		_verif(v.journal.has("ragdoll"), "%s : [victime] lâchée (vitesse nulle) : passe en ragdoll (journal %s)" % [nom, v.journal])
		await _attendre(func() -> bool: return not v.occupe(), 16.0)
		_verif(not v.occupe() and not _j.en_dialogue, "%s : [victime] relevée, contrôle rendu" % nom)
		_verif(not _j.mort and _j.vie >= 1.0, "%s : [victime] jamais mortelle (vie %.1f)" % [nom, _j.vie])
	await _barriere(nom + "_1")
	await _pause(0.3)

## Mort pendant une saisie (tenu) : à la réapparition tout est remis à zéro et le joueur n'est pas figé (AJOUT chantier 1).
func _tour_mort_saisie() -> void:
	_tour_nom = "mort_saisie"
	_role_victime_courant = ""
	_remettre()
	await _barriere("mort_0")
	var v := PvpVictime.pour(_j)
	v.tenir(_j.global_position + Vector3(0, 2.0, 0))
	await get_tree().physics_frame
	_verif(v.tenu and _j.en_dialogue, "mort_saisie : saisi (tenu, contrôles gelés)")
	# la mort survient pendant la pause / dans la même image que la réapparition : le nœud ne tourne pas entre les deux
	v.set_physics_process(false)
	_j.mort = true
	_j.ressusciter(POS[_role], 0.0)
	v.set_physics_process(true)
	await get_tree().physics_frame
	_verif(not v.tenu and not v.en_vol and not v.occupe(), "mort_saisie : `tenu` remis à zéro à la réapparition (tenu=%s en_vol=%s)" % [v.tenu, v.en_vol])
	_verif(not _j.en_dialogue and not _j.mort, "mort_saisie : contrôles rendus (en_dialogue=%s)" % _j.en_dialogue)
	await _pause(1.0)
	_verif(Vector2(_j.global_position.x - POS[_role].x, _j.global_position.z - POS[_role].z).length() < 0.3, "mort_saisie : le joueur réapparu ne repart pas en vol")
	# mort pendant le RAGDOLL : le corps reste en ragdoll (cadavre), la réapparition remet tout d'aplomb
	v.lancer(Vector3(5, 5, 0))
	await _pause(0.5)
	_verif(RagdollJoueur.en_vol(_j) or not RagdollJoueur.actif, "mort_saisie : ragdoll en cours avant la mort")
	_j.mort = true
	await _pause(0.3)
	_verif(not v.en_ragdoll(), "mort_saisie : ragdoll abandonné à la mort")
	_j.ressusciter(POS[_role], 0.0)
	await _pause(0.5)
	_verif(not v.occupe() and not _j.en_dialogue and _j.collision_mask != 0 and not _j.troisieme, "mort_saisie : après réapparition (occupe=%s dialogue=%s masque=%d 3e=%s)" % [v.occupe(), _j.en_dialogue, _j.collision_mask, _j.troisieme])
	var p0 := _j.global_position
	Input.action_press("avant")
	await _pause(0.6)
	Input.action_release("avant")
	var d := Vector2(_j.global_position.x - p0.x, _j.global_position.z - p0.z).length()
	_verif(d > 0.5, "mort_saisie : le joueur marche après (%.2f m)" % d)
	await _barriere("mort_1")
