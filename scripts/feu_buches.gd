class_name FeuBuches
extends Node3D
## fx/feux_buches (2026-12-02) : TAS DE BÛCHES MAISON des feux de camp, à la place des bûches Bonfire Quaternius (q_feu_bois /
## pq_feu_bois teintées MobilierVillage.CALCINES, « bûches pourries » : un bloc sombre illisible). Construit en code (aucun .glb,
## seules les tuiles d'écorce des arbres maison sont lues : sûr dans un fil), shader ps1_bati.
##   - 7 bûches : 3 couchées en ÉTOILE (bout extérieur coupé, CLAIR, à cernes) + 4 dressées en TIPI qui se croisent au-dessus du
##     centre, et 2 brindilles ; 8 pans lissés (normales de sommet : bois rond), axe un peu courbé, effilées ;
##   - ÉCORCE des arbres maison (Ecorces : pin pied à plaques brun désaturé, pin haut pour les brindilles), 64 texels/m, fil le long ;
##   - CHARBON seulement côté feu : le tiers intérieur des bûches couchées, la face intérieure et la tête des bûches du tipi
##     (croûte noire en écailles, fentes de braises qui rougeoient en paliers ; éteint : fentes de cendre) ; écorce roussie autour ;
##   - lit de charbon (r ~0,43, 16 tisons) et couronne de cendre jusqu'aux pierres ; 15 pierres de granit gris froid, face au feu noircie ;
##   - `allume` false (foyer éteint d'un campement) : braises éteintes, pas de palpitation, la neige peut tenir.
## Repère : origine au sol, au centre du foyer ; emprise du tas ~1,4 m, hauteur ~0,8 m ; couronne r ~0,84 m.
## Interrupteur : `--feu-buches-ancien` remet les bûches Quaternius (et les briques de couronne) partout.

static var actif := not ("--feu-buches-ancien" in OS.get_cmdline_user_args())

const EMISSION_BRAISES := Color(1.6, 0.58, 0.14)
const PALPITE_PAS := 0.11      # s : palpitation des braises en paliers (pas de variation continue, esprit PS1)
const TEXELS_ECORCE := 64.0

## Bûches : [azimut (°), départ (dist. au centre, hauteur de l'axe), arrivée, rayon, effilement, écorce, teinte].
## Étoile : départ = bout extérieur (coupé, clair), arrivée = bout intérieur (charbonné). Tipi : départ = pied, arrivée = tête.
const ETOILE := [
	[8.0, Vector2(0.7, 0.135), Vector2(0.10, 0.225), 0.135, 0.88, "pile", Color(1.12, 1.08, 1.04)],
	[128.0, Vector2(0.69, 0.14), Vector2(0.11, 0.235), 0.14, 0.86, "pile", Color(1.22, 1.16, 1.10)],
	[247.0, Vector2(0.68, 0.13), Vector2(0.09, 0.215), 0.13, 0.88, "pile", Color(1.16, 1.10, 1.06)]]
const TIPI := [
	[68.0, Vector2(0.52, 0.07), Vector2(-0.05, 0.78), 0.104, 0.78, "pile", Color(1.18, 1.12, 1.06)],
	[158.0, Vector2(0.5, 0.07), Vector2(-0.06, 0.72), 0.096, 0.78, "pile", Color(1.28, 1.20, 1.12)],
	[218.0, Vector2(0.51, 0.07), Vector2(-0.06, 0.75), 0.1, 0.78, "pile", Color(1.24, 1.18, 1.10)],
	[308.0, Vector2(0.53, 0.07), Vector2(-0.04, 0.76), 0.102, 0.78, "pile", Color(1.10, 1.06, 1.02)]]
const BRINDILLES := [
	[38.0, Vector2(0.38, 0.04), Vector2(-0.02, 0.47), 0.034, 0.75, "pin_haut", Color(0.8, 0.7, 0.62)],
	[278.0, Vector2(0.36, 0.04), Vector2(0.0, 0.43), 0.032, 0.75, "pin_haut", Color(0.8, 0.7, 0.62)]]
