class_name PixelFxRuisseau
extends Node3D
## Pluie qui TOMBE et RUISSELLE (fx/meteo_v2, 2026-12-02) : tout ce que la pluie fait au décor autour du joueur, en pixel art net (shaders PixelFX maison, aucune texture).
##  - IMPACTS SUR L'EAU : anneaux plats concentriques + couronne de gouttelettes + tige (shaders/pixel_fx_impact_eau), jusqu'à ~85/s à l'averse pleine, sur les points d'eau
##    libre trouvés autour de la caméra (cache rafraîchi 2,5 fois par seconde : aucun appel d'eau par impact) ; lisibles de 3 à 44 m.
##  - GOUTTIÈRES : sur les égouts des toits (groupe « egouts_toit », méta « egouts » posée par VillageBati) : gouttes qui chutent (pixel_fx_chute) avec éclaboussure
##    au sol à l'arrivée, et un jet continu au coin de chaque toit ; FILETS pointillés qui coulent sur les gros rochers (méta « rochers_pluie » du monde).
##  - FLAQUES : taches de pixels au sol sous les égouts et semées autour du joueur, qui grandissent avec `mouille` (monte sous la pluie, redescend après) ; anneaux d'impacts.
##  - PACK PixelFX : de près (< PORTEE_PACK m), l'impact sur l'eau et l'éclaboussure dans les flaques et au pied des jets sont la planche `eau_pas` du pack
##    (assets/fx/pixelfx, couronne + anneau pointillé), jouée par un MultiMesh (shaders/pixel_fx_planche_mm) ; plus loin, l'anneau procédural reprend le même dessin à 2 tons.
##  - RIGOLES : sur les pentes autour du joueur, l'eau descend en traits pointillés le long de la plus grande pente (traces sombres de sol mouillé, tête claire).
## Coût : 5 MultiMesh d'au plus 150 instances ; le mouvement est dans les shaders (le script n'écrit qu'à la NAISSANCE d'une goutte) ; émetteurs choisis toutes les 1,1 s,
## cache d'eau toutes les 0,4 s ; rien au-delà de PORTEE_* ; tout est caché hors pluie. Aucun dégât, aucun réseau (effets locaux, l'état météo seul est synchronisé).

const SH_CHUTE := preload("res://shaders/pixel_fx_chute.gdshader")
const SH_EAU := preload("res://shaders/pixel_fx_impact_eau.gdshader")
const SH_FLAQUE := preload("res://shaders/pixel_fx_flaque.gdshader")
const SH_IMPACT := preload("res://shaders/pixel_fx_impact.gdshader")
const SH_PLANCHE := preload("res://shaders/pixel_fx_planche_mm.gdshader")
const SH_RIGOLE := preload("res://shaders/pixel_fx_rigole.gdshader")
const SH_REFLET := preload("res://shaders/pixel_fx_reflet.gdshader")
const PLANCHE_PACK := "eau_pas"
const MAX_CHUTES := 380
const MAX_PACK := 128
const PORTEE_PACK_TOIT := 9.5      # m : éclaboussures RÉDUITES du pack sous les gouttes de toit (lisibles à 5-8 m)
const MAX_FENTES := 96             # points d'égout qui gouttent (rideau régulier)
const PAS_FENTE := 0.4             # m entre deux points d'égout
const PORTEE_TOITS := 13.0
const MAX_ROCHE := 200             # couronnes de pluie sur les rochers
const MAX_REFLETS := 40
const PORTEE_ROCHES := 12.0
const MAX_RIGOLES := 40
const PORTEE_PACK := 6.5           # m : en deçà, impacts = planche du pack (1 pixel de sprite >= 1 pixel du monde)
const PORTEE_RIGOLES := 14.0
const MAX_EAU := 150
const MAX_SOL := 100
const MAX_FLAQUES := 22
const DUREE_EAU := 0.8
const TAUX_EAU := 80.0             # impacts d'eau par seconde à l'averse pleine (le cache d'eau limite ce qui tombe vraiment sur de l'eau)
const PORTEE_EAU := 44.0
const PORTEE_EMETTEURS := 26.0
const GRAVITE := 13.0
const VITESSE_FILET := 1.5
const N_CACHE_EAU := 120

