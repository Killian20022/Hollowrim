class_name EnvCorbeau
extends Node3D
## Corbeau low-poly maison (essai env/essais_environnement) : ~90 triangles, matériau du shader ps1 (double face), battement d'ailes par
## rafales entre deux phases de plané. Pas de modèle tiers : le Raven de Poly Pizza est CC-BY, non animé, 550 triangles. Avant = -Z.

var _aile_g: Node3D
var _aile_d: Node3D
var _bout_g: Node3D
var _bout_d: Node3D
var _ph := 0.0
var _graine := 0.0

static func _maillage(sommets: PackedVector3Array, faces: Array, double_face := false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f: Array in faces:
		for k in 3:
			st.add_vertex(sommets[f[k]])
		if double_face:
			for k in [2, 1, 0]:
				st.add_vertex(sommets[f[k]])
	st.generate_normals()
	return st.commit()

static func _octa(c: Vector3, rx: float, ry: float, rz: float) -> ArrayMesh:
	var v := PackedVector3Array([c + Vector3(rx, 0, 0), c + Vector3(-rx, 0, 0), c + Vector3(0, ry, 0), c + Vector3(0, -ry, 0), c + Vector3(0, 0, -rz), c + Vector3(0, 0, rz)])
	return _maillage(v, [[0, 2, 4], [2, 1, 4], [1, 3, 4], [3, 0, 4], [2, 0, 5], [1, 2, 5], [3, 1, 5], [0, 3, 5]])

## Corps allongé : octaèdre étiré (ventre, dos), plus la tête et le bec en un seul maillage.
static func _corps() -> ArrayMesh:
	var morceaux := [_octa(Vector3(0, 0, 0.02), 0.075, 0.07, 0.24), _octa(Vector3(0, 0.035, -0.22), 0.05, 0.05, 0.065)]
	var am := ArrayMesh.new()
	for m: ArrayMesh in morceaux:
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, m.surface_get_arrays(0))
	# bec : petit tétraèdre pointé vers l'avant
	var bec := _maillage(PackedVector3Array([Vector3(-0.022, 0.035, -0.27), Vector3(0.022, 0.035, -0.27), Vector3(0, 0.055, -0.27), Vector3(0, 0.03, -0.35)]),
		[[0, 3, 1], [1, 3, 2], [2, 3, 0], [0, 1, 2]])
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, bec.surface_get_arrays(0))
	# queue : coin plat qui s'évase vers l'arrière
	var queue := _maillage(PackedVector3Array([Vector3(-0.03, 0, 0.2), Vector3(0.03, 0, 0.2), Vector3(0.075, 0, 0.5), Vector3(-0.075, 0, 0.5)]), [[0, 1, 2], [0, 2, 3]], true)
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, queue.surface_get_arrays(0))
	return am

## Aile côté +X (le côté -X est la même, retournée) : segment intérieur (épaule → coude) ; le bout est un second maillage.
static func _aile_int() -> ArrayMesh:
	return _maillage(PackedVector3Array([Vector3(0, 0.02, -0.12), Vector3(0, 0.02, 0.15), Vector3(0.33, 0.0, 0.17), Vector3(0.33, 0.0, -0.06)]), [[0, 2, 1], [0, 3, 2]], true)

static func _aile_bout() -> ArrayMesh:
	return _maillage(PackedVector3Array([Vector3(0, 0, -0.06), Vector3(0, 0, 0.17), Vector3(0.36, -0.02, 0.2), Vector3(0.42, -0.03, 0.02)]), [[0, 3, 1], [1, 3, 2]], true)

static var _mat: ShaderMaterial

static func _materiau() -> ShaderMaterial:
	if _mat == null:
		var im := Image.create(8, 8, false, Image.FORMAT_RGBA8)
		for y in 8:
			for x in 8:
				var j := 1.0 + (float((x * 5 + y * 11) % 7) - 3.0) * 0.06
				im.set_pixel(x, y, Color(0.075 * j, 0.08 * j, 0.115 * j))   # noir bleuté, reflet froid
		_mat = Palette.materiau(ImageTexture.create_from_image(im), Vector2.ONE, Color(1.3, 1.3, 1.35), true)
	return _mat

static func creer(idx: int) -> EnvCorbeau:
	var c := EnvCorbeau.new()
	c._graine = idx * 2.3
	c._ph = idx * 1.7
	var mi := MeshInstance3D.new()
	mi.mesh = _corps()
	mi.material_override = _materiau()
	c.add_child(mi)
	for cote in [1.0, -1.0]:
		var pivot := Node3D.new()
		pivot.position = Vector3(0.05 * cote, 0.03, -0.02)
		var a := MeshInstance3D.new()
		a.mesh = _aile_int()
		a.material_override = _materiau()
		a.scale = Vector3(cote, 1, 1)
		pivot.add_child(a)
		var coude := Node3D.new()
		coude.position = Vector3(0.33 * cote, 0, 0)
		var b := MeshInstance3D.new()
		b.mesh = _aile_bout()
		b.material_override = _materiau()
		b.scale = Vector3(cote, 1, 1)
		coude.add_child(b)
		pivot.add_child(coude)
		c.add_child(pivot)
		if cote > 0.0:
			c._aile_d = pivot
			c._bout_d = coude
		else:
			c._aile_g = pivot
			c._bout_g = coude
	c.scale = Vector3.ONE * 0.7
	return c

func _process(_dt: float) -> void:
	if not visible:
		return
	var t := Time.get_ticks_msec() * 0.001
	# rafales de battements (≈ 40 % du temps) séparées de planés ailes presque à plat, légèrement relevées
	var bat := smoothstep(0.1, 0.5, sin(t * 0.55 + _graine) * 0.5 + 0.5 - 0.15)
	var s := sin(t * 7.0 + _ph)
	var haut := 0.12 + bat * 0.75 * s
	_aile_d.rotation.z = haut
	_aile_g.rotation.z = -haut
	var plie := 0.15 + bat * 0.5 * sin(t * 7.0 + _ph - 0.8)
	_bout_d.rotation.z = plie
	_bout_g.rotation.z = -plie
