class_name Cascade
extends Node3D
## Cascade : nappe (géométrie Blender `Chute`, shader eau_chute) + falaise de blocs (`Falaise`, matière roche du jeu)
## + gouttelettes + écume au pied + brume discrète. Origine du nœud = LÈVRE (haut de l'eau amont) ; l'eau coule vers +X local
## (tourner le nœud pour l'orienter) et tombe de `hauteur` m ; `largeur` m de large.
## Le bassin d'arrivée est une Eau à part : lui passer `zone_turbulence()` dans ses options "turbulences".
## fx/eau_v2 (option PixelFX) : la nappe de Blender et les particules lisses laissent la place à un rideau PIXEL (maillage procédural à la
## largeur exacte du canal, shaders/eau_chute.gdshader), un pied d'écume et d'anneaux posé sur le bassin (shaders/eau_pied.gdshader) et des
## jets d'écume + de la bruine en carrés pixel (shaders/eau_bruine.gdshader, calculés par le GPU). Sans PixelFX : l'ancienne cascade.

const MODELE := "res://assets/modeles/eau/cascade.glb"
const SHADER := preload("res://shaders/eau_chute.gdshader")
const SH_PIED := preload("res://shaders/eau_pied.gdshader")
const SH_BRUINE := preload("res://shaders/eau_bruine.gdshader")
const DECALAGE_PIED := 0.45     # m : le rideau pixel se plaque contre la paroi, son pied est à cette distance de la lèvre
const N_JETS := 64
const N_BRUINE := 56
const H_MODELE := 1.5
const L_MODELE := 3.0

static var forcer_ancienne := false   # mesures A/B : garde l'ancienne cascade même avec l'eau pixel
var hauteur := 1.5
var largeur := 3.0
var cycle: Node = null
var temps_force := -1.0
var chute: MeshInstance3D
var falaise: MeshInstance3D
var materiau: ShaderMaterial
var gouttes: GPUParticles3D
var ecume: GPUParticles3D
var brume: GPUParticles3D
var _t_ciel := 0.0
# rideau pixel (fx/eau_v2)
var nappe_px: MeshInstance3D
var materiau_px: ShaderMaterial
var plan_pied: MeshInstance3D
var mat_pied: ShaderMaterial
var jets: MultiMeshInstance3D
var bruine: MultiMeshInstance3D
var _mode_px := false
var longueur_arc := 3.4
var pied_ext := 0.0

static func creer(h: float, l: float, options := {}) -> Cascade:
	var c := Cascade.new()
	c.name = "Cascade"
	c.hauteur = h
	c.largeur = l
	c.pied_ext = float(options.get("pied_ext", 0.0))
	c.construire(options)
	return c

## [centre Vector2 (monde), rayon, force] du pied de chute, à passer à Eau.creer (options "turbulences").
func zone_turbulence(rayon := 2.2, force := 1.0) -> Array:
	var p := global_transform * Vector3(0.55, 0.0, 0.0)
	return [Vector2(p.x, p.z), rayon, force]

func construire(options := {}) -> void:
	var scene := load(MODELE) as PackedScene
	var racine: Node = scene.instantiate()
	add_child(racine)
	chute = racine.find_child("Chute", true, false) as MeshInstance3D
	falaise = racine.find_child("Falaise", true, false) as MeshInstance3D
	# le modèle est exporté Y haut, à l'échelle H_MODELE × L_MODELE : on l'étire pour la hauteur / largeur demandées
	racine.scale = Vector3(1.0, hauteur / H_MODELE, largeur / L_MODELE)
	materiau = ShaderMaterial.new()
	materiau.shader = SHADER
	materiau.set_shader_parameter("ruido", Eau.texture_ruido())
	materiau.set_shader_parameter("echelle_y", hauteur / H_MODELE)
	for k in options.get("params", {}):
		materiau.set_shader_parameter(k, options["params"][k])
	chute.material_override = materiau
	chute.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	falaise.material_override = TexturesBati.m_roche()
	_particules()
	_construire_pixel()
	_appliquer_mode(PixelFxLoin.eau_pixel() and not forcer_ancienne)

