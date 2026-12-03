class_name GrotteDecor
extends CrypteDecor
## Décor de la grotte vitrine : coque de roche facettée (sommets colorés = occlusion peinte + masque de neige/glace/mousse),
## concrétions (stalagmites, stalactites, colonnes), rochers, cristaux, et mobilier du campement de bandits.
## Hérite de CrypteDecor (lot 7a) pour le bois, le fer, les os, les flammes sprites, les halos, les lumières vacillantes :
## rien n'est modifié dans la crypte. Les matières propres à la grotte (roche, strate, sol, neige, glace, mousse, cristal…)
## sont peintes dans des fils d'exécution par GrotteTextures et affichées par shaders/grotte.gdshader.

const CASE_C := 10.0
const PAINT_PARENT := ["bois", "fer", "lame", "os", "argile", "parchemin", "toile", "halo", "flamme", "jute", "laine", "lin", "pierre_v2", "mur0"]   # + matières des modules Quaternius (caisses, sacs : MATS_CRYPTE) demandées via CrypteDecor.mat()
const DOSSIER := "res://assets/grotte"
const PROPRES_MIPS := ["roche", "roche_b", "roche_givre", "neige_sol", "strate", "sol", "neige", "glace", "glace_sup", "givre", "glacon", "pic", "dalles", "cristal", "cristal_f", "cristal_v", "planches", "peau", "paille", "or", "piste", "bois"]
const PROPRES_PLATES := ["jour", "ciel", "rai", "flaque", "brume"]
const GRAIN_MIPS := ["roche", "roche_b", "roche_givre", "strate", "sol"]   # passe 2 kit : mipmaps qui gardent le moucheté (GrotteTextures.mips_image)
const GROTTE_SHADER := preload("res://shaders/grotte.gdshader")
const AO_GAMMA := 1.35         # occlusion peinte accentuée : creux et pieds de paroi quasi noirs (références ; passe 2 kit : 1,0 -> 1,35)

## Coques : [texture de base, texture superposée ("" = aucune), teinte, émission, part de texture en émission,
##           givre des faces hautes, sol mouillé, projection monde (1) ou UV (0)]
## Refonte matières : plus de mousse (les styles « mousse » / « strate » gardent leur nom mais deviennent roche brune givrée
## et sol mouillé), plus de bleu saturé ; la glace superposée n'est plus qu'un vernis gris-bleu.
const COQUES := {
	"c_roche_neige": ["roche_givre", "", Color(1, 1, 1), Vector3(0.0, 0.0, 0.0), 0.0, 0.8, 0.0, 1.0],
	"c_roche_bouche": ["roche_givre", "", Color(0.6, 0.72, 1.0), Vector3(0.0, 0.0, 0.0), 0.0, 0.8, 0.0, 1.0],   # C2 : front de roche de la bouche, froid comme l'intérieur (plus de brun dominant)
	"c_roche_mousse": ["roche", "", Color(1, 1, 1), Vector3(0.0, 0.0, 0.0), 0.0, 0.7, 0.0, 1.0],
	"c_roche_glace": ["roche_b", "glace_sup", Color(1, 1, 1), Vector3(0.0, 0.0, 0.0), 0.0, 0.4, 0.0, 1.0],
	"c_autel": ["roche", "", Color(0.9, 0.85, 0.85), Vector3(0.0, 0.0, 0.0), 0.0, 0.0, 0.0, 1.0],   # pierre de l'autel : roche sombre SANS givre (k_roche_nu blanchissait les dessus en « neige »)
	"c_roche_nu": ["roche", "", Color(1, 1, 1), Vector3(0.0, 0.0, 0.0), 0.0, 0.65, 0.0, 1.0],
	"c_roche_mur": ["roche", "", Color(0.74, 0.73, 0.75), Vector3(0.0, 0.0, 0.0), 0.0, 0.4, 0.0, 1.0],   # mur fragile (boîte sans occlusion peinte)
	"c_strate_mousse": ["strate", "", Color(1, 1, 1), Vector3(0.0, 0.0, 0.0), 0.0, 0.0, 0.0, 1.0],
	"c_strate_glace": ["strate", "glace_sup", Color(1, 1, 1), Vector3(0.0, 0.0, 0.0), 0.0, 0.75, 0.0, 1.0],
	"c_strate_suie": ["strate", "", Color(0.8, 0.8, 0.82), Vector3(0.0, 0.0, 0.0), 0.0, 0.35, 0.0, 1.0],
	"c_sol_neige": ["dalles", "neige_sol", Color(1, 1, 1), Vector3(0.0, 0.0, 0.0), 0.0, 0.45, 0.0, 1.0],
	"c_sol_mousse": ["sol", "", Color(1, 1, 1), Vector3(0.0, 0.0, 0.0), 0.0, 0.25, 1.0, 1.0],
	"c_sol_glace": ["sol", "glace_sup", Color(1, 1, 1), Vector3(0.0, 0.0, 0.0), 0.0, 0.2, 0.6, 1.0],
	"c_sol_nu": ["sol", "", Color(1, 1, 1), Vector3(0.0, 0.0, 0.0), 0.0, 0.3, 0.8, 1.0],
	"c_sol_camp": ["sol", "", Color(0.95, 0.95, 0.97), Vector3(0.0, 0.0, 0.0), 0.0, 0.0, 0.35, 1.0],
	"c_glace": ["glace", "", Color(1.3, 1.32, 1.36), Vector3(0.006, 0.01, 0.016), 0.0, 0.15, 0.0, 1.0],   # passe 2 kit : glace MATE plus claire (plus de reflet : aucun effet sur l'eau)
	"c_piste": ["piste", "", Color(1, 1, 1), Vector3(0.0, 0.0, 0.0), 0.0, 0.0, 0.0, 0.0],
	"c_cristal": ["cristal", "", Color(0.7, 0.76, 0.88), Vector3(0.0, 0.0, 0.0), 0.2, 0.0, 0.0, 0.0],
	"c_or": ["or", "", Color(1, 1, 1), Vector3(0.05, 0.035, 0.0), 0.12, 0.0, 0.0, 0.0],
	"c_cristal_f": ["cristal_f", "", Color(0.8, 0.84, 0.95), Vector3(0.0, 0.0, 0.0), 0.22, 0.0, 0.0, 0.0],   # prismes en grappes (UV par face)
	"c_cristal_v": ["cristal_v", "", Color(0.78, 0.95, 1.22), Vector3(0.0, 0.0, 0.0), 0.7, 0.0, 0.0, 0.0],   # passe 2 kit : bleu plus vif (cœurs blancs : c_cristal_c)   # grosses grappes : faces bleu vif émissives
	"c_cristal_c": ["cristal_v", "", Color(1.35, 1.45, 1.5), Vector3(0.02, 0.05, 0.07), 0.9, 0.0, 0.0, 0.0],   # cœur blanc-cyan des grosses grappes
	"c_aiguille": ["pic", "", Color(0.9, 0.95, 1.0), Vector3(0.0, 0.0, 0.0), 0.0, 0.0, 0.0, 1.0],   # finitions : aiguilles de glace texturées (projection monde)
	"c_glacon_c": ["glacon", "", Color(1.12, 1.18, 1.22), Vector3(0.012, 0.02, 0.03), 0.16, 0.0, 0.0, 0.0],   # glace claire bleu-blanc (devant de la cascade)
	"c_glacon": ["glacon", "", Color(0.78, 0.82, 0.86), Vector3(0.006, 0.009, 0.013), 0.06, 0.0, 0.0, 0.0],
	# passe 2 kit : la cascade du kit (lisible à 28 m) et les terrasses givrées du lac
	"c_cascade": ["glacon", "", Color(0.7, 0.76, 0.84), Vector3(0.006, 0.01, 0.018), 0.08, 0.0, 0.0, 0.0],      # fond et stries sombres
	"c_cascade_c": ["glacon", "", Color(1.28, 1.34, 1.4), Vector3(0.016, 0.026, 0.04), 0.24, 0.0, 0.0, 0.0],      # colonnes claires (sans halo)
	"c_terrasse": ["roche_givre", "", Color(1.12, 1.12, 1.15), Vector3(0.0, 0.0, 0.0), 0.0, 1.0, 0.0, 1.0],
}

var _coq := {}
var coll: PackedVector3Array = PackedVector3Array()   # triangles de la coque (collision exacte)
var _gtaches := {}
var _gimg := {}
var _gtex := {}
var _blanc: ImageTexture
var nb_facettes := 0

func _init(parent: Node3D, solide: StaticBody3D) -> void:
	super(parent, solide)
	for nom in PROPRES_MIPS + PROPRES_PLATES:
		var cible: Array = [null]
		_gimg[nom] = cible
		var chemin := "%s/%s.res" % [DOSSIER, nom]
		var pre: Image = load(chemin) if ResourceLoader.exists(chemin) else null     # textures précalculées (outils/generer_grotte.gd)
		if pre != null and pre.get_meta("version", -1) == GrotteTextures.VERSION:
			cible[0] = pre
		else:                                     # repli : peintes à la volée dans un fil d'exécution
			_gtaches[nom] = WorkerThreadPool.add_task(_peindre_g.bind(nom, cible))

func _peindre(nom: String, cible: Array) -> void:
	if nom in PAINT_PARENT:      # les autres textures de la crypte ne servent pas ici : on ne les peint pas
		super._peindre(nom, cible)

func _peindre_g(nom: String, cible: Array) -> void:
	cible[0] = image_finale(nom)

## Image définitive d'une matière (avec mipmaps si besoin) : calculée ici, ou précalculée par outils/generer_grotte.gd.
static func image_finale(nom: String) -> Image:
	var img: Image = or_image() if nom == "or" else GrotteTextures.image(nom)
	img = GrotteTextures.mips_image(img, nom in GRAIN_MIPS) if nom in PROPRES_MIPS else img
	img.set_meta("version", GrotteTextures.VERSION)
	return img

static func or_image() -> Image:
	return CrypteTextures.or_image()   # même or martelé que la crypte (64 texels/m)

## Fondu de la neige à la bouche (uniform `bouche` du shader) : position monde de la bouche et rayon ; appliqué à toutes les matières.
func regler_bouche(pos: Vector3, rayon: float) -> void:
	_bouche = Vector4(pos.x, pos.y, pos.z, rayon)
	for m in _mats.values():
		if m is ShaderMaterial and (m as ShaderMaterial).shader == GROTTE_SHADER:
			(m as ShaderMaterial).set_shader_parameter("bouche", _bouche)

var _bouche := Vector4.ZERO
var _lueurs: Array = [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]

## Lueurs bleues de fond des grandes salles (uniform `lueurs`) : jusqu'à 3 sphères [xyz monde, rayon].
func regler_lueurs(l: Array) -> void:
	_lueurs = [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
	for i in mini(3, l.size()):
		_lueurs[i] = l[i]
	for k: String in _mats:
		var m: Material = _mats[k]
		if k != "c_autel" and m is ShaderMaterial and (m as ShaderMaterial).shader == GROTTE_SHADER:      # c_autel : pas de reflet bleu des lueurs
			(m as ShaderMaterial).set_shader_parameter("lueurs", _lueurs)

func _tex_g(nom: String) -> ImageTexture:
	if not _gtex.has(nom):
		if _gtaches.has(nom):
			FilVerrou.attendre(_gtaches[nom])
			_gtaches.erase(nom)
		_gtex[nom] = ImageTexture.create_from_image((_gimg[nom] as Array)[0])
	return _gtex[nom]

func attendre_tout() -> void:
	super.attendre_tout()
	for nom in _gtaches.keys():
		FilVerrou.attendre(_gtaches[nom])
		_gtaches.erase(nom)

# ------------------------------------------------------------------ matériaux propres
func mat(nom: String) -> Material:
	if _mats.has(nom):
		return _mats[nom]
	var m: Material
	var plat := 1.0
	var nom_k := nom
	if nom.begins_with("k_"):          # variante du kit de décor : même matière, sans le « sol plat » (givre sur les dessus)
		nom = "c_" + nom.substr(2)
		plat = 0.0
	if COQUES.has(nom):
		var d: Array = COQUES[nom]
		var sm := ShaderMaterial.new()
		sm.shader = GROTTE_SHADER
		if plat < 1.0:
			sm.set_shader_parameter("sol_plat", plat)
		sm.set_shader_parameter("tex_base", _tex_g(d[0]))
		if d[1] != "":
			sm.set_shader_parameter("tex_sup", _tex_g(d[1]))
		else:
			if _blanc == null:
				var bi := Image.create(2, 2, false, Image.FORMAT_RGBA8)
				bi.fill(Color(1, 1, 1, 1))
				_blanc = ImageTexture.create_from_image(bi)
			sm.set_shader_parameter("tex_sup", _blanc)
		sm.set_shader_parameter("teinte", d[2])
		sm.set_shader_parameter("emission", d[3])
		sm.set_shader_parameter("emis_tex", d[4])
		sm.set_shader_parameter("givre", d[5])
		sm.set_shader_parameter("tex_givre", _tex_g("givre"))
		sm.set_shader_parameter("mouille", d[6])
		sm.set_shader_parameter("triplan", d[7])
		sm.set_shader_parameter("ao_gamma", AO_GAMMA if not nom in ["c_cristal", "c_cristal_f", "c_cristal_v", "c_cristal_c", "c_glacon", "c_glacon_c", "c_cascade", "c_cascade_c", "c_aiguille"] else 1.0)
		sm.set_shader_parameter("decoupe", 1.0 if nom == "c_piste" else 0.0)
		if d[7] > 0.5:
			sm.set_shader_parameter("modele", 1.0)
		if nom == "c_sol_neige":
			sm.set_shader_parameter("echelle_sup", 0.5)     # neige du sol extérieur : tuile de 8 m (16 texels/m), même grain que dehors
		sm.set_shader_parameter("bouche", _bouche)
		if nom != "c_autel":
			sm.set_shader_parameter("lueurs", _lueurs)
		m = sm
	elif nom == "jour" or nom == "ciel":
		var s := StandardMaterial3D.new()
		s.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		s.albedo_texture = _tex_g(nom)
		s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		s.disable_fog = true
		s.cull_mode = BaseMaterial3D.CULL_DISABLED
		m = s
	elif nom == "brume_g":
		var s := StandardMaterial3D.new()
		s.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		s.albedo_texture = _tex_g("brume")
		s.albedo_color = Color(0.55, 0.6, 0.68)
		s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		s.cull_mode = BaseMaterial3D.CULL_DISABLED
		s.disable_receive_shadows = true
		s.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		m = s
	elif nom == "rai_g" or nom == "flaque_g":
		var s := StandardMaterial3D.new()
		s.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		s.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		s.albedo_texture = _tex_g("rai" if nom == "rai_g" else "flaque")
		s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		s.cull_mode = BaseMaterial3D.CULL_DISABLED
		s.disable_receive_shadows = true
		m = s
	elif nom == "peau" or nom == "paille" or nom == "or" or nom == "planches":
		var sm := ShaderMaterial.new()
		sm.shader = CRYPTE_SHADER
		sm.set_shader_parameter("tex_base", _tex_g(nom))
		sm.set_shader_parameter("crasse", 0.0)
		if nom == "or":
			sm.set_shader_parameter("emission", Vector3(0.10, 0.07, 0.01))
		m = sm
	else:
		m = super.mat(nom)
		if nom == "halo_f" and m is StandardMaterial3D:
			(m as StandardMaterial3D).albedo_color = Color(0.1, 0.36, 1.5)     # halo cyan doux (la texture "halo" est chaude)
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter("crasse", 0.0)
			if nom == "bois":
				(m as ShaderMaterial).set_shader_parameter("tex_base", _tex_g("bois"))     # v2 : planches pixel art de la grotte (grotte_textures.gd)
				(m as ShaderMaterial).set_shader_parameter("teinte", Color(0.4, 0.35, 0.31))     # passe 2 kit : bois de mine brun sombre usé (grottes_cryptes_6), pas orange vif
			if nom == "os":
				(m as ShaderMaterial).set_shader_parameter("teinte", Color(0.5, 0.48, 0.45))     # os assombris (plus de taches blanches)     # pas de bande de crasse (calée sur le sol de la crypte)
	_mats[nom_k] = m
	return m

# ------------------------------------------------------------------ facettes colorées
var _coq_idx := {}     # nom -> { Vector2i(case) -> tampon } : évite de fabriquer une clé texte par facette

func _buf_c(c: Vector3, nom: String) -> Dictionary:
	var par_nom: Dictionary
	if _coq_idx.has(nom):
		par_nom = _coq_idx[nom]
	else:
		par_nom = {}
		_coq_idx[nom] = par_nom
	var ci := Vector2i(floori(c.x / CASE_C), floori(c.z / CASE_C))
	if par_nom.has(ci):
		return par_nom[ci]
	var buf := {"nom": nom, "v": PackedVector3Array(), "n": PackedVector3Array(), "u": PackedVector2Array(), "c": PackedColorArray()}
	par_nom[ci] = buf
	_coq["%d,%d|%s" % [ci.x, ci.y, nom]] = buf
	return buf

static func hash2(a: float, b: float) -> float:
	return fposmod(sin(a * 127.1 + b * 311.7) * 43758.5453, 1.0)

## Un triangle de coque. `ref` : point du côté visible ; si `ref_visible` est faux, c'est le côté caché (objets qui s'éloignent de leur axe).
## `cols` : couleur de chaque sommet (rgb = AO peinte, a = masque de la couche superposée). `tuile` : taille de la tuile en mètres.
func facette(nom: String, a: Vector3, b: Vector3, c: Vector3, ref: Vector3, cols: Array, ref_visible := true, tuile := 4.0, collision := false, uvs: Array = []) -> void:
	var geo := (b - a).cross(c - a)
	if geo.length_squared() < 1e-10:
		return
	var n := geo.normalized()
	var centre := (a + b + c) / 3.0
	var vers: float = (ref - centre).dot(n)
	if (vers < 0.0) == ref_visible:
		n = -n
	var buf := _buf_c(centre, nom)
	var v: PackedVector3Array = buf["v"]
	var nn: PackedVector3Array = buf["n"]
	var uu: PackedVector2Array = buf["u"]
	var cc: PackedColorArray = buf["c"]
	var inv := geo.dot(n) > 0.0                      # ordre d'enroulement (0, 2, 1) ou (0, 1, 2)
	var p1 := c if inv else b
	var p2 := b if inv else c
	var k1 := 2 if inv else 1
	var k2 := 1 if inv else 2
	v.append(a); v.append(p1); v.append(p2)
	nn.append(n); nn.append(n); nn.append(n)
	if uvs.is_empty():
		# base du plan calculée UNE fois pour la facette (et non à chaque sommet)
		var t: Vector3
		var paroi := absf(n.y) < 0.7
		if paroi:
			t = Vector3.UP.cross(n).normalized()
		else:
			t = (Vector3.RIGHT - n * n.x).normalized()
		var bb := n.cross(t)
		if paroi and bb.y > 0.0:
			bb = -bb
		var it := 1.0 / tuile
		uu.append(Vector2(a.dot(t), a.dot(bb)) * it)
		uu.append(Vector2(p1.dot(t), p1.dot(bb)) * it)
		uu.append(Vector2(p2.dot(t), p2.dot(bb)) * it)
	else:
		uu.append(uvs[0]); uu.append(uvs[k1]); uu.append(uvs[k2])
	cc.append(cols[0]); cc.append(cols[k1]); cc.append(cols[k2])
	if _obj_n > 0:
		_obj_v.append(a); _obj_v.append(b); _obj_v.append(c)
	if collision:          # orientées comme la coque : (b - a) x (c - a) vers le côté visible (lu par l'audit ; sans effet physique, double face)
		coll.append(a)
		if geo.dot(n) > 0.0:
			coll.append(b); coll.append(c)
		else:
			coll.append(c); coll.append(b)
	nb_facettes += 1

## UV dans le plan de la facette (mètres / tuile) : densité de texels uniforme quelle que soit la pente (la projection sur un
## axe du monde étirait la roche en « bandes » sur les toits et parois obliques). Parois : haut de la texture = haut du monde
## (strates horizontales) ; sol et toits doux : axe X du monde. Pas de décalage au hasard par facette : la texture est continue
## d'une facette à sa voisine (plus de « triangles » visibles).
static func _uv_plan(p: Vector3, n: Vector3, tuile: float) -> Vector2:
	var t: Vector3
	if absf(n.y) < 0.7:
		t = Vector3.UP.cross(n).normalized()
	else:
		t = (Vector3.RIGHT - n * n.x).normalized()
	var b := n.cross(t)
	if absf(n.y) < 0.7 and b.y > 0.0:
		b = -b                                       # « bas » de la texture vers le bas du monde
	return Vector2(p.dot(t), p.dot(b)) / tuile

static func col(ao: float, masque := 0.0) -> Color:
	return Color(ao, ao * 0.99, ao * 1.02, masque)

# ------------------------------------------------------------------ concrétions et rochers
## Solide de révolution irrégulier. profil : Vector2(rayon, y) de la base vers la pointe (y négatif = stalactite).
## `deforme` (facultatif) : Vector3 -> Vector3 appliqué à chaque sommet (congère drapée sur la pente, voir `congere`).
func revolution(nom: String, base: Vector3, profil: Array, cotes: int, graine: int, jit: float, masque: float, ao_base := 0.6, ao_tete := 1.0, tuile := 2.0, deforme := Callable()) -> void:
	_revolution_anneaux(nom, base, profil, cotes, jit, masque, ao_base, ao_tete, tuile, deforme, anneaux_revolution(base, profil, cotes, graine, jit, deforme))

## Anneaux (sommets) d'un solide de révolution, après `deforme` : séparés du tracé pour juger une forme avant de la poser.
static func anneaux_revolution(base: Vector3, profil: Array, cotes: int, graine: int, jit: float, deforme := Callable()) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = graine
	var a0 := r.randf() * TAU
	var anneaux: Array = []
	var haut: float = (profil[profil.size() - 1] as Vector2).y
	for k in profil.size():
		var p: Vector2 = profil[k]
		var ring: Array = []
		for i in cotes:
			if p.x < 0.001:
				ring.append(base + Vector3(0, p.y, 0))
				continue
			var a := a0 + TAU * (float(i) + (r.randf() - 0.5) * 0.45) / cotes
			var rr := p.x * (1.0 + (r.randf() - 0.5) * jit)
			ring.append(base + Vector3(cos(a) * rr, p.y + (r.randf() - 0.5) * jit * 0.25 * absf(haut) / profil.size(), sin(a) * rr))
		if deforme.is_valid():
			for i in ring.size():
				ring[i] = deforme.call(ring[i])
		anneaux.append(ring)
	return anneaux

## Plus grand écart entre deux sommets voisins de l'anneau du bas, une fois ôtée la pente du plan du sol (m) : le bord fait des marches.
const SAUT_BORD := 0.4
var bords_adoucis := 0
static func saut_anneau_bas(ring: Array, y_plan: float, grad: Vector2, base: Vector3) -> float:
	var mx := 0.0
	for i in ring.size():
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % ring.size()]
		var da := a.y - (y_plan + grad.x * (a.x - base.x) + grad.y * (a.z - base.z))
		var db := b.y - (y_plan + grad.x * (b.x - base.x) + grad.y * (b.z - base.z))
		mx = maxf(mx, absf(da - db))
	return mx

