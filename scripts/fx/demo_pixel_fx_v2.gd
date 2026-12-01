extends "res://scripts/magie/galerie_magie.gd"
## Démo PixelFX v2 (scenes/demo_pixel_fx_v2.tscn) : la galerie de la magie (vue FPS, VRAIE main du héros, draugrs figés) avec, par école,
## le tir du joueur sur un ennemi lointain, un sort ennemi qui arrive sur le joueur et le statut sur les ennemis. Les MÊMES plans servent
## à l'AVANT (sans --pixelfx : effets du jeu seuls) et à l'APRÈS (--pixelfx : branchement réel de PixelFxLoin dans EffetsMagie).
##   godot --path . res://scenes/demo_pixel_fx_v2.tscn -- --lieu=crypte|dehors --cible=15 [--pixelfx] [--captures=<dossier> --instants=1.0,2.3,3.1]
##   Vidéo : --write-movie f.avi --fixed-fps 30 --resolution 1280x720 -- --lieu=dehors --cible=15 [--pixelfx]
## --neige=jeu|pixelfx : chute de neige (dehors) ; --eau : voir scripts/fx/pixel_fx_eau.gd (scène demo_eau).

const PLANS_V2 := [
	["v2_feu", 3.4, 1.0], ["v2_glace", 3.4, 1.0], ["v2_electricite", 3.4, 1.0], ["v2_neige", 3.0, 2.0], ["v2_eau", 3.6, 2.0],
	["v3_zones", 4.4, 1.0], ["v3_reactions", 3.4, 1.0], ["v3_planche", 3.0, 1.0],
	["v3_soin", 3.6, 1.0], ["v3_gel", 3.6, 1.0], ["v3_enchant", 3.6, 1.0],
	# v4 (fx/magie_v4) : AVANT = --sans-v4, APRES = défaut
	["v4_zone_foudre", 4.2, 1.8], ["v4_corps_foudre", 4.2, 1.3], ["v4_tenebres", 5.2, 2.6], ["v4_cometes", 4.2, 1.6],
]
const FORME := {"feu": "boule", "glace": "lance", "electricite": "eclat"}
const STATUT := {"feu": "brulure", "glace": "gel", "electricite": "choc"}

var _ecole_v2 := ""

func _ready() -> void:
	super._ready()
	if _arg("fps") != "":   # mesure : ni plafond d'images (options du jeu) ni synchro verticale
		Engine.max_fps = 0
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var filtre := _arg("plans")
	_plans.clear()
	for p in PLANS_V2:
		if filtre == "" or filtre.split(",").has(p[0]):
			_plans.append(p)
	PixelFx.prechauffer()
	if _arg("nuit") != "" and lieu == "dehors":
		_nuit_dehors()
	# marqueur de tir ennemi : à hauteur de poitrine du draugr du milieu (le sort ne part pas de ses pieds)
	_source_ennemie = Node3D.new()
	add_child(_source_ennemie)
	_source_ennemie.global_position = cibles[1].global_position + Vector3(0, 1.4, 0)

var _source_ennemie: Node3D
var _neige_n: Node
var _eau_demo: Node3D
var _pixel_eau: PixelFxEau
var _corps: Array = []

## Dehors de NUIT : même décor, lumière du soleil coupée, ciel et ambiance sombres bleutés (lune froide).
func _nuit_dehors() -> void:
	for n in get_children():
		if n is DirectionalLight3D:
			n.light_energy = 0.12
			n.light_color = Color(0.55, 0.65, 1.0)
		if n is WorldEnvironment:
			var env: Environment = n.environment
			env.background_color = Color(0.02, 0.03, 0.07)
			env.ambient_light_color = Color(0.16, 0.2, 0.34)
			env.ambient_light_energy = 0.35
			env.fog_light_color = env.background_color
			env.fog_density = 0.03
			env.glow_enabled = false

# ---- FPS (--fps) : temps d'image réels de toute la suite (hors 1 s de chauffe), moyenne et 1 % pires, imprimés à la fin
var _dts: Array = []
var _chauffe := 1.0

func _process(dt: float) -> void:
	if _arg("fps") != "":
		if _chauffe > 0.0:
			_chauffe -= dt
		else:
			_dts.append(dt)
	super._process(dt)

func _terminer() -> void:
	if _arg("fps") != "" and not _dts.is_empty():
		var tri := _dts.duplicate()
		tri.sort()
		var somme := 0.0
		for d in tri:
			somme += float(d)
		var pires := tri.slice(int(tri.size() * 0.99))
		var sp := 0.0
		for d in pires:
			sp += float(d)
		print("FPS_RESULTAT mode=%s lieu=%s images=%d moyenne=%.1f ips p1_bas=%.1f ips mediane=%.1f ips" % [
			"pixelfx" if PixelFxLoin.actif() else "jeu", lieu, tri.size(), tri.size() / somme, pires.size() / maxf(sp, 0.0001), 1.0 / maxf(float(tri[tri.size() / 2]), 0.0001)])
	super._terminer()

