extends SceneTree
## AUDIT 2026-12-03 (agent D, ne modifie rien du jeu) : sonde CPU / mémoire / passage à l'échelle.
##   godot --path . --disable-vsync --script res://technical_audit/outils/sonde_echelle.gd -- --nouvelle --paisible
##     [--extra-draugrs=N] [--extra-betes=N] [--duree=S] [--route] [--stab=S] [--sortie=C:/.../x.json] [--inventaire]
## - charge le monde (scenes/foret_test.tscn, même chemin que outils/audit_mesure_lieu.gd), note le temps de chargement ;
## - --extra-draugrs=N : N draugrs de surface en plus (monde.creer_draugr, moitié endormis, moitié en garde), répartis sur la
##   carte à plus de 45 m du joueur (simulation « plus de contenu sur la même surface », la carte n'est PAS agrandie) ;
##   --extra-betes=N : N bêtes sauvages (BeteQuat « loup », sans meute) idem ;
## - --route : le joueur parcourt une boucle (village, forêt, champs, cercle) à 6 m/s pendant toute la mesure (exploration simulée) ;
##   sinon il reste au témoin (2.5, 16) ;
## - mesure : dt réel, TIME_PROCESS, TIME_PHYSICS_PROCESS, temps CPU des scripts (sondes de priorité extrême), rendu CPU/GPU,
##   appels de dessin ; échantillon mémoire toutes les 10 s (statique, vidéo, nœuds, objets, ressources, orphelins, corps physiques) ;
## - --inventaire : nombre de nœuds par script ayant _process / _physics_process actifs, tailles des groupes, AnimationMixer
##   actifs, Skeleton3D, Area3D surveillantes, corps physiques, lumières (à la fin de la stabilisation).
## Lot R (HR-031) : --proches : les extras sont posés à 8-28 m du joueur, TOUS éveillés (garde), un sur deux archer (vraies flèches) :
##   combat rapproché + pluie de flèches (le joueur est rendu immortel par la sonde) ; --ablation=anim : AnimationMixer des extras
##   inactifs (attribution du coût, documentation seulement). Ajoute au JSON : pas de physique par image, temps physique moteur
##   (TIME_PHYSICS_PROCESS − scripts), projectiles en vol, compteurs du cache ExclusionsGroupes s'il existe, micro move_and_slide.
const SCENE := preload("res://scenes/foret_test.tscn")

var m: Node3D
var j: CharacterBody3D
var rid: RID
var phase := "init"
var t := 0.0
var stab := 10.0
var duree := 20.0
var route := false
var prec_us := 0
var dts := PackedFloat32Array()
var tp := PackedFloat32Array()
var tph := PackedFloat32Array()
var gpu := PackedFloat32Array()
var rcpu := PackedFloat32Array()
var scr_p := PackedFloat32Array()
var scr_ph := PackedFloat32Array()
var appels := 0.0
var prims := 0.0
var _pip0 := 0
var echant: Array = []
var t_echant := 0.0
var res := {}
var _route_pts: Array[Vector2] = [Vector2(2.5, 16), Vector2(30, 30), Vector2(48, 44), Vector2(70, 40), Vector2(80, 10), Vector2(60, -40),
	Vector2(20, -80), Vector2(-30, -60), Vector2(-60, -20), Vector2(-90, 30), Vector2(-50, 80), Vector2(0, 90), Vector2(30, 60), Vector2(2.5, 16)]
var _route_s := 0.0
var extras: Array = []
var phys_par_img := PackedFloat32Array()
var _pf_prec := 0
var projs := 0.0

class Sonde extends Node:
	var debut := false
	var t0 := 0
	var sonde_debut: Sonde
	var dernier := 0.0
	func _process(_dt: float) -> void:
		_tic()
	func _physics_process(_dt: float) -> void:
		_tic()
	func _tic() -> void:
		var n := Time.get_ticks_usec()
		if debut:
			t0 = n
		else:
			dernier += (n - sonde_debut.t0) / 1000.0   # cumul (plusieurs pas de physique possibles par image)

