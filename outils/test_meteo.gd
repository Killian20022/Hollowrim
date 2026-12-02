extends SceneTree
## Test sans fenêtre de la météo (scripts/meteo/meteo.gd, fx/meteo) :
##   godot --headless --fixed-fps 60 --path . --script res://outils/test_meteo.gd -- --pixelfx
## États et climats, transitions douces (pas maximal par image), pluie/neige selon la zone (vallée / montagne), abri (sous terre), tirage pondéré,
## éclairs + tonnerre, réseau hôte -> invité (instantané `exporter` / `importer` + éclair identique), pluie sur l'eau (PixelFxEau.pluie).

class FauxMonde extends Node3D:
	var cycle: Node
	var joueur: CharacterBody3D
	var neige: GPUParticles3D
	var post: ShaderMaterial
	var meteo: Meteo
	var _sous_terre_actif := false
	var village = null
	var pente := 0.0
	func hauteur(x: float, _z: float) -> float:
		return x * pente

var echecs := 0
var racine: Node3D

func ok(cond: bool, msg: String) -> void:
	print(("OK     " if cond else "ECHEC  ") + msg)
	if not cond:
		echecs += 1

func _init() -> void:
	_lancer.call_deferred()

func _frames(n: int) -> void:
	for k in n:
		await process_frame

func _faux_monde(nom: String) -> FauxMonde:
	var m := FauxMonde.new()
	m.name = nom
	racine.add_child(m)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var lum := DirectionalLight3D.new()
	m.add_child(lum)
	var ciel := ShaderMaterial.new()
	ciel.shader = load("res://shaders/ciel_nuit.gdshader")
	m.post = ShaderMaterial.new()
	m.post.shader = load("res://shaders/ps1_post.gdshader")
	m.cycle = Node.new()
	m.cycle.set_script(load("res://scripts/cycle.gd"))
	m.cycle.env = env
	m.cycle.lumiere = lum
	m.cycle.ciel = ciel
	m.cycle.heure = 12.0
	m.add_child(m.cycle)
	m.joueur = CharacterBody3D.new()
	var cam := Camera3D.new()
	cam.name = "Camera"
	m.joueur.add_child(cam)
	m.joueur.set("camera", null)
	m.add_child(m.joueur)
	cam.current = true
	m.joueur.set_meta("cam", cam)
	m.neige = PixelFxNeige.creer(1)
	m.add_child(m.neige)
	return m

func _meteo(m: FauxMonde, etat: String, hote := true) -> Meteo:
	var me := Meteo.new()
	me.monde = m
	me.dynamique = false
	me.etat = etat
	me.etat_cible = etat
	me.invite_force = not hote
	me.process_priority = 50
	m.meteo = me
	m.add_child(me)
	return me