func _mode_txt() -> String:
	return "APRES  " if PixelFxLoin.actif() else "AVANT  "

func _plan_neige() -> void:
	_texte.text = _mode_txt() + "chute de neige (" + ("flocons PixelFX" if PixelFxLoin.neige() else "neige du jeu") + ")"
	_neige_n = PixelFxNeige.creer(7) if PixelFxLoin.neige() else Neige.creer(7)
	add_child(_neige_n)
	_neige_n.position = Vector3(0, 8, -6)

func _plan_eau() -> void:
	_texte.text = _mode_txt() + "eau : clapotis et chute d'objets"
	var niveau := 0.12
	_eau_demo = Node3D.new()
	add_child(_eau_demo)
	var zone := Rect2(-26.0, -40.0, 52.0, 35.0)   # x -26..26, z -40..-5
	var eau := Eau.creer(&"lac", zone, niveau, func(_x: float, _z: float) -> float: return -3.0, {"variante": Eau.Variante.LIQUIDE})
	_eau_demo.add_child(eau)
	var cand := PackedVector3Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 80:
		cand.append(Vector3(rng.randf_range(-24.0, 24.0), niveau, rng.randf_range(-38.0, -7.0)))
	_pixel_eau = PixelFxEau.creer(self, func(x: float, z: float) -> float:
		return niveau if zone.has_point(Vector2(x, z)) else NAN, cand)
	# deux objets qui tombent dans l'eau : un rocher (0,3 s) et un tonneau (1,6 s)
	for k in [[0.3, Vector3(-1.8, 5.0, -6.5), 0.35], [1.6, Vector3(2.4, 5.0, -9.5), 0.5], [2.6, Vector3(-4.0, 5.0, -14.0), 0.4]]:
		get_tree().create_timer(float(k[0])).timeout.connect(func() -> void:
			var rb := RigidBody3D.new()
			var cs := CollisionShape3D.new()
			var sh := SphereShape3D.new()
			sh.radius = float(k[2])
			cs.shape = sh
			rb.add_child(cs)
			var mi := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = float(k[2])
			sm.height = float(k[2]) * 2.0
			mi.mesh = sm
			rb.add_child(mi)
			rb.add_to_group("telekinesable")
			rb.collision_layer = 0
			rb.collision_mask = 0
			add_child(rb)
			rb.global_position = k[1]
			_corps.append(rb))

## --planche=nom[,nom2] --dist=7 --plat : joue la planche seule à `dist` m devant la caméra (mise au point, lisibilité jour/nuit/crypte).
func _plan_planche() -> void:
	_texte.text = _mode_txt() + "planche " + _arg("planche")
	var d := float(_arg("dist", "7"))
	var cam: Vector3 = joueur.camera.global_position
	var devant: Vector3 = -joueur.camera.global_basis.z
	devant.y = 0.0
	devant = devant.normalized()
	var noms := _arg("planche").split(",")
	for i in noms.size():
		var lat: Vector3 = devant.cross(Vector3.UP) * (float(i) - (noms.size() - 1) * 0.5) * float(_arg("ecart", "3"))
		var p := Vector3(cam.x, float(_arg("haut", "0")), cam.z) + devant * d + lat
		var e := float(_arg("echelle", "1"))
		if _arg("plat") != "":
			PixelFxPlat.jouer(noms[i], p + Vector3(0, 0.03, 0), {"boucle": true, "ecrasement": 0.26, "echelle": e})
		else:
			PixelFx.jouer(noms[i], p, {"boucle": true, "echelle": e, "fondu_oeil": false})

## Zones des sorts (feu, glace, électricité, soin) et réactions, posées au pied des trois ennemis puis entre eux.
func _plan_zones() -> void:
	_texte.text = _mode_txt() + "zones : feu, glace, électricité, soin"
	var pos: Array = []
	for c in cibles:
		pos.append(Vector3(c.global_position.x, 0.0, c.global_position.z))
	var suite := [[0.2, "feu", pos[0], 2.2], [1.0, "glace", pos[2], 2.2], [1.8, "electricite", pos[1], 2.4], [2.8, "soin", pos[1] + Vector3(0, 0, 2.0), 1.8]]
	for k in suite:
		get_tree().create_timer(float(k[0])).timeout.connect(func() -> void:
			EffetsMagie.zone(String(k[1]), k[2], float(k[3]), 2.4))

