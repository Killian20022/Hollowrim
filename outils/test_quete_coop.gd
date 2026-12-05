extends Node
## Lot Q (technical_audit/lots/LOT_CORR_Q.md, COOP #5 = STABILITE_COOP §5) : DOUBLE RÉCOMPENSE de quête quand l'invité finit une quête
## pendant que l'hôte est perdu (monde miroir orphelin), puis se reconnecte. UNE instance (hôte ou invité), lancée deux fois par
## outils/test_quete_coop.sh : godot --headless --path . res://outils/test_quete_coop.tscn -- --role=hote|invite --port=25391
## Imprime « TEST ok / ECHEC … » puis « TEST_QUETE_COOP <role> OK|ECHEC ».
##   A  l'invité rend « expedition_sigrun » pendant la coupure, se reconnecte, puis refait la dernière étape (comme un joueur dont la
##      quête est revenue en arrière) : UNE seule récompense chez lui, une chez l'hôte, quête finie chez les deux, objet remis une fois.
##   B  même chose avec « veille_mine », mais l'hôte ne reçoit RIEN de ce que l'invité renvoie à la reprise (opérations perdues) et le
##      registre de l'invité passe par la sauvegarde du personnage (export -> SauvegardeMulti.separer -> import) : toujours UNE récompense.

class FauxCycle extends Node:
	var heure := 12.0
	var jour := 1

class FauxHud extends Control:
	var avis_recus: Array = []
	func avis(t: String) -> void:
		avis_recus.append(t)
	func annonce(_a: String, _b: String) -> void:
		pass
	func objectif_change() -> void:
		pass

class FauxMonde extends Node3D:
	var joueur: CharacterBody3D
	var cycle: Node
	var hud: Node
	var quetes: Node

const JOUEUR := preload("res://scripts/joueur.gd")
const QUETES := preload("res://scripts/quetes.gd")
const CLE_SAUVEGARDE := "quetes_avancees"

var _role := "hote"
var _port := 25391
var _ok := true
var _res: Node
var _monde: FauxMonde
var _joueur: CharacterBody3D
var _hud: FauxHud
var _q: Node
var _vus := {}
var _ops_jetees := 0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="):
			_role = a.substr(7)
		elif a.begins_with("--port="):
			_port = int(a.substr(7))
	_lancer.call_deferred()

func _verif(cond: bool, msg: String) -> void:
	print(("TEST ok     " if cond else "TEST ECHEC  ") + "[" + _role + "] " + msg)
	if not cond:
		_ok = false

func _attendre(cond: Callable, delai: float) -> bool:
	var t := 0.0
	while not cond.call() and t < delai:
		await get_tree().create_timer(0.05).timeout
		t += 0.05
	return cond.call()

func _barriere(nom: String) -> void:
	_res.envoyer_evenement("sync", nom, null)
	if not await _attendre(func() -> bool: return _vus.has(nom), 60.0):
		_verif(false, "barrière « %s » jamais atteinte" % nom)
		print("TEST_QUETE_COOP %s ECHEC" % _role)
		get_tree().quit(1)

func _inv() -> Inventaire:
	return _joueur.inventaire

func _etapes(qid: String) -> Array:
	var r: Array = []
	for qq: Dictionary in _q.donnees["quetes"]:
		if qq["id"] == qid:
			for e: Dictionary in qq["etapes"]:
				r.append(String(e["declencheur"]).split("|")[0])
	return r

## Hôte : les opérations de quête des invités sont jetées (reprise perdue : scénario B).
func _jeter_op(_e: int, _id: Variant, _d: Variant) -> void:
	_ops_jetees += 1

func _jeter_ops(actif: bool) -> void:
	var coop: Node = _q.get_node("QuetesCoop")
	if actif:
		_res.desabonner("quete_op", Callable(coop, "_sur_op"))
		_res.abonner("quete_op", _jeter_op)
	else:
		_res.desabonner("quete_op", _jeter_op)
		_res.abonner("quete_op", Callable(coop, "_sur_op"))