var sp: Array = []
var sph: Array = []

func _init() -> void:
	_go.call_deferred()

func _arg(nom: String, defaut := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a == "--" + nom:
			return "1"
		if a.begins_with("--" + nom + "="):
			return a.substr(nom.length() + 3)
	return defaut

func _mem() -> Dictionary:
	return {"t": snappedf(t, 0.1), "statique_mo": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1),
		"video_mo": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1),
		"textures_mo": snappedf(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, 0.1),
		"tampons_mo": snappedf(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0, 0.1),
		"noeuds": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), "objets": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"ressources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)), "orphelins": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"phys_actifs": int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)), "phys_paires": int(Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS)),
		"pos": str(j.global_position.round()) if j != null else ""}

func _go() -> void:
	stab = float(_arg("stab", "10"))
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	duree = float(_arg("duree", "20"))
	route = _arg("route") != ""
	var t0 := Time.get_ticks_msec()
	res["mem_avant_monde"] = _mem()
	m = SCENE.instantiate()
	root.add_child(m)
	current_scene = m
	var t_inst := Time.get_ticks_msec() - t0
	while m.get("pret") != true and Time.get_ticks_msec() - t0 < 300000:
		await process_frame
	j = m.joueur
	res["chargement_instanciation_ms"] = t_inst
	res["chargement_pret_ms"] = Time.get_ticks_msec() - t0
	# hors écran de chargement (mode outil), village / donjon / grotte / modèles d'ennemis finissent APRÈS `pret` : on les attend
	# (sinon leur construction tombe dans la mesure, biais de banc_fps.gd constaté le 2026-12-03)
	if m.grotte_acces != null:
		m.grotte_acces.hater()
	while Time.get_ticks_msec() - t0 < 300000:
		var ok: bool = m.village.get("prets") == true and m.tertre._donjon_pret() and m.grotte_acces.fonds_prets()
		if ok:
			break
		await process_frame
	res["fonds_prets_ms"] = Time.get_ticks_msec() - t0
	for k in 60:
		await process_frame
	res["mem_charge"] = _mem()
	_ajouter_extras()
	_placer()
	m.cycle.heure = float(_arg("heure", "12"))
	m.cycle._process(0.0)
	m.cycle.process_mode = Node.PROCESS_MODE_DISABLED
	rid = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	for ph in [false, true]:
		var a := Sonde.new()
		var b := Sonde.new()
		a.debut = true
		b.sonde_debut = a
		for s in [a, b]:
			s.process_priority = -100000 if s == a else 100000
			s.process_physics_priority = s.process_priority
			s.process_mode = Node.PROCESS_MODE_ALWAYS
			root.add_child(s)
			s.set_process(not ph)
			s.set_physics_process(ph)
		(sph if ph else sp).assign([a, b])
	prec_us = Time.get_ticks_usec()
	phase = "mesure"
	print("SONDE prête : chargement %d ms, extras=%s, route=%s" % [res["chargement_pret_ms"], _arg("extra-draugrs", "0"), str(route)])

## --lieu=temoin (défaut) | place : mêmes poses que banc_fps_exe.sh (--pose=2.5,8.5,16,4 / --pose=35,30,221,-8 : x, z, lacet°, tangage°).
func _placer() -> void:
	var p := Vector4(2.5, 8.5, 16.0, 4.0) if _arg("lieu", "temoin") != "place" else Vector4(35.0, 30.0, 221.0, -8.0)
	j.global_position = Vector3(p.x, m.hauteur(p.x, p.y) + 0.1, p.y)
	j.rotation.y = deg_to_rad(p.z)
	j.tete.rotation.x = deg_to_rad(p.w)
	j.velocity = Vector3.ZERO