const CHAR_ETOILE := 0.66      # fraction de longueur (depuis le bout extérieur) où commence le charbon
const CHAR_TIPI := 0.58        # tipi : face intérieure au-delà, tout le tour au-delà de 0,82
const R_COURONNE := 0.84
const N_PIERRES := 15
const ECORCES := ["pin_haut", "pile"]      # "pile" : écorce maison du foyer, tons du rondin de la pile voisine (atlas pq_bois)

static var _verrou := Mutex.new()
static var _tex := {}      # "charbon" / "cendre" / "bout" / "granit" -> ImageTexture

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
	for cle: String in m:
		var mm: BatiGeo.Maillage = m[cle]
		if mm.v.is_empty():
			continue
		var mt: ShaderMaterial
		if cle == "charbon" or cle == "lit":      # bûches charbonnées et lit de braises : UNE matière, une palpitation
			if f._mat_charbon == null:
				f._mat_charbon = _materiau("charbon", allume_)
			mt = f._mat_charbon
		else:
			mt = _materiau(cle, allume_)
		var mi := MeshInstance3D.new()
		mi.name = "Foyer_" + cle
		mi.mesh = mm.mesh()
		mi.material_override = mt
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if cle in ["charbon", "lit", "cendre"] else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		f.add_child(mi)
	return f

func _ready() -> void:
	set_process(allume and _mat_charbon != null)      # un foyer éteint ne palpite pas (sinon l'émission constante le peint en orange)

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

## Pieds des langues de flamme (repère du foyer) : sur le dessus de chaque bûche couchée, à ~0,30 m du centre, là où le feu
## lèche le bois. Sert à feu_fixe.camp pour caler les langues PixelFX (feu_langue_a/b/c) sur CE tas.
static func pieds_langues(dist := 0.30) -> Array[Vector3]:
	var r: Array[Vector3] = []
	for b: Array in ETOILE:
		var az := deg_to_rad(float(b[0]))
		var dep: Vector2 = b[1]
		var arr: Vector2 = b[2]
		var t := clampf((dep.x - dist) / (dep.x - arr.x), 0.0, 1.0)
		var y := lerpf(dep.y, arr.y, t) + float(b[3]) * lerpf(1.0, float(b[4]), t) * 0.8
		r.append(Vector3(cos(az) * dist, y, sin(az) * dist))
	return r

func _process(dt: float) -> void:
	if _mat_charbon == null:
		return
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

static func _peindre(cle: String, n: int, fab: Callable) -> ImageTexture:
	_verrou.lock()
	var t: ImageTexture = _tex.get(cle)
	_verrou.unlock()
	if t != null:
		return t
	var img: Image = fab.call(n)
	t = PeintureBati.avec_mips(img)
	_verrou.lock()
	_tex[cle] = t
	_verrou.unlock()
	return t

## Textures maison du foyer : "charbon" / "cendre" (croûte en écailles, 32 px), "bout" (bout coupé, 16 px), "granit" (32 px).
static func texture(cle: String) -> ImageTexture:
	match cle:
		"bout":
			return _peindre(cle, 16, _img_bout)
		"granit":
			return _peindre(cle, 32, _img_granit)
		"cendre_claire":
			return _peindre(cle, 32, _img_cendre_claire)
		"ecorce_pile":
			return _peindre(cle, 32, _img_ecorce_pile)
	return _peindre(cle, 32, func(n: int) -> Image: return _img_charbon(n, cle == "charbon"))

## Croûte de charbon : écailles noir-brun séparées de fentes ; allumé, les fentes et quelques écailles rougeoient (rampe braise,
## émission tirée de la texture) ; éteint, fentes de cendre grise.
static func _img_charbon(n: int, braise_: bool) -> Image:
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
			var dx := absf(cell[i] - cell[y * n + (x + 1) % n])
			var dy := absf(cell[i] - cell[((y + 1) % n) * n + x])
			var fente := dx + dy > 0.16
			var c: Color
			if fente and fin[i] > 0.42:
				c = braise[clampi(int((fin[i] - 0.42) * 14.0 + grain[i] * 2.0), 1, 7)] if braise_ else cendre[clampi(int(grain[i] * 3.0), 0, 3)]
			elif braise_ and fin[i] > 0.8:
				c = braise[clampi(int((fin[i] - 0.8) * 18.0), 0, 3)]
			else:
				c = noir[clampi(int(cell[i] * 3.0 + grain[i] * 1.6), 0, 4)]
			img.set_pixel(x, y, c)
	return img

