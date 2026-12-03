extends SceneTree
## Audit lot F (technical_audit/lots/LOT_F.md) : états bloqués du joueur, scène test_magie, sans fenêtre :
##   godot --headless --fixed-fps 60 --path . --script res://outils/test_etats_joueur.gd -- --nouvelle
## C1 : mort / dialogue pendant une canalisation ou une télékinésie -> plus rien d'actif, aucun dégât après, rien ne reprend à la résurrection.
## C2 : dialogue / mort pendant un coup lourd chargé -> coup annulé (jamais d'ATTAQUE_LOURDE), mannequin intact.
## C3 : dialogue / mort arc bandé -> aucune flèche tirée, flèche gardée.
## C4 : arrêt du temps, une entité libérée pendant l'arrêt -> les autres ennemis repartent.

const SCENE := preload("res://scenes/test_magie.tscn")
const DT := 1.0 / 60.0

var _ok := true
var _n := 0
var s: Node3D
var j: CharacterBody3D
var mains: Node3D
var magie: MainSort

func _init() -> void:
	_tester.call_deferred()

func _verif(cond: bool, msg: String) -> void:
	_n += 1
	print(("OK     " if cond else "ECHEC  ") + msg)
	if not cond:
		_ok = false

func _sim(t: float) -> void:
	for i in roundi(t / DT):
		mains.avancer(DT)
		await physics_frame

func _total() -> float:
	return s.total_degats()

func _calmer_mannequins() -> void:
	for m in [s.mannequin, s.mannequin2, s.mannequin3]:
		var st := Statuts.de(m, false)
		if st != null:
			st.actifs.clear()

func _reset(pos := Vector3(0, 0, 1.2)) -> void:
	j.mort = false
	j.en_dialogue = false
	for m in ["gauche", "droite"]:
		magie._couper(m, false)
		magie.inc[m].changer(Incantation.REPOS)
		magie.inc[m].tenu = false
		magie.inc[m].tampon = -1.0
	magie.tk.tout_lacher()
	magie.recharges.clear()
	j.mana = j.mana_max
	j.vie = j.vie_max
	j.vigueur = j.vigueur_max
	mains.combat.forcer(EtatCombat.REPOS)
	mains.entrees.relacher()
	mains.entrees.tampon = -1.0
	_calmer_mannequins()
	for m in [s.mannequin, s.mannequin2, s.mannequin3]:
		m.total = 0.0
		m.coups.clear()
	s.placer_joueur(pos, 0.0)
	await _sim(0.3)

func _viser_point(c: Vector3) -> void:
	for k in 3:
		var d: Vector3 = c - j.camera.global_position
		j.rotation.y = atan2(-d.x, -d.z)
		j.tete.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
		await physics_frame

func _rien_actif() -> bool:
	for m in ["gauche", "droite"]:
		var i: Incantation = magie.inc[m]
		if i.active() or i.tenu:
			return false
	return not magie.tk.tient("gauche") and not magie.tk.tient("droite")

func _tester() -> void:
	RetourCoups.arret_actif = false
	RetourImpact.arret_actif = false
	s = SCENE.instantiate()
	s.options = {"draugr": "aucun", "sans-aide": ""}
	root.add_child(s)
	j = s.joueur
	mains = j.mains
	magie = mains.magie
	magie.eq.apprendre_tout()
	mains.pas_manuel = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for i in 20:
		await physics_frame
	for cause in ["mort", "dialogue"]:
		await _canalisation(cause)
		await _telekinesie(cause)
		await _coup_charge(cause)
	await _arret_temps()
	for cause in ["mort", "dialogue"]:
		await _arc(cause)
	print("ECHECS : %d" % (0 if _ok else 1), "  (", _n, " vérifications)")
	quit(0 if _ok else 1)

func _couper_par(cause: String) -> void:
	if cause == "mort":
		j.vie = 0.0
		j.mort = true
	else:
		j.en_dialogue = true

func _rendre(cause: String) -> void:
	if cause == "mort":
		j.vie = j.vie_max
		j.mort = false
	else:
		j.en_dialogue = false

# ------------------------------------------------------------------ C1 : canalisation