func _ajouter_extras() -> void:
	var nd := int(_arg("extra-draugrs", "0"))
	var nb := int(_arg("extra-betes", "0"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var poses := 0
	var essais := 0
	var types := ["guerrier", "sbire", "squelette"]
	# lot R : --proches ; lot G (HR-030) : --extra-dist-min=D (défaut 45 m du témoin) et --extra-etendue=E (défaut ±105 m) ; ≥ 150 m : D=150, E=115
	var proches := _arg("proches") != ""
	var dist_min := float(_arg("extra-dist-min", "45"))
	var etendue := float(_arg("extra-etendue", "105"))
	while poses < nd + nb and essais < 20000:
		essais += 1
		var x := rng.randf_range(-etendue, etendue)
		var z := rng.randf_range(-etendue, etendue)
		if proches:
			var a := rng.randf() * TAU
			var r := rng.randf_range(8.0, 28.0)
			x = 2.5 + sin(a) * r
			z = 16.0 + cos(a) * r
		elif Vector2(x, z).distance_to(Vector2(2.5, 16.0)) < dist_min or Vector2(x, z).distance_to(Vector2(44, 40)) < 30.0:
			continue
		var p := Vector3(x, m.hauteur(x, z) + 0.05, z)
		if poses < nd:
			var opts := {"ident": "audit_extra_%d" % poses}
			if proches and poses % 2 == 1:
				opts["archer"] = true
			var d: Node = m.creer_draugr(types[poses % 3], p, rng.randf() * TAU, poses % 2 == 0 and not proches, opts)
			d.set_meta("exterieur", true)
			extras.append(d)
		else:
			m.creer_ennemi(load("res://scripts/bete_quat.gd"), p, rng.randf() * TAU, {"espece": "loup", "ident": "audit_loup_%d" % poses})
		poses += 1
	res["extras_poses"] = poses
	res["proches"] = proches
	if _arg("ablation") == "anim":
		for d: Node in extras:
			for mx in d.find_children("*", "AnimationMixer", true, false):
				(mx as AnimationMixer).active = false
		res["ablation"] = "anim"
	res["extras_dist_min"] = dist_min
	res["extras_etendue"] = etendue

func _inventaire() -> Dictionary:
	var par_script := {}
	var mixers := 0
	var squelettes := 0
	var areas := 0
	var corps := 0
	var lumieres := 0
	var tous := root.find_children("*", "", true, false)
	for nd: Node in tous:
		var sc: Script = nd.get_script()
		var nom := sc.resource_path.get_file() if sc != null and sc.resource_path != "" else ("(" + nd.get_class() + ")")
		var pr := nd.is_processing() and nd.can_process()
		var ph := nd.is_physics_processing() and nd.can_process()
		if pr or ph or sc != null:
			var e: Array = par_script.get(nom, [0, 0, 0])
			e[0] += 1
			e[1] += 1 if pr else 0
			e[2] += 1 if ph else 0
			par_script[nom] = e
		if nd is AnimationMixer and (nd as AnimationMixer).active and nd.can_process():
			mixers += 1
		if nd is Skeleton3D:
			squelettes += 1
		if nd is Area3D and ((nd as Area3D).monitoring or (nd as Area3D).monitorable):
			areas += 1
		if nd is PhysicsBody3D:
			corps += 1
		if nd is Light3D and (nd as Light3D).visible:
			lumieres += 1
	var lignes: Array = []
	for k in par_script:
		var e: Array = par_script[k]
		if e[1] > 0 or e[2] > 0:
			lignes.append([k, e[0], e[1], e[2]])
	lignes.sort_custom(func(a, b): return a[2] + a[3] > b[2] + b[3])
	var groupes := {}
	for g in ["ennemis", "villageois", "gardes_village", "faune", "cassables", "interactifs", "joueur_local", "ragdolls", "projectiles"]:
		groupes[g] = get_nodes_in_group(g).size()
	return {"noeuds_total": tous.size(), "process_par_script": lignes, "mixers_actifs": mixers, "squelettes": squelettes,
		"area3d": areas, "corps_physiques": corps, "lumieres_visibles": lumieres, "groupes": groupes,
		"draugrs_registre": (m.draugrs as Dictionary).size()}

## µs par appel des motifs « liste d'exclusion = tout le groupe ennemis » (rayons de vue, projectiles, sang) et du tick de Vie.
func _micro() -> Dictionary:
	var r := {"ennemis_groupe": get_nodes_in_group("ennemis").size()}
	var t0 := Time.get_ticks_usec()
	for k in 200:
		var ex: Array[RID] = []
		for e in get_nodes_in_group("ennemis"):
			if e is CollisionObject3D:
				ex.append((e as CollisionObject3D).get_rid())
	r["us_exclusion_ennemis"] = (Time.get_ticks_usec() - t0) / 200.0
	var d: Node = null
	for id in m.draugrs:
		var e = m.draugrs[id]
		if is_instance_valid(e) and e.has_method("_ligne_de_vue") and e.get_script() != null and String(e.get_script().resource_path).ends_with("draugr.gd") and e.is_inside_tree():
			d = e
			break
	if d != null:
		t0 = Time.get_ticks_usec()
		for k in 200:
			d.call("_ligne_de_vue")
		r["us_ligne_de_vue_draugr"] = (Time.get_ticks_usec() - t0) / 200.0
	# micro move_and_slide (vitesse nulle : aucun déplacement) d'un extra, pour l'attribution du coût par draugr
	var ex0: Node = null
	for e in extras:
		if is_instance_valid(e) and e.is_inside_tree():
			ex0 = e
			break
	if ex0 != null:
		var v0: Vector3 = ex0.velocity
		ex0.velocity = Vector3.ZERO
		t0 = Time.get_ticks_usec()
		for k in 200:
			ex0.move_and_slide()
		r["us_move_and_slide_extra"] = (Time.get_ticks_usec() - t0) / 200.0
		ex0.velocity = v0
	if ResourceLoader.exists("res://scripts/combat/exclusions_groupes.gd"):
		var eg: Script = load("res://scripts/combat/exclusions_groupes.gd")
		r["eg_appels"] = eg.get("appels")
		r["eg_reconstructions"] = eg.get("reconstructions")
	var vie: Node = m.get("vie")
	if vie != null:
		t0 = Time.get_ticks_usec()
		for k in 20:
			vie.call("tick")
		r["us_tick_vie"] = (Time.get_ticks_usec() - t0) / 20.0
	return r

func _pos_route(dt: float) -> void:
	_route_s += 6.0 * dt
	var s := _route_s
	for i in _route_pts.size() - 1:
		var l := _route_pts[i].distance_to(_route_pts[i + 1])
		if s <= l:
			var q := _route_pts[i].lerp(_route_pts[i + 1], s / l)
			j.global_position = Vector3(q.x, m.hauteur(q.x, q.y) + 0.15, q.y)
			j.velocity = Vector3.ZERO
			var d := _route_pts[i + 1] - _route_pts[i]
			j.rotation.y = atan2(-d.x, -d.y)
			return
		s -= l
	_route_s = 0.0

static func _pire(a: PackedFloat32Array, frac: float) -> float:
	var b := a.duplicate()
	b.sort()
	var k := maxi(1, int(round(b.size() * frac)))
	var s := 0.0
	for i in k:
		s += b[b.size() - 1 - i]
	return s / k

func _pipelines() -> int:
	return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH))

