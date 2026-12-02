class_name PixelFxEclaboussure
extends Node3D
## Éclaboussure d'eau PIXEL (fx/eau_v2), au niveau des sorts PixelFX : de vraies gouttes qui suivent une balistique (gravité) et un plan d'anneaux posé à plat.
## - Gouttes : MultiMesh de carrés face caméra calés sur les pixels de l'écran (shaders/eau_gouttes.gdshader) : cœur + un pixel de liseré, reflet blanc.
##   Elles montent, retombent en arc, et chaque goutte qui touche la surface replonge en un petit anneau.
## - Anneaux : un plan horizontal (shaders/eau_anneaux.gdshader) où 12 sources au plus tracent deux anneaux concentriques et une plaque d'écume qui
##   s'effrite par texels de 1/16 m (jamais d'alpha).
## Taille selon la cause : pas (quelques gouttes) < course < saut / petit objet < chute du joueur, d'un corps ou d'un objet lourd.
## Plouf (fx/eau_plouf_1202, retour exe 10 « la colonne d'eau, c'est trop ») : PLUS de colonne, une gerbe BASSE et LARGE en éventail
## (0,5 à 0,85 m de haut selon la force, retombée en moins de 0,8 s sous une gravité plus sèche G_PLOUF) ; l'anneau d'onde à plat reste.
## Sortie de l'eau : des gouttes se détachent du personnage et tombent. Jamais d'effet permanent sur l'eau. Réglage : PixelFxLoin.eau_pixel().
## Appel : PixelFxEclaboussure.jouer("pas" | "course" | "plouf" | "sortie", point_sur_la_surface, force)

const SH_GOUTTES := preload("res://shaders/eau_gouttes.gdshader")
const SH_ANNEAUX := preload("res://shaders/eau_anneaux.gdshader")
const MAX_ACTIFS := 8
const POOL_GARDE := 6
const G := 7.5                 # gravité stylisée (m/s²) : retombées lisibles à 60 IPS
const G_PLOUF := 12.0          # plouf : gravité plus sèche, la gerbe retombe vite (< 0,8 s)
const H_PLOUF_MIN := 0.5       # m : hauteur max des gouttes d'un petit plouf (caillou)
const H_PLOUF_MAX := 0.82      # m : hauteur max des gouttes de la plus grosse chute
const MAX_GOUTTES := 48
const MAX_SOURCES := 12
const PORTEE := 45.0           # m : au-delà, rien

static var _libres: Array[PixelFxEclaboussure] = []
static var _actifs: Array[PixelFxEclaboussure] = []
static var lancees := 0        # compteur (tests)
static var _mat_gouttes: ShaderMaterial
static var _mesh_gouttes: QuadMesh
static var derniere := {}      # dernier plouf : {"t": ms, "p": Vector3} (anti-doublon réception + scan)

var _mmi: MultiMeshInstance3D
var _plan: MeshInstance3D
var _mat_anneaux: ShaderMaterial
var _y := 0.0
var _age := 0.0
var _duree := 1.0
var _g := G                    # gravité de cette éclaboussure
var _type := ""                # cause (pas, course, plouf, sortie)
var _fin_sources := 0.0
# gouttes : tableaux parallèles
var _gp := PackedVector3Array()
var _gv := PackedVector3Array()
var _gs := PackedFloat32Array()     # taille (m)
var _gton := PackedFloat32Array()   # 0 eau, 1 écume
var _gdelai := PackedFloat32Array()
var _gvie := PackedFloat32Array()   # temps vécu
var _gmicro := PackedFloat32Array() # rayon de l'anneau de retombée (0 = pas d'anneau)
var _src: Array = []                # [x, z, t0, duree, rayon]
var _rng := RandomNumberGenerator.new()

# ---------------------------------------------------------------- API