func _lancer() -> void:
	_res = get_node("/root/Reseau")
	_res.abonner("sync", func(_e: int, id: Variant, _d: Variant) -> void: _vus[String(id)] = true)
	_monde = FauxMonde.new()
	_monde.name = "Monde"
	get_tree().root.add_child(_monde)
	var cyc := FauxCycle.new()
	_monde.add_child(cyc)
	_monde.cycle = cyc
	_hud = FauxHud.new()
	_monde.add_child(_hud)
	_monde.hud = _hud
	_joueur = CharacterBody3D.new()
	_joueur.set_script(JOUEUR)
	_joueur.name = "Joueur"
	_joueur.position = Vector3(0, 50, 0)
	_monde.add_child(_joueur)
	_monde.joueur = _joueur
	_joueur.set_physics_process(false)
	_q = Node.new()
	_q.set_script(QUETES)
	_q.set("joueur", _joueur)
	_q.set("hud", _hud)
	_q.name = "Quetes"
	_monde.add_child(_q)
	_monde.quetes = _q
	await get_tree().create_timer(0.3).timeout
	_joueur.set("est_local", true)
	_inv().ajouter("pieces", 1000)

	if _role == "hote":
		_verif(_res.heberger(_port) == OK, "heberger() OK")
		print("HOTE_PRET")
		await _attendre(func() -> bool: return _res.joueurs().size() > 1, 540.0)   # l invité peut attendre une place du slot
	else:
		# les deux instances partent ensemble (le .sh prend deux places du slot) : l'hôte peut ne pas écouter encore, on réessaie
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 300000:
			if _res.rejoindre("127.0.0.1", _port) == OK and await _attendre(func() -> bool: return _res.joueurs().size() > 1 and _res.mon_id() > 1, 6.0):
				break
			_res.deconnecter()
			await get_tree().create_timer(1.0).timeout
		_verif(_res.est_en_ligne(), "rejoindre() OK")
	_verif(_res.joueurs().size() == 2, "2 joueurs en ligne")
	await _barriere("connectes")
	await get_tree().create_timer(1.0).timeout      # instantané de connexion appliqué

	await _scenario("A", "expedition_sigrun", "broche_sigrun", false)
	await _scenario("B", "veille_mine", "", true)

	print("TEST_QUETE_COOP %s %s" % [_role, "OK" if _ok else "ECHEC"])
	get_tree().quit(0 if _ok else 1)