var hauteur: Callable              # (x, z) -> y du sol
var niveau_eau: Callable           # (x, z) -> y de l'eau libre, NAN sinon
var monde: Node
var mouille := 0.0                 # 0..1 : sol mouillé (flaques)
var chutes: MultiMeshInstance3D
var eau: MultiMeshInstance3D
var sol: MultiMeshInstance3D
var flaques: MultiMeshInstance3D
var nb_eau := 0                    # compteurs (tests)
var nb_gouttes := 0
var nb_filets := 0
var nb_flaques := 0
var nb_pack := 0
var nb_rigoles := 0
var pack: MultiMeshInstance3D
var roche: MultiMeshInstance3D     # passe 2 : couronnes blanches qui rebondissent sur le dessus des rochers
var reflets: MultiMeshInstance3D   # passe 2 : reflets humides sur les rochers
var rigoles: MultiMeshInstance3D   # passe 2 : ruisselets au sol (instances fixes)
var nb_roches := 0
var nb_reflets := 0
var _mm_r: MultiMesh
var _mm_g: MultiMesh
var _mm_rg: MultiMesh
var _mat_r: ShaderMaterial
var _mat_g: ShaderMaterial
var _mat_rg: ShaderMaterial
var _pr := 0
var _pg := 0
var _acc_ref := 0.0
var _n_roc_pres := 0                    # rochers à moins de 8 m (les seuls où la pluie rebondit : ce qui se lit)
var _dessus := {}                       # Vector2i(rocher) -> PackedVector3Array : points du DESSUS réel du rocher (rayons vers le bas, une fois)
var _fentes := PackedVector3Array()      # points d'égout du rideau de gouttes (triés par distance)
var _fentes_h := PackedFloat32Array()    # hauteur de chute sous chaque point
var _fentes_f := PackedFloat32Array()    # fréquence propre (gouttes/s) : rythme régulier, pas d'aléa par goutte
var _fentes_acc := PackedFloat32Array()
var _mm_p: MultiMesh
var _mat_p: ShaderMaterial
var _pp := 0
var _acc_flaq := 0.0
var _acc_rig := 0.0
var _rigoles: Array = []           # [Vector3 départ, Vector3 trajet] actives
var _flaques_pos: Array[Vector3] = []
var _mm_c: MultiMesh
var _mm_e: MultiMesh
var _mm_s: MultiMesh
var _mm_f: MultiMesh
var _mat_c: ShaderMaterial
var _mat_e: ShaderMaterial
var _mat_s: ShaderMaterial
var _mat_f: ShaderMaterial
var _pc := 0
var _pe := 0
var _ps := 0
var _t := 0.0
var _pluie := 0.0
var _jour := -1.0
var _cam := Vector3.ZERO
var _avant := Vector3(0, 0, -1)
var _acc_eau := 0.0
var _acc_toit := 0.0
var _acc_jet := 0.0
var _acc_roc := 0.0
var _cd_eau := 0.0
var _cd_emet := 0.0
var _eaux: Array[Vector3] = []     # points d'eau libre autour de la caméra (cache)
var _egouts: Array = []            # [Vector3 a, Vector3 b, float hauteur_chute_moyenne] actifs (monde)
var _jets: Array = []              # [Vector3 point de départ, float hauteur]
var _rochers: Array = []           # [Vector4(x, z, haut, rayon), float demi-hauteur] actifs
var _flaq_cand_vus := {}
var rng := RandomNumberGenerator.new()

static func creer(parent: Node, hauteur_: Callable, niveau_eau_: Callable) -> PixelFxRuisseau:
	var n := PixelFxRuisseau.new()
	n.name = "PixelFxRuisseau"
	n.hauteur = hauteur_
	n.niveau_eau = niveau_eau_
	n.monde = parent
	parent.add_child(n)
	return n

func _mm(nb: int, mat: ShaderMaterial, aabb: AABB, plat := false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	if plat:
		q.orientation = PlaneMesh.FACE_Y
	q.material = mat
	mm.mesh = q
	mm.instance_count = nb
	for i in nb:
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(0, -1000, 0)))
		mm.set_instance_custom_data(i, Color(-100, 0, 0, 0))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = aabb
	mi.visible = false
	add_child(mi)
	return mi

func _ready() -> void:
	rng.seed = 20261202
	var grand := AABB(Vector3(-90, -90, -90), Vector3(180, 180, 180))
	_mat_c = ShaderMaterial.new()
	_mat_c.shader = SH_CHUTE
	_mat_e = ShaderMaterial.new()
	_mat_e.shader = SH_EAU
	_mat_s = ShaderMaterial.new()
	_mat_s.shader = SH_IMPACT
	_mat_s.set_shader_parameter("duree", 0.4)
	_mat_f = ShaderMaterial.new()
	_mat_f.shader = SH_FLAQUE
	# l'eau (shaders/eau) est transparente : sans priorité, elle se dessine PAR-DESSUS ses impacts selon le tri des transparents (impacts invisibles en jeu)
	_mat_e.render_priority = 7
	_mat_c.render_priority = 7
	_mat_s.render_priority = 7
	_mat_f.render_priority = 1
	chutes = _mm(MAX_CHUTES, _mat_c, grand)
	eau = _mm(MAX_EAU, _mat_e, grand)
	sol = _mm(MAX_SOL, _mat_s, grand)
	flaques = _mm(MAX_FLAQUES, _mat_f, grand, true)
	_mm_c = chutes.multimesh
	_mm_e = eau.multimesh
	_mm_s = sol.multimesh
	_mm_f = flaques.multimesh
	_mat_p = ShaderMaterial.new()
	_mat_p.shader = SH_PLANCHE
	var pl := PixelFx.charger(PLANCHE_PACK)
	if pl != null:
		var tex: Texture2D = pl.mat.get_shader_parameter("planche")
		_mat_p.set_shader_parameter("planche", tex)
		_mat_p.set_shader_parameter("taille_px", pl.taille)
		_mat_p.set_shader_parameter("pivot_px", pl.pivot)
		_mat_p.set_shader_parameter("grille", Vector2(roundf(tex.get_width() / pl.taille.x), roundf(tex.get_height() / pl.taille.y)))
		_mat_p.set_shader_parameter("nb_images", float(pl.cadres.size()))
		_mat_p.set_shader_parameter("ips", pl.cadence)
	_mat_p.set_shader_parameter("m_par_px", 0.016)
	_mat_p.set_shader_parameter("distance_max", PORTEE_PACK)
	_mat_p.render_priority = 8
	_mat_p.set_shader_parameter("distance_max", PORTEE_PACK_TOIT)
	pack = _mm(MAX_PACK, _mat_p, grand)
	_mm_p = pack.multimesh
	_mat_r = ShaderMaterial.new()
	_mat_r.shader = SH_IMPACT
	_mat_r.set_shader_parameter("duree", 0.38)
	_mat_r.set_shader_parameter("distance_max", PORTEE_ROCHES)
	_mat_r.set_shader_parameter("gros", 1.0)
	_mat_r.render_priority = 7
	roche = _mm(MAX_ROCHE, _mat_r, grand)
	_mm_r = roche.multimesh
	_mat_g = ShaderMaterial.new()
	_mat_g.shader = SH_REFLET
	_mat_g.set_shader_parameter("distance_max", PORTEE_ROCHES)
	_mat_g.render_priority = 7
	reflets = _mm(MAX_REFLETS, _mat_g, grand)
	_mm_g = reflets.multimesh
	_mat_rg = ShaderMaterial.new()
	_mat_rg.shader = SH_RIGOLE
	_mat_rg.set_shader_parameter("distance_max", PORTEE_RIGOLES + 1.0)
	_mat_rg.render_priority = 2
	rigoles = _mm(MAX_RIGOLES, _mat_rg, grand)
	_mm_rg = rigoles.multimesh

