extends SceneTree
## Lot G (audit 2026-12-03, HR-030) : gel par distance des draugrs de surface (scripts/gel_distance.gd) et des villageois en LOD 2.
## - un draugr calme (garde ou endormi) loin de tout joueur est gelé (process coupé, caché, collision gardée) ; un draugr à portée
##   visible, ou dans la bande d'hystérésis, ne l'est jamais ;
## - en se rapprochant, il est dégelé : même position, pas de chute à travers le sol, il reprend son IA ;
## - un draugr en combat (traque) ou alerté n'est jamais gelé ; une marionnette (coop, invité) n'est jamais touchée ;
## - sous terre, le gel du dehors (monde._geler_exterieur) garde la main et ne réveille pas à tort un draugr gelé par la distance ;
##   au retour, la distance le dégèle bien en mode hérité ;
## - villageois éveillés loin des joueurs (LOD 2, Vie.tick) : process coupé, repris de près.
##   godot --headless --fixed-fps 60 --path . --script res://outils/test_gel_distance.gd -- --nouvelle
const SCENE := preload("res://scenes/foret_test.tscn")
const GEL := preload("res://scripts/gel_distance.gd")
const TRAQUE := 3   # draugr.gd : enum { DORT, REVEIL, GARDE, TRAQUE, ... }

var m: Node3D
var gel: Node
var _echecs := 0

func _init() -> void:
	_tester.call_deferred()

func _verif(ok: bool, msg: String) -> void:
	print(("OK    " if ok else "ECHEC ") + msg)
	if not ok:
		_echecs += 1

func _images(n: int) -> void:
	for i in n:
		await physics_frame

func _sol(x: float, z: float) -> Vector3:
	return Vector3(x, m.hauteur(x, z), z)

func _placer_joueur(x: float, z: float) -> void:
	m.joueur.global_position = _sol(x, z) + Vector3(0, 0.1, 0)
	m.joueur.velocity = Vector3.ZERO

func _draugr(nom: String, x: float, z: float, dort: bool) -> Node:
	var d: Node = m.creer_draugr("sbire", _sol(x, z) + Vector3(0, 0.05, 0), 0.0, dort, {"ident": "test_gel_" + nom})
	d.set_meta("exterieur", true)
	return d

func _actif(d: Node) -> bool:
	return d.can_process() and d.visible and not d.est_gele()

