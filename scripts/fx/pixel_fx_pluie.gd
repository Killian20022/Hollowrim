class_name PixelFxPluie
extends Node3D
## Pluie PixelFX de la météo (fx/meteo, 2026-12-01) : variante « weather/rain » du pack PixelFX, refaite pour la 3D du jeu.
## Trois couches, toutes suivant le joueur (coût indépendant de la taille de la carte) :
##  - gouttes : GPUParticles3D (TOTAL alloués une fois ; la densité passe par amount_ratio), chaque goutte est un trait de 1 pixel projeté (shaders/pixel_fx_goutte) ;
##  - impacts au sol : MultiMesh (anneau de N instances, MAX_IMPACTS), couronne de quelques pixels (shaders/pixel_fx_impact), posés sur le relief par `hauteur`
##    (Callable x,z -> y) ; JAMAIS sur l'eau libre (la pluie sur l'eau est PixelFxEau.pluie : anneaux plats) ;
##  - bancs de brume basse : MultiMesh de BANCS cartes tramées (shaders/pixel_fx_brume), recyclées autour du joueur, dérivent avec le vent.
## API : `regler(pluie, brume, vent: Vector3, teinte_brume: Color, jour: float)` à chaque image (peu coûteux : n'écrit que ce qui a changé), `centrer(p)`.

const SH_GOUTTE := preload("res://shaders/pixel_fx_goutte.gdshader")
const SH_IMPACT := preload("res://shaders/pixel_fx_impact.gdshader")
const SH_BRUME := preload("res://shaders/pixel_fx_brume.gdshader")
const TOTAL := 3400            # gouttes allouées
const MAX_IMPACTS := 110
const BANCS := 34
const RAYON_BANCS := 34.0
const DUREE_IMPACT := 0.32

var hauteur: Callable          # (x, z) -> y du sol ; absent : y du joueur
var en_eau: Callable           # (x, z) -> bool : eau libre (pas d'impact au sol)
var gouttes: GPUParticles3D
var impacts: MultiMeshInstance3D
var bancs: MultiMeshInstance3D
var _mat_g: ShaderMaterial
var _mat_i: ShaderMaterial
var _mat_b: ShaderMaterial
var _mm_i: MultiMesh
var _mm_b: MultiMesh
var _prochain := 0
var _reste := 0.0
var _pluie := 0.0
var _brume := 0.0
var _vent_pris := Vector3(99, 99, 99)
var _centre := Vector3.ZERO
var _avant := Vector3(0, 0, -1)
var _t := 0.0
var _bancs_pos: Array[Vector3] = []
var _bancs_init := false
var nb_impacts := 0            # compteur (tests)
var rng := RandomNumberGenerator.new()

static func creer(parent: Node, hauteur_: Callable = Callable(), en_eau_: Callable = Callable()) -> PixelFxPluie:
	var n := PixelFxPluie.new()
	n.name = "PixelFxPluie"
	n.hauteur = hauteur_
	n.en_eau = en_eau_
	parent.add_child(n)
	return n

func _ready() -> void:
	rng.seed = 20261201
	# --- gouttes
	gouttes = GPUParticles3D.new()
	gouttes.amount = TOTAL
	gouttes.lifetime = 1.15
	gouttes.preprocess = 1.15
	gouttes.local_coords = false
	gouttes.amount_ratio = 0.0
	gouttes.emitting = false
	gouttes.visibility_aabb = AABB(Vector3(-40, -30, -40), Vector3(80, 50, 80))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(24, 1, 24)
	pm.direction = Vector3(0.08, -1, 0.03)
	pm.spread = 1.5
	pm.initial_velocity_min = 13.0
	pm.initial_velocity_max = 17.0
	pm.gravity = Vector3.ZERO
	pm.scale_min = 1.0
	pm.scale_max = 1.0
	gouttes.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	_mat_g = ShaderMaterial.new()
	_mat_g.shader = SH_GOUTTE
	q.material = _mat_g
	gouttes.draw_pass_1 = q
	gouttes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(gouttes)
	# --- impacts
	_mm_i = MultiMesh.new()
	_mm_i.transform_format = MultiMesh.TRANSFORM_3D
	_mm_i.use_custom_data = true
	var qi := QuadMesh.new()
	qi.size = Vector2.ONE
	_mat_i = ShaderMaterial.new()
	_mat_i.shader = SH_IMPACT
	qi.material = _mat_i
	_mm_i.mesh = qi
	_mm_i.instance_count = MAX_IMPACTS
	for i in MAX_IMPACTS:
		_mm_i.set_instance_transform(i, Transform3D(Basis(), Vector3(0, -1000, 0)))
		_mm_i.set_instance_custom_data(i, Color(-100, 0, 0, 0))
	impacts = MultiMeshInstance3D.new()
	impacts.multimesh = _mm_i
	impacts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	impacts.custom_aabb = AABB(Vector3(-60, -60, -60), Vector3(120, 120, 120))
	impacts.visible = false
	add_child(impacts)
	# --- bancs de brume
	_mm_b = MultiMesh.new()
	_mm_b.transform_format = MultiMesh.TRANSFORM_3D
	var qb := QuadMesh.new()
	qb.size = Vector2.ONE
	_mat_b = ShaderMaterial.new()
	_mat_b.shader = SH_BRUME
	qb.material = _mat_b
	_mm_b.mesh = qb
	_mm_b.instance_count = BANCS
	bancs = MultiMeshInstance3D.new()
	bancs.multimesh = _mm_b
	bancs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bancs.custom_aabb = AABB(Vector3(-80, -20, -80), Vector3(160, 40, 160))
	bancs.visible = false
	add_child(bancs)

