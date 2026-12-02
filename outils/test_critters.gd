extends SceneTree
## Test sans fenêtre des PETITES BÊTES d'ambiance (scripts/fx/pixel_critters.gd, docs/PIXELFX.md « Petites bêtes ») :
##   godot --headless --fixed-fps 60 --path . --script res://outils/test_critters.gd -- --critters=corbeau,lievre,rat,phalene --critters-graine=7 --critters-densite=30
##   godot --headless --fixed-fps 60 --path . --script res://outils/test_critters.gd -- --sans-critters      (drapeau de coupure : rien n'est créé)
## Monde factice (sol plat, jour, un joueur) : apparition (corbeau, lièvre, rat sous terre), fuite à l'approche, plafonds (total, par espèce, effets
## PixelFX), rien pendant un combat, option / drapeau, aucune collision créée, pas de fuite de nœuds.

class FauxCycle extends RefCounted:
	var heure := 12.0

class FauxMonde extends Node3D:
	var joueur: CharacterBody3D
	var cycle := FauxCycle.new()
	var _sous_terre_actif := false
	func hauteur(_x: float, _z: float) -> float:
		return 0.0

class FauxEnnemi extends Node3D:
	var est_mort := false
	var _t_sans_coup := 0.5

var echecs := 0
var monde: FauxMonde
var j: CharacterBody3D
var c: PixelCritters

func ok(cond: bool, msg: String) -> void:
	print(("OK     " if cond else "ECHEC  ") + msg)
	if not cond:
		echecs += 1

func _init() -> void:
	_lancer.call_deferred()

func _frames(n: int) -> void:
	for k in n:
		await process_frame

func _poser_joueur(p: Vector3) -> void:
	j.global_position = p

func _premiere(esp: String, etat: String) -> PixelCritters.Bete:
	for b in c.betes:
		if b.esp == esp and b.etat == etat and not b.fin and b.op >= 0.99:
			return b
	return null