## Réglage de l'image : `pluie` 0..1, `jour` 0..1 (teintes), `cam` position de l'œil, `avant` direction horizontale du regard.
func regler(pluie: float, jour: float, cam: Vector3, avant: Vector3) -> void:
	_pluie = pluie
	_cam = cam
	_avant = avant
	if absf(jour - _jour) > 0.02:
		_jour = jour
		var clair := Color(0.80, 0.90, 1.0).lerp(Color(0.74, 0.86, 1.0), jour)
		var ombre := Color(0.40, 0.54, 0.78).lerp(Color(0.46, 0.60, 0.82), jour)
		_mat_c.set_shader_parameter("clair", clair)
		_mat_c.set_shader_parameter("ombre", ombre)
		_mat_e.set_shader_parameter("clair", Color(0.86, 0.94, 1.0))
		_mat_e.set_shader_parameter("moyen", Color(0.58, 0.72, 0.92).lerp(Color(0.64, 0.78, 0.96), jour))
		_mat_s.set_shader_parameter("clair", clair)
		_mat_s.set_shader_parameter("ombre", ombre)
		_mat_e.set_shader_parameter("ombre", Color(0.16, 0.30, 0.56).lerp(Color(0.18, 0.34, 0.62), jour))
		_mat_c.set_shader_parameter("mouille", Color(0.24, 0.31, 0.46).lerp(Color(0.50, 0.60, 0.78), jour))
		_mat_p.set_shader_parameter("teinte", Color(0.82, 0.88, 1.0).lerp(Color(1, 1, 1), jour))
		_mat_r.set_shader_parameter("clair", Color(0.86, 0.90, 0.98).lerp(Color(0.96, 0.98, 1.0), jour))
		_mat_r.set_shader_parameter("ombre", Color(0.44, 0.52, 0.70).lerp(Color(0.52, 0.62, 0.80), jour))   # assez bleu pour se lire sur la neige des rochers
		_mat_g.set_shader_parameter("clair", Color(0.80, 0.86, 0.96).lerp(Color(0.95, 0.98, 1.0), jour))
		_mat_g.set_shader_parameter("moyen", Color(0.46, 0.54, 0.70).lerp(Color(0.66, 0.76, 0.90), jour))
		# ruisselets : couleur de l'eau du projet (shaders/eau c_peu / c_moyen / c_clair), assombrie la nuit
		# sur la neige, l'eau qui ruisselle se lit comme une trace GRIS-BLEU claire, translucide, avec des éclats blancs (pas un trait foncé)
		var nuit := lerpf(0.6, 1.0, jour)
		_mat_rg.set_shader_parameter("eau", Color(0.52, 0.66, 0.80) * nuit)
		_mat_rg.set_shader_parameter("eau_sombre", Color(0.42, 0.58, 0.74) * nuit)
		_mat_rg.set_shader_parameter("reflet", Color(0.86, 0.93, 1.0).lerp(Color(0.96, 0.99, 1.0), jour) * lerpf(0.85, 1.0, jour))
		_mat_f.set_shader_parameter("fond", Color(0.12, 0.17, 0.28).lerp(Color(0.24, 0.31, 0.44), jour))
		_mat_f.set_shader_parameter("reflet", Color(0.42, 0.54, 0.74).lerp(Color(0.62, 0.72, 0.88), jour))
		_mat_f.set_shader_parameter("bord", Color(0.26, 0.35, 0.54).lerp(Color(0.46, 0.56, 0.74), jour))

## Capture / test : sol déjà mouillé (état imposé sans fondu).
func tremper(v: float) -> void:
	mouille = clampf(v, 0.0, 1.0)

