class_name PixelFxPlat
extends MeshInstance3D
## Effet PixelFX POSÉ À PLAT (fx/pixelfx_v2) : un sprite d'eau (ondes, éclaboussure, gouttes) étalé sur le plan de la surface,
## remis à l'échelle en profondeur (les sprites PixelFX sont écrasés : SY ~ 0,2-0,3). Même planche, même JSON que PixelFx
## (PixelFx.charger) ; shader shaders/pixel_fx_plat.gdshader (filtre au plus proche, passe par le grain PS1 de ps1_post).
##   PixelFxPlat.jouer("eau_ondes", point_surface, {"echelle": 1.0, "boucle": true, "ecrasement": 0.26})  -> nœud ; .arreter()
## Pas de pool : quelques instances seulement (MAX), libérées à la fin.

const SH := preload("res://shaders/pixel_fx_plat.gdshader")
const MAX := 14
static var _en_cours: Array[PixelFxPlat] = []
static var _mats := {}
static var _plan: PlaneMesh

var _p: PixelFx.Planche
var _t := 0.0
var _i := -1
var _boucle := false
var _loin := Vector2.ZERO
var _alpha_base := 1.0
var _duree := 0.0
var _vitesse := 1.0

## opts : parent, echelle, boucle, duree, vitesse, ecrasement (rapport vertical du sprite : 0,26 ondes, 0,22 gerbe), teinte (Color),
## loin (Vector2 : fondu de distance ; invisible sous x m, plein au-delà de y m), retard (décale la phase : s).
static func jouer(nom: String, position: Vector3, opts: Dictionary = {}) -> PixelFxPlat:
	if not PixelFx.actif:
		return null
	var p := PixelFx.charger(nom)
	if p == null:
		return null
	_en_cours = _en_cours.filter(func(n: PixelFxPlat) -> bool: return is_instance_valid(n))
	if _en_cours.size() >= MAX:
		return null
	var parent: Node = opts.get("parent", null)
	if parent == null:
		var arbre := Engine.get_main_loop() as SceneTree
		parent = arbre.current_scene if arbre.current_scene != null else arbre.root
	var n := PixelFxPlat.new()
	parent.add_child(n)
	n._demarrer(p, nom, position, opts)
	_en_cours.append(n)
	return n

func _demarrer(p: PixelFx.Planche, nom: String, position: Vector3, opts: Dictionary) -> void:
	_p = p
	if _plan == null:
		_plan = PlaneMesh.new()
		_plan.size = Vector2.ONE
		_plan.orientation = PlaneMesh.FACE_Y
	mesh = _plan
	if not _mats.has(nom):
		var m := ShaderMaterial.new()
		m.shader = SH
		m.set_shader_parameter("planche", (p.mat.get_shader_parameter("planche") as Texture2D))
		m.set_shader_parameter("eclat", float(p.mat.get_shader_parameter("eclat")))
		_mats[nom] = m
	material_override = _mats[nom]
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	extra_cull_margin = 4.0
	global_position = position
	var e := float(opts.get("echelle", 1.0))
	var sy := float(opts.get("ecrasement", 0.26))
	set_instance_shader_parameter("taille_m", Vector2(p.taille.x * p.m_px * e, p.taille.y * p.m_px * e / sy))
	set_instance_shader_parameter("pivot", Vector2(p.pivot.x / p.taille.x, p.pivot.y / p.taille.y))
	_boucle = bool(opts.get("boucle", p.boucle))
	_duree = float(opts.get("duree", 0.0))
	_vitesse = float(opts.get("vitesse", 1.0))
	_loin = opts.get("loin", Vector2.ZERO)
	var c: Color = opts.get("teinte", Color.WHITE)
	_alpha_base = c.a
	set_instance_shader_parameter("teinte", Vector4(c.r, c.g, c.b, c.a))
	_t = float(opts.get("retard", 0.0))
	_poser(0)

func arreter() -> void:
	_en_cours.erase(self)
	queue_free()

func _poser(i: int) -> void:
	_i = i
	set_instance_shader_parameter("cadre", _p.cadres[i])

func _process(dt: float) -> void:
	_t += dt * _vitesse
	if _duree > 0.0 and _t >= _duree:
		arreter()
		return
	var n := _p.cadres.size()
	var i := int(_t * _p.cadence)
	if i >= n:
		if _boucle:
			i = i % n
		else:
			arreter()
			return
	if i != _i:
		_poser(i)
	if _loin != Vector2.ZERO:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			var k := smoothstep(_loin.x, _loin.y, global_position.distance_to(cam.global_position))
			visible = k > 0.005
			var c := Vector4(1, 1, 1, _alpha_base * k)
			set_instance_shader_parameter("teinte", c)

func _exit_tree() -> void:
	_en_cours.erase(self)
