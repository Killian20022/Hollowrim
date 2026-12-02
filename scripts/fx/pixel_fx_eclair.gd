class_name PixelFxEclair
extends Node3D
## Éclair de l'orage (fx/meteo, refait par fx/meteo_v2 le 2026-12-02) : une VRAIE zébrure, canal principal en déplacement du point milieu (6 niveaux) + fourches et sous-fourches
## qui s'amincissent, lueur bleue épaisse derrière un coeur blanc, étoile d'étincelles au point d'impact. Tracé en bandes continues face caméra dont la largeur est réglée en
## PIXELS D'ÉCRAN (3 à 4 px au coeur, 8 px de lueur) : net à toute distance. Il scintille (trait, pause, rappel, rappel faible) ; le coeur blanc ne revient qu'aux traits forts.
## Posé dans une direction MONDE donnée (azimut) à `distance` m : lointain (55-85 m) ou PROCHE (< 45 m : plus épais, flash du ciel plus fort).
## Aucun dégât, aucune lumière dynamique : le flash du ciel vient de Meteo (`flash` 0..1 lu ici). Déterministe : la forme dépend de `graine` (hôte et invités tracent le même éclair).
##   PixelFxEclair.lancer(parent, centre, azimut, distance, graine, camera_pos) -> PixelFxEclair

const SH := preload("res://shaders/pixel_fx_eclair.gdshader")
## intervalles ALLUMÉS (début, fin, force du flash) : trait, pause, rappel, rappel faible, dernier frémissement
const MOTIF := [[0.0, 0.08, 1.0], [0.14, 0.2, 0.5], [0.29, 0.45, 0.85], [0.55, 0.6, 0.35]]
const PROCHE_M := 45.0
static var _mat_halo: ShaderMaterial
static var sans_araignee := false   # banc A/B (outils/capture_meteo.gd fps_ab « orage_sans »)
static var _mat_coeur: ShaderMaterial

var age := 0.0
var duree := 0.72
var distance := 70.0
var flash := 0.0               # 0..1 : lumière du ciel (courbe propre à l'éclair)
var proche := false
var mi_halo: MeshInstance3D
var mi_coeur: MeshInstance3D
var mi: MeshInstance3D          # = mi_halo (nom d'avant, lu par les tests)
var araignee: PixelFx = null      # fx/meteo_v2 : sprite du pack sous les nuages (tests)
var _px := 1.0                 # largeur monde d'un pixel d'écran à la distance de l'éclair

static func lancer(parent: Node, centre: Vector3, azimut: float, distance_: float, graine: int, camera_pos := Vector3.INF) -> PixelFxEclair:
	var e := PixelFxEclair.new()
	e.name = "Eclair"
	e.distance = distance_
	e.proche = distance_ < PROCHE_M
	parent.add_child(e)
	var rng := RandomNumberGenerator.new()
	rng.seed = graine
	var dir := Vector3(sin(azimut), 0, -cos(azimut))
	var base := centre + dir * distance_
	var cam := camera_pos if camera_pos != Vector3.INF else centre
	var vp := e.get_viewport()
	var cam3 := vp.get_camera_3d() if vp != null else null
	var fov := deg_to_rad(cam3.fov) if cam3 != null else deg_to_rad(75.0)
	var haut_px := maxf(vp.get_visible_rect().size.y if vp != null else 360.0, 180.0)
	e._px = 2.0 * distance_ * tan(fov * 0.5) / haut_px
	e._construire(base, cam, rng)
	e._araignee(base, cam, rng, parent)
	return e

## fx/meteo_v2 : éclair « araignée » du pack PixelFX (planche foudre_impact) qui court sous la base des nuages, à côté du sommet du trait : il prolonge le trait
## dans le ciel (le vrai éclair d'orage se ramifie AUSSI à l'horizontale) ; dessiné par la caméra du monde (pas de couche fine), une seule fois par éclair.
func _araignee(base: Vector3, cam: Vector3, rng: RandomNumberGenerator, parent: Node) -> void:
	if sans_araignee or not PixelFx.actif or not PixelFx.existe("foudre_ciel"):
		return
	var vers_cam := cam - base
	vers_cam.y = 0
	vers_cam = vers_cam.normalized() if vers_cam.length() > 0.01 else Vector3.BACK
	var droite := Vector3.UP.cross(vers_cam).normalized()
	var haut_nuage := clampf(distance * 1.2, 46.0, 100.0)
	var p := base + Vector3(0, haut_nuage * rng.randf_range(0.78, 0.92), 0) + droite * distance * rng.randf_range(-0.22, 0.22) + vers_cam * 4.0
	araignee = PixelFx.jouer("foudre_ciel", p, {"parent": parent, "echelle": distance * (0.17 if proche else 0.13), "vitesse": 1.25, "fondu_oeil": false})

