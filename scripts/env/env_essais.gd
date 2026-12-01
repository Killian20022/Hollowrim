class_name EnvEssais
extends Node
## Essais d'effets d'environnement (chantier env/essais_environnement, 2026-12-01). TOUT est derrière des options de ligne de commande
## (arguments utilisateur, après `--`), RIEN n'est actif par défaut : sans option, `installer` ne crée même pas de nœud (coût nul).
##   --env-neige=vent          neige qui tombe PORTÉE par le vent du monde (rafales de FeuFixe.vent) + poudrerie rasante au sol dans les
##                             fortes rafales + cendre qui monte des feux proches (shader third_party/env_effets/shaders/neige_vent.gdshader)
##   --env-brouillard=bandes   brouillard en bandes de profondeur plein écran (brouillard_bandes.gdshader) à la place du brouillard du moteur
##   --env-faune[=chauves,corbeaux,lucioles]   petite faune : chauves-souris dans la crypte/grotte, corbeaux dehors le jour, lucioles de nuit
##   --env-bandes=N            nombre de bandes du brouillard (7 par défaut)
##   --env-flamme=torch|pixel|les-deux   POSE (à côté du feu de camp, en x = ∓1,8 m) une flamme candidate pour la comparer au feu du jeu :
##                             Torch Flame (gennai, MIT) / 3D Pixelated Fire (dardevv, CC0). Comparaison seulement, rien ne remplace le feu.
## Outils de mesure (captures/films/FPS, ne changent rien au rendu sans --env-neige) :
##   --env-vent=F|ramp         force du vent imposée (0..1 ; `ramp` = monte de 0,35 à 0,9 en 20 s puis redescend, déterministe)
##   --env-bench               TOUT est créé puis activé variante par variante dans UN lancement (base, neige, brume, faune, flammes, tout), 'base'
##                             entre chaque ; écrit « ENVBENCH variante gpu_ms cpu_ms fps » (médianes d'écart apparié au 'base' voisin)
##   --env-fps                 écrit « ENVFPS » (FPS médian, ms GPU/CPU du rendu) toutes les 60 images dans la console
## Les flammes (Torch Flame, 3D Pixelated Fire) ne sont PAS branchées au jeu : essayées seulement à côté du feu de camp par
## outils/env_essais_capture.gd (`flamme_essai`), car le feu actuel (feu_fixe.gd) les bat (voir THIRD_PARTY.md / rapport).
## Ne touche ni couche_neige.gd ni EffetsSol (chantier neige_prediction) ; jamais d'effet sur l'eau.

const SHADER_VENT := preload("res://third_party/env_effets/shaders/neige_vent.gdshader")
const SHADER_BANDES := preload("res://third_party/env_effets/shaders/brouillard_bandes.gdshader")
const BAT := "res://third_party/env_effets/modeles/bat_quaternius_cc0.glb"

var monde: Node
var neige_vent: GPUParticles3D
var poudrerie: GPUParticles3D
var cendre: GPUParticles3D
var brouillard: MeshInstance3D
var brouillard_mat: ShaderMaterial
var faune: Node3D
var chauves: Array = []
var corbeaux: Array = []
var lucioles: GPUParticles3D
var _bandes := 7.0
var _t_feu := 0.0
var _force_vent := 0.0     # force du vent lissée (0..1) : amount_ratio de la poudrerie
var _temps := 0.0
var _images := 0
var _fps: Array[float] = []
var _gpu: Array[float] = []
var _cpu: Array[float] = []

static func arg(nom: String, defaut := "") -> String:
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--" + nom + "="):
			return s.substr(nom.length() + 3)
		if s == "--" + nom:
			return "1"
	return defaut

## Appelé par monde.gd après `_neige()`. Rend null (et ne fait rien) sans option --env-*.
static func installer(monde_: Node) -> EnvEssais:
	if arg("env-neige") == "" and arg("env-brouillard") == "" and arg("env-faune") == "" and arg("env-fps") == "" and arg("env-vent") == "" and arg("env-flamme") == "" and arg("env-bench") == "":
		return null
	var e := EnvEssais.new()
	e.name = "EnvEssais"
	e.monde = monde_
	monde_.add_child(e)
	return e