func _process(dt: float) -> void:
	_t += dt
	var cible := clampf(_pluie * 1.25, 0.0, 1.0) if _pluie > 0.05 else 0.0
	mouille = move_toward(mouille, cible, dt * (0.05 if cible > mouille else 0.025))
	var actif := _pluie > 0.03
	var visible_ := actif or mouille > 0.12
	chutes.visible = actif
	eau.visible = actif
	sol.visible = actif
	pack.visible = actif
	roche.visible = actif
	reflets.visible = visible_
	flaques.visible = visible_
	rigoles.visible = visible_ and mouille > 0.25
	if not visible_:
		return
	_mat_c.set_shader_parameter("maintenant", _t)
	_mat_e.set_shader_parameter("maintenant", _t)
	_mat_s.set_shader_parameter("maintenant", _t)
	_mat_p.set_shader_parameter("maintenant", _t)
	_mat_r.set_shader_parameter("maintenant", _t)
	_mat_g.set_shader_parameter("maintenant", _t)
	_mat_rg.set_shader_parameter("maintenant", _t)
	_mat_rg.set_shader_parameter("mouille", mouille)
	_mat_f.set_shader_parameter("maintenant", _t)
	_mat_f.set_shader_parameter("mouille", mouille)
	_mat_f.set_shader_parameter("pluie", _pluie)
	_cd_emet -= dt
	if _cd_emet <= 0.0:
		_cd_emet = 1.1
		_maj_emetteurs()
	if not actif:
		return
	_cd_eau -= dt
	if _cd_eau <= 0.0:
		_cd_eau = 0.4
		_maj_eau()
	# impacts d'eau
	if not _eaux.is_empty():
		_acc_eau += dt * TAUX_EAU * _pluie
		var n := 0
		while _acc_eau >= 1.0 and n < 6:
			_acc_eau -= 1.0
			n += 1
			_impact_eau()
		_acc_eau = minf(_acc_eau, 1.0)
	# gouttières : la gouttière ne coule qu'une fois le toit trempé
	var coule := clampf(mouille * 2.2 - 0.2, 0.0, 1.0)
	if not _fentes.is_empty() and coule > 0.02:
		# passe 2 : RIDEAU régulier sous le bord des avant-toits : un point d'égout tous les 40 cm, chacun goutte à SON rythme (1,2-1,9 goutte/s)
		var reste := 14
		var fc := _pluie * coule
		for i in _fentes.size():
			_fentes_acc[i] += dt * _fentes_f[i] * fc
			if _fentes_acc[i] >= 1.0:
				_fentes_acc[i] -= 1.0
				if reste > 0:
					reste -= 1
					_goutte_fente(i)
	if not _jets.is_empty() and coule > 0.02:
		_acc_jet += dt * 18.0 * _pluie * coule * minf(float(_jets.size()), 3.0)
		var n3 := 0
		while _acc_jet >= 1.0 and n3 < 6:
			_acc_jet -= 1.0
			n3 += 1
			var j: Array = _jets[_proche(_jets.size())]
			_chute(j[0] + Vector3(rng.randf_range(-0.04, 0.04), 0, rng.randf_range(-0.04, 0.04)), float(j[1]), 2.0, rng.randf(), true)
			if n3 == 1 and rng.randf() < 0.35:
				_eclat_pack((j[0] as Vector3) - Vector3(0, float(j[1]) - 0.03, 0), rng.randf_range(0.6, 0.85))
	if not _rochers.is_empty():
		# passe 2 : la pluie REBONDIT sur le dessus des rochers proches (couronnes blanches) et le dessus mouillé scintille (reflets)
		var nr := float(_rochers.size())
		_acc_roc += dt * 120.0 * _pluie * minf(float(_n_roc_pres), 3.0)   # ~80-120 couronnes/s par rocher proche (< 8 m, au plus 3) : une averse se VOIT rebondir
		var n4 := 0
		while _acc_roc >= 1.0 and n4 < 12:
			_acc_roc -= 1.0
			n4 += 1
			_pluie_rocher(false)
		_acc_ref += dt * 12.0 * clampf(mouille * 1.5, 0.0, 1.0) * minf(float(_n_roc_pres), 3.0) * (0.4 + 0.6 * _pluie)
		var n7 := 0
		while _acc_ref >= 1.0 and n7 < 3:
			_acc_ref -= 1.0
			n7 += 1
			_pluie_rocher(true)
	# éclaboussures du pack dans les flaques proches (sol trempé)
	if not _flaques_pos.is_empty() and mouille > 0.35:
		_acc_flaq += dt * 7.0 * _pluie * minf(float(_flaques_pos.size()), 4.0) * 0.25
		var n5 := 0
		while _acc_flaq >= 1.0 and n5 < 3:
			_acc_flaq -= 1.0
			n5 += 1
			var fp: Vector3 = _flaques_pos[rng.randi() % _flaques_pos.size()]
			_eclat_pack(fp + Vector3(rng.randf_range(-0.45, 0.45), 0.02, rng.randf_range(-0.45, 0.45)), rng.randf_range(0.55, 0.8))
	# rigoles : instances fixes (pixel_fx_rigole), posées par _maj_rigoles ; le shader les fait apparaître avec `mouille`

# ------------------------------------------------------------------------------------------------ eau

