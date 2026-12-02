class_name FeuBuches
extends Node3D
## fx/feux_buches (2026-12-02) : TAS DE BÛCHES MAISON des feux de camp, à la place des bûches Bonfire Quaternius (q_feu_bois /
## pq_feu_bois, « bûches pourries » : un bloc sombre illisible). Construit en code (aucun .glb, aucune ressource chargée : sûr dans un
## fil), avec les MATIÈRES DU BÂTI déjà validées (PeintureBati / TexturesBati, shader ps1_bati) : écorce des rondins du village (fil
## du bois le long de la bûche, UV en mètres), bouts coupés clairs à cernes (bout_rondin), pierre brute pour la couronne.
##   - 6 bûches : 3 couchées en ÉTOILE (bouts extérieurs coupés, clairs, posés sur le sol) + 3 dressées en TIPI qui se croisent
##     au-dessus du centre, et 2 brindilles ; 8 pans, 3 tronçons (légère courbure, effilées vers le haut), écorce texturée ;
##   - CHARBON : la partie de chaque bûche tournée vers le cœur du feu est carbonisée (texture maison : croûte noire en écailles,
##     fentes de braises orange qui rougeoient et palpitent ; éteint : fentes de cendre grise), dégradé noirci sur l'écorce autour ;
##   - lit de cendres/braises au centre, couronne de 10 pierres irrégulières (blocs chanfreinés), face au feu enfumée ;
##   - `allume` false (foyer éteint d'un campement) : braises éteintes, pas de palpitation, la neige peut tenir.
## Repère : origine au sol, au centre du foyer ; emprise du tas ~1,1 m, hauteur 0,56 m ; couronne r ~0,80 m. ~1 300 triangles.
## Interrupteur : `--feu-buches-ancien` remet les bûches Quaternius (et les briques de couronne) partout.

static var actif := not ("--feu-buches-ancien" in OS.get_cmdline_user_args())

const EMISSION_BRAISES := Color(1.55, 0.55, 0.12)
const PALPITE_PAS := 0.11      # s : palpitation des braises en paliers (pas de variation continue, esprit PS1)

## Bûches : [azimut (°), départ (dist. au centre, hauteur de l'axe), arrivée, rayon, effilement]. Étoile : départ = bout extérieur
## (coupé, clair), arrivée = bout intérieur (charbonné). Tipi : départ = pied, arrivée = tête qui dépasse un peu le centre.
const ETOILE := [[12.0, Vector2(0.56, 0.068), Vector2(0.09, 0.15), 0.068, 0.92], [134.0, Vector2(0.55, 0.074), Vector2(0.10, 0.17), 0.074, 0.9],
	[251.0, Vector2(0.53, 0.064), Vector2(0.08, 0.13), 0.064, 0.92]]
const TIPI := [[72.0, Vector2(0.42, 0.05), Vector2(-0.05, 0.56), 0.056, 0.82], [193.0, Vector2(0.41, 0.05), Vector2(-0.06, 0.53), 0.052, 0.82],
	[312.0, Vector2(0.43, 0.05), Vector2(-0.04, 0.55), 0.054, 0.82]]
const BRINDILLES := [[40.0, Vector2(0.30, 0.03), Vector2(-0.02, 0.36), 0.024, 0.8], [275.0, Vector2(0.28, 0.03), Vector2(0.0, 0.33), 0.022, 0.8]]
const R_COURONNE := 0.80
const N_PIERRES := 10

static var _verrou := Mutex.new()
static var _tex := {}      # "charbon" / "cendre" -> ImageTexture

var allume := true
var _mat_charbon: ShaderMaterial
var _t := 0.0
var _palier := 0