var _bench := false
var _flammes: Array[Node3D] = []
var _b_ordre: Array[String] = []
var _b_i := 0
var _b_n := 0
var _b_gpu := {}   # nom -> Array[float] (médianes par passage)
var _b_cpu := {}
var _b_fps := {}
var _b_buf_g: Array[float] = []
var _b_buf_c: Array[float] = []
var _b_buf_f: Array[float] = []
var _var := "tout"   # variante courante du banc : base, neige, brume, faune, flammes, tout
var _vf := {"neige": true, "brume": true, "faune": true}   # fonctions actives (le banc en coupe)

func _ready() -> void:
	_bench = arg("env-bench") != ""
	if _bench:
		var rid0 := get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(rid0, true)
		for k in 2:
			for v in ["base", "neige", "base", "brume", "base", "faune", "base", "flammes", "base", "tout"]:
				_b_ordre.append(v)
		_b_ordre.append("base")
	if arg("env-fps") != "":
		var rid := get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(rid, true)
	_bandes = float(arg("env-bandes", "7"))
	if arg("env-neige") == "vent" or _bench:
		_creer_neige()
	if arg("env-brouillard") == "bandes" or _bench:
		_creer_brouillard()
	if arg("env-flamme") != "" or _bench:
		_flamme_essai(arg("env-flamme") if arg("env-flamme") not in ["", "1"] else "les-deux")
	var f := arg("env-faune") if not _bench else "1"
	if f != "":
		var liste := f.split(",", false) if f != "1" else PackedStringArray(["chauves", "corbeaux", "lucioles"])
		_creer_faune(liste)
	if _bench:
		_regler_variante("base")

# ------------------------------------------------------------------------------------------------ neige portée par le vent

static func _quad(taille: float, couleur: Color, fondu := true, additif := false) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(taille, taille)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = couleur
	if additif:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	if fondu:   # même fondu tramé que Neige.creer : rien de collé à l'objectif
		m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
		m.distance_fade_min_distance = 0.4
		m.distance_fade_max_distance = 1.5
	q.material = m
	return q

static func _particules(nb: int, vie: float, boite: Vector3, params: Dictionary, q: QuadMesh, graine := -1) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = nb
	p.lifetime = vie
	p.preprocess = vie
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sm := ShaderMaterial.new()
	sm.shader = SHADER_VENT
	sm.set_shader_parameter("boite", boite)
	for k: String in params:
		sm.set_shader_parameter(k, params[k])
	p.process_material = sm
	p.draw_pass_1 = q
	if graine >= 0:
		p.use_fixed_seed = true
		p.seed = graine
	return p

func _creer_neige() -> void:
	var graine := int(monde._arguments()["graine-neige"]) if monde._arguments().has("graine-neige") else -1
	neige_vent = _particules(5000, 9.0, Vector3(56, 2, 56), {"chute": 1.1, "vent_gain": 6.0}, _quad(0.05, Color(0.85, 0.9, 1.0)), graine)
	neige_vent.visibility_aabb = AABB(Vector3(-70, -30, -70), Vector3(140, 50, 140))
	add_child(neige_vent)
	# poudrerie : la neige du sol soulevée par les rafales (flocons un peu plus gros et plus clairs, vie courte, rasants)
	poudrerie = _particules(700, 2.2, Vector3(26, 0.4, 26), {"chute": 0.05, "chute_var": 0.5, "vent_gain": 9.0, "vent_puissance": 2.5,
		"flottement": 0.4, "soulevement": 0.9, "echelle_min": 0.8, "echelle_max": 2.0}, _quad(0.06, Color(0.78, 0.84, 0.95)), graine)
	poudrerie.visibility_aabb = AABB(Vector3(-30, -3, -30), Vector3(60, 8, 60))
	poudrerie.emitting = false
	add_child(poudrerie)
	# cendre : petites cendres grises qui montent d'un feu proche et partent sous le vent
	cendre = _particules(120, 6.0, Vector3(0.9, 0.2, 0.9), {"chute": -0.55, "chute_var": 0.5, "vent_gain": 4.0, "vent_puissance": 1.5,
		"flottement": 0.5, "soulevement": 0.5, "echelle_min": 0.7, "echelle_max": 1.4}, _quad(0.035, Color(0.42, 0.40, 0.44), false), graine)
	cendre.visibility_aabb = AABB(Vector3(-20, -2, -20), Vector3(40, 20, 40))
	cendre.emitting = false
	add_child(cendre)