static func _pct(a: PackedFloat32Array, p: float) -> float:
	if a.is_empty():
		return 0.0
	var b := a.duplicate()
	b.sort()
	return b[mini(b.size() - 1, int(b.size() * p))]

func _process(dt: float) -> bool:
	if phase != "mesure":
		return false
	t += dt
	var now := Time.get_ticks_usec()
	var d_ms := (now - prec_us) / 1000.0
	prec_us = now
	j.vie = j.vie_max
	j.mana = 100.0
	if route:
		_pos_route(dt)
	t_echant -= dt
	if t_echant <= 0.0:
		t_echant = 10.0
		echant.append(_mem())
	if t >= stab * 0.5 and not res.has("micro"):
		res["micro"] = _micro()
		if _arg("inventaire") != "":
			res["inventaire"] = _inventaire()
	if t < stab:
		sp[1].dernier = 0.0
		sph[1].dernier = 0.0
		return false
	dts.append(d_ms)
	var pf := Engine.get_physics_frames()
	if _pf_prec > 0:
		phys_par_img.append(pf - _pf_prec)
	_pf_prec = pf
	projs += get_nodes_in_group("projectiles").size()
	tp.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	tph.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	rcpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
	scr_p.append(sp[1].dernier)
	scr_ph.append(sph[1].dernier)
	sp[1].dernier = 0.0
	sph[1].dernier = 0.0
	appels += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	if dts.size() == 1:
		_pip0 = _pipelines()
	if t >= stab + duree:
		phase = "fin"
		_finir()
	return false