func _construire(base: Vector3, cam: Vector3, rng: RandomNumberGenerator) -> void:
	if _mat_halo == null:
		_mat_halo = ShaderMaterial.new()
		_mat_halo.shader = SH
		_mat_halo.render_priority = 0
		_mat_coeur = ShaderMaterial.new()
		_mat_coeur.shader = SH
		_mat_coeur.render_priority = 1
	var vers_cam := cam - base
	vers_cam.y = 0
	vers_cam = vers_cam.normalized() if vers_cam.length() > 0.01 else Vector3.BACK
	var droite := Vector3.UP.cross(vers_cam).normalized()
	var haut_nuage := clampf(distance * 1.2, 46.0, 100.0)
	var haut := base + Vector3(rng.randf_range(-1.0, 1.0) * distance * 0.04, haut_nuage, 0)
	var bas := base + Vector3(0, -6, 0)
	var epais := 1.35 if proche else 1.0
	var h_v := PackedVector3Array()   # halo
	var h_c := PackedColorArray()
	var h_i := PackedInt32Array()
	var c_v := PackedVector3Array()   # coeur
	var c_c := PackedColorArray()
	var c_i := PackedInt32Array()
	# canal principal
	var canal := _canal(haut, bas, vers_cam, rng, 6, haut.distance_to(bas) * 0.1)
	_bande(canal, vers_cam, _px * 11.0 * epais, _px * 6.0 * epais, 1.0, h_v, h_c, h_i)
	_bande(canal, vers_cam, _px * 4.6 * epais, _px * 2.6 * epais, 0.0, c_v, c_c, c_i)
	# fourches (jusqu'à 2 niveaux) : partent du canal vers le bas et sur le côté
	var n := canal.size()
	var nb := 0
	for i in range(int(n * 0.12), int(n * 0.85)):
		if rng.randf() > 0.11 or nb >= 8:
			continue
		nb += 1
		_fourche(canal[i], (canal[mini(i + 3, n - 1)] - canal[i]).normalized(), vers_cam, rng, haut_nuage * rng.randf_range(0.16, 0.3), 1, epais, h_v, h_c, h_i, c_v, c_c, c_i)
	# étoile d'impact : éclats courts qui s'écartent au sol
	for k in 7:
		var a := rng.randf() * TAU
		var d := Vector3(cos(a) * 1.0, rng.randf_range(0.1, 0.9), 0.0)
		d = droite * d.x + Vector3(0, d.y, 0) + vers_cam * sin(a) * 0.3
		var l := _px * rng.randf_range(10.0, 26.0)
		var br := _canal(bas + Vector3(0, 6.0, 0), bas + Vector3(0, 6.0, 0) + d.normalized() * l, vers_cam, rng, 2, l * 0.18)
		_bande(br, vers_cam, _px * 2.6, _px * 1.0, 0.0, c_v, c_c, c_i)
		_bande(br, vers_cam, _px * 5.0, _px * 2.0, 1.0, h_v, h_c, h_i)
	mi_halo = _mesh(h_v, h_c, h_i, _mat_halo, base)
	mi_coeur = _mesh(c_v, c_c, c_i, _mat_coeur, base)
	mi = mi_halo

func _mesh(v: PackedVector3Array, c: PackedColorArray, idx: PackedInt32Array, mat: Material, base: Vector3) -> MeshInstance3D:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(base - Vector3(80, 20, 80), Vector3(160, 140, 160))
	mi.visible = false
	add_child(mi)
	return mi