# ------------------------------------------------------------------------------------------------ brouillard en bandes

func _creer_brouillard() -> void:
	brouillard_mat = ShaderMaterial.new()
	brouillard_mat.shader = SHADER_BANDES
	brouillard_mat.set_shader_parameter("bandes", _bandes)
	brouillard_mat.render_priority = -128    # dessiné avant les flocons (qui restent nets) : la profondeur ne contient que l'opaque
	brouillard = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	q.material = brouillard_mat
	brouillard.mesh = q
	brouillard.extra_cull_margin = 16384.0
	brouillard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(brouillard)

# ------------------------------------------------------------------------------------------------ flammes candidates (comparaison)

func _flamme_essai(mode: String) -> void:
	var h0: float = monde.hauteur(0.0, 0.0)
	if mode in ["torch", "les-deux"]:
		var m := ShaderMaterial.new()
		m.shader = load("res://third_party/env_effets/shaders/torche_flamme_gennai_MIT.gdshader")
		m.set_shader_parameter("intensity", 1.3)
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(1.1, 1.7)
		q.material = m
		mi.mesh = q
		mi.position = Vector3(-2.0, h0 + 0.85 + 0.15, 0.4)
		add_child(mi)
		_flammes.append(mi)
	if mode in ["pixel", "les-deux"]:
		var m := ShaderMaterial.new()
		m.shader = load("res://third_party/env_effets/shaders/feu_pixel_dardevv_CC0.gdshader")
		var nt := NoiseTexture2D.new()
		nt.noise = FastNoiseLite.new()
		(nt.noise as FastNoiseLite).frequency = 0.04
		nt.seamless = true
		nt.width = 128
		nt.height = 128
		m.set_shader_parameter("noise_texture", nt)
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(1.1, 1.7)
		q.material = m
		mi.mesh = q
		mi.position = Vector3(2.0, h0 + 0.85 + 0.15, 0.4)
		add_child(mi)
		_flammes.append(mi)

# ------------------------------------------------------------------------------------------------ petite faune

func _creer_faune(liste: PackedStringArray) -> void:
	faune = Node3D.new()
	faune.name = "FauneAmbiante"
	add_child(faune)
	if "chauves" in liste:
		var ps := load(BAT) as PackedScene
		for i in 5:
			var b := _chauve(ps, i)
			faune.add_child(b)
			chauves.append({"n": b, "ph": i * 1.7, "r": 4.0 + i * 1.3, "h": 1.7 + (i % 3) * 0.6, "v": 0.9 + i * 0.07, "sens": 1.0 if i % 2 == 0 else -1.0})
	if "corbeaux" in liste:
		for i in 4:
			var c := EnvCorbeau.creer(i)
			faune.add_child(c)
			corbeaux.append({"n": c, "ph": i * 1.6, "r": 12.0 + i * 3.5, "h": 5.0 + i * 2.0, "v": 0.22 + i * 0.015})
	if "lucioles" in liste:
		lucioles = _lucioles()
		faune.add_child(lucioles)