func _maj_eau() -> void:
	if not niveau_eau.is_valid():
		return
	# on retire les points trop loin, puis on complète avec quelques essais (70 % dans le champ de vision)
	var i := _eaux.size() - 1
	while i >= 0:
		var p := _eaux[i]
		if Vector2(p.x - _cam.x, p.z - _cam.z).length() > PORTEE_EAU:
			_eaux.remove_at(i)
		i -= 1
	var a0 := atan2(_avant.x, -_avant.z)
	for k in 36:
		if _eaux.size() >= N_CACHE_EAU:
			break
		var a := a0 + (rng.randf_range(-0.95, 0.95) if rng.randf() < 0.7 else rng.randf_range(-PI, PI))
		var r := lerpf(2.5, PORTEE_EAU, pow(rng.randf(), 1.9))   # plus de points près que d'une répartition en surface : ce qui se voit est proche
		var x := _cam.x + sin(a) * r
		var z := _cam.z - cos(a) * r
		var y: float = niveau_eau.call(x, z)
		if not is_nan(y):
			_eaux.append(Vector3(x, y + 0.03, z))
	# un peu de renouvellement : sinon le cache se fige sur les 120 premiers points
	if _eaux.size() >= N_CACHE_EAU:
		_eaux.remove_at(rng.randi() % _eaux.size())

func _impact_eau() -> void:
	var p := _eaux[rng.randi() % _eaux.size()]
	p += Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5))
	if p.distance_to(_cam) < PORTEE_PACK - 0.5 and rng.randf() < 0.8:
		_eclat_pack(p, rng.randf_range(0.7, 1.05))
		nb_eau += 1
		return
	_mm_e.set_instance_transform(_pe, Transform3D(Basis(), p))
	_mm_e.set_instance_custom_data(_pe, Color(_t, rng.randf_range(0.75, 1.3), rng.randf(), 0))
	_pe = (_pe + 1) % MAX_EAU
	nb_eau += 1

## Indice tiré dans une liste TRIÉE par distance, penché vers le début : ce qui est près du joueur ruisselle le plus (ce qui se voit).
func _proche(n: int) -> int:
	return mini(int(pow(rng.randf(), 2.4) * n), n - 1)

## Une éclaboussure de la planche du pack (couronne + anneau) posée en `p` ; `reduite` : planche à demi-taille, `retard` : naît plus tard (goutte en vol).
func _eclat_pack(p: Vector3, echelle: float, reduite := false, retard := 0.0) -> void:
	if p.distance_to(_cam) > (PORTEE_PACK_TOIT if reduite else PORTEE_PACK):
		return
	_mm_p.set_instance_transform(_pp, Transform3D(Basis(), p))
	_mm_p.set_instance_custom_data(_pp, Color(_t + retard, echelle, rng.randf_range(0.85, 1.25), (1.0 if rng.randf() < 0.5 else 0.0) + (2.0 if reduite else 0.0)))
	_pp = (_pp + 1) % MAX_PACK
	nb_pack += 1

# ------------------------------------------------------------------------------------------------ gouttes et filets

## Une chute (goutte, filet ou jet) depuis `p` sur `h` mètres + éclaboussure à l'arrivée (instance « sol » née dans le futur : l'ombrage la cache jusque-là).
func _chute(p: Vector3, h: float, genre: float, graine: float, eclabousse: bool) -> void:
	if h < 0.25:
		return
	_mm_c.set_instance_transform(_pc, Transform3D(Basis(), p))
	_mm_c.set_instance_custom_data(_pc, Color(_t, h, genre, graine))
	_pc = (_pc + 1) % MAX_CHUTES
	if eclabousse:
		var tf := h / (VITESSE_FILET * (0.8 + 0.4 * graine)) if genre > 0.5 and genre < 1.5 else sqrt(2.0 * h / GRAVITE)
		_mm_s.set_instance_transform(_ps, Transform3D(Basis(), Vector3(p.x, p.y - h + 0.05, p.z)))
		_mm_s.set_instance_custom_data(_ps, Color(_t + tf, 0, 0, 0))
		_ps = (_ps + 1) % MAX_SOL

## Une goutte du rideau, depuis le point d'égout `i` : perle chunky qui tombe, puis éclaboussure RÉDUITE du pack (eau_pas) à l'arrivée,
## née au moment où la goutte touche le sol ; au-delà de PORTEE_PACK_TOIT, la petite couronne procédurale.
func _goutte_fente(i: int) -> void:
	var p := _fentes[i]
	var h := _fentes_h[i]
	if h < 0.25:
		return
	var g := rng.randf()
	_chute(p, h, 0.0, g, false)
	# la perle suivante pend aussitôt sous l'égout jusqu'à sa chute : la ligne régulière des points d'égout se lit même entre deux gouttes
	var fc := maxf(_pluie * clampf(mouille * 2.2 - 0.2, 0.0, 1.0), 0.05)
	_mm_c.set_instance_transform(_pc, Transform3D(Basis(), p))
	_mm_c.set_instance_custom_data(_pc, Color(_t, 0.98 / (_fentes_f[i] * fc), 4.0, g))
	_pc = (_pc + 1) % MAX_CHUTES
	var tf := sqrt(2.0 * h / GRAVITE)
	var sol_p := Vector3(p.x, p.y - h + 0.04, p.z)
	if sol_p.distance_to(_cam) < PORTEE_PACK_TOIT and rng.randf() < 0.85:
		_eclat_pack(sol_p, 0.8, true, tf)
		# + la couronne blanche « gros pixels » des rochers : l'éclaboussure se lit sur la neige claire
		var pc := sol_p + (_cam - sol_p).normalized() * 0.1
		_mm_r.set_instance_transform(_pr, Transform3D(Basis(), pc))
		_mm_r.set_instance_custom_data(_pr, Color(_t + tf, 0, 0, 0))
		_pr = (_pr + 1) % MAX_ROCHE
	else:
		_mm_s.set_instance_transform(_ps, Transform3D(Basis(), sol_p))
		_mm_s.set_instance_custom_data(_ps, Color(_t + tf, 0, 0, 0))
		_ps = (_ps + 1) % MAX_SOL
	nb_gouttes += 1