func _revolution_anneaux(nom: String, base: Vector3, profil: Array, cotes: int, jit: float, masque: float, ao_base: float, ao_tete: float, tuile: float, deforme: Callable, anneaux: Array) -> void:
	var haut: float = (profil[profil.size() - 1] as Vector2).y
	var axe := base + Vector3(0, haut * 0.5, 0)
	if deforme.is_valid():
		axe = deforme.call(axe)
	for k in profil.size() - 1:
		var t0 := float(k) / (profil.size() - 1)
		var t1 := float(k + 1) / (profil.size() - 1)
		var c0 := col(lerpf(ao_base, ao_tete, t0), masque)
		var c1 := col(lerpf(ao_base, ao_tete, t1), masque)
		for i in cotes:
			var j := (i + 1) % cotes
			var a: Vector3 = anneaux[k][i]
			var b: Vector3 = anneaux[k][j]
			var c: Vector3 = anneaux[k + 1][j]
			var d: Vector3 = anneaux[k + 1][i]
			facette(nom, a, b, c, axe, [c0, c0, c1], false, tuile)
			facette(nom, a, c, d, axe, [c0, c1, c1], false, tuile)

## Stalagmite (vers le haut) ou stalactite (vers le bas) ; `sommet` = point d'attache pour une stalactite.
func pointe(nom: String, base: Vector3, r: float, h: float, graine: int, masque := 0.0, cotes := 6) -> void:
	objet_debut("stalagmite" if h > 0.0 else "stalactite")
	var s := 1.0 if h > 0.0 else -1.0
	var hh := absf(h)
	var profil := [Vector2(r, 0.0), Vector2(r * 0.62, s * hh * 0.4), Vector2(r * 0.26, s * hh * 0.78), Vector2(0.0, s * hh)]
	if r > 0.3:
		profil = [Vector2(r, 0.0), Vector2(r * 0.8, s * hh * 0.18), Vector2(r * 0.52, s * hh * 0.5), Vector2(r * 0.24, s * hh * 0.82), Vector2(0.0, s * hh)]
	revolution(nom, base, profil, cotes if r > 0.3 else 5, graine, 0.38, masque, 0.55, 1.0)
	objet_fin()

## Colonne : stalagmite et stalactite soudées (y_bas -> y_haut), taille de la taille r_mid.
func colonne(nom: String, x: float, z: float, y_bas: float, y_haut: float, r: float, graine: int, masque := 0.0) -> void:
	objet_debut("colonne")
	var h := y_haut - y_bas
	var profil := [Vector2(r * 1.7, 0.0), Vector2(r * 1.15, h * 0.12), Vector2(r * 0.8, h * 0.36), Vector2(r * 0.62, h * 0.52), Vector2(r * 0.85, h * 0.72), Vector2(r * 1.25, h * 0.92), Vector2(r * 1.8, h + 0.3)]
	revolution(nom, Vector3(x, y_bas, z), profil, 7, graine, 0.3, masque, 0.55, 0.7)
	# colonne = solide : un cylindre approché pour la collision
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = r * 0.95
	cyl.height = h
	cs.shape = cyl
	cs.position = Vector3(x, y_bas + h * 0.5, z)
	corps.add_child(cs)
	if _obj_n > 0:
		_audit_solide(cs.position, Vector3(r * 1.9, h, r * 1.9))
	objet_fin()

## Rocher bas, à facettes (éboulis, blocs sur la glace, congères sous la neige quand masque est grand).
func rocher(nom: String, base: Vector3, r: float, h: float, graine: int, masque := 0.0, collision := true, cotes := 6) -> void:
	objet_debut("rocher")
	if regles_pose and _prof_pose == 0 and _g() != null:      # lot D : rocher seul : pas en l'air au-dessus du vrai sol
		var fo := _g().sol_objet(base.x, base.z, base.y + 0.3)
		if fo > -1e8 and base.y - fo > 0.04:
			base.y = fo - 0.05
	base = enfoncer_neige(base)
	if not roche_libre(base, r * 0.8, h):        # lot D : pas de rocher dans un objet déjà posé
		objet_fin()
		return
	var profil := [Vector2(r, -h * 0.12), Vector2(r * 1.02, h * 0.38), Vector2(r * 0.72, h * 0.82), Vector2(r * 0.3, h), Vector2(0.0, h * 1.02)]
	revolution(nom, base, profil, cotes, graine, 0.5, masque, 0.62, 1.0, 3.0)
	if collision and r > 0.45:
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = r * 0.8
		cyl.height = h * 0.9
		cs.shape = cyl
		cs.position = base + Vector3(0, h * 0.45, 0)
		corps.add_child(cs)
		if _obj_n > 0:
			_audit_solide(cs.position, Vector3(r * 1.6, h * 0.9, r * 1.6))
	objet_fin()

## Congère : monticule bas de neige soufflée (crête de vent), sans collision (haut ≤ 0,5 m : on le traverse comme une neige molle).
## Retours exe 5 (« droits alors qu'ils sont dans une pente ») : la congère est DRAPÉE sur le sol réel — chaque sommet garde sa hauteur
## de neige au-dessus du sol sous lui (la neige se tasse à la verticale, elle ne penche pas comme un objet rigide), l'anneau du bas est
## enterré, et sur une pente le tas s'aplatit et s'étire vers l'aval. Pente trop raide, sol absent ou marche sous le disque : pas de
## tas (`plan_neige`). `sol` : Callable(x, z) -> hauteur du sol (repère du décor) ; par défaut le sol de la grotte (`sol_objet`).
## Renvoie false si la neige ne tient pas là (rien n'est posé).
var neige_bases: Array = []        # anneaux du bas des congères posées (repère du décor) : test_neige_pente
var neige_refus := 0               # congères non posées (pente trop raide, marche ou vide sous le disque)
## Profil en cloche (12 côtés). `lisse` : encore moins d'irrégularité — congères basses qui remplacent celles du kit en pente.
## Objets déjà posés dans le disque (rochers, caisses : empreintes) : la neige S'AMASSE contre eux (collier qui monte à ~1/3 de leur
## hauteur) au lieu de passer sous leur bord — un rocher dans une congère y est enfoncé, il ne semble pas posé dessus.
var neige_disques: Array = []      # [centre, rayon, hauteur, pente°] des congères posées (le kit n'y ajoute ni neige ni roche posée dessus)

## Roche posée au sol dans une congère du décor : enfoncée de 80 % de l'épaisseur de neige (30 cm au plus) — sinon elle semble posée
## SUR la neige. Gardé pour test_neige_pente : [pied, dessus de la neige].
func enfoncer_neige(p: Vector3) -> Vector3:
	var ep := neige_epaisseur(p.x, p.z)
	if ep < 0.02:
		return p
	var q := p - Vector3(0, minf(ep * 0.8, 0.3), 0)
	neige_colliers.append([q, p.y + ep])
	return q

## Épaisseur de neige des congères posées en (x, z) (profil en cloche) : 0 hors des congères.
func neige_epaisseur(x: float, z: float) -> float:
	var ep := 0.0
	for dq: Array in neige_disques:
		var t := Vector2(x - (dq[0] as Vector3).x, z - (dq[0] as Vector3).z).length() / float(dq[1])
		if t < 1.0:
			ep = maxf(ep, float(dq[2]) * pow(1.0 - t * t, 0.7))
	return ep
var neige_colliers: Array = []     # [pied de l'objet, hauteur de la neige contre son bord] (test_neige_pente)
func congere(base: Vector3, r: float, h: float, graine: int, sol := Callable(), lisse := false) -> bool:
	if not sol.is_valid():
		var g := _g()
		if g == null:
			sol = func(_x: float, _z: float) -> float: return base.y
		else:
			var y_ref := base.y + r * tan(deg_to_rad(PENTE_NEIGE)) + 0.3
			sol = func(x: float, z: float) -> float: return g.sol_objet(x, z, y_ref)
	# un contenant (coffre, caisse, tonneau, sac) déjà posé n'est jamais recouvert : la congère se réduit pour le laisser dehors, ou
	# n'est pas posée si presque rien n'en resterait
	var r_ini := r
	for c: Array in contenants:
		var pc: Vector3 = c[0]
		if absf(pc.y - base.y) > r_ini + 1.0:
			continue
		var dc := Vector2(pc.x - base.x, pc.z - base.z).length()
		if dc < r * 1.25 + float(c[1]) + 0.1:
			r = minf(r, (dc - float(c[1]) - 0.3) / 1.25)
	if r < r_ini:
		h *= clampf(r / r_ini, 0.0, 1.0)
		if r < maxf(0.45, r_ini * 0.45):
			neige_refus += 1
			_compter_refus("contenant")
			return false
	var pl := plan_neige(sol, base, r * 1.15)
	if not pl.is_empty() and float(pl["pente"]) > lerpf(PENTE_NEIGE, 22.0, clampf((r - 1.0) / 1.2, 0.0, 1.0)):
		_compter_refus("pente")
		pl = {}                                                  # grand tas sur forte pente : une plaque, pas une congère
	if pl.is_empty():
		neige_refus += 1
		var k_r := "congère r < 0,5" if r < 0.5 else "congère r ≥ 0,5"
		_compter_refus(k_r)
		return false
	objet_debut("congere")
	var k: float = pl["k"]
	var hh := h * lerpf(1.0, 0.75, k)                          # pente : neige tassée, plus basse
	var aval: Vector2 = pl["aval"]
	var c0 := base + Vector3(aval.x, 0.0, aval.y) * (0.12 * k * r)   # le tas glisse un peu vers l'aval
	var etire := 1.0 + 0.15 * k
	var y_plan: float = pl["y"]
	var grad: Vector2 = pl["grad"]
	var objets: Array = []
	for e: Array in _emp_pres(_grille_emp, base, r * 1.3):
		var pe: Vector3 = e[0]
		var ye: float = sol.call(pe.x, pe.z)
		if Vector2(pe.x - base.x, pe.z - base.z).length() < r * 1.1 + float(e[1]) * 0.5 and (ye < -1e8 or absf(pe.y - ye) < 0.3):
			objets.append(e)                                     # posé au sol dans le disque (pas un objet sur une corniche au-dessus)
	if lisse and not objets.is_empty():
		neige_refus += 1                                         # petite congère sur une caisse, un rocher : pas de tas là
		_compter_refus("objet")
		objet_fin()
		return false
	var adoucir := [false]                                       # bord du bas aplani (voir plus bas) : lu par drape
	var drape := func(v: Vector3) -> Vector3:
		var d := Vector2(v.x - base.x, v.z - base.z)
		var t := d.dot(aval)
		if t > 0.0:
			d += aval * t * (etire - 1.0)                       # côté aval : étiré
		var x := c0.x + d.x
		var z := c0.z + d.y
		var ys: float = sol.call(x, z)
		if adoucir[0] and ys < -1e8:                             # sommet au-delà de la paroi : ramené vers le centre, le bord s'enterre contre la roche au lieu d'y piquer
			x = lerpf(c0.x, x, 0.55)
			z = lerpf(c0.z, z, 0.55)
			ys = sol.call(x, z)
		var yp := y_plan + grad.x * (x - base.x) + grad.y * (z - base.z)
		if ys < -1e8:
			ys = yp                                              # dans la roche (au-delà de la paroi) : le plan du sol, caché
		ys = minf(ys, yp + 0.15)                                 # pied de paroi qui remonte : le bord entre dans la roche, la neige ne grimpe pas au mur
		var dy := v.y - base.y
		# bas : sur le sol réel (enterré) ; dessus : sur un sol LISSÉ (moitié plan) — la crête reste ronde, sans pointe sur une bosse
		if adoucir[0]:
			ys = minf(ys, lerpf(ys, yp, 0.65))                   # bord enterré : les bosses du sol y sont rabotées, les creux suivis
		var y := ys + dy - 0.04 if dy < 0.0 else lerpf(ys, yp, 0.9 if adoucir[0] else 0.5) + dy * hh / maxf(h, 0.001)
		if dy >= 0.0:
			for e: Array in objets:                              # collier contre les objets du disque
				var pe: Vector3 = e[0]
				var lim := float(e[1]) + 0.9                         # collier large et doux (pas de pointe entre deux sommets)
				var dd := Vector2(x - pe.x, z - pe.z).length()
				if dd < lim:
					var col := minf(pe.y + clampf(0.33 * float(e[2]), 0.1, 0.3), y + 0.25)
					y = maxf(y, lerpf(y, col, smoothstep(lim, float(e[1]) * 0.8, dd)))
		return Vector3(x, y, z)
	# cloche y = h (1 - t²)^0,7 : sommet rond, flancs doux, 12 côtés peu irréguliers (ni arête vive ni pointe) ; `lisse` : encore
	# moins irrégulière (petites congères qui remplacent celles du kit en pente)
	var profil := [Vector2(r, -0.06)]
	for t: float in [0.9, 0.75, 0.56, 0.36, 0.17, 0.0]:
		profil.append(Vector2(r * t, h * pow(1.0 - t * t, 0.7)))
	var cotes := 12
	var jit := 0.12 if lisse else 0.2
	var anneaux := anneaux_revolution(base, profil, cotes, graine, jit, drape)
	# Grande congère dont le bord du bas suit un sol très inégal (pied de paroi, bosse) : le bord faisait des marches et finissait en
	# coin, comme une plaque. On la refait avec le bord enterré (aplani vers le plan du sol, jamais au-dessus du sol réel), moins
	# irrégulier. Les congères au bord déjà régulier ne sont pas touchées.
	if r >= 1.3 and saut_anneau_bas(anneaux[0], y_plan, grad, base) > SAUT_BORD:
		adoucir[0] = true
		anneaux = anneaux_revolution(base, profil, cotes, graine, jit * 0.5, drape)
		bords_adoucis += 1
	_revolution_anneaux("c_sol_neige", base, profil, cotes, jit, 1.6, 0.8, 1.0, 4.0, drape, anneaux)
	neige_disques.append([base, r, hh, float(pl["pente"])])
	for e: Array in objets:                                      # contrôle (test) : neige au bord de chaque objet du disque
		var pe: Vector3 = e[0]
		var dir := Vector2(base.x - pe.x, base.z - pe.z)
		dir = dir.normalized() if dir.length() > 0.01 else Vector2.RIGHT
		var bord := Vector2(pe.x, pe.z) + dir * float(e[1]) * 1.02
		var dist := Vector2(bord.x - base.x, bord.y - base.z).length()
		if dist < r * 0.9:
			neige_colliers.append([pe, (drape.call(Vector3(bord.x, base.y + _haut_profil(profil, dist), bord.y)) as Vector3).y])
	var bas := PackedVector3Array()
	for i in 18:                                                 # contrôle (test) : 18 points de l'anneau du bas
		var a := TAU * i / 18.0
		bas.append(drape.call(base + Vector3(cos(a) * r, -0.06, sin(a) * r)))
	neige_bases.append(bas)
	objet_fin()
	return true