## Chauve-souris Quaternius (CC0, ~700 triangles ? mesuré par l'outil) : matériaux de couleur unie → texture 8x8 + shader ps1 du jeu.
func _chauve(ps: PackedScene, idx: int) -> Node3D:
	var n := ps.instantiate() as Node3D
	n.scale = Vector3.ONE * 0.3
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			var c := Color(0.12, 0.1, 0.14)
			if src is BaseMaterial3D:
				c = (src as BaseMaterial3D).albedo_color
				c = c.linear_to_srgb()
			# palette de crypte : brun-gris très sombre (jamais de violet saturé) ; ventre un peu plus chaud
			var ventre := c.r > 0.3
			c = Color(0.20, 0.15, 0.12) if ventre else Color(0.085, 0.075, 0.08)
			var im := Image.create(8, 8, false, Image.FORMAT_RGBA8)
			for y in 8:
				for x in 8:
					var j := 1.0 + (float(((x * 7 + y * 13 + idx) % 5)) - 2.0) * 0.045
					im.set_pixel(x, y, Color(c.r * j, c.g * j, c.b * j))
			mi.set_surface_override_material(s, Palette.materiau(ImageTexture.create_from_image(im), Vector2.ONE, Color(1.2, 1.2, 1.25), true))
	var ap := n.find_children("*", "AnimationPlayer", true, false)
	if ap.size() > 0:
		var a := ap[0] as AnimationPlayer
		for nom in a.get_animation_list():
			if String(nom).ends_with("Flying"):
				a.get_animation(nom).loop_mode = Animation.LOOP_LINEAR
				a.play(nom)
				a.seek(float(idx) * 0.13, true)
				a.speed_scale = 1.0 + idx * 0.08
	n.visible = false
	return n

func _lucioles() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 70
	p.lifetime = 4.5
	p.preprocess = 4.5
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-25, -3, -25), Vector3(50, 12, 50))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(18, 1.4, 18)
	pm.direction = Vector3(0, 0.2, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.4
	pm.gravity = Vector3.ZERO
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.2
	pm.turbulence_noise_scale = 2.0
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.15
	var g := Gradient.new()    # clignote : s'allume puis s'éteint sur la vie de la particule
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	g.colors = PackedColorArray([Color(0.7, 0.95, 0.55, 0.0), Color(0.7, 0.95, 0.55, 1.0), Color(0.6, 0.85, 0.5, 0.15), Color(0.7, 0.95, 0.55, 0.9), Color(0.7, 0.95, 0.55, 0.0)])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.07, 0.07)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	q.material = m
	p.draw_pass_1 = q
	p.emitting = false
	return p

# ------------------------------------------------------------------------------------------------ boucle

func _process(dt: float) -> void:
	var j: Node3D = monde.joueur if "joueur" in monde else null
	if j == null or not is_instance_valid(j):
		return
	var dedans: bool = monde._sous_terre_actif
	var p := j.global_position
	_temps += dt
	var vent := FeuFixe.vent
	var imp := arg("env-vent")
	if imp != "":
		var f := 0.35 + 0.55 * (0.5 - 0.5 * cos(_temps * TAU / 20.0)) if imp == "ramp" else float(imp)
		vent = Vector3(0.9, 0.0, 0.42).normalized() * f
		FeuFixe.regler_vent(vent)
	_mesurer()
	var force := Vector2(vent.x, vent.z).length()
	_force_vent = lerpf(_force_vent, force, minf(dt * 3.0, 1.0))
	if neige_vent != null and _vf["neige"]:
		_neige(dt, p, dedans, vent)
	if brouillard != null and _vf["brume"]:
		_brume(dedans, j)
	if faune != null and _vf["faune"]:
		_faune(dt, p, dedans, j)

## Active / coupe chaque essai selon la variante du banc (les nœuds restent créés : seul leur affichage change).
func _regler_variante(v: String) -> void:
	_var = v
	var n := v in ["neige", "tout"]
	var b := v in ["brume", "tout"]
	var f := v in ["faune", "tout"]
	var fl := v in ["flammes", "tout"]
	_vf = {"neige": n, "brume": b, "faune": f}
	if monde.neige != null:
		monde.neige.emitting = not n
	if neige_vent != null:
		neige_vent.visible = n
		neige_vent.emitting = n
	if poudrerie != null and not n:
		poudrerie.emitting = false
		poudrerie.visible = false
	if cendre != null and not n:
		cendre.emitting = false
	if brouillard != null:
		brouillard.visible = b
		(monde._env as Environment).fog_enabled = not b
	if faune != null:
		faune.visible = f
	if lucioles != null and not f:
		lucioles.emitting = false
	for fn in _flammes:
		fn.visible = fl