static func jouer(type: String, point: Vector3, force := 1.0, parent: Node = null) -> PixelFxEclaboussure:
	if _actifs.size() >= MAX_ACTIFS:
		return null
	if parent == null:
		var arbre := Engine.get_main_loop() as SceneTree
		if arbre == null:
			return null
		parent = arbre.current_scene if arbre.current_scene != null else arbre.root
		var cam := parent.get_viewport().get_camera_3d() if parent.is_inside_tree() else null
		if cam != null and cam.global_position.distance_to(point) > PORTEE:
			return null
	var n := _prendre()
	if n.get_parent() != parent:
		if n.get_parent() != null:
			n.get_parent().remove_child(n)
		parent.add_child(n)
	n._lancer(type, point, force)
	_actifs.append(n)
	lancees += 1
	return n

static func actifs() -> int:
	return _actifs.size()

static func tout_arreter() -> void:
	for n in _actifs.duplicate():
		n._liberer()

static func _prendre() -> PixelFxEclaboussure:
	while not _libres.is_empty():
		var n: PixelFxEclaboussure = _libres.pop_back()
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			return n
	return PixelFxEclaboussure.new()

## Luminosité ambiante (jour 1, nuit ~0,55) : celle de PixelFxMonde, posée par monde.gd.
static func _lum() -> float:
	return clampf(PixelFxMonde.lum * 1.12, 0.0, 1.0)

# ---------------------------------------------------------------- nœud

func _init() -> void:
	if _mat_gouttes == null:
		_mat_gouttes = ShaderMaterial.new()
		_mat_gouttes.shader = SH_GOUTTES
		_mat_gouttes.render_priority = 6
		_mesh_gouttes = QuadMesh.new()
		_mesh_gouttes.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _mesh_gouttes
	mm.instance_count = MAX_GOUTTES
	mm.visible_instance_count = 0
	_mmi = MultiMeshInstance3D.new()
	_mmi.multimesh = mm
	_mmi.material_override = _mat_gouttes
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_mmi.extra_cull_margin = 8.0
	_mmi.top_level = true   # les gouttes sont en coordonnées du monde
	add_child(_mmi)
	_mat_anneaux = ShaderMaterial.new()
	_mat_anneaux.shader = SH_ANNEAUX
	_mat_anneaux.render_priority = 5
	var pm := PlaneMesh.new()
	pm.size = Vector2.ONE
	_plan = MeshInstance3D.new()
	_plan.mesh = pm
	_plan.material_override = _mat_anneaux
	_plan.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_plan.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(_plan)
	visible = false
	set_process(false)
	process_priority = 110