## Hauteur d'un profil de révolution (Vector2(rayon, y) de la base vers le sommet) à la distance d de l'axe.
static func _haut_profil(profil: Array, d: float) -> float:
	for k in profil.size() - 1:
		var a: Vector2 = profil[k]
		var b: Vector2 = profil[k + 1]
		if d <= a.x and d >= b.x:
			return lerpf(a.y, b.y, (a.x - d) / maxf(a.x - b.x, 0.0001))
	return (profil[profil.size() - 1] as Vector2).y

static var refus_neige := {}       # motif -> nombre de tas refusés par plan_neige (diagnostic, test_neige_pente)
## Audit W2 (2026-12-03) : `refus_neige` est écrit par plusieurs constructions en fil à la fois (extérieur de la grotte, grotte lancée d'avance,
## grotte reconstruite sur le fil principal) : compteurs sous verrou (un Dictionary n'est pas sûr entre fils).
static var _refus_verrou := Mutex.new()

static func _compter_refus(motif: String) -> void:
	_refus_verrou.lock()
	refus_neige[motif] = int(refus_neige.get(motif, 0)) + 1
	_refus_verrou.unlock()
## Pente maximale (degrés) où un tas de neige tient : au-delà, la neige glisse (pas de tas).
const PENTE_NEIGE := 34.0
## Plan du sol sous un disque de neige (centre c, rayon r) : 9 échantillons (centre + 8 au bord) de `sol` (Callable(x, z) -> y).
## Un échantillon SANS sol (aucune surface tournée vers le haut sous lui : il est dans la roche, au-delà de la paroi) est ignoré — la
## congère s'appuie contre la paroi, son bord y est caché ; il en faut au moins 5 dont le centre. {} si la neige ne tient pas : centre
## sans sol, pente > PENTE_NEIGE, ou une marche (rebord, dalle, trou) sous le disque. Sinon {"y": plan au centre, "grad":
## Vector2(dy/dx, dy/dz), "pente": degrés, "k": 0..1 (raideur relative), "aval": direction horizontale vers le bas, "creux": plus grand
## écart plan - sol (≥ 0) sur les échantillons, "bosse": plus grand écart sol - plan}.
static func plan_neige(sol: Callable, c: Vector3, r: float) -> Dictionary:
	var ds: Array[Vector2] = [Vector2.ZERO]
	for k in 8:
		var a := TAU * k / 8.0
		ds.append(Vector2(cos(a), sin(a)) * r)
	var pts: Array[Vector3] = []          # (dx, y, dz) des échantillons qui ont un sol
	for i in ds.size():
		var y: float = sol.call(c.x + ds[i].x, c.z + ds[i].y)
		if y < -1e8 or y > 1e8:
			if i == 0:
				_compter_refus("sans sol")
				return {}
			continue
		pts.append(Vector3(ds[i].x, y, ds[i].y))
	if pts.size() < 5:
		_compter_refus("sans sol")
		return {}
	# moindres carrés y = y0 + gx·dx + gz·dz (équations normales 3 x 3)
	var n := float(pts.size())
	var sx := 0.0
	var sz := 0.0
	var sxx := 0.0
	var szz := 0.0
	var sxz := 0.0
	var sy := 0.0
	var sxy := 0.0
	var szy := 0.0
	for p in pts:
		sx += p.x
		sz += p.z
		sxx += p.x * p.x
		szz += p.z * p.z
		sxz += p.x * p.z
		sy += p.y
		sxy += p.x * p.y
		szy += p.z * p.y
	var M := Basis(Vector3(n, sx, sz), Vector3(sx, sxx, sxz), Vector3(sz, sxz, szz))   # colonnes (matrice symétrique)
	if absf(M.determinant()) < 1e-9:
		_compter_refus("sans sol")
		return {}
	var sol3 := M.inverse() * Vector3(sy, sxy, szy)
	var y0 := sol3.x
	var grad := Vector2(sol3.y, sol3.z)
	var pente := rad_to_deg(atan(grad.length()))
	if pente > PENTE_NEIGE:
		_compter_refus("pente")
		return {}
	var creux := 0.0
	var bosse := 0.0
	for p in pts:
		var e := y0 + grad.x * p.x + grad.y * p.z - p.y
		creux = maxf(creux, e)
		bosse = maxf(bosse, -e)
	if creux > 0.1 + 0.15 * r or bosse > 0.1 + 0.15 * r:        # marche, rebord de corniche, trou : pas un sol où la neige s'étale
		_compter_refus("marche")
		return {}
	var aval := -grad.normalized() if grad.length() > 1e-4 else Vector2.ZERO
	return {"y": y0, "grad": grad, "pente": pente, "k": smoothstep(8.0, PENTE_NEIGE, pente), "aval": aval, "creux": creux, "bosse": bosse}

## Caillou : pyramide irrégulière à 4 faces (micro-détail du sol, 4 triangles).
func caillou(nom: String, base: Vector3, r: float, h: float, graine: int, masque := 0.0) -> void:
	objet_debut("caillou")
	var rg := RandomNumberGenerator.new()
	rg.seed = graine
	var a0 := rg.randf() * TAU
	var pts: Array = []
	for i in 4:
		var a := a0 + TAU * (float(i) + rg.randf() * 0.3) / 4.0
		var rr := r * rg.randf_range(0.7, 1.15)
		pts.append(base + Vector3(cos(a) * rr, -h * 0.1, sin(a) * rr))
	var sommet := base + Vector3(rg.randf_range(-0.2, 0.2) * r, h, rg.randf_range(-0.2, 0.2) * r)
	var axe := base + Vector3(0, h * 0.4, 0)
	var c0 := col(0.7, masque)
	var c1 := col(1.0, masque)
	for i in 4:
		facette(nom, pts[i], pts[(i + 1) % 4], sommet, axe, [c0, c0, c1], false, 2.0)
	objet_fin()

## Cristal (2e passe, d'après grottes_cryptes_6) : GRAPPE de prismes hexagonaux élancés et pointus, de tailles très variées
## (un maître, beaucoup de petits), pieds enfoncés dans la roche. Chaque face reçoit ses UV (travers x long) : la texture
## cristal_f porte le dégradé bleu nuit -> cyan, l'arête claire d'un texel et les fêlures. `r` et `l` : gabarit du maître.
func cristal(base: Vector3, r: float, l: float, graine: int, incl := 0.5, axe_bias := Vector3.UP) -> void:
	objet_debut("cristal")
	var rng := RandomNumberGenerator.new()
	rng.seed = graine
	var d0 := (axe_bias + Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * incl * 0.6).normalized()
	var u0 := d0.cross(Vector3.RIGHT if absf(d0.x) < 0.9 else Vector3.FORWARD).normalized()
	var w0 := d0.cross(u0)
	_prisme_cristal(base - d0 * l * 0.12, d0, r * 0.5, l, rng)
	var n := 4 + int(clampf(l * 2.0, 0.0, 5.0)) + rng.randi_range(0, 2)
	for k in n:
		var a := rng.randf() * TAU
		var dist := r * rng.randf_range(0.7, 2.4)
		var off := (u0 * cos(a) + w0 * sin(a)) * dist
		var ouv := rng.randf_range(0.25, 0.75)                     # les petits s'écartent du maître
		var d := (d0 + (u0 * cos(a) + w0 * sin(a)) * ouv + Vector3(rng.randf_range(-0.15, 0.15), 0, rng.randf_range(-0.15, 0.15))).normalized()
		var f := pow(rng.randf(), 1.8)                              # beaucoup de petits, quelques moyens
		var lk := l * lerpf(0.14, 0.62, f)
		var rk := r * 0.5 * lerpf(0.3, 0.8, f) * rng.randf_range(0.8, 1.15)
		_prisme_cristal(base + off - d * lk * 0.18, d, rk, lk, rng)
	objet_fin()

## Grosse grappe éclairante (4e passe, grottes_cryptes_6) : 0,5 à 1,5 m, prismes bleu vif autour d'un cœur blanc-cyan,
## lumière cyan locale qui bleuit la roche autour, halo additif au sol et contre la paroi. `axe` : direction moyenne de pousse.
func grosse_grappe(base: Vector3, taille: float, graine: int, axe := Vector3.UP, eclaire := true) -> OmniLight3D:
	objet_debut("grappe")
	var rng := RandomNumberGenerator.new()
	rng.seed = graine
	var d0 := axe.normalized()
	var u0 := d0.cross(Vector3.RIGHT if absf(d0.x) < 0.9 else Vector3.FORWARD).normalized()
	var w0 := d0.cross(u0)
	# cœur : 2-3 grands prismes clairs presque droits
	for k in rng.randi_range(2, 3):
		var a := rng.randf() * TAU
		var d := (d0 + (u0 * cos(a) + w0 * sin(a)) * rng.randf_range(0.05, 0.25)).normalized()
		var lk := taille * rng.randf_range(0.75, 1.0)
		_prisme_cristal(base + (u0 * cos(a) + w0 * sin(a)) * taille * 0.05 - d * lk * 0.1, d, taille * rng.randf_range(0.09, 0.12), lk, rng, "c_cristal_c")
	# couronne : prismes bleu vif qui s'ouvrent, beaucoup de petits
	var n := 9 + int(taille * 6.0)
	for k in n:
		var a := TAU * (float(k) + rng.randf_range(-0.3, 0.3)) / float(n)
		var ouv := rng.randf_range(0.3, 0.95)
		var d := (d0 + (u0 * cos(a) + w0 * sin(a)) * ouv).normalized()
		var f := pow(rng.randf(), 1.6)
		var lk := taille * lerpf(0.18, 0.7, f)
		var dist := taille * rng.randf_range(0.08, 0.3)
		_prisme_cristal(base + (u0 * cos(a) + w0 * sin(a)) * dist - d * lk * 0.15, d, taille * lerpf(0.035, 0.085, f), lk, rng, "c_cristal_v")
	carte("halo_f", base + Vector3(0, 0.04, 0), Vector3.UP, taille * 3.2, taille * 3.2)
	if absf(d0.y) < 0.9:
		carte("halo_f", base + d0 * taille * 0.45, Vector3(d0.x, 0.0, d0.z).normalized(), taille * 2.2, taille * 2.2)
	if not eclaire:
		objet_fin()
		return null
	var l := lumiere(base + d0 * taille * 0.7, Color(0.45, 0.8, 1.0), 3.0, 6.0 + taille * 1.8, 1.2, false)
	l.light_color = Color(0.45, 0.8, 1.0)
	l.set_meta("grappe", true)                     # _retoucher_lumieres n'y touche pas
	objet_fin()
	return l

func _prisme_cristal(base: Vector3, d: Vector3, r: float, l: float, rng: RandomNumberGenerator, nom := "c_cristal_f") -> void:
	var u := d.cross(Vector3.RIGHT if absf(d.x) < 0.9 else Vector3.FORWARD).normalized()
	var w := d.cross(u)
	var a0 := rng.randf() * TAU
	var corps := l * rng.randf_range(0.72, 0.82)
	var pointe_p := base + d * l + (u * rng.randf_range(-0.2, 0.2) + w * rng.randf_range(-0.2, 0.2)) * r
	var r1 := r * rng.randf_range(0.9, 1.05)
	var v1 := corps / l
	var axe := base + d * l * 0.5
	var pied := Color(0.45, 0.45, 0.5, 0.0)                         # pied sombre (dans la roche)
	var haut_c := Color(1, 1, 1, 0.0)
	for i in 6:
		var j := i + 1
		var ra := u * cos(a0 + TAU * i / 6.0) + w * sin(a0 + TAU * i / 6.0)
		var rb := u * cos(a0 + TAU * j / 6.0) + w * sin(a0 + TAU * j / 6.0)
		var p0 := base + ra * r
		var p1 := base + rb * r
		var q0 := base + d * corps + ra * r1
		var q1 := base + d * corps + rb * r1
		facette(nom, p0, p1, q1, axe, [pied, pied, haut_c], false, 2.0, false, [Vector2(0, 1), Vector2(1, 1), Vector2(1, 1.0 - v1)])
		facette(nom, p0, q1, q0, axe, [pied, haut_c, haut_c], false, 2.0, false, [Vector2(0, 1), Vector2(1, 1.0 - v1), Vector2(0, 1.0 - v1)])
		facette(nom, q0, q1, pointe_p, axe, [haut_c, haut_c, Color(1.25, 1.25, 1.25, 0.0)], false, 2.0, false, [Vector2(0, 1.0 - v1), Vector2(1, 1.0 - v1), Vector2(0.5, 0.0)])

# ------------------------------------------------------------------ outils de mobilier
## Prisme entre deux points (bûche, hampe, perche) ; UV en mètres, 32 texels/m.
func prisme(nom: String, a: Vector3, b: Vector3, r: float, cotes := 6, r_b := -1.0) -> void:
	# 2e passe accessoires : les étais de GrotteModules.etai (bois, 8 côtés, r 0,15 / 0,17) et les roues de chariot (fer, 8 côtés,
	# r 0,2) sont reconnus ici et redessinés plus massifs (grotte_modules.gd n'est pas dans ce lot)
	if r_b < 0.0 and cotes == 8:
		if nom == "bois" and (is_equal_approx(r, 0.15) or is_equal_approx(r, 0.17)):
			_bois_etai(a, b, r)
			return
		if nom == "fer" and is_equal_approx(r, 0.2):
			_roue(a, b)
			return
	_prisme(nom, a, b, r, cotes, r_b)

func _prisme(nom: String, a: Vector3, b: Vector3, r: float, cotes := 6, r_b := -1.0) -> void:
	var ax := (b - a)
	var longueur := ax.length()
	if longueur < 0.001:
		return
	var d := ax / longueur
	var u := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized()
	var w := d.cross(u)
	var t: float = TUILE.get(nom, 1.0)
	var rb := r if r_b < 0.0 else r_b
	var cote := 2.0 * r * sin(PI / cotes)
	for i in cotes:
		var a0 := TAU * i / cotes
		var a1 := TAU * (i + 1) / cotes
		var r0 := u * cos(a0) + w * sin(a0)
		var r1 := u * cos(a1) + w * sin(a1)
		var p0 := a + r0 * r
		var p1 := a + r1 * r
		var p2 := b + r1 * rb
		var p3 := b + r0 * rb
		var n := (r0 + r1).normalized()
		quad(nom, p0, p1, p2, p3, n, [Vector2(0, i * cote / t), Vector2(0, (i + 1) * cote / t), Vector2(longueur / t, (i + 1) * cote / t), Vector2(longueur / t, i * cote / t)])
	# bouts : un éventail (bois, fer)
	for k in 2:
		var c := a if k == 0 else b
		var rr := r if k == 0 else rb
		var nn := -d if k == 0 else d
		var bf := _buf(c, nom)
		for i in cotes:
			var a0 := TAU * i / cotes
			var a1 := TAU * (i + 1) / cotes
			var q0 := c + (u * cos(a0) + w * sin(a0)) * rr
			var q1 := c + (u * cos(a1) + w * sin(a1)) * rr
			_tri(bf, c, q0, q1, nn, Vector2(0.5, 0.5), Vector2(0.5 + cos(a0) * 0.2, 0.5 + sin(a0) * 0.2), Vector2(0.5 + cos(a1) * 0.2, 0.5 + sin(a1) * 0.2))
	_nb_pieces += 1

## Boîte orientée par une Basis complète (couvercle ouvert, plateaux inclinés).
func boite_b(nom: String, centre: Vector3, taille: Vector3, basis: Basis) -> void:
	var h := taille * 0.5
	var t: float = TUILE.get(nom, 1.0)
	for f in _FACES:
		var n: Vector3 = f[0]
		var pts: Array = f[1]
		var w: Array = []
		var u: Array = []
		for p: Vector3 in pts:
			w.append(centre + basis * (p * h))
			u.append(_uv(p * h, n, t))
		quad(nom, w[0], w[1], w[2], w[3], basis * n, u)
	_nb_pieces += 1

func solide_rond(centre: Vector3, rayon: float, haut: float) -> void:
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = rayon
	cyl.height = haut
	cs.shape = cyl
	cs.position = centre
	corps.add_child(cs)
	if _obj_n > 0:
		_audit_solide(centre, Vector3(rayon * 2.0, haut, rayon * 2.0))

func projecteur(pos: Vector3, cible: Vector3, couleur: Color, energie: float, portee: float, angle: float) -> SpotLight3D:
	var l := SpotLight3D.new()
	l.light_color = couleur.lerp(Color(0.86, 0.9, 0.97), 0.6)     # jour de la faille : blanc froid, sans bleu saturé
	l.light_energy = energie
	l.spot_range = portee
	l.spot_angle = angle
	l.spot_attenuation = 0.8
	l.shadow_enabled = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = 22.0
	l.distance_fade_length = 6.0
	racine.add_child(l)
	l.position = pos
	l.look_at_from_position(pos, cible, Vector3.RIGHT if absf((cible - pos).normalized().y) > 0.95 else Vector3.UP)
	return l