func _canalisation(cause: String) -> void:
	magie.equiper("droite", "epee")
	magie.equiper("gauche", "jet_flammes")
	await _reset()
	magie.appuyer("gauche")      # bouton tenu, jamais relâché par le test
	await _sim(0.8)
	_verif(magie.inc["gauche"].etat == Incantation.CANALISE and _total() > 1.0, "[%s] contrôle : jet de flammes canalisé, le mannequin brûle (%.1f)" % [cause, _total()])
	_couper_par(cause)
	await _sim(0.1)
	_verif(_rien_actif(), "[%s] canalisation coupée, bouton oublié (état %d)" % [cause, magie.inc["gauche"].etat])
	_calmer_mannequins()
	var t0 := _total()
	var m0: float = j.mana
	await _sim(1.0)
	_verif(absf(_total() - t0) < 0.01, "[%s] aucun dégât après la coupure (%.2f -> %.2f)" % [cause, t0, _total()])
	_verif(j.mana >= m0 - 0.01, "[%s] plus de mana dépensée (%.1f -> %.1f)" % [cause, m0, j.mana])
	_rendre(cause)
	await _sim(0.6)
	_verif(_rien_actif() and absf(_total() - t0) < 0.01, "[%s] après la reprise : le sort ne repart pas tout seul" % cause)

# ------------------------------------------------------------------ C1 : télékinésie

func _telekinesie(cause: String) -> void:
	magie.equiper("droite", "epee")
	magie.equiper("gauche", "telekinesie")
	await _reset(Vector3(0, 0, 4.0))
	var chaise := CorpsTelekinesie.creer("pq_chaise", s, Transform3D(Basis(), Vector3(0.4, 0.0, 1.2)))
	await _sim(1.0)
	await _viser_point(Telekinesie.centre(chaise))
	magie.appuyer("gauche")
	await _sim(0.5)
	_verif(magie.tk.tient("gauche"), "[%s] contrôle : chaise saisie en télékinésie" % cause)
	_couper_par(cause)
	await _sim(0.1)
	_verif(_rien_actif(), "[%s] télékinésie : l'objet est lâché, plus rien d'actif" % cause)
	_verif(is_instance_valid(chaise) and chaise.gravity_scale > 0.5, "[%s] l'objet retrouve sa gravité" % cause)
	var p0 := chaise.global_position
	j.global_position += Vector3(6, 0, 0)      # le joueur s'éloigne (réapparition) : l'objet ne le suit pas
	await _sim(1.0)
	_verif(chaise.global_position.distance_to(j.global_position) > 3.0 and Vector2(chaise.global_position.x - p0.x, chaise.global_position.z - p0.z).length() < 1.5, "[%s] l'objet ne suit plus le joueur" % cause)
	_rendre(cause)
	await _sim(0.4)
	_verif(not magie.tk.tient("gauche"), "[%s] après la reprise : pas de nouvelle saisie seule" % cause)
	chaise.queue_free()

# ------------------------------------------------------------------ C2 : coup lourd chargé

func _coup_charge(cause: String) -> void:
	magie.equiper("droite", "epee")
	magie.equiper("gauche", "vide")
	await _reset()
	mains.entrees.appuyer()      # bouton tenu : la charge s'arme
	var vu_charge := false
	for k in 90:
		await _sim(DT)
		if mains.combat.etat == EtatCombat.CHARGE_LOURDE:
			vu_charge = true
			break
	await _sim(0.3)
	_verif(vu_charge and mains.combat.etat == EtatCombat.CHARGE_LOURDE, "[%s] contrôle : coup lourd en charge (%s)" % [cause, mains.combat.nom()])
	var t0 := _total()
	_couper_par(cause)
	var lourd := false
	for k in 60:
		await _sim(DT)
		if mains.combat.etat in [EtatCombat.ATTAQUE_LOURDE, EtatCombat.RECUPERATION]:
			lourd = true
	_verif(not lourd and mains.combat.etat in [EtatCombat.REPOS, EtatCombat.MOUVEMENT], "[%s] charge annulée, aucun coup lourd (%s)" % [cause, mains.combat.nom()])
	_verif(absf(_total() - t0) < 0.01, "[%s] mannequin intact (%.1f -> %.1f)" % [cause, t0, _total()])
	_rendre(cause)
	mains.entrees.relacher()
	for k in 40:
		await _sim(DT)
		if mains.combat.etat in [EtatCombat.ATTAQUE_LOURDE]:
			lourd = true
	_verif(not lourd, "[%s] après la reprise : le coup ne part pas en retard" % cause)