func _banc() -> void:
	if monde.village == null or not monde.village.prets:
		return    # le monde finit de se construire : ne pas mesurer le chargement
	_images += 1
	if _images < 100:
		return
	_b_n += 1
	var rid := get_viewport().get_viewport_rid()
	if _b_n > 40 and _b_n <= 130:    # 40 images de reprise après chaque permutation, puis 90 mesurées
		_b_buf_g.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		_b_buf_c.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		_b_buf_f.append(Engine.get_frames_per_second())
	if _b_n >= 130:
		var nom := _b_ordre[_b_i]
		for tab: Array in [[_b_gpu, _b_buf_g], [_b_cpu, _b_buf_c], [_b_fps, _b_buf_f]]:
			var d: Dictionary = tab[0]
			if not d.has(nom):
				d[nom] = []
			(d[nom] as Array).append(_med(tab[1]))
		_b_buf_g.clear()
		_b_buf_c.clear()
		_b_buf_f.clear()
		_b_n = 0
		_b_i += 1
		if _b_i >= _b_ordre.size():
			for nm: String in ["base", "neige", "brume", "faune", "flammes", "tout"]:
				print("ENVBENCH %-8s gpu_ms=%.2f cpu_ms=%.2f fps=%.0f (médianes de %d passages)" % [nm, _med_a(_b_gpu[nm]), _med_a(_b_cpu[nm]), _med_a(_b_fps[nm]), (_b_gpu[nm] as Array).size()])
			print("ENVBENCH FIN %s" % RenderingServer.get_video_adapter_name())
			_b_i = 0
			_bench = false
			_regler_variante("tout")
			return
		_regler_variante(_b_ordre[_b_i])

static func _med_a(a: Array) -> float:
	var b := a.duplicate()
	b.sort()
	return float(b[b.size() / 2]) if b.size() > 0 else 0.0

func _mesurer() -> void:
	if _bench:
		_banc()
		return
	if arg("env-fps") == "":
		return
	_images += 1
	if _images < 150:
		return    # préchauffage (shaders, chargement)
	var rid := get_viewport().get_viewport_rid()
	_fps.append(Engine.get_frames_per_second())
	_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	_cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
	if _fps.size() >= 60:
		print("ENVFPS fps=%.1f gpu_ms=%.2f cpu_ms=%.2f (médianes sur 60 images, %s)" % [_med(_fps), _med(_gpu), _med(_cpu), RenderingServer.get_video_adapter_name()])
		_fps.clear()
		_gpu.clear()
		_cpu.clear()

static func _med(a: Array[float]) -> float:
	var b := a.duplicate()
	b.sort()
	return b[b.size() / 2] if b.size() > 0 else 0.0

func _neige(dt: float, p: Vector3, dedans: bool, vent: Vector3) -> void:
	# l'ancienne neige s'éteint (ses flocons finissent leur chute) ; monde.gd continue de piloter sa visibilité
	if monde.neige != null:
		monde.neige.emitting = false
	neige_vent.visible = not dedans
	neige_vent.emitting = true
	# l'émetteur se décale CONTRE le vent : sinon, dans une forte rafale, les flocons nés à plus de 28 m sous le vent manquent
	var dir := Vector3(vent.x, 0, vent.z)
	var dec := dir.normalized() * -clampf(dir.length_squared() * 14.0, 0.0, 12.0) if dir.length() > 0.001 else Vector3.ZERO
	neige_vent.global_position = p + Vector3(0, 10, 0) + dec
	# poudrerie : seulement dehors, sur la neige, quand la rafale dépasse ~0,45 (ratio 0 → 1 vers 0,85)
	var sur_neige := (not dedans) and Sol.est_neige(p.x, p.z)
	var ratio := smoothstep(0.45, 0.85, _force_vent) if sur_neige else 0.0
	poudrerie.visible = ratio > 0.01
	poudrerie.emitting = ratio > 0.01
	poudrerie.amount_ratio = maxf(ratio, 0.01)
	poudrerie.global_position = p + Vector3(0, 0.15, 0) + dec * 0.4
	# cendre : suit le feu actif le plus proche (à moins de 30 m), 2 fois par seconde
	_t_feu -= dt
	if _t_feu <= 0.0:
		_t_feu = 0.5
		var meilleur: Node3D = null
		var dmin := 30.0
		if not dedans:
			for f in FeuFixe._actifs:
				if is_instance_valid(f) and f.visible and f.is_inside_tree():
					var d := f.global_position.distance_to(p)
					if d < dmin:
						dmin = d
						meilleur = f
		cendre.emitting = meilleur != null
		if meilleur != null:
			cendre.global_position = meilleur.global_position + Vector3(0, 0.9, 0)

