extends SceneTree
## Sort « Arrêt du temps » (scripts/magie/arret_temps.gd, docs/ARRET_TEMPS.md), sans fenêtre, scène test_magie :
##   godot --headless --fixed-fps 60 --path . --script res://outils/test_arret_temps.gd -- --nouvelle
## Mana pleine / non pleine (refus), coût = toute la mana, recharge, ennemi et flèche ennemie figés 5 s, flèche du joueur et lanceur libres,
## coup sur un figé (dégâts appliqués, collision gardée), ragdoll et objet physique gelés, particules en pause, reprise (modes rendus),
## hôte / invité (messages réseau simulés : demande validée par l'hôte, début accepté seulement de l'hôte), sort de départ.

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

func _tester() -> void:
	RetourCoups.arret_actif = false
	RetourImpact.arret_actif = false
	s = SCENE.instantiate()
	s.options = {"draugr": "aucun", "sans-aide": ""}
	root.add_child(s)
	j = s.joueur
	mains = j.mains
	magie = mains.magie
	mains.pas_manuel = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for i in 20:
		await physics_frame
	var eq := magie.eq
	_verif(eq.catalogue.get("sorts_depart", []).has("arret_temps"), "« arret_temps » est dans les sorts de départ (inventaire.json)")
	var sort := eq.sort_par_id("arret_temps")
	_verif(sort != null and sort.nom == "Arrêt du temps" and sort.ecole == "esprit" and sort.portee_mode == DonneesSort.Portee.ARRET_TEMPS, "sort chargé : nom, école esprit, portée ARRET_TEMPS")
	_verif(sort != null and sort.recharge >= 60.0, "recharge ≥ 60 s (%.0f)" % (sort.recharge if sort != null else -1.0))
	_verif(IconesCombat.connu("arret_temps"), "icône pixel du sort")
	if not eq.sorts_connus.has("arret_temps"):
		eq.sorts_connus.append("arret_temps")
	eq.equiper("gauche", "arret_temps")
	_verif(String(eq.mains["gauche"].get("id", "")) == "arret_temps", "équipé en main gauche")

	# --- 1. mana non pleine : refus, rien de dépensé ---
	j.mana = j.mana_max - 5.0
	var m0: float = j.mana
	magie.appuyer("gauche")
	await _sim(0.8)
	magie.relacher("gauche")
	_verif(not ArretTemps.actif(), "mana non pleine : le sort ne part pas")
	_verif(absf(j.mana - m0) < 0.5 or j.mana > m0, "mana non pleine : rien dépensé (%.1f -> %.1f)" % [m0, j.mana])
	_verif(String(magie.refus.get("gauche", "")).begins_with("Pas assez de mana"), "message de refus : « %s »" % magie.refus.get("gauche", ""))
	await _sim(0.5)

	# --- 2. mise en place : un draugr actif (marche vers le joueur), une flèche ennemie, un ragdoll, un objet physique, des particules ---
	var d: CharacterBody3D = s.creer_draugr(Vector3(4.0, 0, -6.0), false)
	d.vie_max = 400.0
	d.vie = 400.0
	d.alerter()
	await _sim(1.0)
	var p_avant: Vector3 = d.global_position
	await _sim(0.5)
	_verif(d.global_position.distance_to(p_avant) > 0.15, "contrôle : le draugr marche hors arrêt (%.2f m en 0,5 s)" % d.global_position.distance_to(p_avant))
	var fleche: Projectile = null   # tirée juste avant le lancement, vers le haut : elle vole 4 s sans toucher le décor
	var fleche_j := Projectile.tirer_joueur(s, Vector3(3, 1.6, 2), Vector3(0, 0.05, -1), j, 10.0, 30.0, false)
	var os_rb := RigidBody3D.new()   # objet physique en chute libre
	os_rb.add_child(_forme())
	s.add_child(os_rb)
	os_rb.global_position = Vector3(-2, 6, -2)
	var pa := GPUParticles3D.new()
	s.add_child(pa)
	pa.global_position = Vector3(2, 1, 0)
	var pa_joueur := GPUParticles3D.new()
	j.add_child(pa_joueur)
	await _sim(0.1)
	var flj0: Vector3 = fleche_j.global_position
	var j0: Vector3 = j.global_position

	# --- 3. lancement avec la mana pleine ---
	j.mana = j.mana_max
	var mode_d: int = d.process_mode
	magie.appuyer("gauche")
	await _sim(0.3)
	fleche = Projectile.tirer(s, Vector3(-3, 1.4, -6), Vector3(0.3, 1.0, 0.2).normalized(), d, 5.0, j)
	os_rb.global_position = Vector3(-2, 8, -2)
	os_rb.linear_velocity = Vector3(0, -1, 0)
	await _sim(0.6)
	magie.relacher("gauche")
	var rb0: Vector3 = os_rb.global_position
	_verif(ArretTemps.actif(), "mana pleine : l'arrêt du temps est actif (reste %.1f s)" % ArretTemps.reste())
	_verif(j.mana < 0.01, "toute la mana est dépensée (reste %.2f)" % j.mana)
	_verif(float(magie.recharges.get("arret_temps", 0.0)) > 55.0, "recharge posée (%.0f s)" % float(magie.recharges.get("arret_temps", 0.0)))
	_verif(ArretTemps.est_fige(d) and d.process_mode == Node.PROCESS_MODE_DISABLED, "ennemi figé (process désactivé)")
	_verif(ArretTemps.est_fige(fleche), "flèche ennemie figée")
	_verif(not ArretTemps.est_fige(fleche_j) and fleche_j.process_mode != Node.PROCESS_MODE_DISABLED, "flèche du joueur libre")
	_verif(j.process_mode != Node.PROCESS_MODE_DISABLED and not ArretTemps.est_fige(j), "lanceur libre")
	_verif(pa.speed_scale == 0.0 and pa_joueur.speed_scale > 0.0, "particules du monde en pause, celles du joueur non")
	_verif(os_rb.freeze, "objet physique en mouvement gelé")
	var pd: Vector3 = d.global_position
	var fl1: Vector3 = fleche.global_position
	var vie_d: float = d.vie
	await _sim(2.0)
	_verif(d.global_position.distance_to(pd) < 0.005, "ennemi immobile 2 s (%.4f m)" % d.global_position.distance_to(pd))
	_verif(fleche.global_position.distance_to(fl1) < 0.005 and is_instance_valid(fleche), "flèche ennemie immobile en l'air (%.4f m)" % fleche.global_position.distance_to(fl1))
	_verif(fleche_j.global_position.distance_to(flj0) > 1.0 or not is_instance_valid(fleche_j) or fleche_j.plantee, "flèche du joueur a volé")
	_verif(os_rb.global_position.distance_to(rb0) < 0.02, "objet physique immobile")
	# lanceur libre : il avance
	j.velocity = Vector3(0, 0, -3)
	await _sim(0.5)
	_verif(j.is_physics_processing() and j.global_position.distance_to(j0) > 0.05, "le lanceur reste libre (physique active, %.2f m)" % j.global_position.distance_to(j0))
	# coup sur un figé
	var r: String = d.recevoir_coup(30.0, d.global_position * 2.0 + Vector3(0, 1, -1), true, {})   # par derrière, coup puissant : ni garde ni parade
	_verif(d.vie < vie_d - 1.0, "coup sur un ennemi figé : dégâts appliqués (%.0f -> %.0f, %s)" % [vie_d, d.vie, r])
	_verif(d.process_mode == Node.PROCESS_MODE_DISABLED and d.global_position.distance_to(pd) < 0.05, "...et il reste figé en place")
	var co: CollisionObject3D = d
	_verif(co.disable_mode == CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE, "collision gardée (frappable)")
	_verif(ArretTemps.reste() > 1.0 and ArretTemps.reste() < 2.6, "temps restant cohérent (%.2f s)" % ArretTemps.reste())
	# recast refusé pendant l'arrêt
	_verif(ArretTemps.refus(j) != "", "relance refusée pendant l'arrêt (« %s »)" % ArretTemps.refus(j))

	# --- 4. reprise ---
	await _sim(2.3)
	_verif(not ArretTemps.actif(), "reprise : l'arrêt est terminé")
	_verif(d.process_mode == mode_d, "ennemi : mode de process rendu")
	_verif((d as CollisionObject3D).disable_mode == CollisionObject3D.DISABLE_MODE_REMOVE, "collision : disable_mode rendu")
	_verif(not os_rb.freeze and pa.speed_scale > 0.0, "objet physique et particules rendus")
	var p_rep: Vector3 = d.global_position
	var f_rep: Vector3 = fleche.global_position if is_instance_valid(fleche) else Vector3.INF
	await _sim(0.7)
	_verif(d.global_position.distance_to(p_rep) > 0.1 or d.vie <= 0.0, "l'ennemi repart après la reprise (%.2f m)" % d.global_position.distance_to(p_rep))
	_verif(not is_instance_valid(fleche) or f_rep == Vector3.INF or fleche.global_position.distance_to(f_rep) > 0.5, "la flèche ennemie repart")
	_verif(os_rb.global_position.y < rb0.y - 0.5 or os_rb.sleeping, "l'objet physique retombe")
	await _sim(0.5)
	# recharge
	j.mana = j.mana_max
	magie.inc["gauche"].changer(Incantation.REPOS)
	magie.appuyer("gauche")
	await _sim(0.5)
	magie.relacher("gauche")
	_verif(not ArretTemps.actif() and String(magie.refus.get("gauche", "")).begins_with("Recharge"), "recharge : « %s »" % magie.refus.get("gauche", ""))
	_verif(j.mana >= j.mana_max - 0.5, "recharge : la mana n'est pas dépensée")

	# --- 5. coop simulée : l'hôte décide ---
	# invité : un début venu d'un autre pair que l'hôte est ignoré ; un début de l'hôte fige (alliés libres)
	var a := ArretTemps.obtenir()
	var d2: CharacterBody3D = s.creer_draugr(Vector3(-4.0, 0, -6.0), false)
	await _sim(0.3)
	a._sur_debut(2, 2, {"p": Vector3.ZERO, "d": Vector3.FORWARD, "duree": 5.0})
	_verif(not ArretTemps.actif(), "invité : un « début » d'un autre invité est ignoré")
	a._sur_debut(1, 3, {"p": Vector3(0, 1.6, 0), "d": Vector3.FORWARD, "duree": 5.0})
	_verif(ArretTemps.actif() and ArretTemps.est_fige(d2) and not ArretTemps.est_fige(j), "invité : le « début » de l'hôte fige les ennemis, pas le joueur local")
	await _sim(5.2)
	_verif(not ArretTemps.actif() and d2.process_mode != Node.PROCESS_MODE_DISABLED, "invité : reprise après 5 s")
	# hôte (solo = hôte) : une demande d'un pair inconnu est refusée
	a._sur_demande(9, 9, {"p": Vector3.ZERO, "d": Vector3.FORWARD})
	_verif(not ArretTemps.actif(), "hôte : demande d'un pair inconnu refusée (hors ligne : aucun registre)")
	# nouvel ennemi pendant l'arrêt : figé aussi
	a._sur_debut(1, 1, {"p": Vector3(0, 1.6, 0), "d": Vector3.FORWARD, "duree": 2.0})
	var d3: CharacterBody3D = s.creer_draugr(Vector3(0.0, 0, -9.0), false)
	await _sim(0.2)
	_verif(ArretTemps.est_fige(d3), "ennemi apparu pendant l'arrêt : figé")
	await _sim(2.2)
	_verif(not ArretTemps.actif() and d3.process_mode != Node.PROCESS_MODE_DISABLED, "reprise du nouvel ennemi")
	_verif(ArretTemps.journal.size() >= 4, "journal : %d lignes" % ArretTemps.journal.size())
	print("ECHECS : %d" % (0 if _ok else 1), "  (", _n, " vérifications)")
	quit(0 if _ok else 1)

func _forme() -> CollisionShape3D:
	var c := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 0.3
	c.shape = sp
	return c