func _lancer(type: String, point: Vector3, force: float) -> void:
	_rng.randomize()
	_age = 0.0
	_y = point.y
	global_position = Vector3(point.x, point.y + 0.03, point.z)
	_mmi.global_transform = Transform3D.IDENTITY
	_gp.clear(); _gv.clear(); _gs.clear(); _gton.clear(); _gdelai.clear(); _gvie.clear(); _gmicro.clear()
	_src.clear()
	_type = type
	_g = G_PLOUF if type == "plouf" else G
	var rmax := 0.5
	match type:
		"pas":
			rmax = 0.34 + 0.12 * (force - 1.0)
			_src.append([0.0, 0.0, 0.0, 0.65, rmax])
			# éventail : gouttes séparées, réparties régulièrement autour du pied, qui retombent à 0,25-0,6 m (pas d'amas central)
			var n := 5 + _rng.randi_range(0, 1)
			var a0 := _rng.randf() * TAU
			for i in n:
				_goutte_jet(Vector3.ZERO, _rng.randf_range(1.5, 2.1), _rng.randf_range(0.75, 1.25), _rng.randf_range(0.03, 0.04), 0.0, 0.0, 0.0,
					a0 + TAU * (float(i) + _rng.randf_range(-0.2, 0.2)) / float(n))
		"course":
			rmax = 0.55
			_src.append([0.0, 0.0, 0.0, 0.75, rmax])
			var a1 := _rng.randf() * TAU
			for i in 8:
				_goutte_jet(Vector3.ZERO, _rng.randf_range(1.7, 2.6), _rng.randf_range(0.8, 1.5), _rng.randf_range(0.03, 0.045), 0.0, 0.0, 0.0,
					a1 + TAU * (float(i) + _rng.randf_range(-0.2, 0.2)) / 8.0)
		"plouf":
			var s := clampf((force - 0.5) / 1.7, 0.0, 1.0)   # 0 = caillou / petit saut, 1 = grosse chute
			rmax = lerpf(0.8, 2.3, s)
			_src.append([0.0, 0.0, 0.0, lerpf(0.95, 1.7, s), rmax])
			# gerbe basse et large (plus de colonne) : vitesse verticale bornée par la hauteur visée, couronne en éventail régulier
			var vy_max := sqrt(2.0 * G_PLOUF * lerpf(H_PLOUF_MIN, H_PLOUF_MAX, s))
			var nk := int(lerpf(12.0, 26.0, s))
			var a0 := _rng.randf() * TAU
			for i in nk:
				_goutte_jet(Vector3.ZERO, vy_max * _rng.randf_range(0.72, 1.0), _rng.randf_range(lerpf(1.1, 1.7, s), lerpf(1.7, 2.7, s)),
					_rng.randf_range(0.04, lerpf(0.055, 0.075, s)), _rng.randf() * 0.03, 0.1, 0.0, a0 + TAU * (float(i) + _rng.randf_range(-0.3, 0.3)) / float(nk))
			# cœur : gouttes plus basses près de l'impact (du corps sans faire de colonne)
			for i in int(lerpf(5.0, 12.0, s)):
				_goutte_jet(Vector3.ZERO, vy_max * _rng.randf_range(0.45, 0.75), _rng.randf_range(0.35, 0.9), _rng.randf_range(0.045, lerpf(0.06, 0.085, s)),
					_rng.randf() * 0.03, 0.12)
			# écume : petites gouttes blanches basses
			for i in int(lerpf(3.0, 8.0, s)):
				_goutte_jet(Vector3.ZERO, vy_max * _rng.randf_range(0.3, 0.55), _rng.randf_range(0.3, 1.0), 0.035, 0.0, 0.0, 1.0)
		"sortie":
			rmax = 0.34
			var n2 := 16
			for i in n2:
				# une goutte se détache du corps à une hauteur donnée et tombe (peu d'élan), à tour de rôle
				var a := _rng.randf() * TAU
				var r := _rng.randf_range(0.05, 0.3)
				var h := _rng.randf_range(0.15, 1.5)
				var v := Vector3(cos(a), 0.0, sin(a)) * _rng.randf_range(0.05, 0.35)
				_ajouter(Vector3(cos(a) * r, h, sin(a) * r), Vector3(v.x, _rng.randf_range(-0.2, 0.4), v.z), _rng.randf_range(0.04, 0.06), 0.0,
					_rng.randf() * 0.75, 0.16)
	_duree = 0.4
	for s2 in _src:
		_duree = maxf(_duree, float(s2[2]) + float(s2[3]))
	# durée des gouttes : vol le plus long (estimé) + anneaux de retombée
	for i in _gp.size():
		var vy := _gv[i].y
		var t_vol := (vy + sqrt(vy * vy + 2.0 * _g * maxf(_gp[i].y, 0.0))) / _g
		_duree = maxf(_duree, _gdelai[i] + t_vol + 0.55)
	_duree = minf(_duree, 2.6)
	_plan.visible = true
	_mmi.visible = true
	visible = true
	_mat_anneaux.set_shader_parameter("lum", _lum())
	_mat_gouttes.set_shader_parameter("lum", _lum())
	_dimensionner_plan(rmax)
	set_process(true)
	_maj(0.0)