func _brume(dedans: bool, j: Node3D) -> void:
	var env: Environment = monde._env
	var cam: Camera3D = j.camera if "camera" in j else null
	if cam == null:
		return
	if brouillard.get_parent() != cam:
		brouillard.reparent(cam, false)
	# sous terre : la brume de la crypte / de la grotte (BrumePortee) reste celle du moteur
	brouillard.visible = not dedans
	env.fog_enabled = dedans
	if not dedans:
		brouillard_mat.set_shader_parameter("couleur", env.fog_light_color)
		brouillard_mat.set_shader_parameter("debut", env.fog_depth_begin)
		brouillard_mat.set_shader_parameter("fin", env.fog_depth_end)
		brouillard_mat.set_shader_parameter("courbe", env.fog_depth_curve)
		if arg("env-brume-coupe", "1") == "1":    # --env-brume-coupe=0 : sans (l'arrière-plan lointain est alors recouvert)
			brouillard_mat.set_shader_parameter("coupe", cam.far - 1.5)

func _faune(dt: float, p: Vector3, dedans: bool, j: Node3D) -> void:
	var t := Time.get_ticks_msec() * 0.001
	var heure: float = monde.cycle.heure if monde.cycle != null else 12.0   # FeuFixe.jour n'est pas mis à jour en mode capture
	var jour := smoothstep(7.5, 10.0, heure) * (1.0 - smoothstep(16.5, 18.5, heure))
	# chauves-souris : sous terre seulement, en rond autour du joueur à hauteur de plafond
	for c: Dictionary in chauves:
		var n: Node3D = c["n"]
		n.visible = dedans
		if dedans:
			var a: float = t * float(c["v"]) * float(c["sens"]) + float(c["ph"])
			var r: float = float(c["r"]) + sin(t * 0.37 + float(c["ph"])) * 1.2
			var h: float = float(c["h"]) + sin(t * 0.9 + float(c["ph"]) * 2.0) * 0.25
			var cible := p + Vector3(cos(a) * r, h, sin(a) * r)
			var avant := (n.global_position)
			n.global_position = cible
			var tang := Vector3(-sin(a), 0, cos(a)) * float(c["sens"])
			n.look_at(cible + tang, Vector3.UP)
			n.rotate_object_local(Vector3.UP, PI)   # le modèle regarde vers +Z
			n.rotation.z += sin(t * 1.3 + float(c["ph"])) * 0.18
			if avant == Vector3.ZERO:
				n.global_position = cible
	# corbeaux : dehors, de jour (jour > 0,3), en cercles lents à 13-24 m de haut
	for c: Dictionary in corbeaux:
		var n: Node3D = c["n"]
		n.visible = (not dedans) and jour > 0.3
		if n.visible:
			var a: float = t * float(c["v"]) + float(c["ph"])
			var r: float = float(c["r"])
			var x := p.x + cos(a) * r
			var z := p.z + sin(a) * r
			var y: float = float(monde.hauteur(x, z)) + float(c["h"]) + sin(t * 0.5 + float(c["ph"])) * 1.5
			n.global_position = Vector3(x, y, z)
			var tang := Vector3(-sin(a), -0.05, cos(a))
			n.look_at(n.global_position + tang, Vector3.UP)
			n.rotation.z += -0.35    # inclinée dans le virage
	# lucioles : dehors, la nuit
	if lucioles != null:
		var actif := (not dedans) and jour < 0.15
		lucioles.emitting = actif
		lucioles.visible = actif
		lucioles.global_position = p + Vector3(0, 1.0, 0)