## Nœud du foyer (bûches + charbon + lit + couronne). `couronne` false : bûches seules (l'appelant a ses pierres).
static func noeud(allume_ := true, couronne := true, graine := 7) -> FeuBuches:
	var f := FeuBuches.new()
	f.name = "FeuBuches"
	f.allume = allume_
	var m := maillages(allume_, couronne, graine)
	var ecorce := TexturesBati.m_rondins()
	var bout := TexturesBati.m_bout_rondin(Color(1.12, 1.08, 1.04))
	var charbon := materiau_charbon(allume_)
	var pierre := TexturesBati.m_pierre_brute()
	for mt: ShaderMaterial in [ecorce, bout, pierre]:
		if allume_:
			mt.set_shader_parameter("neige_tient", 0.0)      # pas de neige sur un foyer allumé (ni sur ses pierres chaudes)
	var mats := {"ecorce": ecorce, "bout": bout, "charbon": charbon, "pierre": pierre}
	for cle: String in ["ecorce", "bout", "charbon", "pierre"]:
		var mm: BatiGeo.Maillage = m[cle]
		if mm.v.is_empty():
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Foyer_" + cle
		mi.mesh = mm.mesh()
		mi.material_override = mats[cle]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if cle == "charbon" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		f.add_child(mi)
	f._mat_charbon = charbon
	f.set_process(allume_)
	return f

## Distance d'affichage de tous les maillages du foyer (abords : même portée que les props du lieu).
static func portee(f: Node3D, fin: float) -> void:
	for mi: MeshInstance3D in f.find_children("*", "MeshInstance3D", false, false):
		mi.visibility_range_end = fin
		mi.visibility_range_end_margin = 4.0

## Nombre de triangles du foyer complet (mesure du coût, tests).
static func nb_triangles(couronne := true) -> int:
	var m := maillages(true, couronne, 7)
	var n := 0
	for cle: String in m:
		n += (m[cle] as BatiGeo.Maillage).v.size() / 3
	return n

func _process(dt: float) -> void:
	_t += dt
	if _t < PALPITE_PAS:
		return
	_t = 0.0
	_palier += 1
	# palpitation lente en paliers : deux sinus décalés, échantillonnés tous les 0,11 s (0,78-1,12)
	var k := 0.95 + 0.11 * sin(_palier * 0.61) + 0.06 * sin(_palier * 1.73 + 1.0)
	var e := EMISSION_BRAISES * k
	_mat_charbon.set_shader_parameter("emission", Vector3(e.r, e.g, e.b))

# ------------------------------------------------------------------------------------------------ matières

## Croûte de charbon en écailles (texture maison 32 px = 1 m, rampes de PeintureBati) : écailles noir-brun séparées de fentes ;
## allumé, les fentes et quelques écailles rougeoient (rampe braise, émission tirée de la texture) ; éteint, cendre grise.
static func texture(cle: String) -> ImageTexture:
	_verrou.lock()
	var t: ImageTexture = _tex.get(cle)
	_verrou.unlock()
	if t != null:
		return t
	var n := 32
	var cell := PeintureBati.bruit(n, n, 9, 7, 8101)
	var fin := PeintureBati.fbm(n, n, 8, 8, 3, 8102)
	var grain := PeintureBati.bruit(n, n, 16, 16, 8103)
	var noir := PeintureBati.rampe(["#0b090b", "#141012", "#1d1719", "#28201f", "#342a27"], 5)
	var braise := PeintureBati.rampe(PeintureBati.K_BRAISE)
	var cendre := PeintureBati.rampe(["#3a3a40", "#55545b", "#706e74", "#8d8a8c"], 4)
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var i := y * n + x
			# fente : bord d'écaille (le bruit de cellules change vite d'un texel au voisin, en x ou en y)
			var dx := absf(cell[i] - cell[y * n + (x + 1) % n])
			var dy := absf(cell[i] - cell[((y + 1) % n) * n + x])
			var fente := dx + dy > 0.16
			var c: Color
			if fente and fin[i] > 0.42:
				c = braise[clampi(int((fin[i] - 0.42) * 14.0 + grain[i] * 2.0), 1, 7)] if cle == "charbon" else cendre[clampi(int(grain[i] * 3.0), 0, 3)]
			elif cle == "charbon" and fin[i] > 0.78:
				c = braise[clampi(int((fin[i] - 0.78) * 18.0), 0, 3)]      # écaille encore rouge au cœur
			else:
				c = noir[clampi(int(cell[i] * 3.0 + grain[i] * 1.6), 0, 4)]
			img.set_pixel(x, y, c)
	t = PeintureBati.avec_mips(img)
	_verrou.lock()
	_tex[cle] = t
	_verrou.unlock()
	return t