## Rai oblique : deux plans croisés, du haut (origine du rai) vers le bas ; carte additive "rai_g".
func rai_oblique(haut: Vector3, bas: Vector3, largeur_haut: float, largeur_bas: float) -> void:
	var d := (bas - haut)
	var lat := d.cross(Vector3.UP).normalized()
	for k in 2:
		var s := lat if k == 0 else d.cross(lat).normalized()
		var a := haut - s * largeur_haut * 0.5
		var b := haut + s * largeur_haut * 0.5
		var c := bas + s * largeur_bas * 0.5
		var e := bas - s * largeur_bas * 0.5
		var n := (b - a).cross(e - a).normalized()
		quad("rai_g", a, b, c, e, n, [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])

# ------------------------------------------------------------------ mobilier du campement
## Caisse (2e passe) : planches clouées (texture planches), montants d'angle, écharpe en diagonale sur les grandes faces,
## cerclages de fer haut et bas avec rivets, équerres de fer aux coins. Collision : la boîte entière (inchangée).
# ------------------------------------------------------------------ règles de pose (lot D : aucun objet ne se fond dans le décor)
## Tout objet posé au sol passe par pose_objet : écarté des parois selon son empreinte (rectangle demi-côtés hx, hz tourné de `lacet`),
## collé au sol (Grotte.sol_objet : coque ET dalles des corniches), incliné sur la pente (12° au plus) ou gardé droit (pieds, trépieds),
## planté (poteaux), et décalé s'il chevauche un objet déjà posé ou une roche du kit ; il laisse ensuite son empreinte (`empreintes`)
## que le kit, les cailloux et les objets suivants évitent. Un objet posé SUR un autre (caisse empilée) garde le dessus de l'autre pour sol ;
## un objet en hauteur sur un support inconnu (bougies de l'autel) n'est pas touché. Inactif hors de la grotte et avec --ancienne-pose.
## Contrôle : outils/audit_interpenetrations.gd.
enum { INCLINE, DROIT, PLANTE, PETIT }
const PENTE_MAX := 0.21            # 12° : inclinaison maximale d'un objet posé
const ANCRAGE := 0.015             # le point le plus haut du sol sous l'objet entre de 1,5 cm dans sa base
const MARGE_PAROI := 0.05
var empreintes: Array = []         # [Vector3 pied, rayon, haut]
var _grille_emp := {}              # case de 2 m -> empreintes qui la touchent (recherches locales)
var _grille_kit := {}
var apparitions: Array = []        # pieds des ennemis (Grotte._accroches_zone) : rien ne se pose dessus
var regles_pose := not OS.get_cmdline_user_args().has("--ancienne-pose")
var _poses_faites := {}            # sortie déjà calculée -> résultat (un objet reposé au même endroit ne bouge plus)
var _kit_emp: Array = []
var _kit_emp_n := -1

func _g() -> Grotte:
	return racine as Grotte if racine is Grotte else null

func pose_objet(p: Vector3, hx: float, hz: float, lacet: float, h: float, mode: int, decal_max := 0.5, monte := 0.45, loin := false) -> Dictionary:
	var g := _g()
	if g == null or not regles_pose:
		return {"p": p, "b": Basis(), "ok": true}
	var cle := Vector3i(roundi(p.x * 1000.0), roundi(p.y * 1000.0), roundi(p.z * 1000.0))
	if _poses_faites.has(cle):
		return _poses_faites[cle]
	var B := Basis(Vector3.UP, lacet)
	var support := _support(p, maxf(hx, hz))
	if support < -1e8 and mode == PETIT:
		var f0 := g.sol_objet(p.x, p.z, p.y + 0.45)
		if f0 > -1e8 and p.y - f0 > 0.3:
			return {"p": p, "b": Basis(), "ok": true}     # menu objet en hauteur sur un support inconnu (bougies de l'autel) : laissé tel quel
	_monte = monte
	var r_emp := (hx + hz) * 0.5
	_axe_min = VOIE_POSE + r_emp                                  # un objet DÉPLACÉ ne va jamais dans le chemin
	var axe_p := _dist_axe(g, p)
	# 1. place demandée, écartée des parois : gardée si le sol est assez régulier et la place libre
	var q0 := _ecarter_parois(g, p, hx, hz, B, h)
	var e0 := _evaluer(g, q0, hx, hz, B, h, mode, support, r_emp)
	if not e0.is_empty() and _dist_axe(g, q0) < minf(axe_p, _axe_min) - 0.05:      # place prévue : gardée si elle ne se rapproche pas
		e0 = {}
	var best := {}
	if not e0.is_empty() and float(e0["ecart"]) < 0.05 and float(e0["chev"]) < 0.01:
		best = e0
	else:
		best = _chercher(g, p, q0, e0, hx, hz, B, h, mode, support, r_emp, decal_max)
		if best.is_empty() and (monte > 1.0 or loin):   # accroche du jeu ou pièce maîtresse (coffre, ressource…) sans place tout près : on cherche plus loin ; un objet de décor est retiré
			best = _chercher(g, p, q0, {}, hx, hz, B, h, mode, support, r_emp, decal_max * 2.5 + 0.3)
	var ok := not best.is_empty()
	if best.is_empty():
		best = {"p": p, "b": Basis()}
	best = {"p": best["p"], "b": best["b"], "ok": ok}
	var bp: Vector3 = best["p"]
	_poses_faites[Vector3i(roundi(bp.x * 1000.0), roundi(bp.y * 1000.0), roundi(bp.z * 1000.0))] = best
	return best

var _monte := 0.45
const VOIE_POSE := 1.0              # demi-largeur du chemin central qu'un objet déplacé ne doit pas envahir
var _axe_min := 0.0
var _grille_axe := {}               # case de 2 m -> points de l'axe des branches (sol, tous les 0,5 m)
func _dist_axe(g: Grotte, q: Vector3) -> float:
	if _grille_axe.is_empty():
		var pts := PackedVector2Array()
		var bouts: Array = []                  # [branche, point] : débuts et fins d'axe (les trajets sautent d'une branche à l'autre)
		for id: String in g.ordre:
			var s := 0.0
			while s <= g.longueur(id):
				pts.append(g.xz(id, s))
				s += 0.5
			bouts.append([id, g.xz(id, 1.0)])
			bouts.append([id, g.xz(id, g.longueur(id) - 1.5)])
		for i in bouts.size():                 # raccords entre bouts voisins de branches différentes
			for j in range(i + 1, bouts.size()):
				var a: Vector2 = bouts[i][1]
				var b: Vector2 = bouts[j][1]
				if bouts[i][0] != bouts[j][0] and a.distance_to(b) < 9.0:
					for k in int(a.distance_to(b) / 0.5) + 1:
						pts.append(a.lerp(b, k * 0.5 / maxf(a.distance_to(b), 0.01)))
		for a: Vector2 in pts:
			var k := Vector2i(floori(a.x / 2.0), floori(a.y / 2.0))
			if not _grille_axe.has(k):
				_grille_axe[k] = PackedVector2Array()
			var l: PackedVector2Array = _grille_axe[k]
			l.append(a)
			_grille_axe[k] = l
	var best := 99.0
	var c := Vector2i(floori(q.x / 2.0), floori(q.z / 2.0))
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			for a: Vector2 in _grille_axe.get(c + Vector2i(dx, dz), PackedVector2Array()):
				best = minf(best, a.distance_to(Vector2(q.x, q.z)))
	return best
func _chercher(g: Grotte, p: Vector3, q0: Vector3, e0: Dictionary, hx: float, hz: float, B: Basis, h: float, mode: int, support: float, r_emp: float, decal_max: float) -> Dictionary:
	var best := {}
	if true:
		# 2. sinon : places voisines classées sans les parois (sol + recouvrement), puis les trois meilleures écartées des parois
		var cands: Array = []
		if not e0.is_empty():
			cands.append([float(e0["cout"]), q0])
		for rr: float in [0.2, 0.4, 0.65, 0.9, 1.2, 1.6]:
			if rr > decal_max + 0.01:
				break
			for k in 8:
				var a := TAU * k / 8.0 + rr
				var q := q0 + Vector3(cos(a), 0.0, sin(a)) * rr
				if _dist_axe(g, q) < _axe_min - 0.05:
					continue                         # vers le chemin : refusé (le passage reste libre)
				var ev := _evaluer(g, q, hx, hz, B, h, mode, support, r_emp)
				if not ev.is_empty():
					cands.append([float(ev["cout"]) + rr * 0.5, q])
		cands.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
		var best_cout := INF
		for i in mini(3, cands.size()):
			var q := _ecarter_parois(g, cands[i][1], hx, hz, B, h)
			if Vector2(q.x - p.x, q.z - p.z).length() > decal_max + 0.35:
				continue
			var ev := _evaluer(g, q, hx, hz, B, h, mode, support, r_emp)
			if ev.is_empty() or float(ev["chev"]) > 0.04 or _dist_axe(g, q) < _axe_min - 0.05:      # dans un objet, une roche, le chemin : refusé
				continue
			var cout: float = float(ev["cout"]) + Vector2(q.x - p.x, q.z - p.z).length() * 0.5
			if cout < best_cout:
				best_cout = cout
				best = ev
	return best

func _evaluer(g: Grotte, q: Vector3, hx: float, hz: float, B: Basis, h: float, mode: int, support: float, r_emp: float) -> Dictionary:
	var so := _sol_empreinte(g, q, hx, hz, B, mode, support, h)
	if so.is_empty():
		return {}
	q.y = so["y"]
	var chev := _chevauche(q, r_emp, h)
	var neige := _eviter_neige * _sous_neige(q, r_emp)
	if _eviter_neige == 2:
		chev = maxf(chev, neige)                    # caisse, tonneau, sac : jamais sous une congère (déplacés ou retirés)
	return {"p": q, "b": so["b"], "ecart": so["ecart"], "chev": chev, "cout": float(so["ecart"]) * 4.0 + chev * 6.0 + neige * 6.0}

## Contenants : 0 = indifférent, 1 = préfère une place hors neige (coffre : jamais retiré), 2 = refuse les places sous une congère.
var _eviter_neige := 0
## Enfoncement (m) du disque (q, r) dans les congères déjà posées : 0 hors neige.
func _sous_neige(q: Vector3, r: float) -> float:
	var pire := 0.0
	for dq: Array in neige_disques:
		var b: Vector3 = dq[0]
		if absf(b.y - q.y) < 1.5:
			pire = maxf(pire, float(dq[1]) * 0.97 + r - Vector2(q.x - b.x, q.z - b.z).length())
	return pire

## Dessus d'un objet déjà posé sous p (caisse sur caisse) : son altitude, ou -1e9.
func _support(p: Vector3, r: float) -> float:
	for e: Array in _emp_pres(_grille_emp, p, r):
		var c: Vector3 = e[0]
		var top: float = c.y + float(e[2])
		if Vector2(c.x - p.x, c.z - p.z).length() < float(e[1]) * 0.8 and p.y > top - 0.15 and p.y < top + 0.25:
			return top
	return -1e9

## Écarte de la paroi : rayons horizontaux (8 directions, pied et haut de l'objet) contre l'étendue de l'empreinte dans chaque direction.
func _ecarter_parois(g: Grotte, q: Vector3, hx: float, hz: float, B: Basis, h: float) -> Vector3:
	for _passe in 2:
		var pousse := Vector3.ZERO
		for hh: float in ([maxf(h * 0.6, 0.06)] if h < 0.4 else [0.15, h * 0.5, h * 0.85]):
			for k in 8:
				var a := TAU * k / 8.0
				var d := Vector3(cos(a), 0.0, sin(a))
				var ext := absf(d.dot(B.x)) * hx + absf(d.dot(B.z)) * hz
				var hit := g.rayon_court(q + Vector3(0, hh, 0), d, ext + 0.4)
				if hit.is_empty() or absf((hit["n"] as Vector3).y) > 0.7:
					continue
				var deficit := ext + MARGE_PAROI - float(hit["d"])
				if deficit > 0.0:
					pousse -= d * deficit * 0.6
		if pousse.length() < 0.005:
			break
		q += pousse
	return q

## Sol sous l'empreinte (centre, 4 coins, 4 milieux de côté) : altitude du pied, inclinaison et écart restant (vide sous l'objet).
func _sol_empreinte(g: Grotte, q: Vector3, hx: float, hz: float, B: Basis, mode: int, support: float, h := 0.5) -> Dictionary:
	var pts: Array = []
	var motif: Array = [Vector2.ZERO, Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]
	if maxf(hx, hz) < 0.15:
		motif = [Vector2.ZERO, Vector2(1, 1), Vector2(-1, -1)]          # menu objet : trois points suffisent
	for u: Vector2 in motif:
		var o: Vector3 = B.x * (u.x * hx * 0.95) + B.z * (u.y * hz * 0.95)
		var y := support
		if support < -1e8:
			var sp := g.sol_et_plafond(q.x + o.x, q.z + o.z, q.y + _monte)
			y = sp.x
			if y < -1e8 or sp.y - y < h * 0.95 + 0.02:      # pas de sol, ou surplomb / ventre de paroi au-dessus : refusé
				return {}
		pts.append(Vector3(o.x, y, o.z))
	var ymax := -1e9
	var ymin := 1e9
	for v: Vector3 in pts:
		ymax = maxf(ymax, v.y)
		ymin = minf(ymin, v.y)
	if mode == PLANTE:
		return {"y": ymin, "b": Basis(), "ecart": 0.0}
	if mode != INCLINE or ymax - ymin < 0.02:
		return {"y": ymax - ANCRAGE, "b": Basis(), "ecart": ymax - ANCRAGE - ymin}
	# plan des moindres carrés y = a x + b z + c (repère centré)
	var sxx := 0.0
	var szz := 0.0
	var sxz := 0.0
	var sxy := 0.0
	var szy := 0.0
	var sy := 0.0
	for v: Vector3 in pts:
		sxx += v.x * v.x
		szz += v.z * v.z
		sxz += v.x * v.z
		sxy += v.x * v.y
		szy += v.z * v.y
		sy += v.y
	var det := sxx * szz - sxz * sxz
	var n := Vector3.UP
	if absf(det) > 1e-9:
		var a := (sxy * szz - szy * sxz) / det
		var b := (szy * sxx - sxy * sxz) / det
		n = Vector3(-a, 1.0, -b).normalized()
	var ang := acos(clampf(n.y, -1.0, 1.0))
	var bas := Basis()
	if ang > 0.002:
		var axe := Vector3.UP.cross(n).normalized()
		bas = Basis(axe, minf(ang, PENTE_MAX))
	var nn := bas * Vector3.UP
	var c := -1e9
	for v: Vector3 in pts:
		c = maxf(c, v.y + (nn.x * v.x + nn.z * v.z) / nn.y)
	c -= ANCRAGE
	var ecart := 0.0
	for v: Vector3 in pts:
		ecart = maxf(ecart, c - (nn.x * v.x + nn.z * v.z) / nn.y - v.y)
	return {"y": c, "b": bas, "ecart": ecart}

## Recouvrement (m) d'une empreinte de rayon r et de hauteur h en q avec les objets posés et les roches du kit.
func _chevauche(q: Vector3, r: float, h: float, avec_apparitions := true) -> float:
	var pire := 0.0
	for e: Array in _emp_pres(_grille_emp, q, r):
		var c: Vector3 = e[0]
		if c.y > q.y + h - 0.03 or c.y + float(e[2]) < q.y + 0.03:
			continue
		var re: float = e[1]
		if e.size() > 3:                       # roche seule : bords bas et irréguliers, on ne compte que son cœur ; menus objets : ignorée
			if r < 0.15 or float(e[2]) < 0.15:
				continue
			re *= 0.75
		pire = maxf(pire, r + re - Vector2(c.x - q.x, c.z - q.z).length())
	_empreintes_kit()
	for e: Array in _emp_pres(_grille_kit, q, r):
		var c: Vector3 = e[0]
		if c.y > q.y + h - 0.03 or c.y + float(e[2]) < q.y + 0.03:
			continue
		pire = maxf(pire, r + float(e[1]) - Vector2(c.x - q.x, c.z - q.z).length())
	if avec_apparitions:
		for a: Vector3 in apparitions:
			if absf(a.y - q.y) < 1.5:
				pire = maxf(pire, r + 0.4 - Vector2(a.x - q.x, a.z - q.z).length())
	return maxf(pire, 0.0)

## Empreintes des roches du kit (blocs, stalagmites, aiguilles, pans, neige) : cercle inscrit dans la boîte de chaque instance.
func _empreintes_kit() -> Array:
	var g := _g()
	if g == null or g.kit == null:
		return []
	if g.kit.nb_instances == _kit_emp_n:
		return _kit_emp
	_kit_emp_n = g.kit.nb_instances
	_kit_emp = []
	_grille_kit = {}
	var boites := {}
	for cle: String in g.kit._inst:
		var nom := cle.get_slice("|", 0)
		var fam := nom.get_slice("_", 0)
		if not fam in ["bloc", "stalag", "pic", "pan", "neige", "dalle", "caillou"]:
			continue
		if not boites.has(nom):
			var mn := Vector3(INF, INF, INF)
			var mx := -mn
			var G: Dictionary = g.kit.gab[nom]
			for mt: String in G["surf"]:
				for v: Vector3 in (G["surf"][mt]["v"] as PackedVector3Array):
					mn = mn.min(v)
					mx = mx.max(v)
			boites[nom] = AABB(mn, mx - mn)
		var bl: AABB = boites[nom]
		for xf: Transform3D in g.kit._inst[cle]:
			var bw: AABB = xf * bl
			var kr := 0.5 if fam in ["neige", "dalle"] else 0.4                     # tas de neige et terrasses : ronds et plats
			var ek := [Vector3(bw.get_center().x, bw.position.y, bw.get_center().z), kr * minf(bw.size.x, bw.size.z), bw.size.y]
			_kit_emp.append(ek)
			_emp_ajouter(_grille_kit, ek)
	return _kit_emp

## Vrai si p est à moins de r (à l'horizontale, 1,5 m en hauteur) d'un point d'apparition d'ennemi.
func pres_apparition(p: Vector3, r: float) -> bool:
	if not regles_pose:
		return false
	for a: Vector3 in apparitions:
		if absf(a.y - p.y) < 1.5 and Vector2(a.x - p.x, a.z - p.z).length() < r:
			return true
	return false