## Réglage de l'image : `pluie` 0..1 (densité), `brume` 0..1 (bancs), `vent` (vecteur, m/s ressentis ~0..1), `jour` 0..1 (teinte des gouttes).
func regler(pluie: float, brume: float, vent: Vector3, teinte_brume: Color, jour: float) -> void:
	_pluie = pluie
	# Bancs de brume basse SUPPRIMÉS (2026-12-03, retour exe 11) : des masses de brouillard dérivant à 3-15 m autour du joueur.
	_brume = 0.0
	var actif := pluie > 0.01
	gouttes.emitting = actif
	gouttes.visible = actif
	gouttes.amount_ratio = clampf(pluie, 0.0, 1.0) if actif else 0.0
	impacts.visible = actif
	bancs.visible = false
	if (vent - _vent_pris).length() > 0.03:
		_vent_pris = vent
		var pm := gouttes.process_material as ParticleProcessMaterial
		var d := Vector3(vent.x * 0.32, -1.0, vent.z * 0.32).normalized()
		pm.direction = d
		_mat_g.set_shader_parameter("chute", d * 15.0)
	_mat_g.set_shader_parameter("tete", Color(0.66, 0.78, 0.94).lerp(Color(0.82, 0.91, 1.0), 1.0 - jour * 0.35))
	_mat_g.set_shader_parameter("queue", Color(0.26, 0.38, 0.60).lerp(Color(0.42, 0.55, 0.76), jour))
	_mat_i.set_shader_parameter("clair", Color(0.74, 0.86, 1.0).lerp(Color(0.62, 0.74, 0.92), jour))
	_mat_i.set_shader_parameter("ombre", Color(0.36, 0.48, 0.70).lerp(Color(0.40, 0.52, 0.72), jour))
	_mat_b.set_shader_parameter("teinte", teinte_brume)
	_mat_b.set_shader_parameter("densite", clampf(brume, 0.0, 1.0) * 0.85)

func centrer(p: Vector3, avant: Vector3) -> void:
	_centre = p
	_avant = avant
	gouttes.global_position = p + Vector3(0, 12, 0)

func _process(dt: float) -> void:
	_t += dt
	_mat_i.set_shader_parameter("maintenant", _t)
	_mat_b.set_shader_parameter("temps", _t)
	if _pluie > 0.01:
		_reste += dt * 75.0 * _pluie
		while _reste >= 1.0:
			_reste -= 1.0
			_impact()
	if _brume > 0.02:
		_bancs_maj(dt)

func _impact() -> void:
	# 75 % dans le champ de vision (±55°) : seuls ces points se voient
	var a := atan2(_avant.x, -_avant.z) if _avant.length() > 0.1 else 0.0
	var ang := a + (rng.randf_range(-0.96, 0.96) if rng.randf() < 0.75 else rng.randf_range(-PI, PI))
	var r := lerpf(1.8, 17.0, sqrt(rng.randf()))
	var x := _centre.x + sin(ang) * r
	var z := _centre.z - cos(ang) * r
	if en_eau.is_valid() and en_eau.call(x, z):
		return
	var y := float(hauteur.call(x, z)) if hauteur.is_valid() else _centre.y - 1.0
	_mm_i.set_instance_transform(_prochain, Transform3D(Basis(), Vector3(x, y + 0.04, z)))
	_mm_i.set_instance_custom_data(_prochain, Color(_t, 0, 0, 0))
	_prochain = (_prochain + 1) % MAX_IMPACTS
	nb_impacts += 1

func _bancs_maj(dt: float) -> void:
	if not _bancs_init:
		_bancs_init = true
		for i in BANCS:
			_bancs_pos.append(_tirer_banc(true))
	var derive := Vector3(_vent_pris.x, 0, _vent_pris.z) * 1.4 + Vector3(0.25, 0, 0.1)
	for i in BANCS:
		var p := _bancs_pos[i] + derive * dt
		var d := Vector2(p.x - _centre.x, p.z - _centre.z)
		if d.length() > RAYON_BANCS:
			p = _tirer_banc(false)
		elif hauteur.is_valid():
			p.y = lerpf(p.y, float(hauteur.call(p.x, p.z)) + 0.9, minf(dt * 0.6, 1.0))
		_bancs_pos[i] = p
		var s := 7.0 + 8.0 * fposmod(float(i) * 0.6180339, 1.0)
		_mm_b.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(s, s, s)), p))

func _tirer_banc(partout: bool) -> Vector3:
	var ang := rng.randf() * TAU
	var r := RAYON_BANCS * (sqrt(rng.randf()) if partout else rng.randf_range(0.75, 0.98))
	if not partout:
		# renaissance du côté d'où vient le vent (sinon un banc qui sort réapparaît dans le dos)
		ang = atan2(-_vent_pris.x, _vent_pris.z) + rng.randf_range(-1.4, 1.4)
	var x := _centre.x + sin(ang) * r
	var z := _centre.z - cos(ang) * r
	var y := (float(hauteur.call(x, z)) if hauteur.is_valid() else _centre.y - 1.0) + 0.9
	return Vector3(x, y, z)
