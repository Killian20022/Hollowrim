extends Node
## Chantier net/respawn_bloque : après « à terre » -> mort (30 s sans secours) -> réapparition, le joueur doit pouvoir bouger/agir
## (joueur.en_dialogue retombé, mort/a_terre faux), pour l'HÔTE comme pour l'INVITÉ. 2 instances headless :
##   godot --headless --path . res://outils/test_respawn_coop.tscn -- --role=hote|invite --port=24821
## Imprime « TEST_RESPAWN <role> OK|ECHEC ».

class FauxMonde extends Node3D:
	var joueur: CharacterBody3D
	var village: Node3D
	var cycle: Node
	var hud: Node
	var dialogue: Control
	var vie: Node
	var faune: Node
	var marchand: Node

const JOUEUR := preload("res://scripts/joueur.gd")

var _role := "hote"
var _port := 24821
var _ok := true
var _res: Node
var _joueur: CharacterBody3D
var _monde: FauxMonde
var _vus := {}
var _point := Vector3(0, 0.1, 0)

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

func _pause(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _barriere(nom: String) -> void:
	_res.envoyer_evenement("sync", nom, null)
	if not await _attendre(func() -> bool: return _vus.has(nom), 60.0):
		_verif(false, "barrière « %s » jamais atteinte" % nom)
		_fin()

func _fin() -> void:
	print("TEST_RESPAWN %s %s" % [_role, "OK" if _ok else "ECHEC"])
	await _pause(0.5)
	get_tree().quit(0 if _ok else 1)

## Mort puis réapparition (même chaîne que monde.gd : deces -> ressusciter au point de départ).
func _mort_et_reapparition(titre: String) -> void:
	_joueur.call("_vaincu")
	var at := ATerre.de(_joueur)
	_verif(_joueur.a_terre and _joueur.en_dialogue, "%s : tombe à terre (gelé)" % titre)
	at.reste = 0.05          # 30 s écoulées sans secours
	await _attendre(func() -> bool: return _joueur.mort, 3.0)   # _mourir -> deces -> (monde) ressusciter
	_verif(_joueur.mort or _joueur.vie > 0.0, "%s : mort constatée" % titre)
	await _pause(0.3)

func _lancer() -> void:
	_res = get_node("/root/Reseau")
	_res.abonner("sync", func(_e: int, id: Variant, _d: Variant) -> void: _vus[String(id)] = true)
	_monde = FauxMonde.new()
	_monde.name = "Monde"
	get_tree().root.add_child(_monde)
	var sol := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 1, 400)
	col.shape = box
	sol.add_child(col)
	sol.position = Vector3(0, -0.5, 0)
	_monde.add_child(sol)
	_joueur = CharacterBody3D.new()
	_joueur.set_script(JOUEUR)
	_joueur.name = "Joueur"
	_joueur.position = _point if _role == "hote" else Vector3(2.0, 0.1, 0)
	_monde.add_child(_joueur)
	_monde.joueur = _joueur
	await _pause(0.5)
	_joueur.set("est_local", true)
	# relais de monde.gd (sans fondu) : à la mort, réapparition au point de départ
	_joueur.deces.connect(func() -> void: _joueur.ressusciter(_joueur.position + Vector3(0, 0, 5), 0.0))
	if _role == "hote":
		_verif(_res.heberger(_port) == OK, "heberger() OK")
		print("HOTE_PRET")
		await _attendre(func() -> bool: return _res.joueurs().size() > 1, 240.0)
	else:
		_verif(_res.rejoindre("127.0.0.1", _port) == OK, "rejoindre() OK")
		await _attendre(func() -> bool: return _res.joueurs().size() > 1 and _res.mon_id() > 1, 90.0)
	_verif(_res.joueurs().size() == 2, "2 joueurs en ligne")
	await _barriere("connectes")
	# tour 1 : l'hôte tombe, meurt, réapparaît ; tour 2 : l'invité. L'autre reste debout (sinon mort immédiate sans « à terre »).
	for tour in ["hote", "invite"]:
		if tour == _role:
			await _mort_et_reapparition(tour)
			_verif(not _joueur.mort and not _joueur.a_terre and _joueur.vie > 0.0, "%s : réapparu (mort/a_terre faux, PV > 0)" % tour)
			_verif(not _joueur.en_dialogue, "%s : contrôles rendus (en_dialogue faux) — sinon FIGÉ" % tour)
			# entrée réelle : avant maintenu 0,6 s -> le joueur avance
			var p0 := _joueur.global_position
			Input.action_press("avant")
			await _pause(0.6)
			Input.action_release("avant")
			var d := _joueur.global_position.distance_to(p0)
			_verif(d > 0.5, "%s : le joueur marche après la réapparition (%.2f m)" % [tour, d])
		await _barriere("fin_" + tour)
		await _pause(0.3)
	_fin()