## Bout coupé (UV 0..1 du disque) : bois clair crème à cernes, cœur plus foncé, fentes de séchage, liseré d'écorce.
static func _img_bout(n: int) -> Image:
	var bois := ["#3e2a1e", "#7a5a3a", "#94714c", "#a8845a", "#b89466", "#c4a274"]      # bois clair MAT (bouts de la pile voisine), pas crème : ne vire pas au blanc sous la lueur
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5, y + 0.5) / n * 2.0 - Vector2.ONE
			var r := p.length()
			var a := atan2(p.y, p.x)
			var k: int
			if r > 0.94:
				k = 0                                                  # liseré d'écorce
			elif r > 0.84:
				k = 1                                                  # aubier roussi
			else:
				k = 4 + int(r * 7.0 + 0.6 * sin(a * 3.0)) % 2 if r > 0.18 else 3      # cernes, cœur
				if r < 0.62 and absf(wrapf(a - 0.7, -PI, PI)) < 0.12:
					k = 2                                              # fentes de séchage
				if r > 0.3 and absf(wrapf(a + 2.2, -PI, PI)) < 0.09:
					k = 2
			img.set_pixel(x, y, Color(bois[k]))
	return img

## Écorce du foyer (32 px, 40 texels/m ; x autour de la bûche, y le long) : les tons du rondin de la pile voisine (atlas pq_bois des
## props, brun chaud) en lanières de 2-4 px séparées de sillons sombres, fil le long de la bûche, quelques reflets clairs et nœuds.
static func _img_ecorce_pile(n: int) -> Image:
	var tons := ["#251b20", "#47322a", "#513a2d", "#614537", "#6d4e3c", "#8f6e52"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 8401
	var larg := PeintureBati._decouper(rng, n, 2, 4)
	var fil := PeintureBati.bruit(n, n, 16, 3, 8402)
	var gros := PeintureBati.bruit(n, n, 4, 2, 8403)
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var x0 := 0
	for w: int in larg:
		var base := rng.randi_range(2, 4)
		var coupe := rng.randi_range(0, n - 1)      # sillon transversal (écorce qui se fend en plaques)
		for x in range(x0, x0 + w):
			for y in n:
				var i := y * n + x
				var k := clampi(base + int(round((fil[i] - 0.5) * 2.2 + (gros[i] - 0.5) * 1.6)), 1, 5)
				if x == x0:
					k = 0 if fil[i] < 0.7 else 1      # sillon entre deux lanières
				elif absi(y - coupe) == 0 and w > 2:
					k = 1
				img.set_pixel(x, y, Color(tons[k]))
		x0 += w
	for q in 2:      # nœuds
		var cx := rng.randi_range(2, n - 3)
		var cy := rng.randi_range(2, n - 3)
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				img.set_pixel((cx + dx) % n, (cy + dy) % n, Color(tons[0 if dx == 0 and dy == 0 else 1]))
	return img

## Cendre claire (couronne du lit) : gris pâle poudreux, mouchetures de charbon noir, quelques tisons sombres.
static func _img_cendre_claire(n: int) -> Image:
	var tons := PeintureBati.rampe(["#1a1517", "#363437", "#4b494c", "#5f5c5e", "#747170", "#8a857f"], 6)
	var gros := PeintureBati.bruit(n, n, 5, 5, 8301)
	var fin := PeintureBati.bruit(n, n, 16, 16, 8302)
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var i := y * n + x
			var k := clampi(int(1.6 + gros[i] * 2.6 + (fin[i] - 0.5) * 1.4), 1, 5)
			if fin[i] < 0.12:
				k = 0
			img.set_pixel(x, y, tons[k])
	return img

## Granit gris de pierre des champs (64 texels/m) : 6 tons, mouchetures claires et sombres, aucune mousse.
static func _img_granit(n: int) -> Image:
	var tons := PeintureBati.rampe(["#3b3936", "#54504b", "#6c6761", "#857f77", "#9d968b", "#b5ad9f"], 6)
	var gros := PeintureBati.bruit(n, n, 4, 4, 8201)
	var fin := PeintureBati.bruit(n, n, 16, 16, 8202)
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var i := y * n + x
			var k := clampi(int(1.0 + gros[i] * 2.6 + (fin[i] - 0.5) * 1.6), 0, 5)
			if fin[i] > 0.86:
				k = 5
			elif fin[i] < 0.1:
				k = 0
			img.set_pixel(x, y, tons[k])
	return img

static func _base(tex: Texture2D, texels: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = TexturesBati.SHADER
	m.set_shader_parameter("tex_base", tex)
	m.set_shader_parameter("tex_neige", TexturesBati.tex("neige"))
	m.set_shader_parameter("tex_relief", TexturesBati.relief_neutre())
	m.set_shader_parameter("tex_neige_relief", TexturesBati.relief_neutre())
	m.set_shader_parameter("texels_par_m", texels)
	m.set_shader_parameter("relief", 0.0)
	return m

static func _materiau(cle: String, allume_: bool) -> ShaderMaterial:
	var m: ShaderMaterial
	if cle == "charbon":
		var tx := texture("charbon" if allume_ else "cendre")
		m = _base(tx, 48.0)
		m.set_shader_parameter("tex_neige", tx)
		m.set_shader_parameter("uv_metres", true)
		if allume_:
			m.set_shader_parameter("emission", Vector3(EMISSION_BRAISES.r, EMISSION_BRAISES.g, EMISSION_BRAISES.b))
			m.set_shader_parameter("emission_texture", true)
	elif cle == "cendre":      # couronne de cendre grise autour du lit de braises : détache le foyer du sol éclairé
		m = _base(texture("cendre_claire"), 48.0)
		m.set_shader_parameter("tex_neige", texture("cendre_claire"))
		m.set_shader_parameter("uv_metres", true)
	elif cle == "bout":
		m = _base(texture("bout"), 16.0)
		m.set_shader_parameter("uv_maillage", true)
	elif cle == "pierre":
		m = _base(texture("granit"), 64.0)
	else:      # écorce : "ecorce_<tuile>"
		m = _base(texture("ecorce_pile") if cle == "ecorce_pile" else Ecorces.tuile(cle.trim_prefix("ecorce_")), 40.0 if cle == "ecorce_pile" else TEXELS_ECORCE)
		m.set_shader_parameter("uv_metres", true)
		if cle == "ecorce_pin_haut":
			m.set_shader_parameter("saturation", 0.48)      # l'écorce orangée du fût, sous la lueur du feu, virait au rouge flamme
	m.set_shader_parameter("neige_tient", 0.0 if allume_ else 1.0)      # pas de neige sur un foyer allumé ni sur ses pierres chaudes
	Palette._appliquer(m, Palette._ps1_actif)
	Palette.suivre(m)
	return m

# ------------------------------------------------------------------------------------------------ géométrie

## Triangle à normales de sommet (bois rond, pierres rondes), orienté comme les normales (ou comme `oriente` si donné).
static func _tri(m: BatiGeo.Maillage, a: Vector3, b: Vector3, d: Vector3, na: Vector3, nb: Vector3, nd: Vector3,
		ca: Color, cb: Color, cd: Color, ua: Vector2, ub: Vector2, ud: Vector2, oriente := Vector3.ZERO) -> void:
	var nn := (d - a).cross(b - a)
	if nn.length_squared() < 1e-12:
		return
	if nn.dot(oriente if oriente != Vector3.ZERO else na + nb + nd) < 0.0:
		var t := b
		b = d
		d = t
		var tn := nb
		nb = nd
		nd = tn
		var tc := cb
		cb = cd
		cd = tc
		var tu := ub
		ub = ud
		ud = tu
	m.v.append(a)
	m.v.append(b)
	m.v.append(d)
	m.n.append(na)
	m.n.append(nb)
	m.n.append(nd)
	m.c.append(ca)
	m.c.append(cb)
	m.c.append(cd)
	m.uv.append(ua)
	m.uv.append(ub)
	m.uv.append(ud)

## {"ecorce_<tuile>"…, "bout", "charbon", "pierre"} -> BatiGeo.Maillage (repère du foyer).
static func maillages(allume_ := true, couronne := true, graine := 7) -> Dictionary:
	var r := {"bout": BatiGeo.Maillage.new(), "charbon": BatiGeo.Maillage.new(), "lit": BatiGeo.Maillage.new(), "cendre": BatiGeo.Maillage.new(), "pierre": BatiGeo.Maillage.new()}
	for e: String in ECORCES:
		r["ecorce_" + e] = BatiGeo.Maillage.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = graine
	var k := 0
	for b: Array in ETOILE:
		_buche(r, b, rng, 0)
		k += 1
	for b: Array in TIPI:
		_buche(r, b, rng, 1)
		k += 1
	for b: Array in BRINDILLES:
		_buche(r, b, rng, 2, 5)
		k += 1
	_lit(r["lit"], r["cendre"], rng)
	if couronne:
		_couronne(r["pierre"], rng)
	return r

## Une bûche : `pans` pans lissés, axe légèrement courbé, effilée de b[4] vers l'arrivée. genre 0 étoile, 1 tipi, 2 brindille.
static func _buche(r: Dictionary, b: Array, rng: RandomNumberGenerator, genre: int, pans := 8) -> void:
	var az := deg_to_rad(float(b[0]) + rng.randf_range(-4.0, 4.0))
	var d := Vector3(cos(az), 0.0, sin(az))
	var dep: Vector2 = b[1]
	var arr: Vector2 = b[2]
	var A := d * dep.x + Vector3.UP * dep.y
	var B := d * arr.x + Vector3.UP * arr.y
	var ray: float = b[3]
	var eff: float = b[4]
	var ecorce: BatiGeo.Maillage = r["ecorce_" + String(b[5])]
	var teinte: Color = b[6]
	var axe := (B - A).normalized()
	var cote := axe.cross(Vector3.UP).normalized()
	var haut := cote.cross(axe).normalized()
	var L := A.distance_to(B)
	var ts: Array = [0.0, 0.3, 0.55, 0.68, 0.84, 1.0] if genre != 2 else [0.0, 0.5, 1.0]
	var t_char := CHAR_ETOILE if genre == 0 else (CHAR_TIPI if genre == 1 else 0.8)
	var courbe := Vector2(rng.randf_range(-0.018, 0.018), rng.randf_range(-0.012, 0.018))
	var v0 := rng.randf() * 4.0
	var u0 := rng.randf() * 4.0
	var tourne := rng.randf() * TAU
	var jit: Array = []
	for q in pans:
		jit.append(1.0 + rng.randf_range(-0.06, 0.06))
	var anneaux: Array = []
	var normales: Array = []
	var centres: Array = []
	for t: float in ts:
		var c := A.lerp(B, t) + (cote * courbe.x + haut * courbe.y) * 4.0 * t * (1.0 - t)
		var rad := ray * lerpf(1.0, eff, t)
		var ring := PackedVector3Array()
		var nr := PackedVector3Array()
		for q in pans:
			var a := tourne + TAU * q / pans
			var dirn := cote * cos(a) + haut * sin(a)
			ring.append(c + dirn * rad * float(jit[q]))
			nr.append(dirn)
		anneaux.append(ring)
		normales.append(nr)
		centres.append(c)
	# bout coupé de départ (clair) taillé en biais, plan tourné vers le haut et vers l'extérieur du foyer : le disque à cernes se voit
	# d'en haut (œil du joueur) au lieu de regarder le sol ou l'horizon ; étoile ~37°, tipi : plan presque vertical face au dehors
	var dehors_h := Vector3(d.x, 0.0, d.z)
	var n_coupe := (dehors_h * (0.8 if genre == 0 else 0.99) + Vector3.UP * (0.6 if genre == 0 else 0.14)).normalized()
	if genre != 2:
		var r0: PackedVector3Array = anneaux[0]
		var c0: Vector3 = centres[0]
		var den := axe.dot(n_coupe)
		for q in pans:
			var tt := -(r0[q] - c0).dot(n_coupe) / den
			r0[q] = r0[q] + axe * tt
			r0[q].y = maxf(r0[q].y, 0.0)
		anneaux[0] = r0
	var tour := TAU * ray
	var vers_axe := Vector2(-d.x, -d.z)      # horizontal, du pied vers le centre du feu
	for s in ts.size() - 1:
		var ra: PackedVector3Array = anneaux[s]
		var rb: PackedVector3Array = anneaux[s + 1]
		var na: PackedVector3Array = normales[s]
		var nb: PackedVector3Array = normales[s + 1]
		var ta: float = ts[s]
		var tb: float = ts[s + 1]
		var tm := (ta + tb) * 0.5
		var va := v0 + L * ta
		var vb := v0 + L * tb
		for q in pans:
			var q2 := (q + 1) % pans
			var nf := (na[q] + na[q2]).normalized()
			var dedans := Vector2(nf.x, nf.z).dot(vers_axe)      # face tournée vers le feu (> 0)
			var charbon: bool
			match genre:
				0: charbon = tm > t_char or (tm > t_char - 0.14 and nf.y < -0.3)
				1: charbon = tm > 0.84 or (tm > t_char and dedans > 0.3) or (tm > 0.45 and dedans > 0.7 and nf.y < 0.0)
				_: charbon = tm > t_char
			var ua := u0 + tour * float(q) / pans
			var ub := u0 + tour * float(q + 1) / pans
			if charbon:
				var cc := Color(1, 1, 1, 1)
				_tri(r["charbon"], ra[q], rb[q], rb[q2], na[q], nb[q], nb[q2], cc, cc, cc, Vector2(va, ua), Vector2(vb, ua), Vector2(vb, ub))
				_tri(r["charbon"], ra[q], rb[q2], ra[q2], na[q], nb[q2], na[q2], cc, cc, cc, Vector2(va, ua), Vector2(vb, ub), Vector2(va, ub))
			else:
				var c0 := _teinte_ecorce(ta, na[q], genre, t_char, vers_axe, teinte)
				var c1 := _teinte_ecorce(tb, nb[q], genre, t_char, vers_axe, teinte)
				var c2 := _teinte_ecorce(tb, nb[q2], genre, t_char, vers_axe, teinte)
				var c3 := _teinte_ecorce(ta, na[q2], genre, t_char, vers_axe, teinte)
				# fil du bois : x autour de la bûche, y le long (comme la tuile d'écorce sur un tronc debout)
				_tri(ecorce, ra[q], rb[q], rb[q2], na[q], nb[q], nb[q2], c0, c1, c2, Vector2(ua, va), Vector2(ua, vb), Vector2(ub, vb))
				_tri(ecorce, ra[q], rb[q2], ra[q2], na[q], nb[q2], na[q2], c0, c2, c3, Vector2(ua, va), Vector2(ub, vb), Vector2(ub, va))
	# bouts : départ coupé clair (étoile : bout extérieur ; tipi : pied), arrivée charbonnée (tête dans le feu)
	var cc := Color(1, 1, 1, 1)
	for fin: int in [0, ts.size() - 1]:
		var ring: PackedVector3Array = anneaux[fin]
		var nr: PackedVector3Array = normales[fin]
		var c: Vector3 = centres[fin]
		var dehors := -axe if fin == 0 else axe
		var clair := fin == 0
		var cible: BatiGeo.Maillage = r["bout"] if clair else r["charbon"]
		var pointe := c + dehors * (0.004 if clair else ray * 0.35)      # tête charbonnée un peu arrondie, bout coupé plat
		for q in pans:
			var q2 := (q + 1) % pans
			var o1: Vector3 = ring[q] - c
			var o2: Vector3 = ring[q2] - c
			var u1: Vector2
			var u2: Vector2
			if clair:
				u1 = Vector2(0.5, 0.5) + Vector2(o1.dot(cote), o1.dot(haut)) / maxf(o1.length(), 0.001) * 0.5
				u2 = Vector2(0.5, 0.5) + Vector2(o2.dot(cote), o2.dot(haut)) / maxf(o2.length(), 0.001) * 0.5
			else:      # charbon : UV en mètres
				u1 = Vector2(o1.dot(cote), o1.dot(haut))
				u2 = Vector2(o2.dot(cote), o2.dot(haut))
			# bout coupé : normale relevée vers le ciel (et le feu) pour l'éclairage seulement, sinon le disque clair tourné vers
			# l'extérieur ne reçoit que l'ambiance et se lit gris-bleu ; la tête charbonnée garde une normale arrondie
			var nc := ((n_coupe if genre != 2 else dehors) * 0.5 + Vector3.UP * 0.6).normalized()
			var n1 := nc if clair else (dehors + nr[q]).normalized()
			var n2 := nc if clair else (dehors + nr[q2]).normalized()
			_tri(cible, ring[q], ring[q2], pointe, n1, n2, nc if clair else dehors, cc, cc, cc, u1, u2, Vector2(0.5, 0.5) if clair else Vector2.ZERO, dehors)

## Teinte de sommet de l'écorce : teinte de l'essence, ombre du dessous, roussi en approchant du charbon.
static func _teinte_ecorce(t: float, n: Vector3, genre: int, t_char: float, vers_axe: Vector2, teinte: Color) -> Color:
	var ao := 0.66 if n.y < -0.5 else (0.84 if n.y < 0.0 else 1.0)
	var roussi := smoothstep(t_char - 0.2, t_char, t)
	if genre == 1:
		var dedans := maxf(Vector2(n.x, n.z).dot(vers_axe), 0.0)
		roussi = maxf(roussi * dedans, smoothstep(0.7, 0.86, t))
	var c := Color(teinte.r * ao, teinte.g * ao, teinte.b * ao, 1.0)
	return c.lerp(Color(0.24, 0.17, 0.14, 1.0), roussi * 0.85)

## Lit sous les bûches : disque de charbon et de braises (r 0,34-0,42, 10 pans), couronne de cendre grise jusqu'à ~0,7 m (au pied des pierres)
## qui le détache du sol éclairé, et une dizaine de tisons (prismes bas) éparpillés sur le lit.
static func _lit(m: BatiGeo.Maillage, mc: BatiGeo.Maillage, rng: RandomNumberGenerator) -> void:
	var c := Vector3(0, 0.085, 0)
	var n := 10
	var pts: Array = []
	var ext: Array = []
	for q in n:
		var a := TAU * q / n + rng.randf_range(-0.1, 0.1)
		var rr := rng.randf_range(0.38, 0.47)
		pts.append(Vector3(cos(a) * rr, 0.072, sin(a) * rr))
		var re := rr + rng.randf_range(0.28, 0.34)
		ext.append(Vector3(cos(a) * re, 0.045, sin(a) * re))
	var cc := Color(1, 1, 1, 1)
	var up := Vector3.UP
	for q in n:
		var p1: Vector3 = pts[q]
		var p2: Vector3 = pts[(q + 1) % n]
		_tri(m, c, p1, p2, up, up, up, cc, cc, cc, Vector2(c.x, c.z), Vector2(p1.x, p1.z), Vector2(p2.x, p2.z))
		var e1: Vector3 = ext[q]
		var e2: Vector3 = ext[(q + 1) % n]
		var cs := Color(0.62, 0.62, 0.64, 1)
		_tri(mc, p1, e1, e2, up, up, up, cc, cs, cs, Vector2(p1.x, p1.z), Vector2(e1.x, e1.z), Vector2(e2.x, e2.z))
		_tri(mc, p1, e2, p2, up, up, up, cc, cs, cc, Vector2(p1.x, p1.z), Vector2(e2.x, e2.z), Vector2(p2.x, p2.z))
	for q in 16:      # tisons
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.12, 0.45)
		var o := Vector3(cos(a) * d, 0.072 + 0.013 * maxf(1.0 - d / 0.45, 0.0), sin(a) * d)
		var lo := rng.randf_range(0.06, 0.12)
		var la := rng.randf_range(0.03, 0.05)
		var h := rng.randf_range(0.025, 0.045)
		var bs := Basis(Vector3.UP, rng.randf() * TAU)
		var x := bs * Vector3(lo * 0.5, 0, 0)
		var z := bs * Vector3(0, 0, la * 0.5)
		var base: Array[Vector3] = [o - x - z, o + x - z, o + x + z, o - x + z]
		var haut: Array[Vector3] = []
		for p: Vector3 in base:
			haut.append(p + Vector3(0, h, 0) + (o - p) * 0.25)
		for i in 4:
			var j := (i + 1) % 4
			var nn: Vector3 = ((base[i] + base[j]) * 0.5 - o).normalized()
			_tri(m, base[i], base[j], haut[j], nn, nn, nn, cc, cc, cc, Vector2(base[i].x, base[i].y), Vector2(base[j].x, base[j].y), Vector2(haut[j].x, haut[j].y + 0.03), nn)
			_tri(m, base[i], haut[j], haut[i], nn, nn, nn, cc, cc, cc, Vector2(base[i].x, base[i].y), Vector2(haut[j].x, haut[j].y + 0.03), Vector2(haut[i].x, haut[i].y + 0.03), nn)
		_tri(m, haut[0], haut[1], haut[2], up, up, up, cc, cc, cc, Vector2(haut[0].x, haut[0].z), Vector2(haut[1].x, haut[1].z), Vector2(haut[2].x, haut[2].z), up)
		_tri(m, haut[0], haut[2], haut[3], up, up, up, cc, cc, cc, Vector2(haut[0].x, haut[0].z), Vector2(haut[2].x, haut[2].z), Vector2(haut[3].x, haut[3].z), up)

## Couronne de pierres des champs : ellipsoïdes bosselés (7 x 4), un peu enfoncés, normales lissées, face au feu noircie.
static func _couronne(m: BatiGeo.Maillage, rng: RandomNumberGenerator) -> void:
	var lon := 7
	var lat := 4
	for q in N_PIERRES:
		var a := TAU * q / N_PIERRES + rng.randf_range(-0.08, 0.08)
		var taille := Vector3(rng.randf_range(0.1, 0.21), rng.randf_range(0.07, 0.16), rng.randf_range(0.15, 0.28))
		var rr := R_COURONNE + rng.randf_range(-0.05, 0.06)
		var centre := Vector3(cos(a) * rr, taille.y * 0.45, sin(a) * rr)
		var bas := Basis(Vector3.UP, -a + rng.randf_range(-0.3, 0.3))
		var gris := rng.randf_range(1.0, 1.45)
		var chaud := rng.randf_range(-0.14, -0.06)
		var bosses: Array = []
		for i in (lat + 1) * lon:
			bosses.append(rng.randf_range(0.88, 1.1))
		var pts: Array = []
		var nrm: Array = []
		for i in lat + 1:
			var phi := PI * float(i) / lat - PI * 0.5
			for j in lon:
				var th := TAU * float(j) / lon
				var u := Vector3(cos(phi) * cos(th), sin(phi), cos(phi) * sin(th))
				var k := 1.0 if (i == 0 or i == lat) else float(bosses[i * lon + j])
				var p := centre + bas * Vector3(u.x * taille.x, u.y * taille.y, u.z * taille.z) * k
				p.y = maxf(p.y, -0.01)      # posée, le dessous enfoncé
				pts.append(p)
				nrm.append((bas * Vector3(u.x / taille.x, u.y / taille.y, u.z / taille.z)).normalized())
		var vers := Vector2(-centre.x, -centre.z).normalized()
		var cols: Array = []
		for i in pts.size():
			var nn: Vector3 = nrm[i]
			var suie := maxf(Vector2(nn.x, nn.z).dot(vers), 0.0) * smoothstep(-0.2, 0.5, nn.y + 0.3)
			var kk := lerpf(gris, 0.4, suie * 0.85)
			kk *= lerpf(0.42, 1.0, smoothstep(-0.55, 0.45, nn.y))      # pied sombre : chaque pierre se détache du sol et de ses voisines
			cols.append(Color(kk * (1.0 + chaud), kk, kk * (1.0 - chaud), 1.0))
		for i in lat:
			for j in lon:
				var j2 := (j + 1) % lon
				var i00 := i * lon + j
				var i01 := i * lon + j2
				var i10 := (i + 1) * lon + j
				var i11 := (i + 1) * lon + j2
				_tri(m, pts[i00], pts[i10], pts[i11], nrm[i00], nrm[i10], nrm[i11], cols[i00], cols[i10], cols[i11], Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
				_tri(m, pts[i00], pts[i11], pts[i01], nrm[i00], nrm[i11], nrm[i01], cols[i00], cols[i11], cols[i01], Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