# ------------------------------------------------------------------ C3 : arc bandé

func _arc(cause: String) -> void:
	await _reset(Vector3(0, 0, 4.0))
	var arc: ArcJoueur = j.arc
	arc.souris_reelle = false
	if not j.inventaire.a("arc_chasseur"):
		j.inventaire.ajouter("arc_chasseur", 1)
	j.inventaire.ajouter("fleche", 10)
	if not arc.actif:
		_verif(arc.equiper() == "", "[%s] arc équipé" % cause)
	await _sim(0.6)
	var f0: int = j.inventaire.nombre("fleche")
	var tirs0: int = arc.tirs
	arc.appuyer()
	await _sim(0.7)
	_verif(arc.etat == ArcJoueur.BANDE and arc.tension > 0.3, "[%s] contrôle : arc bandé (tension %.2f)" % [cause, arc.tension])
	_couper_par(cause)
	await _sim(0.5)
	_verif(arc.tirs == tirs0 and j.inventaire.nombre("fleche") == f0, "[%s] aucune flèche tirée (tirs %d -> %d, flèches %d -> %d)" % [cause, tirs0, arc.tirs, f0, j.inventaire.nombre("fleche")])
	_verif(arc.etat == ArcJoueur.REPOS and not arc.tenu_force, "[%s] bandage annulé, bouton oublié" % cause)
	_rendre(cause)
	await _sim(0.8)
	_verif(arc.tirs == tirs0 and arc.etat == ArcJoueur.REPOS, "[%s] après la reprise : pas de bandage ni de tir seuls" % cause)
	arc.ranger()
	await _sim(0.3)

# ------------------------------------------------------------------ C4 : arrêt du temps + entité libérée

func _arret_temps() -> void:
	await _reset()
	var a := ArretTemps.obtenir()
	var d1: CharacterBody3D = s.creer_draugr(Vector3(4.0, 0, -6.0), false)
	var d2: CharacterBody3D = s.creer_draugr(Vector3(-4.0, 0, -6.0), false)
	var d3: CharacterBody3D = s.creer_draugr(Vector3(0.0, 0, -9.0), false)
	for d in [d1, d2, d3]:
		d.vie_max = 400.0
		d.vie = 400.0
		d.alerter()
	var mode2: int = d2.process_mode
	await _sim(1.0)
	a._sur_debut(1, 1, {"p": Vector3(0, 1.6, 0), "d": Vector3.FORWARD, "duree": 2.0})
	await _sim(0.3)
	_verif(ArretTemps.actif() and ArretTemps.est_fige(d1) and ArretTemps.est_fige(d2) and ArretTemps.est_fige(d3), "contrôle : arrêt du temps actif, 3 draugrs figés")
	d1.queue_free()      # entité libérée pendant l'arrêt (bête de la faune, cadavre nettoyé…)
	await _sim(0.6)      # une vérification périodique passe sur l'entrée libérée
	d3.free()            # libération immédiate, juste avant la reprise
	await _sim(1.6)
	_verif(not ArretTemps.actif(), "reprise : l'arrêt est terminé")
	_verif(is_instance_valid(d2) and d2.process_mode == mode2 and d2.process_mode != Node.PROCESS_MODE_DISABLED, "l'ennemi restant repart (mode rendu : %d)" % d2.process_mode)
	_verif((d2 as CollisionObject3D).disable_mode == CollisionObject3D.DISABLE_MODE_REMOVE, "collision de l'ennemi restant rendue")
	var p0 := d2.global_position
	await _sim(1.0)
	_verif(d2.global_position.distance_to(p0) > 0.1, "il bouge de nouveau (%.2f m en 1 s)" % d2.global_position.distance_to(p0))
	d2.queue_free()
	await _sim(0.2)