func _plan_reactions() -> void:
	_texte.text = _mode_txt() + "réactions : vapeur, décharge, décharge incendiaire"
	var pos: Array = []
	for c in cibles:
		pos.append(Vector3(c.global_position.x, 0.0, c.global_position.z))
	var suite := [[0.2, "vapeur", pos[0]], [1.0, "decharge", pos[1]], [1.8, "decharge_incendiaire", pos[2]]]
	for k in suite:
		get_tree().create_timer(float(k[0])).timeout.connect(func() -> void:
			EffetsMagie.reaction(String(k[1]), k[2], 2.0))

## Soin : zones et impacts de soin autour des ennemis (lisibilité jour / nuit / crypte).
func _plan_soin() -> void:
	_texte.text = _mode_txt() + "soin : zone et impact"
	var pos: Array = []
	for c in cibles:
		pos.append(Vector3(c.global_position.x, 0.0, c.global_position.z))
	for k in [[0.2, pos[1], 2.4], [1.2, pos[0], 1.8], [1.6, pos[2], 1.8]]:
		get_tree().create_timer(float(k[0])).timeout.connect(func() -> void:
			EffetsMagie.zone("soin", k[1], float(k[2]), 2.0)
			EffetsMagie.impact("soin", k[1] + Vector3(0, 1.0, 0), Vector3.UP, 1.0))

## Statut « gel » sur les trois ennemis (tourbillon de givre).
func _plan_gel() -> void:
	_texte.text = _mode_txt() + "statut gel : tourbillon de givre"
	for c in cibles:
		EffetsMagie.statut_cible(c, "gel", 3.2)

var _armes: Array = []

## Enchantement d'arme sur un autre porteur : une lame posée dans la main de chaque ennemi, feu / glace / électricité.
func _plan_enchant() -> void:
	_texte.text = _mode_txt() + "enchantement d'arme (feu, glace, électricité) vu d'un autre porteur"
	var ecoles := ["feu", "glace", "electricite"]
	for i in cibles.size():
		var arme := Node3D.new()
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.07, 0.95, 0.02)
		mi.mesh = bm
		mi.position = Vector3(0, 0.35, 0)
		arme.add_child(mi)
		cibles[i].add_child(arme)
		arme.position = Vector3(0.45, 1.15, 0.25)
		arme.rotation_degrees = Vector3(0, 0, -20)
		_armes.append(arme)
		EffetsMagie.enchant_arme(arme, ecoles[i], true)

func _pos_sol(i: int) -> Vector3:
	return Vector3(cibles[i].global_position.x, 0.0, cibles[i].global_position.z)

func _apres(t: float, f: Callable) -> void:
	get_tree().create_timer(t).timeout.connect(f)

func _debut_v4(nom: String) -> void:
	_texte.text = ("APRES  " if PixelFxV4.actif() else "AVANT  ") + nom.trim_prefix("v4_")
	match nom:
		"v4_zone_foudre":
			_apres(0.2, func() -> void: EffetsMagie.zone("electricite", _pos_sol(1) + Vector3(0, 0, 0.8), 3.2, 2.6))
		"v4_corps_foudre":
			# éclair direct sur l'ennemi du milieu, puis chaîne d'éclairs sur les trois
			_apres(0.1, func() -> void:
				EffetsMagie.aura_main(paume_g, "electricite", 1.0)
				_tirer("electricite", "eclat", _vise(1), 0.7))
			_apres(1.0, func() -> void: EffetsMagie.aura_main(paume_g, "electricite", 0.0))
			_apres(1.9, func() -> void:
				var pts: Array[Vector3] = [paume_g.global_position, _vise(0), _vise(1), _vise(2)]
				EffetsMagie.chaine("electricite", pts)
				for i in 3:
					EffetsMagie.impact("electricite", pts[i + 1], Vector3(0, 0, 1), 0.8))
		"v4_tenebres":
			_apres(1.5, func() -> void:
				EffetsMagie.impact("tenebres", _vise(0), Vector3(0, 0, 1), 1.0)
				EffetsMagie.statut_cible(cibles[0], "corruption", 2.6)
				EffetsMagie.statut_cible(cibles[2], "corruption", 2.6))
			_apres(2.3, func() -> void: EffetsMagie.zone("tenebres", _pos_sol(1), 2.6, 2.4))
			_apres(3.6, func() -> void: EffetsMagie.reaction("flammes_obscures", _pos_sol(0), 2.0))
			_apres(3.8, func() -> void: EffetsMagie.reaction("cristaux_corrompus", _pos_sol(2), 2.0))
			_apres(4.1, func() -> void: EffetsMagie.reaction("arcs_violets", _pos_sol(1), 2.0))
		"v4_cometes":
			_apres(0.2, func() -> void: EffetsMagie.zone("tenebres", _pos_sol(1) + Vector3(0, 0, 0.5), 3.4, 3.0))