func _particules() -> void:
	var h := hauteur
	var l := largeur
	# gouttelettes projetées hors de la nappe
	gouttes = GPUParticles3D.new()
	gouttes.name = "Gouttelettes"
	gouttes.amount = 70
	gouttes.lifetime = 0.9
	gouttes.local_coords = false
	gouttes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gouttes.visibility_aabb = AABB(Vector3(-3, -h - 2, -l), Vector3(7, h + 4, l * 2))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.12, h * 0.42, l * 0.42)
	pm.direction = Vector3(1, 0.15, 0)
	pm.spread = 55.0
	pm.initial_velocity_min = 0.35
	pm.initial_velocity_max = 1.1
	pm.gravity = Vector3(0, -7.0, 0)
	pm.scale_min = 0.7
	pm.scale_max = 1.4
	gouttes.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.035, 0.035)
	var mq := StandardMaterial3D.new()
	mq.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mq.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mq.albedo_color = Color(0.82, 0.9, 1.0)
	mq.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	mq.distance_fade_min_distance = 0.3
	mq.distance_fade_max_distance = 1.0
	q.material = mq
	gouttes.draw_pass_1 = q
	gouttes.position = Vector3(0.3, -h * 0.5, 0)
	add_child(gouttes)
	# écume projetée au pied
	ecume = GPUParticles3D.new()
	ecume.name = "EcumePied"
	ecume.amount = 48
	ecume.lifetime = 1.1
	ecume.local_coords = false
	ecume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ecume.visibility_aabb = AABB(Vector3(-2, -h - 1, -l), Vector3(6, 3, l * 2))
	var pe := ParticleProcessMaterial.new()
	pe.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pe.emission_box_extents = Vector3(0.35, 0.02, l * 0.4)
	pe.direction = Vector3(0.6, 1, 0)
	pe.spread = 40.0
	pe.initial_velocity_min = 0.5
	pe.initial_velocity_max = 1.6
	pe.gravity = Vector3(0, -6.5, 0)
	pe.scale_min = 0.8
	pe.scale_max = 2.0
	ecume.process_material = pe
	var qe := QuadMesh.new()
	qe.size = Vector2(0.05, 0.05)
	qe.material = mq
	ecume.draw_pass_1 = qe
	ecume.position = Vector3(0.7, -h + 0.03, 0)
	add_child(ecume)
	# brume discrète : voiles verticaux tramés au pied
	brume = GPUParticles3D.new()
	brume.name = "Brume"
	brume.amount = 8
	brume.lifetime = 5.0
	brume.preprocess = 5.0
	brume.local_coords = false
	brume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	brume.visibility_aabb = AABB(Vector3(-3, -h - 1, -l), Vector3(8, h + 3, l * 2))
	var pb := ParticleProcessMaterial.new()
	pb.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pb.emission_box_extents = Vector3(0.4, 0.1, l * 0.45)
	pb.direction = Vector3(0.5, 1, 0)
	pb.spread = 20.0
	pb.initial_velocity_min = 0.12
	pb.initial_velocity_max = 0.35
	pb.gravity = Vector3.ZERO
	pb.scale_min = 0.9
	pb.scale_max = 1.6
	var rampe := Gradient.new()
	rampe.set_color(0, Color(1, 1, 1, 0.0))
	rampe.set_color(1, Color(1, 1, 1, 0.0))
	rampe.add_point(0.25, Color(1, 1, 1, 0.45))
	rampe.add_point(0.6, Color(1, 1, 1, 0.3))
	var tr := GradientTexture1D.new()
	tr.gradient = rampe
	pb.color_ramp = tr
	brume.process_material = pb
	var qb := QuadMesh.new()
	qb.size = Vector2(1.4, 1.4)
	var mb := StandardMaterial3D.new()
	mb.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mb.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
	mb.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mb.vertex_color_use_as_albedo = true
	mb.albedo_color = Color(0.5, 0.58, 0.7)
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	var gr := Gradient.new()
	gr.set_color(0, Color(1, 1, 1, 1))
	gr.set_color(1, Color(1, 1, 1, 0))
	g.gradient = gr
	g.width = 64
	g.height = 64
	mb.albedo_texture = g
	qb.material = mb
	brume.draw_pass_1 = qb
	brume.position = Vector3(0.9, -h + 0.5, 0)
	add_child(brume)