## Place libre pour un objet de rayon r : aucun objet posé, aucune roche du kit, aucun point d'apparition dans le cercle.
func place_libre(p: Vector3, r: float, h := 1.0) -> bool:
	if not regles_pose:
		return true
	return _chevauche(p, r, h) < 0.05 and not pres_apparition(p, r + 0.4)

func _empreinte(p: Vector3, r: float, h: float) -> void:
	if _g() != null and regles_pose:
		_emp_ajouter(_grille_emp, [p, r, h])
		empreintes.append([p, r, h])

## Contenants (coffres, caisses, tonneaux, sacs : ce qui se fouille ou se casse) : JAMAIS enfouis sous la neige. Une congère cède devant
## eux (rayon réduit ou refusée) ; [pied, rayon, haut]. Gardé aussi pour test_neige_pente.
var contenants: Array = []
func _empreinte_contenant(p: Vector3, r: float, h: float) -> void:
	_empreinte(p, r, h)
	if _g() != null and regles_pose:
		contenants.append([p, r, h])

static func _emp_ajouter(grille: Dictionary, e: Array) -> void:
	var c: Vector3 = e[0]
	var r: float = e[1]
	for cx in range(floori((c.x - r) / 2.0), floori((c.x + r) / 2.0) + 1):
		for cz in range(floori((c.z - r) / 2.0), floori((c.z + r) / 2.0) + 1):
			var k := Vector2i(cx, cz)
			if not grille.has(k):
				grille[k] = []
			(grille[k] as Array).append(e)

## Empreintes qui touchent le disque (q, r) (sans doublon).
static func _emp_pres(grille: Dictionary, q: Vector3, r: float) -> Array:
	var res: Array = []
	var x0 := floori((q.x - r) / 2.0)
	var x1 := floori((q.x + r) / 2.0)
	var z0 := floori((q.z - r) / 2.0)
	var z1 := floori((q.z + r) / 2.0)
	if x0 == x1 and z0 == z1:
		return grille.get(Vector2i(x0, z0), [])
	var vus := {}
	for cx in range(x0, x1 + 1):
		for cz in range(z0, z1 + 1):
			for e: Array in grille.get(Vector2i(cx, cz), []):
				var id_e := e.hash()
				if not vus.has(id_e):
					vus[id_e] = true
					res.append(e)
	return res

## Roche seule (rocher, stalagmite) : rien si elle tomberait dans un objet déjà posé ou sur un point d'apparition ; sinon son empreinte
## est gardée (les objets posés ensuite l'évitent). Les roches qui font partie d'un objet (pierres du feu, minerai) ne sont pas jugées.
func roche_libre(base: Vector3, r: float, h: float) -> bool:
	if _g() == null or not regles_pose or _prof_pose > 0:
		return true
	if _chevauche_objets(base, r, h) > 0.04 or pres_apparition(base, r * 0.8 + 0.3):
		return false
	_emp_ajouter(_grille_emp, [base, r, h, true])
	empreintes.append([base, r, h, true])        # 4e champ : roche (le kit ne s'en écarte pas : son tracé ne bouge pas pour elles)
	return true

func _chevauche_objets(q: Vector3, r: float, h: float) -> float:
	var pire := 0.0
	for e: Array in _emp_pres(_grille_emp, q, r):
		if e.size() > 3:
			continue                               # roche contre roche : amas et éboulis voulus
		var c: Vector3 = e[0]
		if c.y > q.y + h - 0.03 or c.y + float(e[2]) < q.y + 0.03:
			continue
		pire = maxf(pire, r + float(e[1]) - Vector2(c.x - q.x, c.z - q.z).length())
	return pire

var _prof_pose := 0         # > 0 : on dessine les pièces d'un objet (ses roches ne sont pas des roches « seules »)

## Incline les pièces de l'objet autour de son pied (transformation `xf` appliquée par quad/tour/solide) ; rend l'ancienne `xf`.
func _incliner(pz: Dictionary) -> Transform3D:
	var x0 := xf
	var b: Basis = pz["b"]
	if b != Basis():
		var q: Vector3 = pz["p"]
		xf = Transform3D(b, q) * Transform3D(Basis(), -q)
	return x0

# ------------------------------------------------------------------ modules Blender du camp (lot L5)
## sources_blender/scripts/grotte_objets.py → assets/grotte/modules/grotte_objets.dat (même format que crypte_v2.dat) : lu en
## FileAccess (sûr dans le fil de construction : aucun .glb, aucune matière neuve) et versé dans les tables de modules de
## CrypteDecor, puis posé par modele() : fondu dans les mêmes tampons par case (aucun nœud de plus), UV triplanaires en mètres.
## Les objets gardent pose_objet, solide et _empreinte d'avant : seul le visuel change.
const OBJETS_GROTTE_DAT := "res://assets/grotte/modules/grotte_objets.dat"
## matières des modules -> matières de la grotte (« pierre » / « roche » : roche nue du kit, sans givre en plaque sur les dessus, et roche
## givrée de la coque ; toutes déjà employées par la grotte)
const MAT_OBJETS := {"bois": "bois", "planches": "planches", "fer": "fer", "lame": "lame", "os": "os", "peau": "peau", "paille": "paille",
	"or": "or", "toile": "toile", "braise": "braise", "noir": "noir", "pierre": "k_roche_nu", "roche": "c_roche_mousse"}
static var _objets_lus := false

static func _charger_objets() -> void:
	_charger_modeles()          # d'abord crypte_v2.dat (CrypteDecor ne relit ses tables que si elles sont vides)
	_modeles_verrou.lock()
	if not _objets_lus:
		_objets_lus = true
		var f := FileAccess.open(OBJETS_GROTTE_DAT, FileAccess.READ)
		if f == null:
			push_error("GrotteDecor : %s introuvable" % OBJETS_GROTTE_DAT)
		else:
			var n := f.get_32()
			for _k in n:
				var nom := f.get_buffer(f.get_8()).get_string_from_utf8()
				var nb := f.get_32()
				var fl := f.get_buffer(nb * 28).to_float32_array()
				var v := PackedVector3Array()
				var c := PackedColorArray()
				v.resize(nb)
				c.resize(nb)
				for q in nb:
					var o := q * 7
					v[q] = Vector3(fl[o], fl[o + 1], fl[o + 2])
					c[q] = Color(fl[o + 3], fl[o + 4], fl[o + 5], 1.0)
				_modeles[nom] = {"v": v, "c": c}
				var parts := nom.split("__")
				if not _modeles_de.has(parts[0]):
					_modeles_de[parts[0]] = []
				(_modeles_de[parts[0]] as Array).append(parts[1])
	_modeles_verrou.unlock()

## Pose un module du camp (repère du module : x largeur, y haut, z profondeur ; origine au sol, au centre de l'emprise).
func objet(nom: String, pos: Vector3, lacet := 0.0, ech := Vector3.ONE, mats: Dictionary = MAT_OBJETS) -> void:
	_charger_objets()
	modele(nom, pos, lacet, ech, mats)
	if _obj_n > 0 and not muet and _modeles_de.has(nom):
		# registre d'audit (outils/audit_interpenetrations.gd) : modele() ne passe pas par quad(), on y verse ses triangles
		var T := xf * Transform3D(Basis(Vector3.UP, lacet) * Basis.from_scale(ech), pos)
		for mat: String in _modeles_de[nom]:
			if mat != "pts":
				_obj_v.append_array(T * ((_modeles["%s__%s" % [nom, mat]] as Dictionary)["v"] as PackedVector3Array))

## Variante tirée de la position (stable d'un lancement à l'autre, ne consomme pas `rng`) : "a", "b" ou "c".
static func variante(pos: Vector3, n: int) -> String:
	return "abc"[absi(int(floorf(pos.x * 7.31 + pos.z * 13.17 + pos.y * 3.7))) % n]

## Lacet de variété tiré de la position (objets ronds).
static func lacet_libre(pos: Vector3) -> float:
	return fposmod(pos.x * 4.1 + pos.z * 2.7, TAU)

func caisse(pos: Vector3, taille := Vector3(0.7, 0.5, 0.5), lacet := 0.0) -> void:
	objet_debut("caisse")
	_eviter_neige = 2
	var pz := pose_objet(pos, taille.x * 0.5, taille.z * 0.5, lacet, taille.y, INCLINE, 0.5, 0.45, true)
	_eviter_neige = 0
	pos = pz["p"]
	if regles_pose and _chevauche(pos, (taille.x + taille.z) * 0.25, taille.y, false) > 0.05:      # v3 : pas de caisse dans un rocher (44 % au camp)
		objet_fin()
		return
	var x0 := _incliner(pz)
	if not pz["ok"]:          # lot D : aucune place sûre (roche, objet) : objet retiré
		xf = x0
		objet_fin()
		return
	var b := Basis(Vector3.UP, lacet)
	# L5 : module Blender (planches jointives, montants, écharpes, cercles et cornières de fer, couvercle), étiré à la taille demandée
	var s := b * Vector3(taille.x, 0, taille.z)
	var casse := cassable_debut("caisse", pos, 1.0, (xf.basis * Vector3(absf(s.x), taille.y, absf(s.z))).abs() if xf != Transform3D.IDENTITY else Vector3(absf(s.x), taille.y, absf(s.z)))      # brisable (cassable.gd)
	objet("g_caisse_" + variante(pos, 2), pos, lacet, taille / Vector3(0.7, 0.5, 0.5))
	cassable_fin()
	if casse:      # le Cassable porte lui-même le solide (retiré à la casse)
		if _obj_n > 0 and not muet:
			_audit_solide(xf * (pos + Vector3(0, taille.y * 0.5, 0)), Vector3(absf(s.x), taille.y, absf(s.z)))
	else:
		solide(pos + Vector3(0, taille.y * 0.5, 0), Vector3(absf(s.x), taille.y, absf(s.z)))
	xf = x0
	_empreinte_contenant(pos, (taille.x + taille.z) * 0.25, taille.y)
	objet_fin()

## Benne de chariot (interceptée dans boite) : flancs de trois planches, fond, montants et bandes de fer rivetées.
func _benne(c: Vector3, t: Vector3, lacet: float) -> void:
	var b := Basis(Vector3.UP, lacet)
	var hx := t.x * 0.5
	var hp := (t.y - 0.03) / 3.0
	for sx: float in [-1.0, 1.0]:
		for k in 3:
			var y := -t.y * 0.5 + hp * (k + 0.5)
			super.boite("planches", c + b * Vector3(sx * (hx - 0.03), y, 0), Vector3(0.05, hp - 0.012, t.z), lacet)
		for z: float in [-0.68, 0.0, 0.68]:
			super.boite("fer", c + b * Vector3(sx * (hx + 0.005), 0, z * t.z / 1.5), Vector3(0.03, t.y + 0.04, 0.07), lacet)
			for y: float in [-0.17, 0.0, 0.17]:
				super.boite("fer", c + b * Vector3(sx * (hx + 0.02), y, z * t.z / 1.5), Vector3(0.02, 0.025, 0.025), lacet)
	super.boite("planches", c + b * Vector3(0, -t.y * 0.5 + 0.03, 0), Vector3(t.x - 0.08, 0.05, t.z - 0.04), lacet)
	super.boite("noir", c + b * Vector3(0, -t.y * 0.5 + 0.06, 0), Vector3(t.x - 0.12, 0.01, t.z - 0.1), lacet)

## Fond de benne (plaque de fer 1,0 x 0,55 x 0,05 du module) : trois planches et deux bandes de fer.
func _fond_benne(c: Vector3, t: Vector3, lacet: float) -> void:
	var b := Basis(Vector3.UP, lacet)
	var hp := t.y / 3.0
	for k in 3:
		super.boite("planches", c + b * Vector3(0, -t.y * 0.5 + hp * (k + 0.5), 0), Vector3(t.x - 0.06, hp - 0.012, t.z), lacet)
	for sx: float in [-1.0, 1.0]:
		super.boite("fer", c + b * Vector3(sx * (t.x * 0.5 - 0.03), 0, 0), Vector3(0.06, t.y + 0.04, t.z + 0.02), lacet)
	super.boite("fer", c + b * Vector3(0, t.y * 0.5 - 0.04, 0), Vector3(t.x, 0.04, t.z + 0.02), lacet)

## Bord de benne (plaque 1,0 x 0,04 x 1,56 du module) : quatre fers d'angle au lieu d'un couvercle plein.
func _bord_benne(c: Vector3, t: Vector3, lacet: float) -> void:
	var b := Basis(Vector3.UP, lacet)
	for sx: float in [-1.0, 1.0]:
		super.boite("fer", c + b * Vector3(sx * (t.x * 0.5 - 0.03), 0, 0), Vector3(0.06, 0.05, t.z), lacet)
	for sz: float in [-1.0, 1.0]:
		super.boite("fer", c + b * Vector3(0, 0, sz * (t.z * 0.5 - 0.03)), Vector3(t.x, 0.05, 0.06), lacet)

func boite(nom: String, centre: Vector3, taille: Vector3, lacet := 0.0, sans_dessous := false, decal := Vector3.ZERO) -> void:
	# pièces de GrotteModules.chariot reconnues à leur gabarit (grotte_modules.gd n'est pas dans ce lot)
	if nom == "bois" and taille.is_equal_approx(Vector3(0.95, 0.5, 1.5)):
		_benne(centre, taille, lacet)
		return
	if nom == "fer" and taille.is_equal_approx(Vector3(1.0, 0.55, 0.05)):
		_fond_benne(centre, taille, lacet)
		return
	if nom == "fer" and taille.is_equal_approx(Vector3(1.0, 0.04, 1.56)):
		_bord_benne(centre, taille, lacet)
		return
	super.boite(nom, centre, taille, lacet, sans_dessous, decal)

# ------------------------------------------------------------------ pièces de CrypteDecor posées par les règles de pose
func coffre(pos: Vector3, lacet := 0.0, collision := true, deux_pieces := false) -> Dictionary:
	_eviter_neige = 1
	var pz := pose_objet(pos, 0.47, 0.3, lacet, 0.64, INCLINE, 0.35)
	_eviter_neige = 0
	var x0 := _incliner(pz)
	var info := super.coffre(pz["p"], lacet, collision, deux_pieces)      # L1 : repère du couvercle pris SOUS l'inclinaison de la pose
	xf = x0
	_empreinte_contenant(pz["p"], 0.45, 0.64)
	return info

func tonneau(pos: Vector3, e := 1.0) -> void:
	_eviter_neige = 2
	var pz := pose_objet(pos, 0.38 * e, 0.38 * e, 0.0, e, INCLINE, 0.5, 0.45, true)
	_eviter_neige = 0
	if not pz["ok"]:
		return
	var x0 := _incliner(pz)
	super.tonneau(pz["p"], e)
	xf = x0
	_empreinte_contenant(pz["p"], 0.38 * e, e)

func table(pos: Vector3, lacet := 0.0) -> void:
	var pz := pose_objet(pos, 0.55, 0.33, lacet, 0.8, DROIT)
	super.table(pz["p"], lacet)
	_empreinte(pz["p"], 0.45, 0.8)

func urne(pos: Vector3, e := 1.0, cotes := 8) -> void:
	var pz := pose_objet(pos, 0.25 * e, 0.25 * e, 0.0, 0.6 * e, DROIT)
	super.urne(pz["p"], e, cotes)
	_empreinte(pz["p"], 0.25 * e, 0.6 * e)

func arme(pos: Vector3, lacet := 0.0) -> void:
	var pz := pose_objet(pos, 0.5, 0.12, lacet, 0.04, INCLINE, 0.3)
	var x0 := _incliner(pz)
	super.arme(pz["p"], lacet)
	xf = x0

func crane(pos: Vector3, lacet := 0.0) -> void:
	super.crane(pose_objet(pos, 0.1, 0.12, lacet, 0.18, PETIT, 0.2)["p"], lacet)

func os_tas(pos: Vector3, n := 4, rayon := 0.4) -> void:
	super.os_tas(pose_objet(pos, rayon * 0.7, rayon * 0.7, 0.0, 0.15, PETIT, 0.3)["p"], n, rayon)

func bougie(pos: Vector3, avec_lumiere := true) -> void:
	var pz := pose_objet(pos, 0.035, 0.035, 0.0, 0.14, PETIT, 0.25)
	if pz["ok"]:                               # lot D : pas de bougie enfouie dans un rebord ou sous un surplomb
		super.bougie(pz["p"], avec_lumiere)

## Roue de chariot : bandage de fer, jante de bois, moyeu et essieu.
func _roue(a: Vector3, b: Vector3) -> void:
	var d := (b - a).normalized()
	var m := (a + b) * 0.5
	_prisme("fer", m - d * 0.045, m + d * 0.045, 0.21, 10)
	_prisme("bois", m - d * 0.055, m + d * 0.055, 0.16, 10)
	_prisme("fer", m - d * 0.09, m + d * 0.09, 0.05, 6)
	_prisme("fer", m - d * 0.2, m + d * 0.2, 0.022, 4)

## Étai de mine massif (poteaux et chapeau de GrotteModules.etai) : bois équarri, frettes de fer, contrefiches sous le chapeau.
var _poteaux: Array = []      # sommets des poteaux déjà posés (pour les contrefiches)
func _bois_etai(a: Vector3, b: Vector3, r: float) -> void:
	if is_equal_approx(r, 0.15):
		_prisme("bois", a, b, 0.2, 4)
		super.boite("fer", b - Vector3(0, 0.12, 0), Vector3(0.32, 0.06, 0.32))
		super.boite("fer", a + Vector3(0, 0.45, 0), Vector3(0.32, 0.05, 0.32))
		_poteaux.append(b)
		return
	_prisme("bois", a, b, 0.23, 4)
	var R := (b - a).normalized()
	for bout: Vector3 in [a + R * 0.3, b - R * 0.3]:
		var haut: Vector3 = Vector3.ZERO
		var ok := false
		for p: Vector3 in _poteaux:
			if p.distance_to(bout) < 0.25:
				haut = p
				ok = true
		if not ok:
			continue
		var vers := (R if bout.distance_to(a) < bout.distance_to(b) else -R)
		var bas := haut - Vector3(0, 0.95, 0) + vers * 0.12
		var tete := haut + vers * 0.85 - Vector3(0, 0.16, 0)
		_prisme("bois", bas, tete, 0.075, 4)
		super.boite("fer", tete + Vector3(0, 0.02, 0), Vector3(0.14, 0.05, 0.14))
		chaine(haut + vers * 0.5 - Vector3(0, 0.12, 0), haut + vers * 0.5 - Vector3(0, 0.5, 0))