func _finir() -> void:
	var tot := 0.0
	var s33 := 0
	for d in dts:
		tot += d
		if d > 33.0:
			s33 += 1
	var n := dts.size()
	var geles := 0
	for id in m.draugrs:
		var dd: Node = m.draugrs[id]
		if String(id).begins_with("audit_extra_") and is_instance_valid(dd) and not dd.can_process():
			geles += 1
	res["extras_geles_fin"] = geles   # lot G : extras sans process à la fin de la mesure (gel par distance)
	res.merge({"extra_draugrs": int(_arg("extra-draugrs", "0")), "extra_betes": int(_arg("extra-betes", "0")), "route": route, "duree": duree, "n": n,
		"lieu": _arg("lieu", "temoin"), "fps_moy": 1000.0 * n / maxf(tot, 0.001), "fps_1pc_bas": 1000.0 / maxf(_pire(dts, 0.01), 0.001), "dt_max": _pct(dts, 1.0),
		"pipelines_pendant_mesure": _pipelines() - _pip0, "prims": prims / maxf(1, n), "noeuds": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), "dt_med": _pct(dts, 0.5), "dt_p99": _pct(dts, 0.99), "sup_33": s33,
		"time_process_med": _pct(tp, 0.5), "time_physics_med": _pct(tph, 0.5),
		"scripts_process_med": _pct(scr_p, 0.5), "scripts_physics_med": _pct(scr_ph, 0.5), "scripts_physics_p95": _pct(scr_ph, 0.95),
		"pas_physique_par_image_moy": (Array(phys_par_img).reduce(func(a, b): return a + b, 0.0) / maxf(1, phys_par_img.size())),
		"physique_moteur_med": _pct(tph, 0.5) - _pct(scr_ph, 0.5), "projectiles_moy": projs / maxf(1, n),
		"eg_fin": ({"appels": load("res://scripts/combat/exclusions_groupes.gd").get("appels"), "reconstructions": load("res://scripts/combat/exclusions_groupes.gd").get("reconstructions")} if ResourceLoader.exists("res://scripts/combat/exclusions_groupes.gd") else {}),
		"rendu_cpu_med": _pct(rcpu, 0.5), "gpu_med": _pct(gpu, 0.5), "appels": appels / maxf(1, n),
		"mem_fin": _mem(), "echantillons": echant, "debug": OS.is_debug_build(), "editeur": OS.has_feature("editor"),
		"args": " ".join(OS.get_cmdline_user_args()), "date": Time.get_datetime_string_from_system()})
	var txt := JSON.stringify(res, "\t")
	print("SONDE_RES " + JSON.stringify(res))
	var sortie := _arg("sortie")
	if sortie != "":
		var f := FileAccess.open(sortie, FileAccess.WRITE)
		if f != null:
			f.store_string(txt)
			f.close()
	quit(0)