func _tester() -> void:
	m = SCENE.instantiate()
	m.set_meta("test", true)
	root.add_child(m)
	for i in 1200:
		if m.get_node_or_null("GelDistance") != null and m.vie != null and not get_nodes_in_group("villageois").is_empty():
			break
		await process_frame
	gel = m.get_node_or_null("GelDistance")
	_verif(gel != null and gel.get_script() == GEL, "monde : le gel par distance est en place (%s)" % gel)
	if gel == null:
		quit(1)
		return
	_verif(GEL.DIST_REVEIL > 90.0 + 2.6 and GEL.DIST_GEL > GEL.DIST_REVEIL, "rayons : dégel %.0f m > portée de la caméra (90 m + 2,6 m), gel %.0f m > dégel" % [GEL.DIST_REVEIL, GEL.DIST_GEL])
	gel.process_mode = Node.PROCESS_MODE_DISABLED   # passes à la main (déterministe) ; la passe minutée est vérifiée à la fin
	# --- joueur dans un coin, draugrs de test à 100 m (visible : jamais gelé), 115 m (hystérésis), 150 m (garde et endormi)
	_placer_joueur(-100.0, -100.0)
	var pres := _draugr("pres", 0.0, -100.0, false)        # 100 m
	var bord := _draugr("bord", 15.0, -100.0, false)       # 115 m
	var loin := _draugr("loin", 50.0, -100.0, false)       # 150 m, garde
	var dort := _draugr("dort", 50.0, -90.0, true)         # ~150 m, endormi
	var traque := _draugr("traque", 50.0, -110.0, false)   # ~150 m, en combat
	var mario := _draugr("mario", 40.0, -80.0, false)      # ~141 m, marionnette (invité)
	mario.set("marionnette", true)
	await _images(20)
	var p_loin: Vector3 = loin.global_position
	traque.set("etat", TRAQUE)
	gel.passe()
	_verif(_actif(pres), "100 m (encore visible) : jamais gelé")
	_verif(_actif(bord), "115 m (bande d'hystérésis, éveillé) : pas gelé")
	_verif(loin.est_gele() and not loin.can_process() and not loin.visible, "150 m, en garde : gelé (process coupé, caché)")
	_verif(dort.est_gele() and not dort.can_process(), "150 m, endormi : gelé")
	_verif(not traque.est_gele() and traque.can_process(), "150 m, en combat (traque) : jamais gelé")
	_verif(not mario.est_gele() and mario.can_process(), "marionnette (coop, invité) : jamais touchée")
	var cs := loin.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if cs == null:
		for c in loin.get_children():
			if c is CollisionShape3D:
				cs = c
	_verif(cs != null and not cs.disabled, "gelé : la collision reste en place")
	await _images(30)
	_verif(loin.global_position.distance_to(p_loin) < 0.01, "gelé : il ne bouge plus (%.3f m)" % loin.global_position.distance_to(p_loin))
	# --- bande d'hystérésis : un draugr gelé à 115 m reste gelé ; sous 110 m il se réveille
	_placer_joueur(-75.0, -100.0)     # loin à 125 m, bord à 90 m
	gel.passe()
	_verif(loin.est_gele(), "125 m : toujours gelé")
	_placer_joueur(-65.0, -100.0)     # loin à 115 m
	gel.passe()
	_verif(loin.est_gele(), "115 m (hystérésis) : toujours gelé")
	_placer_joueur(-45.0, -100.0)     # loin à 95 m, dort à ~96 m
	gel.passe()
	_verif(_actif(loin) and not loin.has_meta(GEL.META), "95 m : dégelé (process repris, visible)")
	_verif(_actif(dort), "95 m : l'endormi est dégelé")
	await _images(60)
	var h: float = m.hauteur(loin.global_position.x, loin.global_position.z)
	var dxz := Vector2(loin.global_position.x - p_loin.x, loin.global_position.z - p_loin.z).length()
	_verif(dxz < 0.5, "réveil : pas de téléportation (%.2f m à l'horizontale en 1 s)" % dxz)
	_verif(absf(loin.global_position.y - h) < 0.4 and loin.is_on_floor(), "réveil : il tient sur le sol (écart %.2f m, au sol %s)" % [loin.global_position.y - h, loin.is_on_floor()])
	_verif(int(loin.get("etat")) == 2, "réveil : il reprend sa garde (état %d)" % int(loin.get("etat")))
	# --- alerté pendant le gel : dégelé par alerter(), et la passe suivante ne le regèle pas (il traque)
	_placer_joueur(-100.0, -100.0)
	gel.passe()
	_verif(loin.est_gele(), "de nouveau à 150 m : regelé")
	loin.alerter()
	_verif(not loin.est_gele() and loin.can_process(), "alerté pendant le gel : dégelé par alerter()")
	gel.passe()
	_verif(not loin.est_gele() and not loin.has_meta(GEL.META), "alerté (traque) : la passe ne le regèle pas et l'oublie")
	# --- gelé puis devenu marionnette (invité reconnecté après une fenêtre hors ligne) : la passe le DÉGÈLE (contradictoire STABILITE_COOP P1)
	_verif(dort.est_gele() and dort.has_meta(GEL.META), "loin, endormi : gelé par la distance")
	dort.set("marionnette", true)
	gel.passe()
	_verif(not dort.est_gele() and dort.can_process() and not dort.has_meta(GEL.META), "gelé puis marionnette : dégelé, plus suivi")
	dort.set("marionnette", false)
	# --- sous terre : le gel du dehors ne réveille pas un draugr gelé par la distance ; au retour, dégel en mode hérité
	var sous := dort
	gel.passe()
	_verif(sous.est_gele(), "avant la descente : l'endormi lointain est gelé")
	m._sous_terre(true)
	await _images(3)
	_placer_joueur(40.0, -90.0)       # tout près de lui, mais sous terre la passe ne fait rien
	gel.passe()
	_verif(sous.est_gele() and not sous.can_process(), "sous terre : la distance ne touche à rien, il reste gelé")
	m._sous_terre(false)
	await _images(3)
	_verif(sous.est_gele() and not sous.can_process(), "retour dehors : _geler_exterieur ne l'a pas réveillé à tort")
	gel.passe()
	_verif(_actif(sous) and sous.process_mode == Node.PROCESS_MODE_INHERIT, "retour dehors, joueur proche : dégelé en mode hérité")
	# --- passe minutée (process réel) : un draugr lointain est gelé en moins d'une seconde
	_placer_joueur(-100.0, -100.0)
	var minute := _draugr("minute", 50.0, -95.0, false)
	gel.process_mode = Node.PROCESS_MODE_INHERIT
	for i in 60:
		await process_frame
	_verif(minute.est_gele(), "passe minutée : gelé en moins d'une seconde")
	gel.process_mode = Node.PROCESS_MODE_DISABLED
	# --- villageois éveillés loin des joueurs (LOD 2) : process coupé, repris de près (comme les gardes)
	var civils: Array = []
	for c: Dictionary in m.vie.civils:
		var n: Node = c["n"]
		if is_instance_valid(n) and not n.est_endormi() and n.get("remplace") == null:
			civils.append(n)
	_verif(civils.size() >= 3, "villageois éveillés : %d" % civils.size())
	_placer_joueur(-110.0, -110.0)    # village (44, 40) à ~215 m
	m.vie.tick()
	var geles := 0
	for n: Node in civils:
		if int(n.get("lod")) == 2 and not n.can_process() and not n.visible:
			geles += 1
	_verif(geles == civils.size(), "loin : %d / %d villageois éveillés en LOD 2 gelés (process coupé)" % [geles, civils.size()])
	_placer_joueur(m.VILLAGE.x, m.VILLAGE.z + 6.0)
	m.vie.tick()
	var repris := 0
	for n: Node in civils:
		if n.est_endormi() or (int(n.get("lod")) < 2 and n.can_process()):
			repris += 1
	_verif(repris == civils.size(), "de près : %d / %d villageois repris" % [repris, civils.size()])
	print("ECHECS : %d" % _echecs if _echecs > 0 else "TEST GEL DISTANCE : OK")
	quit(1 if _echecs > 0 else 0)