## Une goutte projetée depuis le point d'impact : vitesse verticale `vy`, vitesse horizontale `vh` dans une direction au hasard.
func _goutte_jet(depart: Vector3, vy: float, vh: float, taille: float, delai: float, anneau: float, ton := 0.0, angle := -1.0) -> void:
	var a := _rng.randf() * TAU if angle < 0.0 else angle
	var ecart := Vector3(cos(a), 0.0, sin(a)) * (0.07 if angle >= 0.0 else 0.0)   # les gouttes en éventail partent déjà écartées
	_ajouter(depart + Vector3(0, 0.02, 0) + ecart, Vector3(cos(a) * vh, vy, sin(a) * vh), taille, ton, delai, anneau)

func _ajouter(p: Vector3, v: Vector3, taille: float, ton: float, delai: float, anneau: float) -> void:
	if _gp.size() >= MAX_GOUTTES:
		return
	_gp.append(p); _gv.append(v); _gs.append(taille); _gton.append(ton); _gdelai.append(delai); _gvie.append(0.0); _gmicro.append(anneau)

func _dimensionner_plan(rmax: float) -> void:
	# assez large pour l'anneau principal ET les gouttes qui retombent autour
	var demi := rmax + 0.45 + (1.0 if rmax > 0.5 else 0.35)
	(_plan.mesh as PlaneMesh).size = Vector2(demi * 2.0, demi * 2.0)

func _liberer() -> void:
	set_process(false)
	visible = false
	_actifs.erase(self)
	if is_inside_tree() and _libres.size() < POOL_GARDE:
		_libres.append(self)
	else:
		if get_parent() != null:
			get_parent().remove_child(self)
		queue_free()

func _exit_tree() -> void:
	_actifs.erase(self)
	_libres.erase(self)

func _process(dt: float) -> void:
	_age += dt
	if _age >= _duree:
		_liberer()
		return
	_maj(dt)

## Intègre les gouttes (gravité), crée les anneaux de retombée, pousse l'état au shader.
func _maj(dt: float) -> void:
	var mm := _mmi.multimesh
	var n_vis := 0
	for i in _gp.size():
		if _gvie[i] < -0.5:
			continue   # déjà retombée
		if _age < _gdelai[i]:
			continue
		_gvie[i] += dt
		if dt > 0.0:
			_gv[i].y -= _g * dt
			_gp[i] += _gv[i] * dt
		var p := _gp[i]
		if p.y <= 0.0 and _gv[i].y < 0.0 and _gvie[i] > 0.02:
			# elle touche la surface : petit anneau si elle est assez grosse, puis disparaît
			if _gmicro[i] > 0.0 and _src.size() < MAX_SOURCES:
				_src.append([p.x, p.z, _age, 0.5, _gmicro[i] * (0.8 + 0.5 * _gs[i] / 0.04)])
			_gvie[i] = -1.0
			continue
		# les gouttes s'éteignent par damier en fin de vie si elles n'ont pas retouché l'eau (filet de sécurité)
		var op := 1.0 if _gvie[i] < 3.0 else 0.0
		mm.set_instance_transform(n_vis, Transform3D(Basis.IDENTITY, global_position - Vector3(0, 0.03, 0) + p))
		mm.set_instance_custom_data(n_vis, Color(_gs[i], _gton[i], op, 0.0))
		n_vis += 1
	mm.visible_instance_count = n_vis
	# sources d'anneaux
	var em := PackedVector4Array()
	em.resize(MAX_SOURCES)
	for k in MAX_SOURCES:
		em[k] = Vector4(0, 0, -1.0, 0.1)
	var k2 := 0
	for s in _src:
		var t := (_age - float(s[2])) / float(s[3])
		if t < 0.0 or t >= 1.0 or k2 >= MAX_SOURCES:
			continue
		em[k2] = Vector4(float(s[0]), float(s[1]), t, float(s[4]))
		k2 += 1
	_mat_anneaux.set_shader_parameter("em", em)
