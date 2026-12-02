class_name PixelFxEclair
extends Node3D
## Éclair LOINTAIN de l'orage (fx/meteo) : un trait en zigzag (quads face caméra, ~3 pixels d'écran de large, noyau clair + liseré bleu) posé à 55-84 m
## dans une direction MONDE donnée (azimut) ; il scintille (3 à 4 allumages en 0,5 s). Aucun dégât, aucune lumière dynamique : le flash du ciel
## vient de Meteo (flash 0..1 lu ici). Déterministe : la forme dépend de `graine` (hôte et invités tracent le même éclair).
##   PixelFxEclair.lancer(parent, centre, azimut, distance, graine) -> PixelFxEclair ; `flash` est lu par Meteo.

const SH := preload("res://shaders/pixel_fx_eclair.gdshader")
const MOTIF := [[0.0, 0.07, 1.0], [0.12, 0.19, 0.55], [0.27, 0.42, 0.85]]   # intervalles ALLUMÉS (début, fin, force du flash) : trait, pause, rappel
static var _mat: ShaderMaterial

var age := 0.0
var duree := 0.55
var distance := 70.0
var flash := 0.0               # 0..1 : lumière du ciel (courbe propre à l'éclair)
var mi: MeshInstance3D

static func lancer(parent: Node, centre: Vector3, azimut: float, distance_: float, graine: int, camera_pos := Vector3.INF) -> PixelFxEclair:
	var e := PixelFxEclair.new()
	e.name = "Eclair"
	e.distance = distance_
	parent.add_child(e)
	var rng := RandomNumberGenerator.new()
	rng.seed = graine
	var dir := Vector3(sin(azimut), 0, -cos(azimut))
	var base := centre + dir * distance_
	var cam := camera_pos if camera_pos != Vector3.INF else centre
	e._construire(base, cam, rng)
	return e

func _construire(base: Vector3, cam: Vector3, rng: RandomNumberGenerator) -> void:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SH
	var haut := base + Vector3(0, 78, 0)
	var bas := base + Vector3(0, -6, 0)
	var vers_cam := (cam - base)
	vers_cam.y = 0
	vers_cam = vers_cam.normalized()
	var droite := Vector3.UP.cross(vers_cam).normalized()
	var largeur := maxf(distance * 0.0105, 0.4)
	var pts: Array[Vector3] = _zigzag(haut, bas, droite, rng, 15, distance * 0.05)
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	_ruban(pts, droite, largeur, 0.0, 0.0, verts, cols, idx, vers_cam)
	# halo : plus large, un peu derrière
	_ruban(pts, droite, largeur * 2.2, 1.0, 1.0, verts, cols, idx, vers_cam)
	# deux branches
	for k in 2:
		var i0 := rng.randi_range(4, 9)
		var p0: Vector3 = pts[i0]
		var fin := p0 + droite * rng.randf_range(-1.0, 1.0) * distance * 0.22 + Vector3(0, -rng.randf_range(14.0, 26.0), 0)
		var br := _zigzag(p0, fin, droite, rng, 6, distance * 0.025)
		_ruban(br, droite, largeur * 0.55, 0.0, 0.0, verts, cols, idx, vers_cam)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mi = MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(base - Vector3(60, 20, 60), Vector3(120, 120, 120))
	mi.visible = false
	add_child(mi)

func _zigzag(a: Vector3, b: Vector3, droite: Vector3, rng: RandomNumberGenerator, n: int, amp: float) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	var lat := 0.0
	for i in n + 1:
		var t := float(i) / n
		lat = clampf(lat + rng.randf_range(-amp, amp) * (0.6 if i > 0 else 0.0), -amp * 2.2, amp * 2.2)
		var p := a.lerp(b, t)
		pts.append(p + droite * (0.0 if i == 0 or i == n else lat))
	return pts

func _ruban(pts: Array[Vector3], droite: Vector3, largeur: float, bord: float, recul: float, verts: PackedVector3Array, cols: PackedColorArray, idx: PackedInt32Array, vers_cam: Vector3) -> void:
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var seg := (b - a).normalized()
		var perp := seg.cross(vers_cam)
		perp = (perp.normalized() if perp.length() > 0.01 else droite) * largeur * 0.5
		var o := verts.size()
		var d := -vers_cam * recul * 1.5
		verts.append_array([a - perp + d, a + perp + d, b + perp + d, b - perp + d])
		for k in 4:
			cols.append(Color(bord, 0, 0, 1))
		idx.append_array([o, o + 1, o + 2, o, o + 2, o + 3])

func _process(dt: float) -> void:
	age += dt
	if age > duree:
		queue_free()
		return
	var on := false
	flash = 0.0
	for iv: Array in MOTIF:
		if age >= float(iv[0]) and age < float(iv[1]):
			on = true
		if age >= float(iv[0]):
			flash = maxf(flash, float(iv[2]) * exp(-(age - float(iv[0])) * 7.0))   # le ciel s'éteint vite après chaque trait
	mi.visible = on