## Nappe procédurale : course sur la lèvre à y = 0 (aucune bande en amont : le bief s'arrête exactement à la lèvre, rien ne se chevauche),
## chute qui se plaque contre la paroi (x = DECALAGE_PIED au pied), largeur = celle du canal. Sommets : R = distance au bord latéral (m / 0,5),
## G = progression 0 → 1, UV = (z, longueur d'arc) en mètres.
func _mesh_nappe() -> ArrayMesh:
	var nv := 26
	var nu := maxi(8, int(ceil(largeur * 6.0)))
	var pts: Array = []
	var arc := 0.0
	var prev := Vector2.ZERO
	for j in nv + 1:
		var s := float(j) / float(nv)
		var p := Vector2(DECALAGE_PIED * (1.0 - pow(1.0 - s, 3.0)), -hauteur * pow(s, 1.35))
		if j > 0:
			arc += p.distance_to(prev)
		prev = p
		pts.append([p.x, p.y, s, arc])
	longueur_arc = arc
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	for e: Array in pts:
		var demi := largeur * 0.5 * (1.0 + 0.04 * float(e[2]))
		for i in nu + 1:
			var z := (float(i) / float(nu) * 2.0 - 1.0) * demi
			verts.append(Vector3(e[0], e[1], z))
			uvs.append(Vector2(z, e[3]))
			cols.append(Color(clampf((demi - absf(z)) / 0.5, 0.0, 1.0), e[2], 0.0, 1.0))
			norms.append(Vector3(1, 0, 0))
	for j in nv:
		for i in nu:
			var a := j * (nu + 1) + i
			idx.append_array([a, a + 1, a + nu + 2, a, a + nu + 2, a + nu + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m

func _construire_pixel() -> void:
	var l := largeur
	var h := hauteur
	nappe_px = MeshInstance3D.new()
	nappe_px.name = "NappePixel"
	nappe_px.mesh = _mesh_nappe()
	materiau_px = ShaderMaterial.new()
	materiau_px.shader = SHADER
	materiau_px.set_shader_parameter("ruido", Eau.texture_ruido())
	materiau_px.set_shader_parameter("pixel_eau", true)
	materiau_px.set_shader_parameter("longueur", longueur_arc)
	nappe_px.material_override = materiau_px
	nappe_px.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(nappe_px)
	# pied : plan d'écume et d'anneaux posé sur le bassin (le nœud tourne avec la cascade, la grille de texels reste celle du monde)
	plan_pied = MeshInstance3D.new()
	plan_pied.name = "PiedPixel"
	var pm := PlaneMesh.new()
	pm.size = Vector2(3.8 + pied_ext, l + 3.2)
	plan_pied.mesh = pm
	mat_pied = ShaderMaterial.new()
	mat_pied.shader = SH_PIED
	mat_pied.render_priority = 5
	mat_pied.set_shader_parameter("demi", l * 0.5)
	mat_pied.set_shader_parameter("ext", pied_ext)
	plan_pied.material_override = mat_pied
	plan_pied.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plan_pied.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	plan_pied.position = Vector3(1.55 + pied_ext * 0.5, -h + 0.035, 0.0)
	add_child(plan_pied)
	jets = _carres("JetsPixel", 0, N_JETS)
	bruine = _carres("BruinePixel", 1, N_BRUINE)
	for n: Node3D in [nappe_px, plan_pied, jets, bruine]:
		(n as GeometryInstance3D).visibility_range_end = 90.0

## Carrés pixel dont le GPU calcule les positions (shaders/eau_bruine.gdshader) : `mode` 0 = jets d'écume, 1 = bruine.
func _carres(nom: String, mode: int, n: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	mm.mesh = q
	mm.instance_count = n
	for i in n:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
	var mi := MultiMeshInstance3D.new()
	mi.name = nom
	mi.multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = SH_BRUINE
	m.render_priority = 6
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("larg", largeur)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.custom_aabb = AABB(Vector3(-0.5, -0.6, -largeur * 0.5 - 1.5), Vector3(4.5, hauteur + 2.0, largeur + 3.0))
	mi.position = Vector3(0.0, -hauteur + 0.03, 0.0)
	add_child(mi)
	return mi

## Bascule ancienne cascade (nappe de Blender + particules lisses) / rideau pixel selon l'option PixelFX.
func _appliquer_mode(pix: bool) -> void:
	_mode_px = pix
	chute.visible = not pix
	for pe: GPUParticles3D in [gouttes, ecume, brume]:
		pe.visible = not pix
		pe.emitting = not pix
	nappe_px.visible = pix
	plan_pied.visible = pix
	jets.visible = pix
	bruine.visible = pix
	if pix:
		_regler_pixel()

func _regler_pixel() -> void:
	var lum := clampf(PixelFxMonde.lum * 1.12, 0.0, 1.0)
	mat_pied.set_shader_parameter("lum", lum)
	for mi: MultiMeshInstance3D in [jets, bruine]:
		(mi.material_override as ShaderMaterial).set_shader_parameter("lum", lum)
	if is_inside_tree():
		var o := Vector2(global_transform.basis.x.x, global_transform.basis.x.z).normalized()
		var p := global_transform * Vector3(DECALAGE_PIED, 0.0, 0.0)
		mat_pied.set_shader_parameter("pied", Vector4(p.x, p.z, o.x, o.y))

func _ready() -> void:
	if cycle == null and get_parent() != null and get_parent().get("cycle") is Node:
		cycle = get_parent().get("cycle")
	_synchroniser()
	if _mode_px:
		_regler_pixel()

func _process(dt: float) -> void:
	_t_ciel -= dt
	if _t_ciel <= 0.0:
		_t_ciel = 0.25
		_synchroniser()
	if temps_force >= 0.0:
		materiau.set_shader_parameter("temps_force", temps_force)
		materiau_px.set_shader_parameter("temps_force", temps_force)
		mat_pied.set_shader_parameter("temps_force", temps_force)
		for mi: MultiMeshInstance3D in [jets, bruine]:
			(mi.material_override as ShaderMaterial).set_shader_parameter("temps_force", temps_force)

func _synchroniser() -> void:
	if cycle == null or brume == null:
		return
	var pix := PixelFxLoin.eau_pixel() and not forcer_ancienne
	var h_c: float = cycle.get("heure") if cycle.get("heure") != null else 12.0
	var jour_k := smoothstep(6.5, 10.0, h_c) * (1.0 - smoothstep(16.0, 19.0, h_c))
	if pix != _mode_px:
		_appliquer_mode(pix)
	materiau_px.set_shader_parameter("nuit_k", 1.0 - jour_k)
	if pix:
		_regler_pixel()
	var fb: Color = cycle.call("couleur_brume")
	var mb: StandardMaterial3D = brume.draw_pass_1.material
	mb.albedo_color = Color(fb.r * 1.2 + 0.03, fb.g * 1.2 + 0.03, fb.b * 1.2 + 0.04, 1.0)
	# gouttelettes et écume : un peu plus sombres la nuit (elles ne brillent pas)
	var jour: float = cycle.call("clarte")
	var q: StandardMaterial3D = gouttes.draw_pass_1.material
	var k := lerpf(0.42, 1.0, maxf(jour, cycle.call("chaleur") * 0.8))
	q.albedo_color = Color(0.82 * k, 0.9 * k, 1.0 * k)