func coffre_ouvert(pos: Vector3, lacet := 0.0) -> void:
	objet_debut("coffre_ouvert")
	_eviter_neige = 1
	var pose := pose_objet(pos, 0.47, 0.3, lacet, 0.6, INCLINE)
	_eviter_neige = 0
	pos = pose["p"]
	var x0 := _incliner(pose)
	if not pose["ok"]:          # lot D : aucune place sûre (roche, objet) : objet retiré
		xf = x0
		objet_fin()
		return
	var b := Basis(Vector3.UP, lacet)
	boite("bois", pos + Vector3(0, 0.22, 0), Vector3(0.9, 0.44, 0.56), lacet)
	boite("fer", pos + Vector3(0, 0.02, 0), Vector3(0.94, 0.05, 0.6), lacet)
	for dx in [-0.3, 0.3]:
		boite("fer", pos + b * Vector3(dx, 0.22, 0), Vector3(0.09, 0.46, 0.6), lacet)
	# couvercle rabattu en arrière (charnière à l'arrière du dessus)
	var charn := pos + b * Vector3(0, 0.44, -0.28)
	var rot := b * Basis(Vector3.RIGHT, deg_to_rad(-112.0))
	boite_b("bois", charn + rot * Vector3(0, 0.07, 0.25), Vector3(0.9, 0.1, 0.5), rot)
	boite_b("fer", charn + rot * Vector3(-0.3, 0.07, 0.25), Vector3(0.09, 0.12, 0.52), rot)
	boite_b("fer", charn + rot * Vector3(0.3, 0.07, 0.25), Vector3(0.09, 0.12, 0.52), rot)
	# butin : pièces en tas dans le coffre
	for k in 14:
		var px := rng.randf_range(-0.34, 0.34)
		var pz := rng.randf_range(-0.2, 0.2)
		boite("or", pos + b * Vector3(px, 0.43 + 0.04 * (1.0 - absf(px) * 2.0), pz), Vector3(0.07, 0.025, 0.07), rng.randf() * TAU)
	var sz := b * Vector3(0.9, 0, 0.56)
	solide(pos + Vector3(0, 0.3, 0), Vector3(absf(sz.x), 0.6, absf(sz.z)))
	xf = x0
	_empreinte_contenant(pos, 0.4, 0.6)
	objet_fin()

func pieces(pos: Vector3, n: int, rayon: float) -> void:
	objet_debut("pieces")
	# L5 : tas, piles et pièces éparses (module) ; les tirages de `rng` d'avant sont gardés (le décor tiré ensuite ne bouge pas)
	for _k in n:
		rng.randf()
		rng.randf()
		rng.randf()
	objet("g_pieces_" + variante(pos, 2), pos, lacet_libre(pos), Vector3(rayon / 0.3, 1.0, rayon / 0.3))
	objet_fin()

func sac(pos: Vector3, e := 1.0) -> void:
	objet_debut("sac")
	_eviter_neige = 2
	var pz := pose_objet(pos, 0.25 * e, 0.25 * e, 0.0, 0.56 * e, INCLINE, 0.5, 0.45, true)
	_eviter_neige = 0
	pos = pz["p"]
	var x0 := _incliner(pz)
	if not pz["ok"]:          # lot D : aucune place sûre (roche, objet) : objet retiré
		xf = x0
		objet_fin()
		return
	objet("g_sac_" + variante(pos, 3), pos, lacet_libre(pos), Vector3.ONE * e)     # L5 : sac de jute noué (module)
	xf = x0
	_empreinte_contenant(pos, 0.25 * e, 0.56 * e)
	objet_fin()

func tabouret(pos: Vector3) -> void:
	objet_debut("tabouret")
	var pz := pose_objet(pos, 0.19, 0.19, 0.3, 0.45, DROIT)
	pos = pz["p"]
	var x0 := _incliner(pz)
	if not pz["ok"]:          # lot D : aucune place sûre (roche, objet) : objet retiré
		xf = x0
		objet_fin()
		return
	objet("g_tabouret_" + variante(pos, 2), pos, 0.3)     # L5 : rondelle sur 3 pieds ou planches sur 4 pieds (module)
	xf = x0
	_empreinte(pos, 0.2, 0.45)
	objet_fin()

func couchage(pos: Vector3, lacet := 0.0, peau_col := true) -> void:
	objet_debut("couchage")
	var pz := pose_objet(pos, 0.5, 1.0, lacet, 0.65, INCLINE, 0.5, 0.45, true)
	pos = pz["p"]
	var x0 := _incliner(pz)
	if not pz["ok"]:          # lot D : aucune place sûre (roche, objet) : objet retiré
		xf = x0
		objet_fin()
		return
	var b := Basis(Vector3.UP, lacet)
	# L5 : châlit sur 4 pieds, longerons, planches, paillasse de toile, fourrure drapée et roulée, oreiller (module ; tête vers -z)
	objet("g_couchage_a" if peau_col else "g_couchage_b", pos, lacet)
	var s := b * Vector3(1.0, 0, 2.0)
	solide(pos + Vector3(0, 0.3, 0), Vector3(absf(s.x), 0.6, absf(s.z)))
	xf = x0
	_empreinte(pos, 0.7, 0.65)
	objet_fin()

func ratelier(pos: Vector3, lacet := 0.0) -> void:
	objet_debut("ratelier")
	var pz := pose_objet(pos, 0.85, 0.3, lacet, 1.8, DROIT)
	pos = pz["p"]
	var x0 := _incliner(pz)
	if not pz["ok"]:          # lot D : aucune place sûre (roche, objet) : objet retiré
		xf = x0
		objet_fin()
		return
	# L5 : montants sur patins, traverses, peigne, auge ; 2 lances et 4 épées (module). Tirages de `rng` d'avant gardés.
	for _k in 6:
		rng.randf_range(-0.04, 0.04)
	objet("g_ratelier", pos, lacet)
	solide(pos + Vector3(0, 0.75, 0), Vector3(1.8, 1.5, 0.5) if absf(cos(lacet)) > 0.7 else Vector3(0.5, 1.5, 1.8))
	xf = x0
	_empreinte(pos, 0.45, 1.8)
	objet_fin()

func trophee(pos: Vector3, hauteur := 1.6, lacet := 0.0) -> void:
	objet_debut("trophee")
	var pz := pose_objet(pos, 0.08, 0.08, lacet, hauteur, PLANTE)
	pos = pz["p"]
	var x0 := _incliner(pz)
	if not pz["ok"]:
		xf = x0
		objet_fin()
		return
	objet("g_trophee", pos, lacet, Vector3(1.0, hauteur / 1.6, 1.0))     # L5 : pique ligaturée, lanières, os pendus (module)
	crane(pos + Basis(Vector3.UP, lacet) * Vector3(0.03, hauteur - 0.01, 0), lacet)
	solide_rond(pos + Vector3(0, hauteur * 0.5, 0), 0.08, hauteur)
	xf = x0
	_empreinte(pos, 0.1, hauteur)
	objet_fin()

## props/lot4 : pose un prop Quaternius du camp (Survival, Ultimate Food, Medieval Dungeon) fondu dans les tampons du décor (aucun nœud).
## Sans `absolu`, passe par pose_objet (écart des parois, pente, chevauchement) ; `absolu` : posé tel quel (sur un rondin, accroché).
## `solide_b` : boîte de collision de l'emprise. Rien sans `PropsQuaternius.lot4` (-- --sans-lot4 = exe 3).
func q4(nom: String, pos: Vector3, lacet := 0.0, e := 1.0, solide_b := false, absolu := false, mats := {}, mode := DROIT) -> Vector3:
	if not PropsQuaternius.lot4 or muet:
		return Vector3.INF
	PropsQuaternius.preparer_crypte()
	if not _modeles_de.has(nom) and not (nom.begins_with("pq_") and PropsQuaternius.pq and _modeles_de.has("pq:" + nom)):
		return Vector3.INF
	var bb := PropsQuaternius.boite(nom)
	var hx := bb.size.x * 0.5 * e
	var hz := bb.size.z * 0.5 * e
	var h := bb.size.y * e
	var x0 := xf
	var b := Basis(Vector3.UP, lacet)
	var cl := (b * Vector3(hx, 0, 0)).abs() + (b * Vector3(0, 0, hz)).abs()
	if not absolu:
		var pz := pose_objet(pos, maxf(cl.x, 0.1), maxf(cl.z, 0.1), lacet, h, mode, 0.5, 0.45, solide_b)
		if not pz["ok"]:
			return Vector3.INF
		pos = pz["p"]
		x0 = _incliner(pz)
	var m := PropsQuaternius.MATS_CRYPTE.duplicate()
	m.merge(mats, true)
	modele(nom, pos, lacet, Vector3.ONE * e, m, true)
	if solide_b:
		solide(pos + b * (bb.get_center() * e), Vector3(cl.x * 2.0, h, cl.z * 2.0))
	xf = x0
	if not absolu:
		_empreinte(pos, maxf(cl.x, cl.z), h)
	PropsQuaternius.compter("grotte_lot4")
	_tris_lot4 += PropsQuaternius.nb_triangles(nom)
	return pos

var _tris_lot4 := 0
## props/maximum : compositions de props texturés en attente (GrotteModules.differer) : [branche, [[s, côté]…], items].
var compos_differees: Array = []

func feu_camp(pos: Vector3) -> void:
	objet_debut("feu_camp")
	var pz := pose_objet(pos, 0.75, 0.75, 0.0, 0.3, DROIT)
	pos = pz["p"]
	var x0 := _incliner(pz)
	_prof_pose += 1
	PropsQuaternius.preparer_crypte()
	if FeuBuches.actif:
		# fx/feux_buches : foyer maison (6 bûches écorcées, charbon rougeoyant, couronne de 10 pierres) ; braises, flammes, halo et lumière inchangés
		if not muet:
			var foyer := FeuBuches.noeud(true, true, 11)
			foyer.transform = xf * Transform3D(Basis(Vector3.UP, 0.5).scaled(Vector3.ONE * 0.85), pos)
			racine.add_child(foyer)
	elif PropsQuaternius.remplace and _modeles_de.has("q_brique_1") and _modeles_de.has("q_bucher"):
		# props/remplacement : couronne de briques Quaternius (9) + bûcher Woodfire (Modular Dungeon) au lieu des cailloux et des bûches procédurales
		for k in 9:
			var a := TAU * k / 9.0 + 0.2
			modele("q_brique_" + str(1 + k % 4), pos + Vector3(cos(a) * 0.62, 0.0, sin(a) * 0.62), -a, Vector3(1.3, 1.1, 1.1), PropsQuaternius.MATS_CRYPTE, false)
		if PropsQuaternius.lot4 and _modeles_de.has("q_feu_bois"):
			# props/lot4 : bûches Bonfire (Survival) à la place du bûcher ; braises, flammes, halo et lumière inchangés
			modele("q_feu_bois", pos, 0.5, Vector3(1.0, 1.0, 1.0), PropsQuaternius.MATS_CRYPTE, false)
			_tris_lot4 += PropsQuaternius.nb_triangles("q_feu_bois")
		else:
			modele("q_bucher", pos, 0.5, Vector3(0.85, 0.5, 0.85), PropsQuaternius.MATS_CRYPTE, false)
	else:
		for k in 9:
			var a := TAU * k / 9.0 + 0.2
			rocher("c_roche_nu", pos + Vector3(cos(a) * 0.62, 0.0, sin(a) * 0.62), 0.17, 0.2, 400 + k, 0.0, false, 5)
		for k in 5:
			var a := TAU * k / 5.0 + 0.4
			prisme("bois", pos + Vector3(cos(a) * 0.5, 0.05, sin(a) * 0.5), pos + Vector3(-cos(a) * 0.05, 0.28, -sin(a) * 0.05), 0.05, 6)
	tour("braise", pos + Vector3(0, 0.07, 0), [Vector2(0.42, 0.0), Vector2(0.38, 0.03)], 8, 0.0, true)
	flamme(pos + Vector3(0, 0.2, 0), 2.1)
	flamme(pos + Vector3(0.12, 0.2, 0.08), 1.4)
	carte("halo", pos + Vector3(0, 0.03, 0), Vector3.UP, 3.6, 3.6)
	solide_rond(pos + Vector3(0, 0.15, 0), 0.7, 0.3)
	_prof_pose -= 1
	xf = x0
	_empreinte(pos, 0.75, 0.3)
	objet_fin()

# ------------------------------------------------------------------ fin : coque colorée
func finir() -> void:
	if racine is Grotte:
		_habiller(racine as Grotte)
		(racine as Grotte).poser_cailloux()
		GrotteModules.poser_differees(racine as Grotte)      # props/maximum : compositions en dernier (le décor aléatoire ne bouge pas)
	super.finir()
	for cle in _coq:
		var b: Dictionary = _coq[cle]
		var v: PackedVector3Array = b["v"]
		if v.is_empty():
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = b["n"]
		arr[Mesh.ARRAY_TEX_UV] = b["u"]
		arr[Mesh.ARRAY_COLOR] = b["c"]
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = mat(b["nom"])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.name = "Coque_" + String(cle).replace("|", "_").replace(",", "_").replace("-", "m")
		racine.add_child(mi)
	_coq.clear()
	_coq_idx.clear()

# ------------------------------------------------------------------ habillage (refonte matières, lumière, accessoires)
## Passe finale, après les modules de GrotteModules et avant la fusion des maillages : n'utilise que l'interface publique de Grotte
## (zones, branches, sol_en, plafond_en, demi_l, droite, tang, libre). Aucun accessoire n'ajoute de facette de collision à la coque ;
## les solides éventuels (caisses, poteaux) ne sont posés que là où `libre` le permet (voie centrale et réserves intactes).
##  - lumières : les lumières vert-bleu « décoratives » deviennent des LANTERNES orange (sur étai de mine, sur poteau, ou brasero au camp) ;
##    restent froides : l'entrée (jour), le lac gelé, la branche des cristaux.
##  - glaçons au plafond (denses à l'entrée, au lac, aux cristaux), toiles d'araignée dans les angles, chaînes, caisses et tonneaux
##    (mine, camp, cache), braseros du camp, cascade gelée vers le lac, nappes de brume au sol.
const FROID_LAC := Color(0.62, 0.78, 0.86)
const FROID_CRISTAL := Color(0.6, 0.74, 1.0)
const JOUR_C := Color(0.78, 0.86, 1.0)
const LANTERNE_C := Color(1.0, 0.6, 0.28)
const LANT_E := 9.0      # lanternes : énergie, portée, atténuation (2e passe : flaques chaudes locales, chute forte)
const LANT_P := 9.0
const LANT_A := 2.0

var _hab_r := RandomNumberGenerator.new()

func _habiller(g: Grotte) -> void:
	_hab_r.seed = 9173
	_retoucher_lumieres(g)
	for zid: String in g.zones:
		var z: Dictionary = g.zones[zid]
		match String(z.get("theme", "")):
			"mine":
				_hab_mine(g, z)
			"repaire":
				_hab_camp(g, z)
			"lac":
				_hab_lac(g, z)
			"cristaux":
				_hab_cristaux(g, z)
			"cache":
				_hab_cache(g, z)
			"boyau", "carrefour":
				_hab_boyau(g, z)
	_glacons(g)
	_hab_relief(g)
	_toiles_rares(g)

## v2 : TOILES D'ARAIGNÉE TRÈS RARES (7 au plus dans toute la grotte, petites : 0,6 à 0,85 m), seulement dans des angles paroi / voûte
## et près des étais : bouche, boyau, galerie de la mine (contre le dernier étai), chambre, camp (deux angles), cachette.
## RNG à part : aucune autre pose n'est décalée.
var nb_toiles := 0
func _toiles_rares(g: Grotte) -> void:
	var rt := RandomNumberGenerator.new()
	rt.seed = 5531
	for zid: String in g.zones:
		var z: Dictionary = g.zones[zid]
		var id: String = z["branche"]
		var s0: float = z["s"][0]
		var s1: float = z["s"][1]
		var th := String(z.get("theme", ""))
		var role := String(z.get("role", ""))
		var cibles: Array = []        # [s, côté]
		match th:
			"entree":
				cibles = [[s0 + 9.5, -1.0]]
			"boyau":
				cibles = [[s0 + 8.0, 1.0]]
			"mine":
				var etais: Array = (z.get("params", {}) as Dictionary).get("etais", [])
				if role == "combat" and not etais.is_empty():
					cibles = [[float(etais[etais.size() - 1]) + 0.8, 1.0]]
				elif role == "ressources":
					cibles = [[s0 + 7.0, -1.0]]
			"repaire":
				if role == "combat":
					cibles = [[s0 + 2.5, -1.0], [s1 - 3.2, 1.0]]
			"cache":
				cibles = [[s0 + 10.0, -1.0]]
		for c: Array in cibles:
			if _toile_rare(g, id, float(c[0]), float(c[1]), rt.randf_range(0.6, 0.85), 1.0 if rt.randf() < 0.5 else -1.0):
				nb_toiles += 1
	print("grotte v2 : %d toiles d'araignée" % nb_toiles)

func _toile_rare(g: Grotte, id: String, s: float, cote: float, l: float, sens: float) -> bool:
	objet_debut("toile")
	if not g.hors_jonction(id, s):
		objet_fin()
		return false
	var dl := g.demi_l(id, s)
	var w := (dl.y if cote > 0.0 else dl.x)
	var lat := cote * w * 0.82
	var haut := g.plafond_en(id, s, lat)
	var sol := g.sol_en(id, s, lat)
	if haut.y - sol.y < 2.0:
		objet_fin()
		return false
	toile(Vector3(haut.x, haut.y - 0.15, haut.z), g.tang(id, s) * sens, -g.droite(id, s) * cote, l)
	objet_fin()
	return true