## Déplacement du point milieu : `prof` niveaux, déplacement perpendiculaire dans le plan de l'écran, amplitude divisée par 1,8 à chaque niveau.
func _canal(a: Vector3, b: Vector3, vers_cam: Vector3, rng: RandomNumberGenerator, prof: int, amp: float) -> Array[Vector3]:
	var pts: Array[Vector3] = [a, b]
	var amplitude := amp
	for k in prof:
		var nv: Array[Vector3] = []
		for i in pts.size() - 1:
			nv.append(pts[i])
			var seg := pts[i + 1] - pts[i]
			var perp := seg.cross(vers_cam)
			perp = perp.normalized() if perp.length() > 0.001 else Vector3.RIGHT
			nv.append((pts[i] + pts[i + 1]) * 0.5 + perp * rng.randf_range(-1.0, 1.0) * amplitude)
		nv.append(pts[pts.size() - 1])
		pts = nv
		amplitude /= 1.8
	return pts

func _fourche(p0: Vector3, dir0: Vector3, vers_cam: Vector3, rng: RandomNumberGenerator, longueur: float, niveau: int, epais: float,
		hv: PackedVector3Array, hc: PackedColorArray, hi: PackedInt32Array, cv: PackedVector3Array, cc: PackedColorArray, ci: PackedInt32Array) -> void:
	var perp := dir0.cross(vers_cam)
	perp = perp.normalized() if perp.length() > 0.001 else Vector3.RIGHT
	var cote := -1.0 if rng.randf() < 0.5 else 1.0
	var theta := rng.randf_range(0.35, 1.0)
	var dir := (dir0 * cos(theta) + perp * sin(theta) * cote)
	dir.y = minf(dir.y, -0.15)
	dir = dir.normalized()
	var fin := p0 + dir * longueur
	var br := _canal(p0, fin, vers_cam, rng, 4, longueur * 0.1)
	var w := 1.0 if niveau == 1 else 0.6
	_bande(br, vers_cam, _px * 7.0 * w * epais, _px * 2.4 * w, 1.0, hv, hc, hi)
	_bande(br, vers_cam, _px * 3.2 * w * epais, _px * 1.4 * w, 0.0, cv, cc, ci)
	if niveau == 1 and longueur > 9.0:
		for i in range(2, br.size() - 3):
			if rng.randf() < 0.07:
				_fourche(br[i], (br[i + 2] - br[i]).normalized(), vers_cam, rng, longueur * rng.randf_range(0.3, 0.5), 2, epais, hv, hc, hi, cv, cc, ci)
				break

## Bande continue (jonctions moyennées, élargissement limité) de largeur w0 -> w1 le long de la ligne `pts`.
func _bande(pts: Array[Vector3], vers_cam: Vector3, w0: float, w1: float, bord: float, verts: PackedVector3Array, cols: PackedColorArray, idx: PackedInt32Array) -> void:
	var n := pts.size()
	if n < 2:
		return
	var o := verts.size()
	var recul := -vers_cam * (0.4 if bord > 0.5 else 0.0)   # la lueur est un peu derrière
	for i in n:
		var d0 := (pts[i] - pts[maxi(i - 1, 0)])
		var d1 := (pts[mini(i + 1, n - 1)] - pts[i])
		var p0 := d0.cross(vers_cam)
		var p1 := d1.cross(vers_cam)
		p0 = p0.normalized() if p0.length() > 0.0001 else Vector3.ZERO
		p1 = p1.normalized() if p1.length() > 0.0001 else Vector3.ZERO
		var perp := p0 + p1
		var l := perp.length()
		var coupe := 1.0
		if l > 0.0001:
			perp /= l
			coupe = clampf(2.0 / maxf(l, 0.001), 1.0, 1.8)   # joint en onglet, borné
		var w := lerpf(w0, w1, float(i) / float(n - 1)) * 0.5 * coupe
		verts.append(pts[i] - perp * w + recul)
		verts.append(pts[i] + perp * w + recul)
		cols.append(Color(bord, 0, 0, 1))
		cols.append(Color(bord, 0, 0, 1))
	for i in n - 1:
		var a := o + i * 2
		idx.append_array([a, a + 1, a + 3, a, a + 3, a + 2])

func _process(dt: float) -> void:
	age += dt
	if age > duree:
		queue_free()
		return
	var on := false
	var fort := false
	flash = 0.0
	for iv: Array in MOTIF:
		if age >= float(iv[0]) and age < float(iv[1]):
			on = true
			fort = float(iv[2]) > 0.6
		if age >= float(iv[0]):
			flash = maxf(flash, float(iv[2]) * exp(-(age - float(iv[0])) * 7.0))   # le ciel s'éteint vite après chaque trait
	flash *= 1.0 if proche else 0.8
	mi_halo.visible = on
	mi_coeur.visible = on and fort