static func materiau_charbon(allume_: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = TexturesBati.SHADER
	var tx := texture("charbon" if allume_ else "cendre")
	m.set_shader_parameter("tex_base", tx)
	m.set_shader_parameter("tex_neige", tx)
	m.set_shader_parameter("tex_relief", TexturesBati.relief_neutre())
	m.set_shader_parameter("tex_neige_relief", TexturesBati.relief_neutre())
	m.set_shader_parameter("texels_par_m", 32.0)
	m.set_shader_parameter("uv_metres", true)
	m.set_shader_parameter("relief", 0.0)
	m.set_shader_parameter("neige_tient", 0.0)
	if allume_:
		m.set_shader_parameter("emission", Vector3(EMISSION_BRAISES.r, EMISSION_BRAISES.g, EMISSION_BRAISES.b))
		m.set_shader_parameter("emission_texture", true)
	Palette._appliquer(m, Palette._ps1_actif)
	Palette.suivre(m)
	return m

# ------------------------------------------------------------------------------------------------ géométrie

## {"ecorce", "bout", "charbon", "pierre"} -> BatiGeo.Maillage (repère du foyer).
static func maillages(allume_ := true, couronne := true, graine := 7) -> Dictionary:
	var r := {"ecorce": BatiGeo.Maillage.new(), "bout": BatiGeo.Maillage.new(), "charbon": BatiGeo.Maillage.new(), "pierre": BatiGeo.Maillage.new()}
	var rng := RandomNumberGenerator.new()
	rng.seed = graine
	var k := 0
	for b: Array in ETOILE:
		_buche(r, b, rng, true, 100 + k)
		k += 1
	for b: Array in TIPI:
		_buche(r, b, rng, false, 200 + k)
		k += 1
	for b: Array in BRINDILLES:
		_buche(r, b, rng, false, 300 + k, 5)
		k += 1
	_lit(r["charbon"], rng)
	if couronne:
		_couronne(r["pierre"], rng)
	return r

## Charbonnage d'un point de la surface (0 = écorce, 1 = carbonisé) : près de l'axe du feu, et côté tourné vers le cœur.
static func _charge(p: Vector3, n: Vector3) -> float:
	var dh := Vector2(p.x, p.z).length()
	var c := smoothstep(0.34, 0.14, dh)
	var vers := Vector2(-p.x, -p.z).normalized() if dh > 0.001 else Vector2.ZERO
	var face := maxf(Vector2(n.x, n.z).dot(vers), 0.0)
	c += face * smoothstep(0.42, 0.2, dh) * 0.55
	c += maxf(-n.y, 0.0) * smoothstep(0.45, 0.25, dh) * 0.35      # dessous : couché sur les braises
	return clampf(c, 0.0, 1.0)

## Une bûche : 8 pans (5 pour une brindille), 3 tronçons, axe légèrement courbé, effilée de `b[4]` vers l'arrivée.
static func _buche(r: Dictionary, b: Array, rng: RandomNumberGenerator, etoile: bool, graine: int, pans := 8) -> void:
	var az := deg_to_rad(float(b[0]) + rng.randf_range(-4.0, 4.0))
	var d := Vector3(cos(az), 0.0, sin(az))
	var dep: Vector2 = b[1]
	var arr: Vector2 = b[2]
	var A := d * dep.x + Vector3.UP * dep.y
	var B := d * arr.x + Vector3.UP * arr.y
	var ray: float = b[3]
	var eff: float = b[4]
	var axe := (B - A).normalized()
	var cote := axe.cross(Vector3.UP).normalized()
	if cote.length_squared() < 0.01:
		cote = Vector3.RIGHT
	var haut := cote.cross(axe).normalized()
	var L := A.distance_to(B)
	var stations := 4
	var anneaux: Array = []
	var centres: Array = []
	var courbe := Vector2(rng.randf_range(-0.018, 0.018), rng.randf_range(-0.012, 0.018))
	var u0 := rng.randf() * 6.0
	var strate := rng.randi_range(0, 3)
	var tourne := rng.randf() * TAU
	for s in stations:
		var t := float(s) / (stations - 1)
		var c := A.lerp(B, t) + (cote * courbe.x + haut * courbe.y) * 4.0 * t * (1.0 - t)
		var rad := ray * lerpf(1.0, eff, t) * (1.0 + rng.randf_range(-0.05, 0.05))
		var ring := PackedVector3Array()
		for q in pans:
			var a := tourne + TAU * q / pans
			var jr := 1.0 + rng.randf_range(-0.07, 0.07)
			ring.append(c + (cote * cos(a) + haut * sin(a)) * rad * jr)
		anneaux.append(ring)
		centres.append(c)
	var tour := TAU * ray
	for s in stations - 1:
		var ra: PackedVector3Array = anneaux[s]
		var rb: PackedVector3Array = anneaux[s + 1]
		var ua := u0 + L * float(s) / (stations - 1)
		var ub := u0 + L * float(s + 1) / (stations - 1)
		var ctr: Vector3 = (centres[s] + centres[s + 1]) * 0.5
		for q in pans:
			var q2 := (q + 1) % pans
			var p := [ra[q], rb[q], rb[q2], ra[q2]]
			var mil: Vector3 = (p[0] + p[1] + p[2] + p[3]) * 0.25
			var nf := (mil - ctr).normalized()
			var ch := _charge(mil, nf)
			var v0 := strate + 0.93 * float(q) / pans
			var v1 := strate + 0.93 * float(q + 1) / pans
			if ch > 0.55:
				# carbonisé : texture de charbon, UV en mètres (longueur, tour)
				var w0 := tour * float(q) / pans
				var w1 := tour * float(q + 1) / pans
				var cc := Color(1, 1, 1, 1)
				(r["charbon"] as BatiGeo.Maillage).tri(p[0], p[1], p[2], cc, cc, cc, ctr, Vector2(ua, w0), Vector2(ub, w0), Vector2(ub, w1))
				(r["charbon"] as BatiGeo.Maillage).tri(p[0], p[2], p[3], cc, cc, cc, ctr, Vector2(ua, w0), Vector2(ub, w1), Vector2(ua, w1))
			else:
				var cols: Array = []
				for pp: Vector3 in p:
					var cv := _charge(pp, nf)
					var ao := 0.72 if nf.y < -0.4 else (0.9 if nf.y < 0.0 else 1.0)
					var noirci := clampf(cv / 0.55, 0.0, 1.0)
					cols.append(Color(ao, ao, ao, 1.0).lerp(Color(0.2, 0.15, 0.13, 1.0), noirci * noirci))
				(r["ecorce"] as BatiGeo.Maillage).tri(p[0], p[1], p[2], cols[0], cols[1], cols[2], ctr, Vector2(ua, v0), Vector2(ub, v0), Vector2(ub, v1))
				(r["ecorce"] as BatiGeo.Maillage).tri(p[0], p[2], p[3], cols[0], cols[2], cols[3], ctr, Vector2(ua, v0), Vector2(ub, v1), Vector2(ua, v1))
	# bouts : extérieur coupé clair (cernes : UV en mètres agrandies x2 autour du centre du disque de bout_rondin), intérieur charbonné
	for fin: int in [0, stations - 1]:
		var ring: PackedVector3Array = anneaux[fin]
		var c: Vector3 = centres[fin]
		var dehors := -axe if fin == 0 else axe
		var charbonne := (not etoile and fin == stations - 1) or (etoile and fin == stations - 1) or _charge(c, dehors) > 0.5
		var cible: BatiGeo.Maillage = r["charbon"] if charbonne else r["bout"]
		var cc := Color(1, 1, 1, 1) if charbonne else Color(0.96, 0.96, 0.96, 1)
		var ech := 1.0 if charbonne else 2.0 * 0.07 / ray
		for q in pans:
			var q2 := (q + 1) % pans
			var o1: Vector3 = ring[q] - c
			var o2: Vector3 = ring[q2] - c
			var u1 := Vector2(o1.dot(cote), o1.dot(haut)) * ech
			var u2 := Vector2(o2.dot(cote), o2.dot(haut)) * ech
			cible.tri(ring[q], ring[q2], c + dehors * 0.004, cc, cc, cc, c - dehors, CENTRE_BOUT + u1, CENTRE_BOUT + u2, CENTRE_BOUT)

## Centre (m, UV en mètres à 64 texels/m) du disque clair de la texture bout_rondin.
const CENTRE_BOUT := Vector2(0.25, 0.25)

## Lit de cendres et de braises sous les bûches : disque irrégulier à 9 pans, à peine bombé.
static func _lit(m: BatiGeo.Maillage, rng: RandomNumberGenerator) -> void:
	var c := Vector3(0, 0.035, 0)
	var n := 9
	var pts: Array = []
	for q in n:
		var a := TAU * q / n + rng.randf_range(-0.12, 0.12)
		var rr := rng.randf_range(0.36, 0.46)
		pts.append(Vector3(cos(a) * rr, 0.005, sin(a) * rr))
	var cc := Color(1, 1, 1, 1)
	for q in n:
		var p1: Vector3 = pts[q]
		var p2: Vector3 = pts[(q + 1) % n]
		m.tri(c, p1, p2, cc, cc, cc, c - Vector3.UP, Vector2(c.x, c.z), Vector2(p1.x, p1.z), Vector2(p2.x, p2.z))

## Couronne de pierres irrégulières (blocs chanfreinés de BatiGeo), légèrement enfoncées, face au feu enfumée.
static func _couronne(m: BatiGeo.Maillage, rng: RandomNumberGenerator) -> void:
	for q in N_PIERRES:
		var a := TAU * q / N_PIERRES + rng.randf_range(-0.07, 0.07)
		var taille := Vector3(rng.randf_range(0.2, 0.26), rng.randf_range(0.15, 0.21), rng.randf_range(0.27, 0.36))
		var bl := BatiGeo.bloc(taille, 900 + q, 0.42, 0.13, 0.0, 0.55)
		var rr := R_COURONNE + rng.randf_range(-0.04, 0.04)
		var xf := Transform3D(Basis(Vector3.UP, -a) * Basis(Vector3.FORWARD, rng.randf_range(-0.12, 0.12)), Vector3(cos(a) * rr, taille.y * 0.5 - 0.035, sin(a) * rr))
		for i in range(0, bl.v.size(), 3):
			var p0 := xf * bl.v[i]
			var p1 := xf * bl.v[i + 1]
			var p2 := xf * bl.v[i + 2]
			var nn := (xf.basis * bl.n[i]).normalized()
			var vers := Vector3(-xf.origin.x, 0, -xf.origin.z).normalized()
			var suie := maxf(Vector2(nn.x, nn.z).dot(Vector2(vers.x, vers.z)), 0.0)      # face tournée vers le feu : noircie
			var cols: Array = []
			for j in 3:
				var cb: Color = bl.c[i + j]
				var kk := lerpf(1.0, 0.42, suie)
				cols.append(Color(cb.r * kk, cb.g * kk * 0.97, cb.b * kk * 0.95, 1.0))
			var cg := (p0 + p1 + p2) / 3.0
			m.tri(p0, p1, p2, cols[0], cols[1], cols[2], cg - nn, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