## Accroches du relief (Grotte.levres / Grotte.rebords, lot « grotte relief ») :
##  - lèvres (dessous de surplomb) : franges de glaçons de longueurs variées, quelques toiles dans les zones sèches ;
##  - rebords (dessus de corniches) : croûtes de givre épais (congères plates), os et bougies éteintes dans les zones habitées.
## Rien de solide (pas de collision), rien sous 2,3 m au-dessus du passage.
func _hab_relief(g: Grotte) -> void:
	var nl := 0
	for e: Array in g.levres:
		if _hab_r.randf() > 0.3:
			continue
		var p: Vector3 = e[0]
		var sit := _situer(g, p)
		var id: String = sit[0]
		if id == "":
			continue
		var s: float = sit[1]
		var sty := _style_en(g, id, s)
		if sty == "camp" or g.faille_f(g.br[id], s) > 0.02:
			continue
		var th := String(_zone_en(g, id, s).get("theme", ""))
		var sol := g.sol_en(id, s, float(sit[2]))
		var garde := p.y - sol.y
		var au_passage := absf(float(sit[2])) < 1.2
		if (th == "mine" or th == "boyau" or th == "cache") and _hab_r.randf() < 0.12:
			_hab_r.randf_range(0.6, 1.1)       # v2 : toiles TRÈS RARES (voir _toiles_rares) ; le tirage est gardé pour ne rien décaler
			continue
		var n := _hab_r.randi_range(2, 5)
		for k in n:
			var q := p + Vector3(_hab_r.randf_range(-0.35, 0.35), 0.06, _hab_r.randf_range(-0.35, 0.35))
			var l := _hab_r.randf_range(0.1, 0.45) if _hab_r.randf() < 0.7 else _hab_r.randf_range(0.5, 1.3)
			if au_passage:
				l = minf(l, garde - 2.3)
			l = minf(l, garde - 0.3)
			if l < 0.08:
				continue
			pointe("c_glacon", q, _hab_r.randf_range(0.025, 0.06) * (0.6 + l * 0.6), -l, _hab_r.randi(), 0.0, 5)
			nl += 1
	for e: Array in g.rebords:
		var p: Vector3 = e[0]
		var r := _hab_r.randf()
		if r > 0.5:
			continue
		var sit := _situer(g, p)
		var id: String = sit[0]
		if id == "":
			continue
		var s: float = sit[1]
		var sty := _style_en(g, id, s)
		var th := String(_zone_en(g, id, s).get("theme", ""))
		if sty == "camp":
			if r < 0.12:
				bougie(p + Vector3(0, 0.02, 0), false)
			continue
		if r < 0.2 and (sty == "neige" or sty == "glace" or sty == "mousse"):
			congere(p - Vector3(0, 0.04, 0), _hab_r.randf_range(0.2, 0.45), _hab_r.randf_range(0.05, 0.12), _hab_r.randi())     # givre épais
		elif r < 0.36 and (th == "cache" or th == "mine"):
			bougie(p + Vector3(0, 0.02, 0), false)

## Style de matière d'une branche en s (même lecture que Grotte._matiere).
static func _style_en(g: Grotte, id: String, s: float) -> String:
	var sty := "nu"
	for m: Array in ((g.br[id] as Dictionary)["d"] as Dictionary).get("matieres", [[999.0, "nu"]]):
		sty = String(m[1])
		if s < float(m[0]):
			break
	return sty

## (branche, s, lat) du point de la galerie le plus proche d'une position locale.
static func _situer(g: Grotte, p: Vector3) -> Array:
	var grille: Dictionary = g.get_meta("_situer_grille", {})
	if grille.is_empty():                                  # anneaux rangés par case de 4 m (calculé une fois par grotte)
		for id: String in g.ordre:
			for r: Dictionary in (g.br[id] as Dictionary)["anneaux"]:
				var c: Vector3 = r["P"]
				var k := Vector2i(floori(c.x / 4.0), floori(c.z / 4.0))
				if not grille.has(k):
					grille[k] = []
				(grille[k] as Array).append([id, r])
		g.set_meta("_situer_grille", grille)
	var best := ["", 0.0, 0.0]
	var bd := 1e18
	var k0 := Vector2i(floori(p.x / 4.0), floori(p.z / 4.0))
	for ray in [1, 3, 8]:
		for dx in range(-ray, ray + 1):
			for dz in range(-ray, ray + 1):
				for e: Array in grille.get(k0 + Vector2i(dx, dz), []):
					var r: Dictionary = e[1]
					var c: Vector3 = r["P"]
					var d := Vector2(c.x - p.x, c.z - p.z).length_squared()
					if d < bd:
						bd = d
						best = [e[0], float(r["s"]), (p - c).dot(r["R"] as Vector3)]
		if bd < float(ray * ray) * 16.0:
			break
	return best

static func _zone_en(g: Grotte, id: String, s: float) -> Dictionary:
	for zid: String in g.zones:
		var z: Dictionary = g.zones[zid]
		if String(z["branche"]) == id and s >= float(z["s"][0]) and s <= float(z["s"][1]):
			return z
	return {}

func _retoucher_lumieres(g: Grotte) -> void:
	var etais := {}       # branche -> [s des étais]
	for zid: String in g.zones:
		var z: Dictionary = g.zones[zid]
		var pr: Dictionary = z.get("params", {})
		if pr.has("etais"):
			var l: Array = etais.get(String(z["branche"]), [])
			l.append_array(pr["etais"])
			etais[String(z["branche"])] = l
	for l: OmniLight3D in toutes.duplicate():
		if l.has_meta("grappe"):
			continue
		var col := l.light_color
		var a_source := false                          # une flamme visible tout près (feu de camp, torche) : rien à changer
		for f: Array in _flammes_def:
			if (f[0] as Vector3).distance_to(l.position) < 1.6:
				a_source = true
				break
		if a_source:
			if col.r > col.b:                            # feu, torche : flaque chaude plus courte et plus franche
				l.omni_range = minf(l.omni_range, 8.0)
				l.omni_attenuation = maxf(l.omni_attenuation, 1.8)
			continue
		var sit := _situer(g, l.position)
		var id: String = sit[0]
		if id == "":
			continue
		var s: float = sit[1]
		var z := _zone_en(g, id, s)
		var th := String(z.get("theme", ""))
		var sty := _style_en(g, id, s)
		if th == "entree" and s < 12.0:
			l.light_color = JOUR_C                      # jour froid de la bouche
			continue
		if th == "cristaux" and sty == "cristaux":
			l.light_color = FROID_CRISTAL                # DA « cristal bleu » : accent court, pas d'éclairage d'ensemble
			l.light_energy = 0.9
			l.omni_range = 4.5
			continue
		if th == "lac" and sty == "glace" and col.b > col.g and _hab_r.randf() < 0.6:
			l.light_color = FROID_LAC
			l.light_energy *= 0.75
			continue
		# lumière chaude : on lui donne une source visible
		l.light_color = LANTERNE_C.lerp(Color(1.0, 0.5, 0.2), _hab_r.randf())
		l.light_energy = LANT_E                       # flaque locale : forte au pied, chute rapide (références)
		l.omni_range = LANT_P
		l.omni_attenuation = LANT_A
		lumieres.append([l, l.light_energy, _hab_r.randf() * 10.0])
		var proche_etai := -1.0
		for se: float in etais.get(id, []):
			if absf(se - s) < 4.5 and (proche_etai < 0.0 or absf(se - s) < absf(proche_etai - s)):
				proche_etai = se
		if proche_etai >= 0.0:
			l.position = _lanterne_etai(g, id, proche_etai, 1.0 if fmod(proche_etai, 2.0) < 1.0 else -1.0)
			if l.position == Vector3.INF:
				l.position = _poser_poteau(g, id, s, 1.0 if float(sit[2]) >= 0.0 else -1.0)
		elif th == "repaire":
			var dl := g.demi_l(id, s)
			var cote := 1.0 if float(sit[2]) >= 0.0 else -1.0
			var lat := cote * (dl.y if cote > 0.0 else dl.x) * 0.72
			for essai in 5:          # v3 : trépied d'aplomb (30 cm de vide sous un pied au camp) : on se rapproche de l'axe jusqu'à un sol plat
				var y0 := g.sol_en(id, s, lat).y
				var ecart := 0.0
				for o: Vector2 in [Vector2(0.4, 0.0), Vector2(-0.4, 0.0), Vector2(0.0, 0.4), Vector2(0.0, -0.4)]:
					ecart = maxf(ecart, absf(g.sol_en(id, s + o.y, lat + o.x).y - y0))
				if ecart < 0.08:
					break
				lat *= 0.85
			var p := g.sol_en(id, s, lat)
			var pbr := brasero_fer(p, g.libre(id, s, lat, 0.45))
			l.position = pbr + Vector3(0, 1.3, 0) if pbr != Vector3.INF else _poser_poteau(g, id, s, cote)
		else:
			var cote := 1.0 if float(sit[2]) >= 0.0 else -1.0
			l.position = _poser_poteau(g, id, s, cote)

# ------------------------------------------------------------------ pièces d'accessoires
## Lanterne de fer suspendue (crochet en `haut`) : chaînette, anneau, chapeau à 6 pans, cadre, vitres de corne, bougie (lot L8 :
## module « lanterne_fer », ObjLuminaires), flamme, halo. Rend le centre de la flamme (inchangé).
func lanterne(haut: Vector3, chaine_l := 0.18) -> Vector3:
	objet_debut("lanterne")
	var f := ObjLuminaires.lanterne(self, haut, chaine_l)
	objet_fin()
	return f

## Poteau de bois planté au sol, potence et lanterne pendue côté galerie (`vers` = vers le centre). Rend la position de la lumière.
func poteau_lanterne(pied: Vector3, vers: Vector3, avec_solide := false) -> Vector3:
	objet_debut("poteau_lanterne")
	var pz := pose_objet(pied, 0.12, 0.12, 0.0, 2.35, PLANTE)
	pied = pz["p"]
	var x0 := _incliner(pz)
	var d := Vector3(vers.x, 0, vers.z).normalized()
	var h := 2.35
	prisme("bois", pied + Vector3(0, -0.1, 0), pied + Vector3(0, h, 0), 0.085, 6)
	prisme("bois", pied + Vector3(0, h - 0.12, 0) - d * 0.08, pied + Vector3(0, h - 0.12, 0) + d * 0.62, 0.05, 5)
	prisme("bois", pied + Vector3(0, h - 0.62, 0), pied + Vector3(0, h - 0.16, 0) + d * 0.4, 0.035, 5)    # jambe de force
	boite("fer", pied + Vector3(0, h - 0.12, 0) + d * 0.58, Vector3(0.05, 0.06, 0.05))
	for y: float in [h - 0.2, h - 0.6]:                                                                   # L8 : frettes de fer (potence, jambe de force)
		boite("fer", pied + Vector3(0, y, 0), Vector3(0.19, 0.035, 0.19))
	boite("fer", pied + Vector3(0, h - 0.12, 0) + d * 0.3, Vector3(0.11, 0.03, 0.11), atan2(d.x, d.z))
	for k in 3:                                                                                           # cordage autour du pied
		boite("paille", pied + Vector3(0, 0.25 + 0.06 * k, 0), Vector3(0.2, 0.035, 0.2), 0.4 * k)
	if avec_solide:
		solide_rond(pied + Vector3(0, 1.1, 0), 0.1, 2.2)
	var lp := lanterne(pied + Vector3(0, h - 0.16, 0) + d * 0.58, 0.16)
	xf = x0
	_empreinte(pied, 0.15, 2.35)
	objet_fin()
	return lp

## Lot D : poteau à lanterne sur une place sûre près de (s, côté) : hors des jonctions (piliers), sol de la galerie, poteau et lanterne
## hors de la roche (Grotte.sol_et_plafond), écarté des parois et des objets (pose_objet). Repli : lanterne pendue à la voûte.
## Rend la position de la lumière. `lat_impose` : décalage voulu (rive du lac), sinon au pied de la paroi du côté `cote`.
func _poser_poteau(g: Grotte, id: String, s: float, cote: float, solide := false, lat_impose := 999.0) -> Vector3:
	var L := g.longueur(id)
	for essai in 18:
		var ds: float = [0.0, 0.8, -0.8, 1.6, -1.6, 2.4, -2.4, 3.2, -3.2][essai % 9]
		if essai >= 9:
			if lat_impose < 900.0:
				break
			cote = -cote                         # l'autre paroi
		var ss := s + ds
		if ss < 0.6 or ss > L - 0.6 or not g.hors_jonction(id, ss):
			continue
		var dl := g.demi_l(id, ss)
		var lat := lat_impose if lat_impose < 900.0 else cote * maxf((dl.y if cote > 0.0 else dl.x) - 0.55, 0.9)
		var p := g.sol_en(id, ss, lat)
		if g._hauteurs(p.x, p.z).x > 1e8:
			continue
		var pz := pose_objet(p, 0.12, 0.12, 0.0, 2.35, PLANTE, 0.5)
		if not pz["ok"]:
			continue
		var q: Vector3 = pz["p"]
		var vers := -g.droite(id, ss) * cote
		var lant := q + Vector3(0, 2.35 - 0.16 - 0.5, 0) + Vector3(vers.x, 0, vers.z).normalized() * 0.58
		var sp := g.sol_et_plafond(lant.x, lant.z, lant.y)
		if sp.x < -1e8 or sp.y < lant.y + 0.7:
			continue
		var vh := Vector3(vers.x, 0, vers.z).normalized()
		if not g.rayon_court(q + Vector3(0, 2.0, 0), vh, 0.85).is_empty() or not g.rayon_court(q + Vector3(0, 1.0, 0), vh, 0.85).is_empty():
			continue                               # la potence et la lanterne ne rentrent pas dans la paroi d'en face
		return poteau_lanterne(q, vers, solide and g.libre(id, ss, lat, 0.2))
	for ds: float in [0.0, 1.0, -1.0, 2.0, -2.0, 3.0, -3.0, 4.5, -4.5, 6.0, -6.0, 7.5, -7.5, 9.0, -9.0]:     # repli : lanterne pendue à la voûte
		var ss := clampf(s + ds, 0.6, L - 0.6)
		if not g.hors_jonction(id, ss):
			continue
		var c := g.plafond_en(id, ss, 0.0)
		var sol := g.sol_en(id, ss, 0.0)
		var chaine_l := clampf(c.y - sol.y - 2.6, 0.2, 1.5)
		var f := c - Vector3(0, 0.05 + chaine_l + 0.3, 0)
		if c.y - sol.y > 2.9 and _chevauche(Vector3(c.x, f.y - 0.3, c.z), 0.25, c.y - f.y + 0.3) < 0.01:
			return lanterne(c - Vector3(0, 0.05, 0), chaine_l)
	var c0 := g.plafond_en(id, s, 0.0)
	return lanterne(c0 - Vector3(0, 0.05, 0), clampf(c0.y - g.sol_en(id, s, 0.0).y - 2.6, 0.2, 1.5))

## Lanterne pendue à la traverse d'un étai de mine (côté `cote`). Rend la position de la lumière.
func _lanterne_etai(g: Grotte, id: String, s: float, cote: float) -> Vector3:
	var dl := g.demi_l(id, s)
	var w := (dl.y if cote > 0.0 else dl.x) - 0.25
	var h := Grotte._interp((g.br[id] as Dictionary)["profil"], s, 4)
	var pa := g.sol_en(id, s, -(dl.x - 0.25))
	var pb := g.sol_en(id, s, dl.y - 0.25)
	var haut := minf(pa.y, pb.y) + h - 0.55 - 0.17
	var T := g.tang(id, s)
	var cle := "%s|%d" % [id, roundi(s * 10.0)]
	if regles_pose and _etais_pris.has(cle + "|%d" % int(cote)):        # lot D : ce côté de l'étai porte déjà une lanterne : l'autre côté
		cote = -cote
	var lat_l := cote * maxf(w - 0.55, 0.6)
	if regles_pose:
		_etais_pris[cle + "|%d" % int(cote)] = true
		for k in 4:                                  # pas dans un pan de paroi du kit : on rapproche la lanterne de l'axe
			var pk := g.sol_en(id, s, lat_l)
			if _chevauche(Vector3(pk.x, haut - 0.75, pk.z) + T * 0.2, 0.14, 0.75) < 0.02:
				break
			lat_l -= cote * 0.3
	var p := g.sol_en(id, s, lat_l)
	if regles_pose and _chevauche(Vector3(p.x, haut - 0.75, p.z) + T * 0.2, 0.14, 0.75) > 0.05:
		return Vector3.INF                        # lot D : pas de place hors de la roche sur cet étai (nez de pilier, pan) : pas de lanterne
	return lanterne(Vector3(p.x, haut, p.z) + T * 0.2, 0.3)
var _etais_pris := {}

## Brasero de fer forgé : trépied, vasque (lot L8 : module « brasero_trepied »), braises, grande flamme, halo au sol.
func brasero_fer(pos: Vector3, avec_solide := true) -> Vector3:
	objet_debut("brasero")
	var pz := pose_objet(pos, 0.4, 0.4, 0.0, 1.0, DROIT, 0.5, 0.45, true)
	pos = pz["p"]
	var x0 := _incliner(pz)
	if not pz["ok"]:          # lot D : aucune place sûre (roche, objet) : objet retiré
		xf = x0
		objet_fin()
		return Vector3.INF
	ObjLuminaires.brasero_fer(self, pos)       # L8 : trépied à pieds enroulés, cerclage, vasque rivetée (module « brasero_trepied »)
	tour("braise", pos + Vector3(0, 0.9, 0), [Vector2(0.36, 0.0), Vector2(0.3, 0.04)], 8, 0.0, true)
	flamme(pos + Vector3(0, 0.92, 0), 1.8)
	flamme(pos + Vector3(0.1, 0.92, 0.06), 1.2)
	carte("halo", pos + Vector3(0, 0.03, 0), Vector3.UP, 3.2, 3.2)
	if avec_solide:
		solide_rond(pos + Vector3(0, 0.5, 0), 0.42, 1.0)
	xf = x0
	_empreinte(pos, 0.42, 1.0)
	objet_fin()
	return pos

## Toile d'araignée tendue dans l'angle paroi / plafond, côté `cote`.
func _toile_angle(g: Grotte, id: String, s: float, cote: float, l := 1.0, poser := false) -> void:
	objet_debut("toile")
	var dl := g.demi_l(id, s)
	var w := (dl.y if cote > 0.0 else dl.x)
	var lat := cote * w * 0.82
	var haut := g.plafond_en(id, s, lat)
	var sol := g.sol_en(id, s, lat)
	if haut.y - sol.y < 2.0:
		objet_fin()
		return
	var coin := Vector3(haut.x, haut.y - 0.15, haut.z)
	var T := g.tang(id, s)
	var R := g.droite(id, s)
	var sens := T * (1.0 if _hab_r.randf() < 0.5 else -1.0)      # v2 : le tirage est gardé, la toile n'est plus posée (voir _toiles_rares)
	if poser:
		toile(coin, sens, -R * cote, l)
	objet_fin()