## Pluie sur un rocher proche : un point du DESSUS de l'ellipsoïde (60 % central du rayon), avancé de 30 cm vers l'œil ;
## couronne blanche qui rebondit (impact) ou, `reflet`, pixel humide qui scintille.
func _pluie_rocher(reflet: bool) -> void:
	var e: Array = _rochers[rng.randi() % mini(_n_roc_pres, 3)] if _n_roc_pres > 0 else _rochers[_proche(_rochers.size())]
	var r: Vector4 = e[0]
	var pts: PackedVector3Array = _dessus.get(Vector2i(roundi(r.x * 10.0), roundi(r.y * 10.0)), PackedVector3Array())
	var p: Vector3
	if pts.is_empty():
		# sans collision (test, rocher hors physique) : dessus de l'ellipsoïde nominale
		var hy: float = e[1]
		var d := sqrt(rng.randf()) * 0.6 * r.w
		var a := rng.randf() * TAU
		var u := d / maxf(1.06 * r.w, 0.05)
		p = Vector3(r.x + cos(a) * d, r.z - hy + hy * sqrt(maxf(1.0 - u * u, 0.0)) + 0.04, r.y + sin(a) * d)
	else:
		# deux tirages, on garde le point le plus tourné vers l'œil (la face du rocher que le joueur voit)
		var p1 := pts[rng.randi() % pts.size()]
		var p2 := pts[rng.randi() % pts.size()]
		var vc := Vector2(_cam.x - r.x, _cam.z - r.y)
		if Vector2(p2.x - r.x, p2.z - r.y).dot(vc) > Vector2(p1.x - r.x, p1.z - r.y).dot(vc):
			p1 = p2
		p = p1 + Vector3(rng.randf_range(-0.06, 0.06), 0.03, rng.randf_range(-0.06, 0.06))
	p += (_cam - p).normalized() * 0.12
	if reflet:
		_mm_g.set_instance_transform(_pg, Transform3D(Basis(), p))
		_mm_g.set_instance_custom_data(_pg, Color(_t, 0, 0, 0))
		_pg = (_pg + 1) % MAX_REFLETS
		nb_reflets += 1
	else:
		_mm_r.set_instance_transform(_pr, Transform3D(Basis(), p))
		_mm_r.set_instance_custom_data(_pr, Color(_t, 0, 0, 0))
		_pr = (_pr + 1) % MAX_ROCHE
		nb_roches += 1

# ------------------------------------------------------------------------------------------------ émetteurs et flaques