func _debut(nom: String) -> void:
	if nom.begins_with("v4_"):
		_debut_v4(nom)
		return
	if nom == "v3_soin":
		_plan_soin()
		return
	if nom == "v3_gel":
		_plan_gel()
		return
	if nom == "v3_enchant":
		_plan_enchant()
		return
	if nom == "v3_zones":
		_plan_zones()
		return
	if nom == "v3_reactions":
		_plan_reactions()
		return
	if nom == "v3_planche":
		_plan_planche()
		return
	if nom == "v2_neige":
		_plan_neige()
		return
	if nom == "v2_eau":
		_plan_eau()
		return
	if nom.begins_with("v2_"):
		_ecole_v2 = nom.trim_prefix("v2_")
		var e := _ecole_v2
		_texte.text = ("APRES  " if PixelFxLoin.actif() else "AVANT  ") + e + " : tir, sort ennemi, statut"
		# 0,1 s : tir du joueur sur l'ennemi du milieu ; 1,7 s : sort de l'ennemi sur le joueur ; statut sur les deux ennemis des côtés
		get_tree().create_timer(0.1).timeout.connect(func() -> void:
			EffetsMagie.aura_main(paume_g, e, 1.0)
			_tirer(e, FORME[e], _vise(1), 0.8))
		get_tree().create_timer(0.9).timeout.connect(func() -> void:
			EffetsMagie.aura_main(paume_g, e, 0.0)
			EffetsMagie.statut_cible(cibles[0], STATUT[e], 2.4)
			EffetsMagie.statut_cible(cibles[2], STATUT[e], 2.4))
		get_tree().create_timer(1.7).timeout.connect(func() -> void:
			var cam: Vector3 = joueur.camera.global_position
			var dir: Vector3 = (cam - cibles[1].global_position).normalized()
			_tirer(e, FORME[e], cam - dir * 2.5 + Vector3(0.0, -0.1, 0.0), 0.95, _source_ennemie))
		return
	super._debut(nom)

func _fin(nom: String) -> void:
	if nom.begins_with("v4_"):
		for c in cibles:
			EffetsMagie.statut_cible(c, "corruption", 0.0)
		EffetsMagie.rayon_noir(paume_g, Vector3.ZERO, Vector3.FORWARD, Vector3.UP, false, null, 0.3, 1.0, false)
		PixelFx.tout_arreter()
		EffetsMagie.tout_arreter()
		return
	var sol := EffetsSol.obtenir()   # les blocs de glace de l'impact précédent ne doivent pas masquer le plan suivant
	if sol != null:
		sol.reinitialiser()
	if nom == "v3_soin" or nom == "v3_gel" or nom == "v3_enchant":
		for a in _armes:
			if is_instance_valid(a):
				EffetsMagie.enchant_arme(a, "feu", false)
				EffetsMagie.enchant_arme(a, "glace", false)
				EffetsMagie.enchant_arme(a, "electricite", false)
				a.queue_free()
		_armes.clear()
		for c in cibles:
			EffetsMagie.statut_cible(c, "gel", 0.0)
		PixelFx.tout_arreter()
		EffetsMagie.tout_arreter()
		return
	if nom == "v3_planche" or nom == "v3_zones" or nom == "v3_reactions":
		PixelFx.tout_arreter()
		EffetsMagie.tout_arreter()
		return
	if nom == "v2_neige" or nom == "v2_eau":
		for n in [_neige_n, _eau_demo, _pixel_eau]:
			if is_instance_valid(n):
				n.queue_free()
		for c in _corps:
			if is_instance_valid(c):
				c.queue_free()
		_corps.clear()
		PixelFx.tout_arreter()
		return
	if nom.begins_with("v2_"):
		for c in cibles:
			for s in ["brulure", "gel", "choc"]:
				EffetsMagie.statut_cible(c, s, 0.0)
		EffetsMagie.aura_main(paume_g, _ecole_v2, 0.0)
		PixelFx.tout_arreter()
		return
	super._fin(nom)

func _pendant(nom: String, t: float) -> void:
	if nom == "v4_tenebres" and t > 0.15 and t < 1.35:
		var dep: Vector3 = paume_g.global_position
		EffetsMagie.rayon_noir(paume_g, dep, _vise(1), Vector3(0, 0, 1), false, cibles[1], 0.3, 1.0, true)
		return
	if nom == "v4_tenebres" and t >= 1.35 and t < 1.45:
		EffetsMagie.rayon_noir(paume_g, paume_g.global_position, _vise(1), Vector3(0, 0, 1), false, cibles[1], 0.3, 1.0, false)
		return
	if nom.begins_with("v2_") or nom.begins_with("v4_"):
		return
	super._pendant(nom, t)