## Caisse empilée (une ou deux) près de la paroi ; collision seulement si la place est libre.
func _caisses(g: Grotte, id: String, s: float, cote: float, n := 2) -> void:
	var dl := g.demi_l(id, s)
	var w := (dl.y if cote > 0.0 else dl.x)
	if w < 1.6:
		return
	var lat := cote * (w - 0.75)
	if not g.libre(id, s, lat, 0.6):
		return
	var p := g.sol_en(id, s, lat)
	var lac := atan2(g.tang(id, s).x, g.tang(id, s).z) + _hab_r.randf_range(-0.3, 0.3)
	caisse(p, Vector3(0.75, 0.55, 0.6), lac)
	if n > 1:
		var b := Basis(Vector3.UP, lac)
		caisse(p + b * Vector3(0.05, 0.55, 0.02), Vector3(0.55, 0.42, 0.48), lac + 0.35)
		if g.libre(id, s + 0.9, lat, 0.45):
			tonneau(g.sol_en(id, s + 0.9, lat), 0.85)

# ------------------------------------------------------------------ zones
func _hab_mine(g: Grotte, z: Dictionary) -> void:
	var id: String = z["branche"]
	var s0: float = z["s"][0]
	var s1: float = z["s"][1]
	# une lanterne allumée sur chaque étai qui n'en porte pas encore (une sur deux de chaque côté)
	var pr: Dictionary = z.get("params", {})
	var ke := 0
	for se: float in pr.get("etais", []):
		var cote := 1.0 if fmod(se, 2.0) < 1.0 else -1.0
		var deja := false
		for l: OmniLight3D in toutes:
			var sit := _situer(g, l.position)
			if String(sit[0]) == id and absf(float(sit[1]) - se) < 1.0:
				deja = true
				break
		if not deja:
			var pl := _lanterne_etai(g, id, se, -cote if ke % 2 == 0 else cote)
			if pl != Vector3.INF:
				lumiere(pl, LANTERNE_C, LANT_E, LANT_P, LANT_A, true)
		ke += 1
	var s := s0 + 2.5
	var k := 0
	while s < s1 - 1.5:
		var cote := 1.0 if k % 2 == 0 else -1.0
		if _hab_r.randf() < 0.55:
			_toile_angle(g, id, s, cote, _hab_r.randf_range(0.7, 1.3))
		if k % 3 == 1:
			_caisses(g, id, s, -cote, 1 + (k % 2))
		if k % 3 == 2:
			var dl := g.demi_l(id, s)
			var lat := cote * maxf((dl.y if cote > 0.0 else dl.x) - 0.55, 0.9)
			if g.libre(id, s, lat, 0.2):
				var pl := _poser_poteau(g, id, s, cote, true)
				lumiere(pl, LANTERNE_C, LANT_E, LANT_P, LANT_A, true)
		s += _hab_r.randf_range(3.5, 6.0)
		k += 1

func _hab_camp(g: Grotte, z: Dictionary) -> void:
	var id: String = z["branche"]
	var s0: float = z["s"][0]
	var s1: float = z["s"][1]
	# braseros de fer contre les parois (deux par zone de camp), lumière orange vacillante
	for k in 2:
		var sb := lerpf(s0, s1, 0.3 + 0.4 * k)
		var cote := -1.0 if k == 0 else 1.0
		var dlb := g.demi_l(id, sb)
		var latb := cote * (dlb.y if cote > 0.0 else dlb.x) * 0.7
		for essai in 5:          # v3 : trépied d'aplomb (30 cm de vide sous un pied au camp) : on se rapproche de l'axe jusqu'à un sol plat
			var y0 := g.sol_en(id, sb, latb).y
			var ecart := 0.0
			for o: Vector2 in [Vector2(0.4, 0.0), Vector2(-0.4, 0.0), Vector2(0.0, 0.4), Vector2(0.0, -0.4)]:
				ecart = maxf(ecart, absf(g.sol_en(id, sb + o.y, latb + o.x).y - y0))
			if ecart < 0.08:
				break
			latb *= 0.85
		if g.libre(id, sb, latb, 0.5):
			var pb := g.sol_en(id, sb, latb)
			pb = brasero_fer(pb, true)
			if pb != Vector3.INF:
				lumiere(pb + Vector3(0, 1.4, 0), Color(1.0, 0.52, 0.2), LANT_E * 1.25, LANT_P + 1.5, LANT_A, true)
	# chaînes pendues au plafond, crochets
	var s := s0 + 3.0
	var k := 0
	while s < s1 - 2.0:
		var cote := 1.0 if k % 2 == 0 else -1.0
		var dl := g.demi_l(id, s)
		var lat := cote * (dl.y if cote > 0.0 else dl.x) * _hab_r.randf_range(0.45, 0.75)
		var haut := g.plafond_en(id, s, lat)
		var sol := g.sol_en(id, s, lat)
		var libre_h := haut.y - sol.y
		if libre_h > 3.2:
			var bas := haut.y - minf(libre_h - 2.4, _hab_r.randf_range(0.8, 1.8))
			chaine(Vector3(haut.x, haut.y + 0.1, haut.z), Vector3(haut.x, bas, haut.z))
			boite("fer", Vector3(haut.x, bas - 0.06, haut.z), Vector3(0.12, 0.03, 0.03))
		_caisses(g, id, s + 1.5, -cote, 2)
		if _hab_r.randf() < 0.6:
			_toile_angle(g, id, s + 0.7, cote, 1.1)
		s += _hab_r.randf_range(3.5, 5.0)
		k += 1

func _hab_boyau(g: Grotte, z: Dictionary) -> void:
	var id: String = z["branche"]
	var s := float(z["s"][0]) + 2.0
	var k := 0
	while s < float(z["s"][1]) - 1.0:
		_toile_angle(g, id, s, 1.0 if k % 2 == 0 else -1.0, _hab_r.randf_range(0.6, 1.1))
		s += _hab_r.randf_range(3.0, 5.5)
		k += 1

func _hab_cache(g: Grotte, z: Dictionary) -> void:
	var id: String = z["branche"]
	var s := float(z["s"][0]) + 1.5
	var k := 0
	while s < float(z["s"][1]) - 0.5:
		_toile_angle(g, id, s, 1.0, _hab_r.randf_range(0.8, 1.4))
		_toile_angle(g, id, s + 1.2, -1.0, _hab_r.randf_range(0.8, 1.4))
		s += _hab_r.randf_range(2.0, 3.0)
		k += 1

## Lac : cascade gelée sur la paroi du côté du lac, nappes de brume sur la glace.
func _hab_lac(g: Grotte, z: Dictionary) -> void:
	var id: String = z["branche"]
	var b: Dictionary = g.br[id]
	var s0: float = z["s"][0]
	var s1: float = z["s"][1]
	if String(z.get("role", "")) == "combat":
		# cascade AU FOND de la caverne (dernier point du plateau du lac), éclairée par un jour bleuté
		var best := -1.0
		var s := s0 + 3.0
		while s < s1 - 2.0:
			if g.lac_f(b, s) > 0.9 and g.faille_f(b, s) < 0.02:
				best = s
			s += 0.5
		if best > 0.0 and g.kit == null:      # kit actif : la cascade est une pièce du kit (GrotteKit._cascade)
			_cascade(g, id, best - 1.0)
		# lanternes sur la rive : flaques chaudes et reflets sur la glace
		for sl: float in [s0 + 7.0, s0 + 19.0, s0 + 29.0]:
			var rv := GrotteModules._rive(g, id, sl)
			if rv > 900.0:
				continue
			var lat := rv + 0.9
			if g.libre(id, sl, lat, 0.2):
				var pl := _poser_poteau(g, id, sl, 1.0, true, lat)
				lumiere(pl, LANTERNE_C, LANT_E, LANT_P + 1.0, LANT_A, true)
	# brume : cartes horizontales au ras du sol / de la glace
	var s := s0 + 2.0
	while s < s1 - 1.0:
		var dl := g.demi_l(id, s)
		var lat := _hab_r.randf_range(-dl.x * 0.7, dl.y * 0.7)
		var p := g.sol_en(id, s, lat)
		_nappe(p + Vector3(0, _hab_r.randf_range(0.12, 0.3), 0), _hab_r.randf_range(4.0, 6.5))
		if _hab_r.randf() < 0.6:                         # nappe supplémentaire sur la glace, au ras (vue de profil, une nappe haute fait un trait)
			var lat2 := -_hab_r.randf_range(3.0, dl.x * 0.85)
			_nappe(g.sol_en(id, s, lat2) + Vector3(0, _hab_r.randf_range(0.15, 0.4), 0), _hab_r.randf_range(5.0, 8.0))
		s += _hab_r.randf_range(2.5, 3.5)

func _hab_cristaux(g: Grotte, z: Dictionary) -> void:
	var id: String = z["branche"]
	var s := float(z["s"][0]) + 6.0
	while s < float(z["s"][1]) - 1.0:
		var dl := g.demi_l(id, s)
		var p := g.sol_en(id, s, _hab_r.randf_range(-dl.x * 0.6, dl.y * 0.6))
		_nappe(p + Vector3(0, _hab_r.randf_range(0.1, 0.25), 0), _hab_r.randf_range(3.5, 5.5))
		s += _hab_r.randf_range(3.0, 4.0)

## Nappe de brume : deux cartes horizontales décalées (tons en paliers, bords rongés), sans collision.
func _nappe(c: Vector3, taille: float) -> void:
	objet_debut("nappe")
	var a := _hab_r.randf() * TAU
	var u := Vector3(cos(a), 0, sin(a)) * taille * 0.5
	var v := Vector3(-sin(a), 0, cos(a)) * taille * 0.5
	quad("brume_g", c - u - v, c + u - v, c + u + v, c - u + v, Vector3.UP, [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	var c2 := c + Vector3(0, 0.22, 0) + u * 0.3
	quad("brume_g", c2 - v * 0.8 - u * 0.7, c2 + u * 0.7 - v * 0.8, c2 + u * 0.7 + v * 0.8, c2 - u * 0.7 + v * 0.8, Vector3.UP, [Vector2(1, 0), Vector2(0, 0), Vector2(0, 1), Vector2(1, 1)])
	objet_fin()

## Cascade gelée : rideau de colonnes de glace du haut de la paroi (côté lac, à gauche) jusqu'à la glace, pied évasé.
func _cascade(g: Grotte, id: String, s: float) -> void:
	objet_debut("cascade")
	# 5e passe : colonnes de glace irrégulières de largeurs variées, en trois couches (fond sombre -> devant bleu-blanc),
	# sommet sous un ressaut de roche, pied élargi en cônes de glace ; déployée en travers du fond, face au rivage
	var dl := g.demi_l(id, s)
	var R := g.droite(id, s)
	var y_bas := g.lac_y - 0.05
	var lat_c := -dl.x * 0.5
	var larg := 3.4
	# ressaut de roche : dalles en surplomb sous la voûte, à la tête de la cascade
	var y_res := INF
	for k in 4:
		var lat := lat_c + (float(k) - 1.5) * 1.5
		var top := g.plafond_en(id, s + 0.4, lat)
		y_res = minf(y_res, top.y)
	var top0 := g.plafond_en(id, s + 0.4, lat_c)
	y_res = maxf(y_res - 1.1, y_bas + 3.0)
	for k in 4:
		var lat := lat_c + (float(k) - 1.5) * 1.45 + _hab_r.randf_range(-0.2, 0.2)
		var c := g.sol_en(id, s + 0.5, lat)
		var rb := _hab_r.randf_range(1.0, 1.4)
		var hb := _hab_r.randf_range(0.7, 1.1)
		var prof := [Vector2(0.0, -hb * 0.15), Vector2(rb * 0.6, -hb * 0.05), Vector2(rb * 1.05, hb * 0.3), Vector2(rb * 0.95, hb * 0.8), Vector2(rb * 0.5, hb), Vector2(0.0, hb * 1.02)]
		revolution("c_roche_nu", Vector3(c.x, y_res - hb * 0.2, c.z), prof, 7, _hab_r.randi(), 0.3, 0.0, 0.55, 0.9, 3.0)
	# trois couches de colonnes : 0 = fond (c_glacon), 1 = milieu, 2 = devant (c_glacon_c, plus clair)
	var T := (g.sol_en(id, s + 1.0, lat_c) - g.sol_en(id, s, lat_c))
	T.y = 0.0
	T = T.normalized()
	for couche in 3:
		var nom := "c_glacon" if couche < 2 else "c_glacon_c"
		var prof_t := 0.15 - float(couche) * 0.45
		var lat := lat_c - larg * 0.5 - 0.6 + float(couche) * 0.25
		while lat < lat_c + larg * 0.5 + 0.6:
			var r := _hab_r.randf_range(0.08, 0.5) * (1.0 - 0.25 * float(couche))
			lat += r * 1.5
			var bord := absf(lat - lat_c) / (larg * 0.5 + 0.6)
			var base := g.sol_en(id, s, lat) - T * 0.0 + T * prof_t
			var pied := Vector3(base.x, minf(y_bas, base.y - 0.1), base.z)
			var y_haut := y_res + _hab_r.randf_range(-0.1, 0.25)
			var h := y_haut - pied.y
			if h < 1.5:
				lat += r * 1.5
				continue
			if couche == 2 and _hab_r.randf() < 0.45 or bord > 0.85:       # orgues : s'arrêtent en grands glaçons
				var lq := h * _hab_r.randf_range(0.35, 0.8)
				pointe(nom, Vector3(pied.x, y_haut + 0.05, pied.z), r * 1.4, -lq, _hab_r.randi(), 0.0, 6)
			else:
				var w1 := _hab_r.randf_range(0.75, 1.15)
				var w2 := _hab_r.randf_range(0.6, 1.0)
				var prof := [Vector2(r * 2.4, 0.0), Vector2(r * 1.5, h * 0.07), Vector2(r * w1, h * 0.25), Vector2(r * w2, h * 0.5), Vector2(r * w1, h * 0.75), Vector2(r * 1.6, h * 0.96), Vector2(r * 2.0, h + 0.05)]
				revolution(nom, pied, prof, 6, _hab_r.randi(), 0.35, 0.0, 0.7 if couche < 2 else 0.85, 1.0, 1.0)
			lat += r * 1.5 + _hab_r.randf_range(0.0, 0.25)
	# pied : cônes de glace élargis sur la glace du lac
	for k in 4:
		var lat := lat_c + (float(k) - 1.5) * 1.1 + _hab_r.randf_range(-0.2, 0.2)
		var c := g.sol_en(id, s, lat) - T * 0.5
		var rc := _hab_r.randf_range(0.8, 1.2)
		var hc := _hab_r.randf_range(0.7, 1.3)
		revolution("c_glacon_c", Vector3(c.x, y_bas - 0.05, c.z), [Vector2(rc * 1.4, 0.0), Vector2(rc, hc * 0.3), Vector2(rc * 0.55, hc * 0.7), Vector2(rc * 0.25, hc), Vector2(0.0, hc * 1.05)], 7, _hab_r.randi(), 0.3, 0.0, 0.8, 1.0, 1.0)
	var pied_c := g.sol_en(id, s, lat_c)
	carte("halo_f", Vector3(pied_c.x, maxf(pied_c.y, g.lac_y) + 0.03, pied_c.z) - T * 1.0, Vector3.UP, 6.0, 6.0)
	# jour bleuté qui tombe sur la cascade (lumière fixe, froide)
	var lj := lumiere(Vector3(top0.x, lerpf(pied_c.y, y_res, 0.7), top0.z) - T * 1.0, JOUR_C, 2.0, 10.0, 1.2, false)
	lj.light_color = JOUR_C
	# éclairage bleu de face (depuis le rivage) : la cascade se lit au fond
	var face := g.sol_en(id, s - 3.5, lat_c)
	var lb := lumiere(Vector3(face.x, maxf(face.y, g.lac_y) + 2.4, face.z), Color(0.5, 0.72, 1.0), 2.6, 9.0, 1.3, false)
	lb.light_color = Color(0.5, 0.72, 1.0)
	lb.set_meta("grappe", true)
	objet_fin()

## Glaçons pendus au plafond, par grappes : denses à l'entrée, au lac gelé et chez les cristaux, rares ailleurs, jamais au camp.
## Ils restent hors de portée de la tête (2,3 m de garde au sol, ou près des parois).
func _glacons(g: Grotte) -> void:
	for id: String in g.ordre:
		var b: Dictionary = g.br[id]
		var L: float = b["L"]
		var s := 1.0
		while s < L - 1.0:
			var sty := _style_en(g, id, s)
			var dens := 0.0
			match sty:
				"neige":
					dens = 0.7
				"glace", "cristaux":
					dens = 0.5
				"camp", "goulot":
					dens = 0.0
				_:
					dens = 0.2
			if g.faille_f(b, s) > 0.02:
				dens = 0.0
			if _hab_r.randf() < dens:
				# frange : une rangée de glaçons serrés le long de la voûte, près de l'arête paroi / plafond, longueurs très variées
				var dl := g.demi_l(id, s)
				var cote := 1.0 if _hab_r.randf() < 0.5 else -1.0
				var w := (dl.y if cote > 0.0 else dl.x)
				var lat0 := cote * w * _hab_r.randf_range(0.5, 0.9)
				var n := _hab_r.randi_range(4, 10)
				var T := g.tang(id, s)
				for k in n:
					var lat := lat0 + _hab_r.randf_range(-0.2, 0.2)
					var ss := s + (float(k) - n * 0.5) * _hab_r.randf_range(0.12, 0.22)
					var top := g.plafond_en(id, ss, lat)
					var sol := g.sol_en(id, ss, lat)
					var garde := top.y - sol.y
					var l := _hab_r.randf_range(0.12, 0.5) if _hab_r.randf() < 0.65 else _hab_r.randf_range(0.6, 1.5)
					if garde - l < 2.3 and absf(lat) < w * 0.7:
						l = garde - 2.3
					if l < 0.1 or garde < 1.0:
						continue
					pointe("c_glacon", top + Vector3(0, 0.1, 0) + T * 0.0, _hab_r.randf_range(0.025, 0.07) * (0.6 + l * 0.6), -l, _hab_r.randi(), 0.0, 5)
			s += 0.7