func _maj_emetteurs() -> void:
	_egouts.clear()
	_jets.clear()
	_rochers.clear()
	var cand: Array = []     # [Vector3 centre, float diamètre, float graine, float taille] flaques candidates
	var c2 := Vector2(_cam.x, _cam.z)
	var maisons: Array[Vector2] = []
	for n in get_tree().get_nodes_in_group("egouts_toit"):
		var nd := n as Node3D
		if nd == null or not nd.is_inside_tree() or not nd.has_meta("egouts"):
			continue
		var cm := Vector2(nd.global_position.x, nd.global_position.z)
		if cm.distance_to(c2) > PORTEE_EMETTEURS + 10.0:
			continue
		maisons.append(cm)
		var k := 0
		for e: Array in nd.get_meta("egouts"):
			var a: Vector3 = nd.global_transform * (e[0] as Vector3)
			var b: Vector3 = nd.global_transform * (e[1] as Vector3)
			var sortie: Vector3 = (nd.global_transform.basis * Vector3(0, 0, float(e[2]))).normalized()
			if Vector2((a.x + b.x) * 0.5, (a.z + b.z) * 0.5).distance_to(c2) > PORTEE_EMETTEURS:
				continue
			_egouts.append([a, b])
			var gy: float = float(hauteur.call(a.x, a.z)) if hauteur.is_valid() else a.y - 3.0
			if k == 0:
				_jets.append([a + sortie * 0.05, a.y - gy])   # le coin de la gouttière : jet continu
			k += 1
			for f in [0.15, 0.5, 0.85]:
				var q: Vector3 = a.lerp(b, f) + sortie * 0.5
				cand.append([q, 1.1 + 0.9 * fposmod(q.x * 0.37 + q.z * 0.61, 1.0), fposmod(q.x * 1.7 + q.z * 2.3, 1.0), 0.6 + 0.4 * fposmod(q.x * 0.9, 1.0)])
	if monde != null and monde.has_meta("rochers_pluie"):
		var hys: PackedFloat32Array = monde.get_meta("rochers_pluie_hy", PackedFloat32Array())
		var k := 0
		for r: Vector4 in monde.get_meta("rochers_pluie"):
			if Vector2(r.x, r.y).distance_to(c2) < PORTEE_ROCHES:
				_rochers.append([r, hys[k] if k < hys.size() else r.w * 0.6])
			k += 1
	_maj_rigoles(maisons)
	var c3 := _cam
	_egouts.sort_custom(func(a: Array, b: Array) -> bool:
		return ((a[0] as Vector3) + (a[1] as Vector3)).distance_squared_to(c3 * 2.0) < ((b[0] as Vector3) + (b[1] as Vector3)).distance_squared_to(c3 * 2.0))
	_jets.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Vector3).distance_squared_to(c3) < (b[0] as Vector3).distance_squared_to(c3))
	_rochers.sort_custom(func(a: Array, b: Array) -> bool:
		return Vector2((a[0] as Vector4).x - c3.x, (a[0] as Vector4).y - c3.z).length_squared() < Vector2((b[0] as Vector4).x - c3.x, (b[0] as Vector4).y - c3.z).length_squared())
	if _rochers.size() > 6:
		_rochers.resize(6)
	_maj_dessus()
	_n_roc_pres = 0
	for e: Array in _rochers:
		var r4: Vector4 = e[0]
		if Vector2(r4.x - c3.x, r4.y - c3.z).length() < 8.0:
			_n_roc_pres += 1
	_maj_fentes()
	# flaques semées sur une grille de 7 m autour du joueur (déterministes : elles ne bougent pas d'une seconde à l'autre)
	var gx0 := floori(_cam.x / 7.0)
	var gz0 := floori(_cam.z / 7.0)
	for ix in range(gx0 - 3, gx0 + 4):
		for iz in range(gz0 - 3, gz0 + 4):
			var h := fposmod(sin(float(ix) * 12.9898 + float(iz) * 78.233) * 43758.5453, 1.0)
			if h > 0.42:
				continue
			var x := (float(ix) + fposmod(h * 7.3, 1.0)) * 7.0
			var z := (float(iz) + fposmod(h * 13.7, 1.0)) * 7.0
			var dedans := false
			for cm: Vector2 in maisons:
				if cm.distance_to(Vector2(x, z)) < 7.0:
					dedans = true
					break
			if dedans:
				continue
			cand.append([Vector3(x, 0.0, z), 1.0 + 1.6 * fposmod(h * 5.1, 1.0), fposmod(h * 31.0, 1.0), 0.5 + 0.5 * fposmod(h * 17.0, 1.0)])
	_poser_flaques(cand)

func _poser_flaques(cand: Array) -> void:
	cand.sort_custom(func(a: Array, b: Array) -> bool:
		return Vector2((a[0] as Vector3).x - _cam.x, (a[0] as Vector3).z - _cam.z).length_squared() < Vector2((b[0] as Vector3).x - _cam.x, (b[0] as Vector3).z - _cam.z).length_squared())
	var n := 0
	_flaques_pos.clear()
	for c: Array in cand:
		if n >= MAX_FLAQUES:
			break
		var p: Vector3 = c[0]
		if Vector2(p.x - _cam.x, p.z - _cam.z).length() > 26.0 or not hauteur.is_valid():
			continue
		var y: float = hauteur.call(p.x, p.z)
		if niveau_eau.is_valid() and not is_nan(float(niveau_eau.call(p.x, p.z))):
			continue
		# sol plat seulement : écart de hauteur sur 0,7 m
		var dh := absf(float(hauteur.call(p.x + 0.7, p.z)) - y) + absf(float(hauteur.call(p.x, p.z + 0.7)) - y)
		if dh > 0.16:
			continue
		_mm_f.set_instance_transform(n, Transform3D(Basis(), Vector3(p.x, y + 0.05, p.z)))
		_flaques_pos.append(Vector3(p.x, y + 0.05, p.z))
		_mm_f.set_instance_custom_data(n, Color(0, c[1], c[2], c[3]))
		n += 1
	for i in range(n, MAX_FLAQUES):
		_mm_f.set_instance_transform(i, Transform3D(Basis(), Vector3(0, -1000, 0)))
	nb_flaques = n

## Rigoles : grille de 2,5 m autour de la caméra ; une case sur trois (hachage fixe : les rigoles ne bougent pas) qui est en PENTE (> 9 %), hors eau et hors maisons,
## donne un trajet de 1,4 à 2,2 m le long de la plus grande pente, posé 4 cm au-dessus du sol (le bout suit la vraie hauteur).
func _maj_rigoles(maisons: Array[Vector2]) -> void:
	_rigoles.clear()
	if not hauteur.is_valid():
		return
	var pas := 2.5
	var gx0 := floori(_cam.x / pas)
	var gz0 := floori(_cam.z / pas)
	var n := int(ceil(PORTEE_RIGOLES / pas))
	for ix in range(gx0 - n, gx0 + n + 1):
		for iz in range(gz0 - n, gz0 + n + 1):
			var hh := fposmod(sin(float(ix) * 39.346 + float(iz) * 11.135) * 24634.6345, 1.0)
			if hh > 0.34:
				continue
			var x := (float(ix) + fposmod(hh * 9.1, 1.0)) * pas
			var z := (float(iz) + fposmod(hh * 5.7, 1.0)) * pas
			if Vector2(x - _cam.x, z - _cam.z).length() > PORTEE_RIGOLES:
				continue
			var dedans := false
			for cm: Vector2 in maisons:
				if cm.distance_to(Vector2(x, z)) < 6.0:
					dedans = true
					break
			if dedans:
				continue
			var y: float = hauteur.call(x, z)
			var gxv := (float(hauteur.call(x + 0.4, z)) - float(hauteur.call(x - 0.4, z))) / 0.8
			var gzv := (float(hauteur.call(x, z + 0.4)) - float(hauteur.call(x, z - 0.4))) / 0.8
			var g := Vector2(gxv, gzv)
			if g.length() < 0.09 or g.length() > 1.4:
				continue
			if niveau_eau.is_valid() and not is_nan(float(niveau_eau.call(x, z))):
				continue
			var d := -g.normalized() * lerpf(1.4, 2.2, fposmod(hh * 3.3, 1.0))
			var fin := Vector3(x + d.x, 0, z + d.y)
			fin.y = float(hauteur.call(fin.x, fin.z)) + 0.04
			var dep := Vector3(x, y + 0.04, z)
			_rigoles.append([dep, fin - dep, hh])
			if _rigoles.size() >= MAX_RIGOLES:
				break
		if _rigoles.size() >= MAX_RIGOLES:
			break
	_poser_rigoles()