## `remis` : objet rendu au donneur (retiré du sac de l'invité qui rend la quête) ; `reprise_perdue` : scénario B.
func _scenario(nom: String, qid: String, remis: String, reprise_perdue: bool) -> void:
	var et: Array = _etapes(qid)
	var n := et.size()
	var gain: int = int(_q.recompense_de(qid).get("pieces", 0))
	_verif(gain > 0 and n >= 2, "%s : quête « %s » : %d étapes, %d pièces de récompense" % [nom, qid, n, gain])
	await _barriere("%s_debut" % nom)
	var pieces0: int = _inv().pieces
	if _role != "hote":
		if remis != "":
			_inv().ajouter(remis, 1)
		# étapes 0 .. n-2 en ligne, par l'hôte
		for i in range(n - 1):
			_q.signaler(et[i])
			await _attendre(func() -> bool: return _q.index(qid) >= i + 1, 8.0)
		_verif(_q.index(qid) == n - 1, "%s : invité, quête à la dernière étape (index %d / %d)" % [nom, _q.index(qid), n])
	await _barriere("%s_avant_coupure" % nom)
	await get_tree().create_timer(0.8).timeout       # laisse partir le « sync » avant que l'invité coupe
	if _role != "hote":
		var res := get_tree().root.get_node_or_null("Resilience")
		_verif(res != null, "%s : Resilience présente" % nom)
		res.set("retour_titre_auto", false)
		res.set("pause_essais", 2.0)
		_res.call("_serveur_perdu")                    # même chemin que la perte détectée (ENet ou silence)
		_verif(bool(_res.get("monde_miroir_orphelin")), "%s : invité orphelin (hôte perdu)" % nom)
		# la dernière étape est faite PENDANT la coupure (dialogue avec le donneur…) : jouée localement, récompense dans le sac
		_q.signaler(et[n - 1])
		_verif(_q.fini(qid), "%s : orphelin, quête finie localement" % nom)
		_verif(_inv().pieces == pieces0 + gain, "%s : orphelin, récompense créditée une fois (+%d)" % [nom, _inv().pieces - pieces0])
		var coop: Node = _q.get_node("QuetesCoop")
		print("TEST info  [invite] %s : opérations gardées pour la reprise : %s" % [nom, str(coop.get("_file"))])
		_verif(await _attendre(func() -> bool: return _res.est_en_ligne() and not bool(_res.get("monde_miroir_orphelin")) and _res.joueurs().size() > 1, 45.0),
			"%s : reconnexion confirmée" % nom)
		await get_tree().create_timer(2.0).timeout   # instantané + éventuelle reprise + état de l'hôte
		if not reprise_perdue:
			# ce qui a été fait pendant la coupure est renvoyé à l'hôte, qui l'arbitre : la quête est finie SANS rien refaire
			_verif(await _attendre(func() -> bool: return _q.fini(qid), 5.0), "%s : reprise : l'hôte a arbitré la fin faite pendant la coupure (index %d / %d)" % [nom, _q.index(qid), n])
		print("TEST info  [invite] %s : après la reprise, file %s, index %d" % [nom, str(_q.get_node("QuetesCoop").get("_file")), _q.index(qid)])
		if reprise_perdue:
			# registre de l'invité : sauvegarde du personnage puis rechargement (le personnage est écrit après la reprise)
			var a: Array = _q.call("exporter_avancees") if _q.has_method("exporter_avancees") else []
			var perso: Dictionary = SauvegardeMulti.separer({CLE_SAUVEGARDE: a, "jour": 3})["personnage"]
			_verif(a.has(qid), "%s : invité, la récompense avancée est inscrite au registre (%s)" % [nom, str(a)])
			_verif(perso.get(CLE_SAUVEGARDE, []) == a, "%s : le registre suit le PERSONNAGE (SauvegardeMulti.separer) : %s" % [nom, str(a)])
			_q.set("recompenses_avancees", {})
			if _q.has_method("importer_avancees"):
				_q.call("importer_avancees", perso.get(CLE_SAUVEGARDE, []))
		await _barriere("%s_retour" % nom)
	else:
		_verif(await _attendre(func() -> bool: return _res.joueurs().size() == 1, 30.0), "%s : hôte : l'invité est parti" % nom)
		if reprise_perdue:
			_jeter_ops(true)
		_verif(await _attendre(func() -> bool: return _res.joueurs().size() >= 2, 60.0), "%s : hôte : l'invité est revenu" % nom)
		await _barriere("%s_retour" % nom)
		if reprise_perdue:
			_jeter_ops(false)
			_verif(_ops_jetees > 0, "%s : hôte : la reprise de l'invité est arrivée et a été jetée (%d opération(s))" % [nom, _ops_jetees])
	await _barriere("%s_reprise" % nom)              # l'hôte traite de nouveau les opérations avant que l'invité refasse l'étape
	# le joueur refait la dernière étape (chez lui la quête est revenue à l'état de l'hôte, ou déjà finie : sans effet)
	if _role != "hote":
		if not _q.fini(qid):
			print("TEST info  [invite] %s : quête revenue à l'index %d, dernière étape refaite" % [nom, _q.index(qid)])
		if remis != "" and _inv().nombre(remis) == 0:
			_inv().ajouter(remis, 1)                 # base : l'objet remis pendant la coupure est redonné pour pouvoir refaire l'étape
		_q.signaler(et[n - 1])
	_verif(await _attendre(func() -> bool: return _q.fini(qid), 10.0), "%s : quête « %s » finie (index %d / %d)" % [nom, qid, _q.index(qid), n])
	await get_tree().create_timer(1.5).timeout
	var recu: int = _inv().pieces - pieces0
	_verif(recu == gain, "%s : %s : UNE seule récompense (+%d pièces, attendu +%d)" % [nom, "invité" if _role != "hote" else "hôte", recu, gain])
	if _role != "hote":
		var reste: Variant = _q.get("recompenses_avancees")
		_verif(reste == null or (reste as Dictionary).is_empty(), "%s : invité, registre des récompenses avancées vidé (%s)" % [nom, str(reste)])
	await _barriere("%s_fin" % nom)
