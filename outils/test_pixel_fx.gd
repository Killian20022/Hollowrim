extends SceneTree
## Test sans fenêtre du lecteur PixelFX (scripts/fx/pixel_fx.gd, docs/PIXELFX.md) :
##   godot --headless --fixed-fps 60 --path . --script res://outils/test_pixel_fx.gd
## - chaque planche du catalogue : PNG + JSON lisibles, cases dans la texture, pivot dans le cadre, cadence et durée sensées ;
## - convention du projet : additif = premultiplié avec ALPHA = 0 (jamais blend_add), filtre au plus proche, calque de la couche fine ;
## - cycle de vie : une passe se termine seule et revient au pool, le nœud est RÉUTILISÉ, boucle bornée par `duree`, `suit` libéré ;
## - plafonds : MAX_ACTIFS respecté, refus comptés, pool borné (POOL_GARDE), aucun nœud ne fuit ;
## - passerelle réseau : PixelFx.evenement("impact" | "projectile", école, ...) ; interrupteur `actif`.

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

func _nb_fx() -> int:
	return racine.find_children("*", "PixelFx", true, false).size()

func _lancer() -> void:
	racine = Node3D.new()
	root.add_child(racine)
	current_scene = racine
	await _frames(2)
	# ---- planches
	for nom: String in PixelFx.CATALOGUE.keys():
		var p := PixelFx.charger(nom)
		ok(p != null, "planche %s chargée" % nom)
		if p == null:
			continue
		var tex: Texture2D = p.mat.get_shader_parameter("planche")
		ok(tex != null and p.cadres.size() > 0, "%s : %d cases, texture %s" % [nom, p.cadres.size(), tex.get_size() if tex != null else "?"])
		ok(p.cadence >= 10.0 and p.cadence <= 60.0, "%s : cadence %.0f i/s" % [nom, p.cadence])
		ok(p.duree() > 0.2 and p.duree() < 4.0, "%s : durée %.2f s" % [nom, p.duree()])
		ok(p.pivot.x >= 0 and p.pivot.y >= 0 and p.pivot.x <= p.taille.x and p.pivot.y <= p.taille.y, "%s : pivot %s dans le cadre %s" % [nom, p.pivot, p.taille])
		var dans := true
		for c in p.cadres:
			dans = dans and c.x >= 0.0 and c.y >= 0.0 and c.x + c.z <= 1.0 and c.y + c.w <= 1.0
		ok(dans, "%s : toutes les cases dans la texture" % nom)
	ok(PixelFx.charger("inconnue") == null, "planche inconnue : null sans planter")
	# ---- convention de shader
	var mode_add := ""
	for l in PixelFx.SH_ADD.code.split("\n"):
		if l.begins_with("render_mode"):
			mode_add = l
	ok(mode_add.contains("blend_premul_alpha") and not mode_add.contains("blend_add") and PixelFx.SH_ADD.code.contains("ALPHA = 0.0"), "additif : premultiplié, ALPHA = 0 (pas de masse noire)")
	ok(PixelFx.SH_MIX.code.contains("blend_mix"), "mélange : blend_mix")
	var inc := FileAccess.get_file_as_string("res://shaders/pixel_fx.gdshaderinc")
	ok(inc.contains("filter_nearest") and inc.contains("magie_occ.gdshaderinc") and PixelFx.SH_MIX.code.contains("magie_cachee") and PixelFx.SH_ADD.code.contains("magie_cachee"), "filtre au plus proche + occlusion par le monde")
	ok(PixelFx.charger("foudre_impact").mat.shader == PixelFx.SH_ADD and PixelFx.charger("boule_feu").mat.shader == PixelFx.SH_MIX, "modes du catalogue appliqués (add / mix)")
	# ---- cycle de vie
	var base_noeuds := _nb_fx()
	var e := PixelFx.jouer("etincelles_lame", Vector3(0, 1, -3), {"parent": racine})
	ok(e != null and e.visible and e.layers == CoucheMagie.CALQUE, "jouer : nœud visible sur le calque de la couche fine")
	ok(PixelFx.stats().actifs == 1, "1 effet actif")
	await _frames(int(PixelFx.charger("etincelles_lame").duree() * 60.0) + 8)
	ok(PixelFx.stats().actifs == 0 and not e.visible, "une passe se termine seule et se cache")
	ok(PixelFx.stats().libres == 1, "nœud rendu au pool")
	var e2 := PixelFx.jouer("etincelles_lame", Vector3(1, 1, -3), {"parent": racine})
	ok(e2 == e and PixelFx.stats().crees == 1, "nœud réutilisé (aucune allocation)")
	e2.arreter()
	# case courante : mi-parcours
	var e3 := PixelFx.jouer("boule_feu", Vector3(0, 1, -3), {"parent": racine, "boucle": true, "duree": 0.5})
	await _frames(15)
	ok(e3.visible and e3._i > 0, "animation : case %d après 0,25 s" % e3._i)
	await _frames(25)
	ok(not e3.visible, "boucle bornée par `duree` (0,5 s)")
	# suit : cible libérée
	var cible := Node3D.new()
	racine.add_child(cible)
	var e4 := PixelFx.jouer("orbe_esprit", Vector3.ZERO, {"parent": racine, "suit": cible, "boucle": true})
	await _frames(3)
	cible.queue_free()
	await _frames(3)
	ok(not e4.visible and PixelFx.stats().actifs == 0, "cible suivie libérée : effet libéré")
	# ---- plafonds
	var avant_refus: int = PixelFx.stats().refus
	var nb := 0
	for k in 50:
		if PixelFx.jouer("parade_lames", Vector3(k * 0.1, 1, -3), {"parent": racine}) != null:
			nb += 1
	ok(nb == PixelFx.MAX_ACTIFS, "plafond : %d effets acceptés sur 50 demandes" % nb)
	ok(PixelFx.stats().refus - avant_refus == 50 - PixelFx.MAX_ACTIFS, "refus comptés : %d" % (PixelFx.stats().refus - avant_refus))
	await _frames(int(PixelFx.charger("parade_lames").duree() * 60.0) + 8)
	await _frames(2)
	var s := PixelFx.stats()
	ok(s.actifs == 0 and s.libres <= PixelFx.POOL_GARDE, "tout est fini ; pool borné (%d <= %d)" % [s.libres, PixelFx.POOL_GARDE])
	ok(_nb_fx() <= base_noeuds + PixelFx.POOL_GARDE, "aucun nœud ne fuit (%d nœuds PixelFx en place, plafond du pool %d)" % [_nb_fx(), PixelFx.POOL_GARDE])
	# ---- passerelle réseau / sorts
	var imp := PixelFx.evenement("impact", "feu", Vector3(0, 0, -4), Vector3.UP, 1.0)
	ok(imp != null and imp._p.nom == "explosion_feu", "évènement impact feu -> explosion_feu")
	ok(PixelFx.evenement("projectile", "tenebres", Vector3.ZERO) != null, "évènement projectile ténèbres -> rayon_noir")
	ok(PixelFx.evenement("impact", "ecole_inconnue", Vector3.ZERO) == null, "école inconnue : null")
	PixelFx.tout_arreter()
	PixelFx.actif = false
	ok(PixelFx.jouer("boule_feu", Vector3.ZERO) == null, "interrupteur actif=false : rien n'est joué")
	PixelFx.actif = true
	# ---- monde passe 2 : planches procédurales, flocons nets, blizzard
	for nom in ["eau_pas", "eau_plouf", "eau_sortie", "casse_poussiere", "casse_gravats", "poussiere_crypte", "poussiere_tombe"]:
		var pm := PixelFx.charger(nom)
		ok(pm != null and pm.monde and pm.mat.shader == PixelFx.SH_MONDE, "%s : planche « monde » (calque 1, sans couche fine)" % nom)
	var neige := PixelFxNeige.creer(1)
	root.add_child(neige)
	ok(neige.amount == PixelFxNeige.TOTAL and is_equal_approx(neige.amount_ratio, PixelFxNeige.CALME), "flocons : %d alloués, %d visibles par temps calme" % [neige.amount, int(neige.amount * neige.amount_ratio)])
	var code: String = PixelFxNeige.SH.code
	ok(code.contains("floor(p") and code.contains("px_max") and not code.contains("texture("), "flocons : carrés accrochés à la grille, sans texture")
	PixelFxNeige.meteo(neige, 1.0)
	ok(is_equal_approx(neige.amount_ratio, 1.0) and (neige.process_material as ParticleProcessMaterial).gravity.x > 2.0, "blizzard : tous les flocons, vent couché")
	PixelFxNeige.meteo(neige, 0.0)
	ok(is_equal_approx(neige.amount_ratio, PixelFxNeige.CALME), "retour au calme")
	neige.queue_free()
	var eau := PixelFxEau.creer(racine, func(x: float, _z: float) -> float: return 0.0 if x > 0.0 else NAN, PackedVector3Array())
	ok(PixelFxEau.sur_surface(Vector3(2, -0.5, 0)).y > -0.1 and PixelFxEau.sur_surface(Vector3(-2, -0.5, 0)).y == -0.5, "sur_surface : ramené sur l'eau, inchangé hors eau")
	var bonhomme := Node3D.new()
	bonhomme.add_to_group("ennemis")
	racine.add_child(bonhomme)
	bonhomme.global_position = Vector3(3, -0.3, 0)
	eau._surveiller()
	for k in 14:   # il marche dans l'eau : gouttes de pas
		bonhomme.global_position.z += 0.17
		eau._t_scan = 0.0
		eau._surveiller()
	ok(eau.pas_eau >= 1, "ennemi qui marche dans l'eau : %d pas éclaboussés" % eau.pas_eau)
	bonhomme.global_position = Vector3(-3, 0.0, 0)   # il sort de l'eau
	eau._surveiller()
	ok(eau.sorties == 1, "sortie de l'eau détectée (%d)" % eau.sorties)
	bonhomme.queue_free()
	eau.queue_free()
	# ---- eau v2 : éclaboussures en gouttes balistiques + anneaux, taille selon la cause, détection du joueur
	PixelFxEclaboussure.tout_arreter()   # les pas de l'ennemi ci-dessus ont déjà occupé des places du plafond
	var sc_pas := PixelFxEclaboussure.jouer("pas", Vector3(1, 0, 0), 1.0, racine)
	var sc_p0 := PixelFxEclaboussure.jouer("plouf", Vector3(1, 0, 3), 0.6, racine)
	var sc_p1 := PixelFxEclaboussure.jouer("plouf", Vector3(1, 0, 6), 1.4, racine)
	var sc_p2 := PixelFxEclaboussure.jouer("plouf", Vector3(1, 0, 9), 2.3, racine)
	var sc_so := PixelFxEclaboussure.jouer("sortie", Vector3(1, 0, 12), 1.0, racine)
	ok(sc_pas != null and sc_p0 != null and sc_p1 != null and sc_p2 != null and sc_so != null, "éclaboussures : 5 lancées")
	ok(sc_pas._gp.size() < sc_p0._gp.size() and sc_p0._gp.size() < sc_p1._gp.size() and sc_p1._gp.size() < sc_p2._gp.size(),
		"taille selon la cause : pas %d < caillou %d < saut %d < chute %d gouttes" % [sc_pas._gp.size(), sc_p0._gp.size(), sc_p1._gp.size(), sc_p2._gp.size()])
	ok(sc_p2._gp.size() <= PixelFxEclaboussure.MAX_GOUTTES, "gouttes plafonnées (%d <= %d)" % [sc_p2._gp.size(), PixelFxEclaboussure.MAX_GOUTTES])
	var haut := 0.0
	var haut_saut := 0.0
	var en_l_air := 0.0   # dernier instant où une goutte de la grosse chute est encore en l'air
	var retombees := 0
	for k in 150:   # 2,5 s à 60 IPS : les gouttes montent, puis retombent (gravité) et chacune qui replonge ajoute un anneau
		for sc: PixelFxEclaboussure in [sc_p1, sc_p2]:
			sc._age += 1.0 / 60.0
			sc._maj(1.0 / 60.0)
		for g in sc_p1._gp.size():
			if sc_p1._gvie[g] >= 0.0:
				haut_saut = maxf(haut_saut, sc_p1._gp[g].y)
		for g in sc_p2._gp.size():
			if sc_p2._gvie[g] >= 0.0 and sc_p2._age >= sc_p2._gdelai[g]:
				haut = maxf(haut, sc_p2._gp[g].y)
				en_l_air = sc_p2._age
	for g in sc_p2._gvie.size():
		if sc_p2._gvie[g] < -0.5:
			retombees += 1
	# fx/eau_plouf_1202 : plus de colonne d'eau — gerbe basse et large, 0,6-0,9 m au plus haut, retombée en moins de 0,8 s
	ok(haut > 0.6 and haut <= 0.9, "grosse chute : gerbe basse (%.2f m au plus haut, 0,6-0,9 attendu)" % haut)
	ok(haut_saut > 0.45 and haut_saut <= 0.9, "saut : gerbe basse (%.2f m au plus haut)" % haut_saut)
	ok(en_l_air < 0.8, "la gerbe retombe en moins de 0,8 s (dernière goutte en l'air à %.2f s)" % en_l_air)
	ok(not FileAccess.get_file_as_string("res://scripts/fx/pixel_fx_eau.gd").contains("\"eau_geyser\""), "plouf : plus de colonne « eau_geyser » (gerber)")
	ok(retombees >= sc_p2._gp.size() - 2, "presque toutes les gouttes sont retombées en arc (%d / %d)" % [retombees, sc_p2._gp.size()])
	ok(sc_p2._src.size() > 1, "les gouttes qui replongent tracent des anneaux (%d sources)" % sc_p2._src.size())
	ok(sc_p2._mmi.multimesh.visible_instance_count <= sc_p2._gp.size(), "gouttes visibles bornées")
	PixelFxEclaboussure.tout_arreter()
	ok(PixelFxEclaboussure.actifs() == 0, "tout arrêté")
	var plein := 0
	for k in 12:
		if PixelFxEclaboussure.jouer("plouf", Vector3(0, 0, k), 1.0, racine) != null:
			plein += 1
	ok(plein == PixelFxEclaboussure.MAX_ACTIFS, "plafond d'éclaboussures simultanées (%d)" % plein)
	PixelFxEclaboussure.tout_arreter()
	# le JOUEUR (groupe joueur_local) qui tombe dans l'eau puis en sort : plouf + sortie, comme un ennemi
	var eau2 := PixelFxEau.creer(racine, func(x: float, _z: float) -> float: return 0.0 if x > 0.0 else NAN, PackedVector3Array())
	var joueur := CharacterBody3D.new()
	joueur.add_to_group("joueur_local")
	racine.add_child(joueur)
	joueur.global_position = Vector3(4, 2.0, 0)
	eau2._surveiller()
	joueur.global_position = Vector3(4, 1.0, 0)
	eau2._surveiller()
	joueur.global_position = Vector3(4, -0.4, 0)   # a traversé la surface à ~14 m/s
	eau2._surveiller()
	ok(eau2.gerbes >= 1, "joueur qui tombe à l'eau : plouf détecté (%d)" % eau2.gerbes)
	for k in 8:   # il reste dans l'eau plus de 0,6 s
		eau2._surveiller()
	joueur.global_position = Vector3(-4, 0.0, 0)
	eau2._surveiller()
	ok(eau2.sorties == 1, "joueur qui sort de l'eau : sortie détectée (%d)" % eau2.sorties)
	joueur.queue_free()
	eau2.queue_free()
	PixelFxEclaboussure.tout_arreter()
	PixelFxEclaboussure.derniere = {}
	ok(not PixelFxLoin.eau_ancienne, "eau_ancienne : faux par défaut")
	var sh: String = (preload("res://shaders/eau.gdshader") as Shader).code
	ok(sh.contains("uniform bool pixel_eau = false"), "surface pixel : désactivée par défaut dans le shader (ancienne eau à l'identique)")
	PixelFx.tout_arreter()
	print("STATS ", PixelFx.stats())
	print("TEST_PIXELFX ", "OK" if echecs == 0 else "%d ECHEC(S)" % echecs)
	quit(0 if echecs == 0 else 1)