## Ruisselets : une instance FIXE par trajet (graine tirée du hachage de la case : même ruisselet, mêmes reflets d'une seconde à l'autre).
func _poser_rigoles() -> void:
	var n := 0
	for rg: Array in _rigoles:
		var tr: Vector3 = rg[1]
		_mm_rg.set_instance_transform(n, Transform3D(Basis(tr, Vector3.UP, Vector3.BACK), rg[0]))
		var g := float(rg[2]) if rg.size() > 2 else 0.5
		_mm_rg.set_instance_custom_data(n, Color(fposmod(g * 7.77, 1.0), 2.5 + 2.5 * fposmod(g * 3.1, 1.0), 0, 0))
		n += 1
	for i in range(n, MAX_RIGOLES):
		_mm_rg.set_instance_transform(i, Transform3D(Basis(), Vector3(0, -1000, 0)))
	nb_rigoles = n

## Points d'égout du rideau : sur les égouts à moins de PORTEE_TOITS, un point tous les PAS_FENTE (positions fixes le long de l'égout),
## fréquence propre tirée du hachage de la position (le rideau garde son rythme quand la liste est refaite).
func _maj_fentes() -> void:
	var anc := {}
	for i in _fentes.size():
		anc[Vector3i(roundi(_fentes[i].x * 10.0), roundi(_fentes[i].y * 10.0), roundi(_fentes[i].z * 10.0))] = _fentes_acc[i]
	_fentes = PackedVector3Array()
	_fentes_h = PackedFloat32Array()
	_fentes_f = PackedFloat32Array()
	_fentes_acc = PackedFloat32Array()
	var c2 := Vector2(_cam.x, _cam.z)
	for e: Array in _egouts:
		var a: Vector3 = e[0]
		var b: Vector3 = e[1]
		var L := a.distance_to(b)
		var n := maxi(int(L / PAS_FENTE), 1)
		for k in n:
			if _fentes.size() >= MAX_FENTES:
				return
			var p := a.lerp(b, (float(k) + 0.5) / float(n))
			if Vector2(p.x, p.z).distance_to(c2) > PORTEE_TOITS:
				continue
			var sol_y: float = float(hauteur.call(p.x, p.z)) if hauteur.is_valid() else p.y - 3.0
			var hsh := fposmod(sin(p.x * 12.9898 + p.z * 78.233) * 43758.5453, 1.0)
			_fentes.append(p)
			_fentes_h.append(p.y - sol_y)
			_fentes_f.append(2.2 + 0.9 * hsh)
			var cle := Vector3i(roundi(p.x * 10.0), roundi(p.y * 10.0), roundi(p.z * 10.0))
			_fentes_acc.append(float(anc[cle]) if anc.has(cle) else fposmod(hsh * 7.31, 1.0))

## Dessus réel des rochers proches : 24 rayons verticaux sur tout le rayon sur la collision convexe du rocher, une fois par rocher
## (le maillage est une sphère bosselée de ±45 % : l'ellipsoïde nominale met la moitié des impacts dans la roche ou en l'air).
func _maj_dessus() -> void:
	if not is_inside_tree():
		return
	var w := get_world_3d()
	if w == null:
		return
	var sp := w.direct_space_state
	if sp == null:
		return
	for e: Array in _rochers:
		var r: Vector4 = e[0]
		var cle := Vector2i(roundi(r.x * 10.0), roundi(r.y * 10.0))
		if _dessus.has(cle):
			continue
		var pts := PackedVector3Array()
		var sol: float = float(hauteur.call(r.x, r.y)) if hauteur.is_valid() else r.z - 1.0
		for k in 24:
			var d := sqrt((float(k) + 0.5) / 24.0) * 1.0 * r.w
			var a := float(k) * 2.39996
			var x := r.x + cos(a) * d
			var z := r.y + sin(a) * d
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, r.z + 1.5, z), Vector3(x, sol - 0.2, z))
			var hit := sp.intersect_ray(q)
			if not hit.is_empty() and (hit.position as Vector3).y > sol + 0.15 and (hit.normal as Vector3).y > 0.3:
				pts.append(hit.position)
		_dessus[cle] = pts
	if _dessus.size() > 64:
		_dessus.clear()