func _lancer() -> void:
	racine = Node3D.new()
	root.add_child(racine)
	current_scene = racine
	await _frames(2)
	# ---- tables
	for e: String in Meteo.ORDRE:
		ok(Meteo.ETATS.has(e) and Meteo.INTENSITE.has(e), "état %s : paramètres + intensité" % e)
		for c: String in Meteo.CLIMATS:
			ok(Meteo.CLIMATS[c]["poids"].has(e), "climat %s : poids de %s" % [c, e])
	# ---- monde 1 : vallée (hauteur négative), transitions et climats
	var m := _faux_monde("M1")
	m.pente = 0.0
	var me := _meteo(m, "clair")
	me.forcer("clair", true)
	await _frames(3)
	m.joueur.global_position = Vector3(-4, 0, 0)
	m.pente = -0.3   # x = -4 -> h = +1,2 ; on règle plus bas pour la vallée
	var c_val := me.climat_en(-30.0, 0.0)   # h = +9
	m.pente = 0.0
	var h_val := 0.0
	me.hauteur = func(x: float, _z: float) -> float: return x   # h = x : -3 vallée, 6 plaine, 20 montagne
	var c_v := me.climat_en(-3.0, 0.0)
	var c_p := me.climat_en(4.5, 0.0)
	var c_m := me.climat_en(20.0, 0.0)
	ok(float(c_v["froid"]) < 0.2 and float(c_m["froid"]) > 0.9, "climats par altitude : vallée froid %.2f, plaine %.2f, montagne %.2f" % [c_v["froid"], c_p["froid"], c_m["froid"]])
	ok(float(c_v["poids"]["averse"]) > float(c_m["poids"]["averse"]) and float(c_m["poids"]["blizzard"]) > float(c_v["poids"]["blizzard"]), "vallée plus pluvieuse, montagne plus neigeuse")
	me.declarer_zone(Vector2(100, 100), 40.0, "foret")
	var c_f := me.climat_en(100.0, 100.0)
	var c_bord := me.climat_en(100.0 + 35.0, 100.0)
	ok(absf(float(c_f["froid"]) - float(Meteo.CLIMATS["foret"]["froid"])) < 0.01 and float(c_bord["froid"]) > float(c_f["froid"]), "zone déclarée (forêt) prioritaire, fondu au bord (%.2f -> %.2f)" % [c_f["froid"], c_bord["froid"]])
	# transition douce : clair -> blizzard en 14 s
	m.joueur.global_position = Vector3(20.0, 0, 0)   # montagne
	me.climat = me.climat_en(20.0, 0.0)
	me._t_abri = 0.0
	me.forcer("blizzard")
	var prec := 0.0
	var max_pas := 0.0
	var monotone := true
	var t14 := 0.0
	for i in 60 * 16:
		await process_frame
		var v := float(me.cur["neige"])
		max_pas = maxf(max_pas, v - prec)
		monotone = monotone and v >= prec - 0.00001
		prec = v
		if i == 60 * 7 - 1:
			t14 = v
	ok(monotone and max_pas < 1.0 / 14.0 / 60.0 * 1.05, "transition clair -> blizzard monotone, pas max %.5f/image (limite %.5f)" % [max_pas, 1.0 / 14.0 / 60.0])
	ok(absf(t14 - 0.5) < 0.04, "à mi-parcours (7 s) neige = %.2f (~0,5)" % t14)
	ok(float(me.cur["neige"]) > 0.999 and me.vent > 0.9 and float(m.cycle.tempete) > 0.85, "blizzard atteint : neige %.2f, vent %.2f, brume (cycle.tempete) %.2f" % [me.cur["neige"], me.vent, m.cycle.tempete])
	ok(me.neige_amt > 0.8 and me.pluie_amt < 0.05, "montagne : le blizzard est de la NEIGE (neige %.2f, pluie %.2f)" % [me.neige_amt, me.pluie_amt])
	ok(m.neige.emitting and m.neige.amount_ratio > 0.8, "flocons : émission %s, part visible %.2f" % [m.neige.emitting, m.neige.amount_ratio])
	# même état en vallée : de la pluie
	m.joueur.global_position = Vector3(-3.0, 0, 0)
	me._t_abri = 0.0
	for i in 140:
		await process_frame
	ok(me.pluie_amt > 0.5 and me.neige_amt < 0.15, "vallée : le blizzard devient PLUIE (pluie %.2f, neige %.2f)" % [me.pluie_amt, me.neige_amt])
	ok(me.pluie_fx.gouttes.emitting and me.pluie_fx.gouttes.amount_ratio > 0.5, "gouttes émises (part %.2f)" % me.pluie_fx.gouttes.amount_ratio)
	# ---- abri : sous terre -> plus rien
	m._sous_terre_actif = true
	me._t_abri = 0.0
	for i in 150:
		await process_frame
	ok(me.neige_amt < 0.01 and me.pluie_amt < 0.01, "sous terre : aucune précipitation (neige %.3f, pluie %.3f)" % [me.neige_amt, me.pluie_amt])
	ok(not me.pluie_fx.gouttes.emitting and not me.pluie_fx.visible, "sous terre : gouttes éteintes et couche masquée")
	m._sous_terre_actif = false
	me._t_abri = 0.0
	for i in 150:
		await process_frame
	ok(me.pluie_amt > 0.5, "retour dehors : la pluie revient (%.2f)" % me.pluie_amt)
	# ---- tirage pondéré
	var compte := {}
	me.climat = me.climat_en(30.0, 0.0)   # montagne pure (h = 30 ; à 20 le mélange avec la plaine donnait ~4 % d’averses)
	me.etat_cible = "clair"
	for i in 3000:
		var e := me.tirer_etat()
		compte[e] = int(compte.get(e, 0)) + 1
	ok(int(compte.get("averse", 0)) == 0 and int(compte.get("blizzard", 0)) > 3 * int(compte.get("orage", 0)), "montagne : jamais d'averse, blizzard >> orage %s" % [compte])
	compte.clear()
	me.climat = me.climat_en(-3.0, 0.0)   # vallée
	for i in 3000:
		var e2 := me.tirer_etat()
		compte[e2] = int(compte.get(e2, 0)) + 1
	ok(int(compte.get("blizzard", 0)) == 0 and int(compte.get("averse", 0)) > int(compte.get("neige_forte", 0)) and not compte.has("clair"), "vallée : jamais de blizzard, averse > neige forte, l'état courant exclu %s" % [compte])
	# ---- changements automatiques
	me.dynamique = true
	me.climat = me.climat_en(4.5, 0.0)
	me.forcer("clair", true)
	me.duree_etat = 1.0
	var vus := {}
	for i in 60 * 8:
		await process_frame
		vus[me.etat_cible] = true
		me.duree_etat = 1.0
	ok(vus.size() >= 3, "dynamique : au moins 3 états différents en 8 s (durée raccourcie) : %s" % [vus.keys()])
	me.dynamique = false
	# ---- éclairs, tonnerre
	me.climat = me.climat_en(4.5, 0.0)
	me.forcer("orage", true)
	me._eclair_t = 0.5
	var flash_max := 0.0
	var n0 := me.eclairs
	for i in 60 * 14:
		await process_frame
		flash_max = maxf(flash_max, me.flash)
	ok(me.eclairs - n0 >= 2, "orage : %d éclairs en 14 s" % (me.eclairs - n0))
	ok(flash_max > 0.5, "flash du ciel (max %.2f)" % flash_max)
	ok(me.tonnerres >= 1, "tonnerre décalé : %d" % me.tonnerres)
	me.forcer("clair", true)
	me._eclair_t = 0.0
	n0 = me.eclairs
	for i in 60 * 5:
		await process_frame
	ok(me.eclairs == n0, "pas d'éclair hors orage")
	# ---- réseau : hôte -> invité
	var m2 := _faux_monde("M2")
	m.joueur.global_position = Vector3(4.5, 0, 0)
	m2.joueur.global_position = Vector3(4.5, 0, 0)
	var inv := _meteo(m2, "clair", false)
	inv.hauteur = me.hauteur
	me.forcer("neige_forte", true)
	me.climat = me.climat_en(4.5, 0.0)
	var d := me.exporter()
	ok(d is Dictionary and bytes_to_var(var_to_bytes(d)) == d, "instantané sérialisable : %s" % [d])
	inv.importer(d)
	ok(inv.etat_cible == "neige_forte", "l'invité adopte l'état de l'hôte (%s)" % inv.etat_cible)
	# l'hôte ne change pas sur un importer
	var avant := me.etat_cible
	me.importer({"e": "blizzard", "t": 0.0})
	ok(me.etat_cible == avant, "l'hôte ignore importer()")
	for i in 60 * 16:
		await process_frame
	var ecart := 0.0
	for k: String in me.cur:
		ecart = maxf(ecart, absf(float(me.cur[k]) - float(inv.cur[k])))
	ok(ecart < 0.02, "paramètres hôte/invité alignés après le fondu (écart max %.3f)" % ecart)
	# l'invité ne tire jamais de lui-même
	inv.duree_etat = 0.5
	inv.dynamique = true
	for i in 120:
		await process_frame
	ok(inv.etat_cible == "neige_forte", "l'invité ne change pas d'état seul")
	# éclair identique chez tous
	var e1 := PixelFxEclair.lancer(m, Vector3.ZERO, 0.4, 70.0, 777, Vector3.ZERO)
	var e2 := PixelFxEclair.lancer(m2, Vector3.ZERO, 0.4, 70.0, 777, Vector3.ZERO)
	var v1: PackedVector3Array = (e1.mi.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var v2: PackedVector3Array = (e2.mi.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var e3 := PixelFxEclair.lancer(m2, Vector3.ZERO, 0.4, 70.0, 778, Vector3.ZERO)
	var v3: PackedVector3Array = (e3.mi.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	ok(not PixelFx.actif or (e1.araignee != null and e1.araignee._p != null and e1.araignee._p.nom == "foudre_ciel"), "éclair : araignée du pack (planche foudre_impact) sous les nuages")
	ok(v1.size() > 100 and v1 == v2 and v1 != v3, "même graine = même éclair chez tous (%d sommets), graine différente = autre tracé" % v1.size())
	# ---- pluie sur l'eau (les deux météos se taisent : elles réécriraient l'intensité à chaque image)
	me.set_process(false)
	inv.set_process(false)
	var eau := PixelFxEau.creer(racine, func(_x: float, _z: float) -> float: return 0.0, PackedVector3Array())
	var cam: Camera3D = m.joueur.get_meta("cam")
	await _frames(3)
	PixelFxEau.pluie(1.0)
	for i in 180:
		await process_frame
		pass
	ok(eau.anneaux_pluie > 5, "pluie sur l'eau : %d grandes ondes en 3 s (les impacts sont dans PixelFxRuisseau)" % eau.anneaux_pluie)
	ok(racine.find_children("*", "PixelFxPlat", true, false).size() <= PixelFxPlat.MAX, "anneaux bornés par PixelFxPlat.MAX (%d)" % PixelFxPlat.MAX)
	var n_av := eau.anneaux_pluie
	PixelFxEau.pluie(0.0)
	for i in 5:
		await process_frame
	n_av = eau.anneaux_pluie
	for i in 60:
		await process_frame
	ok(eau.anneaux_pluie == n_av, "pluie 0 : plus d'anneau")
	# ---- fx/meteo_v2 : impacts sur l'eau, gouttières, filets, flaques (PixelFxRuisseau)
	var mai := Node3D.new()
	mai.position = Vector3(-8, 0, -6)
	mai.set_meta("egouts", [[Vector3(-4, 3, 3), Vector3(4, 3, 3), 1.0], [Vector3(-4, 3, -3), Vector3(4, 3, -3), -1.0]])
	mai.add_to_group("egouts_toit")
	racine.add_child(mai)
	racine.set_meta("rochers_pluie", [Vector4(-2, -4, 1.2, 0.7), Vector4(3, -9, 1.4, 0.8)] as Array[Vector4])
	var rf := PixelFxRuisseau.creer(racine, func(_x: float, _z: float) -> float: return 0.0, func(x: float, _z: float) -> float: return 0.1 if x > 0.0 else NAN)
	rf.monde = racine
	rf.tremper(1.0)
	var cam_p := Vector3(-2.0, 1.7, 2.0)
	for i in 240:
		rf.regler(1.0, 0.5, cam_p, Vector3(1, 0, 0))
		await process_frame
	ok(rf.nb_eau > 60, "impacts d'eau : %d en 4 s (averse pleine)" % rf.nb_eau)
	ok(rf.nb_gouttes > 20 and rf._fentes.size() > 10, "rideau de gouttes : %d gouttes depuis %d points d'égout" % [rf.nb_gouttes, rf._fentes.size()])
	var regulier := true
	for i in range(1, mini(rf._fentes.size(), 8)):
		if absf(rf._fentes[i].distance_to(rf._fentes[i - 1]) - PixelFxRuisseau.PAS_FENTE) > 0.08 and rf._fentes[i].distance_to(rf._fentes[i - 1]) < 1.0:
			regulier = false
	ok(regulier, "rideau régulier : points d'égout espacés de %.2f m" % PixelFxRuisseau.PAS_FENTE)
	ok(rf.nb_roches > 10 and rf.nb_reflets > 0, "rochers : %d couronnes de pluie, %d reflets humides" % [rf.nb_roches, rf.nb_reflets])
	ok(rf._mm_r.instance_count == PixelFxRuisseau.MAX_ROCHE and rf._mm_g.instance_count == PixelFxRuisseau.MAX_REFLETS and rf._mm_rg.instance_count == PixelFxRuisseau.MAX_RIGOLES, "pools rochers / reflets / ruisselets à taille fixe")
	ok(rf.nb_flaques > 0 and rf.nb_flaques <= PixelFxRuisseau.MAX_FLAQUES, "flaques posées : %d (max %d)" % [rf.nb_flaques, PixelFxRuisseau.MAX_FLAQUES])
	ok(rf.nb_pack > 10, "impacts proches = planche eau_pas du pack : %d en 4 s" % rf.nb_pack)
	ok(rf._mm_p.instance_count == PixelFxRuisseau.MAX_PACK, "pool du pack à taille fixe (%d)" % PixelFxRuisseau.MAX_PACK)
	ok(rf._eaux.size() <= PixelFxRuisseau.N_CACHE_EAU, "cache d'eau borné (%d)" % rf._eaux.size())
	ok(rf._mm_c.instance_count == PixelFxRuisseau.MAX_CHUTES and rf._mm_e.instance_count == PixelFxRuisseau.MAX_EAU, "pools à taille fixe (aucune allocation en cours de pluie)")
	ok(rf.eau.visible and rf.chutes.visible, "pluie 1 : effets visibles")
	var n_eau := rf.nb_eau
	for i in 30:
		rf.regler(0.0, 0.5, cam_p, Vector3(1, 0, 0))
		await process_frame
	ok(not rf.eau.visible and not rf.chutes.visible and rf.nb_eau == n_eau, "pluie 0 : plus d'impact, effets cachés")
	rf.mouille = 0.0
	for i in 20:
		rf.regler(0.0, 0.5, cam_p, Vector3(1, 0, 0))
		await process_frame
	ok(not rf.flaques.visible, "sol sec : plus de flaque")
	# rigoles : sur une pente de 20 %, l'eau descend le long de la plus grande pente
	var rf2 := PixelFxRuisseau.creer(racine, func(x: float, _z: float) -> float: return -0.2 * x, func(_x: float, _z: float) -> float: return NAN)
	rf2.monde = racine
	rf2.tremper(1.0)
	for i in 180:
		rf2.regler(1.0, 0.5, Vector3(30, 1.7, 30), Vector3(1, 0, 0))
		await process_frame
	var vers_bas := true
	for r: Array in rf2._rigoles:
		if (r[1] as Vector3).x <= 0.0 or (r[1] as Vector3).y >= 0.0:
			vers_bas = false
	ok(rf2._rigoles.size() > 5 and vers_bas and rf2.nb_rigoles > 5, "rigoles : %d trajets, tous vers le bas de la pente, %d filets lancés" % [rf2._rigoles.size(), rf2.nb_rigoles])
	print("TEST_METEO_FIN echecs=%d" % echecs)
	quit(1 if echecs > 0 else 0)