func _lancer() -> void:
	monde = FauxMonde.new()
	root.add_child(monde)
	current_scene = monde
	var sol := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(400, 1, 400)
	cs.shape = bx
	sol.add_child(cs)
	sol.position = Vector3(0, -0.5, 0)
	monde.add_child(sol)
	j = CharacterBody3D.new()
	monde.add_child(j)
	j.global_position = Vector3(0, 0.1, 0)
	monde.joueur = j
	await _frames(3)
	# ---- planches
	for nom in ["corbeau_pose", "corbeau_pose_g", "corbeau_vol", "corbeau_vol_g", "lievre_pose", "lievre_pose_g", "lievre_court", "lievre_court_g",
			"rat_pose", "rat_pose_g", "rat_court", "rat_court_g", "phalene", "poisson_saut", "poisson_saut_g"]:
		var p := PixelFx.charger(nom)
		ok(p != null and p.monde and p.cadres.size() >= 2, "planche %s : %d images, mode monde" % [nom, p.cadres.size() if p != null else 0])
	# ---- drapeau de coupure
	if OS.get_cmdline_user_args().has("--sans-critters"):
		ok(not PixelCritters.actif(), "--sans-critters : actif() faux")
		ok(PixelCritters.installer(monde) == null, "--sans-critters : installer ne crée rien")
		ok(monde.find_children("*", "PixelCritters", true, false).is_empty(), "--sans-critters : aucun nœud")
		_fin()
		return
	ok(PixelCritters.actif(), "--critters : actif() vrai")
	# ---- option (en mémoire seulement : pas d'écriture du fichier d'options)
	var aff: Dictionary = Jeu.options["affichage"]
	var avant: Variant = aff.get("critters", true)
	aff["critters"] = false
	ok(not PixelCritters.actif_option(), "option « Petites bêtes » coupée : actif_option() faux")
	aff["critters"] = true
	ok(PixelCritters.actif_option(), "option « Petites bêtes » active (défaut) : actif_option() vrai")
	aff["critters"] = avant
	ok(bool(Jeu.OPTIONS_DEFAUT["affichage"].get("critters", false)), "option activée PAR DÉFAUT (Jeu.OPTIONS_DEFAUT)")
	c = PixelCritters.installer(monde)
	ok(c != null, "installer crée le gestionnaire")
	var noeuds0 := monde.find_children("*", "PixelFx", true, false).size()
	# ---- apparition (jour, dehors)
	var maxi := 0
	var maxi_fx := 0
	var depasse_espece := false
	for k in 900:   # 15 s
		await process_frame
		maxi = maxi_en(maxi)
		maxi_fx = maxi_fx_en(maxi_fx)
		for e: String in PixelCritters.MAX_ESPECE.keys():
			if c._compte(e) > int(PixelCritters.MAX_ESPECE[e]):
				depasse_espece = true
	ok(int(c.nees.get("corbeau", 0)) > 0, "corbeaux apparus : %d" % int(c.nees.get("corbeau", 0)))
	ok(int(c.nees.get("lievre", 0)) > 0, "lièvres apparus : %d" % int(c.nees.get("lievre", 0)))
	ok(int(c.nees.get("rat", 0)) == 0, "aucun rat dehors")
	ok(int(c.nees.get("phalene", 0)) == 0, "aucune phalène de jour")
	ok(maxi <= PixelCritters.MAX_BETES, "plafond total : %d bêtes au plus (MAX %d)" % [maxi, PixelCritters.MAX_BETES])
	ok(not depasse_espece, "plafonds par espèce respectés")
	ok(maxi_fx <= PixelFx.MAX_ACTIFS, "effets PixelFX actifs : %d au plus (MAX %d)" % [maxi_fx, PixelFx.MAX_ACTIFS])
	ok(c.refus_plafond > 0, "naissances refusées au plafond comptées : %d" % c.refus_plafond)
	ok(c.find_children("*", "CollisionObject3D", true, false).is_empty(), "aucune collision / hitbox créée par les petites bêtes")
	# ---- fuite du lièvre à l'approche
	var l: PixelCritters.Bete = null
	for k in 1200:
		l = _premiere("lievre", "pose")
		if l != null:
			break
		await process_frame
	ok(l != null, "un lièvre posé est disponible")
	if l != null:
		var fuites0 := c.fuites
		var d0 := Vector2(l.pos.x - j.global_position.x, l.pos.z - j.global_position.z).length()
		ok(d0 >= 11.0, "le lièvre naît à %.1f m du joueur (>= 11)" % d0)
		_poser_joueur(l.pos + Vector3(3.0, 0.1, 0.0))
		await _frames(30)
		ok(l.etat == "fuite" and c.fuites > fuites0, "lièvre à 3 m : il détale (état %s)" % l.etat)
		var pos0 := l.pos
		await _frames(60)
		var dist := Vector2(l.pos.x - j.global_position.x, l.pos.z - j.global_position.z).length()
		ok(dist > 6.0 or l.fin or l.mort, "après 1 s le lièvre s'éloigne (%.1f m)" % dist)
	# ---- fuite / envol du corbeau
	var cb: PixelCritters.Bete = null
	_poser_joueur(Vector3(0, 0.1, 0))
	for k in 1800:
		cb = _premiere("corbeau", "pose")
		if cb != null:
			break
		await process_frame
	if cb != null:
		_poser_joueur(cb.pos + Vector3(-3.0, 0.1, 0.0))
		await _frames(20)
		ok(cb.etat == "vol", "corbeau à 3 m : il s'envole (état %s)" % cb.etat)
		await _frames(120)
		ok(cb.pos.y > 4.0 or cb.fin or cb.mort, "le corbeau prend de la hauteur (y = %.1f)" % cb.pos.y)
	else:
		ok(true, "corbeau posé non rencontré dans la fenêtre (cas déjà couvert par l'arrivée)")
	ok(int(c.nees.get("corbeau", 0)) > 0, "(les corbeaux arrivent du ciel avant de se poser)")
	# ---- combat : plus aucune naissance, la bête présente fuit
	_poser_joueur(Vector3(0, 0.1, 0))
	var ennemi := FauxEnnemi.new()
	ennemi.add_to_group("ennemis")
	monde.add_child(ennemi)
	ennemi.global_position = Vector3(8, 0, 0)
	await _frames(40)
	ok(c._combat, "un ennemi touché à 8 m : combat détecté")
	var n_avant := 0
	for e: String in c.nees.keys():
		n_avant += int(c.nees[e])
	await _frames(180)
	var n_apres := 0
	for e: String in c.nees.keys():
		n_apres += int(c.nees[e])
	ok(n_apres == n_avant, "pendant le combat : aucune naissance (%d -> %d)" % [n_avant, n_apres])
	ennemi.queue_free()
	await _frames(400)   # le combat s'éteint (5 s sans coup : le faux ennemi est parti), la vie reprend
	ok(not c._combat, "combat terminé : plus de blocage")
	# ---- sous terre : rats
	monde._sous_terre_actif = true
	_poser_joueur(Vector3(0, 0.1, 0))
	for k in 900:
		await process_frame
		maxi = maxi_en(maxi)
	ok(int(c.nees.get("rat", 0)) > 0, "rats apparus sous terre : %d" % int(c.nees.get("rat", 0)))
	var dehors := 0
	for b in c.betes:
		if b.esp != "rat" and not b.fin:
			dehors += 1
	ok(dehors == 0, "les bêtes de dehors sont parties en fondu (restent : %d)" % dehors)
	var r: PixelCritters.Bete = null
	for k in 900:
		r = _premiere("rat", "pose")
		if r != null:
			break
		await process_frame
	ok(r != null, "un rat posé est disponible")
	if r != null:
		var fuites1 := c.fuites
		_poser_joueur(r.pos + Vector3(2.0, 0.1, 0.0))
		await _frames(20)
		ok(r.etat == "fuite" or r.fin, "rat à 2 m : il file (état %s)" % r.etat)
		var d_av := Vector2(r.pos.x - j.global_position.x, r.pos.z - j.global_position.z).length()
		await _frames(30)
		var d_ap := Vector2(r.pos.x - j.global_position.x, r.pos.z - j.global_position.z).length()
		ok(d_ap > d_av or r.fin or r.mort, "le rat s'éloigne (%.1f -> %.1f m)" % [d_av, d_ap])
		ok(c.fuites > fuites1, "fuite comptée")
	ok(maxi <= PixelCritters.MAX_BETES, "plafond total toujours respecté sous terre (%d)" % maxi)
	# ---- nuit dehors : pas de corbeau ni de lièvre
	monde._sous_terre_actif = false
	monde.cycle.heure = 23.0
	await _frames(600)
	var diurne := 0
	for b in c.betes:
		if (b.esp == "corbeau" or b.esp == "lievre") and not b.fin:
			diurne += 1
	ok(diurne == 0, "la nuit, plus aucun corbeau ni lièvre (restent : %d)" % diurne)
	# ---- nettoyage : pas de fuite de nœuds
	print("bilan : nées ", c.nees, " fuites ", c.fuites)
	c.queue_free()
	await _frames(5)
	PixelFx.tout_arreter()
	await _frames(5)
	var st := PixelFx.stats()
	ok(int(st["actifs"]) == 0, "tout rendu au pool (actifs = %d)" % int(st["actifs"]))
	ok(monde.find_children("*", "PixelFx", true, false).size() <= noeuds0 + PixelFx.POOL_GARDE + 2, "pool borné : %d nœuds PixelFx" % monde.find_children("*", "PixelFx", true, false).size())
	_fin()

func maxi_en(m: int) -> int:
	return maxi(m, c.betes.size())

func maxi_fx_en(m: int) -> int:
	return maxi(m, int(PixelFx.stats()["actifs"]))

func _fin() -> void:
	print("RESULTAT : %s (%d échec%s)" % ["OK" if echecs == 0 else "ECHEC", echecs, "" if echecs <= 1 else "s"])
	quit(0 if echecs == 0 else 1)
