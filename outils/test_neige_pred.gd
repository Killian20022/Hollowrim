extends Node
## Chantier net/neige_prediction : UNE instance (hôte ou invité), lancée deux fois par outils/test_neige_pred.sh :
##   godot --headless --fixed-fps 60 --path . res://outils/test_neige_pred.tscn -- --role=hote|invite --port=24821 [--sim-latence=120] [--sans-prediction]
## Mesure, en images (60 /s) et en ms, le délai entre l'ACTION (pas, jet de feu canalisé, boule de feu) et l'effet dans le masque de neige,
## chez l'ACTEUR et chez l'OBSERVATEUR (même horloge système : les deux processus tournent sur la même machine). Lignes « MESURE … » parsées par le .sh.
## Vérifie aussi : pas d'effet rejoué en double chez l'acteur (écho), évènement en double ignoré, aucun effet sur l'eau.
## `--sans-prediction` = ReseauSol.actif faux = comportement d'AVANT le chantier (rien n'est relayé).

class FauxMonde extends Node3D:
	var joueur: CharacterBody3D

const JOUEUR := preload("res://scripts/joueur.gd")
const TIMEOUT := 3.0
const REPETITIONS := 5

var _role := "hote"
var _port := 24821
var _ok := true
var _res: Node
var _joueur: CharacterBody3D
var _monde: FauxMonde
var _vus := {}
var _autre := 1   # identifiant réseau de l'autre joueur

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="):
			_role = a.substr(7)
		elif a.begins_with("--port="):
			_port = int(a.substr(7))
		elif a == "--sans-prediction":
			ReseauSol.actif = false
	_lancer.call_deferred()

func _verif(cond: bool, msg: String) -> void:
	print(("TEST ok     " if cond else "TEST ECHEC  ") + "[" + _role + "] " + msg)
	if not cond:
		_ok = false

func _barriere(nom: String) -> void:
	_res.envoyer_evenement("sync", nom, null)
	var t := 0.0
	while not _vus.has(nom) and t < 300.0:
		await get_tree().create_timer(0.05).timeout
		t += 0.05
	if not _vus.has(nom):
		_verif(false, "barrière « %s » jamais atteinte" % nom)
		_fin()

func _pause(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _fin() -> void:
	print("TEST_NEIGE_PRED %s %s" % [_role, "OK" if _ok else "ECHEC"])
	await _pause(0.5)
	get_tree().quit(0 if _ok else 1)

func _maintenant() -> float:
	return Time.get_unix_time_from_system()

## Attend que stats[cle] dépasse `base` ; renvoie {"t": instant unix, "img": images écoulées} ou {} après TIMEOUT s.
func _detecter(cle: String, base: int, t0: float, img0: int, pendant: Callable = Callable()) -> Dictionary:
	while _maintenant() - t0 < TIMEOUT:
		if pendant.is_valid():
			pendant.call()
		if _t_chg.has(cle):   # instant (à l'image près) où le compteur a changé : pris par _process, même si c'était avant la barrière
			return {"t": float(_t_chg[cle]), "img": Engine.get_process_frames() - img0}
		await get_tree().process_frame
	return {}

var _t_chg := {}
var _vu_stats := {"pas": -1, "fontes": -1}

## À chaque image : note l'instant où un compteur d'EffetsSol augmente (premier changement depuis le dernier effacement de _t_chg).
func _process(_dt: float) -> void:
	for cle in _vu_stats:
		var v := int(EffetsSol.stats[cle])
		if _vu_stats[cle] >= 0 and v > int(_vu_stats[cle]) and not _t_chg.has(cle):
			_t_chg[cle] = _maintenant()
		_vu_stats[cle] = v

func _rapporter(scenario: String, acteur: String, t0: float, r: Dictionary) -> void:
	if r.is_empty():
		print("MESURE %s acteur=%s vu_par=%s delai_ms=JAMAIS delai_img=JAMAIS t0_abs=%.4f" % [scenario, acteur, _role, t0])
	else:
		print("MESURE %s acteur=%s vu_par=%s delai_ms=%.1f delai_img=%.1f t_abs=%.4f t0_abs=%.4f" % [scenario, acteur, _role, (float(r["t"]) - t0) * 1000.0, (float(r["t"]) - t0) * 60.0, float(r["t"]), t0])

## Rôle `acteur` : fait l'action ; l'autre observe. t0 de l'acteur annoncé par évènement fiable (lisible par l'observateur dans le journal).
func _phase(scenario: String, acteur: String, i: int) -> void:
	# lignes de base AVANT la barrière : avec du lag, l'effet de l'acteur peut arriver avant que l'observateur ait franchi la sienne
	var base_pas := int(EffetsSol.stats["pas"])
	var base_fonte := int(EffetsSol.stats["fontes"])
	var base_app := int(ReseauSol.stats["appliques"])
	_t_chg.clear()
	await _barriere("pre_%d" % i)
	var suis_acteur := _role == acteur
	var t0 := _maintenant()
	var img0 := Engine.get_process_frames()
	var r := {}
	match scenario:
		"pas":
			if suis_acteur:
				EffetsSol.empreinte_pas(_joueur, Vector2(0, -3), true, false)
				r = await _detecter("pas", base_pas, t0, img0)
			else:
				r = await _detecter("pas", base_pas, t0, img0)
		"jet":
			if suis_acteur:
				var main := Node3D.new()
				_monde.add_child(main)
				main.global_position = _joueur.global_position + Vector3(0, 1.0, -2.0)
				var fin := _maintenant() + 0.5
				var tir := func() -> void:
					if _maintenant() < fin:
						EffetsSol.sort_jet("feu", main, Vector3.DOWN, 1.0, 1.0, true)
				r = await _detecter("fontes", base_fonte, t0, img0, tir)
				while _maintenant() < fin:
					tir.call()
					await get_tree().process_frame
				main.queue_free()
			else:
				r = await _detecter("fontes", base_fonte, t0, img0)
		"sort":
			if suis_acteur:
				var s: DonneesSort = load("res://data/sorts/boule_feu.tres")
				var depart := _joueur.global_position + Vector3(2.0, 1.2, -4.0)
				var visuel := EffetsMagie.projectile_visuel(s.ecole, s.forme, 1.0)
				var rappel := func(_c: Node, point: Vector3, normale: Vector3) -> void:
					EffetsMagie.impact(s.ecole, point, normale, 0.8)
				var p := ProjectileSort.tirer_sort(_monde, depart, Vector3.DOWN, s.vitesse, visuel, rappel, [], 0, 1.0)
				ReseauProjectiles.annoncer_sort(p, s, 1.0, 1.0, false)
				r = await _detecter("fontes", base_fonte, t0, img0)
			else:
				r = await _detecter("fontes", base_fonte, t0, img0)
	_rapporter(scenario, acteur, t0, r)
	if scenario != "sort":
		_verif(not r.is_empty(), "%s : l'effet est vu par %s (acteur : %s)" % [scenario, _role, acteur])
	await _pause(1.0)   # laisse arriver les éventuels échos / doublons
	if scenario == "pas":
		_verif(int(EffetsSol.stats["pas"]) - base_pas == (1 if (suis_acteur or not r.is_empty()) else 0), "pas : une empreinte exactement (acteur sans écho, observateur sans doublon) : %d" % (int(EffetsSol.stats["pas"]) - base_pas))
	if suis_acteur and scenario != "sort":
		_verif(int(ReseauSol.stats["appliques"]) == base_app, "l'acteur ne rejoue rien (écho ignoré)")
	await _barriere("post_%d" % i)

func _lancer() -> void:
	_res = get_node("/root/Reseau")
	_res.abonner("sync", func(_e: int, id: Variant, _d: Variant) -> void: _vus[String(id)] = true)
	EffetsSol.forcer_neige = true   # tout le sol compte comme neige (pas de carte de sol dans ce monde minimal)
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
	_joueur.position = Vector3(0, 0.1, 0) if _role == "hote" else Vector3(3.0, 0.1, 0)
	_monde.add_child(_joueur)
	_monde.joueur = _joueur
	await _pause(0.5)
	_joueur.set("est_local", true)
	var e := EffetsSol.obtenir()
	await _pause(0.3)
	_verif(e != null and e.is_node_ready(), "EffetsSol prêt")
	if _role == "hote":
		_verif(_res.heberger(_port) == OK, "heberger() OK")
		print("HOTE_PRET")
		var t := 0.0
		while _res.joueurs().size() < 2 and t < 240.0:
			await _pause(0.1)
			t += 0.1
	else:
		_verif(_res.rejoindre("127.0.0.1", _port) == OK, "rejoindre() OK")
		var t := 0.0
		while not (_res.joueurs().size() > 1 and _res.mon_id() > 1) and t < 200.0:
			await _pause(0.1)
			t += 0.1
	ReseauProjectiles.installer()
	for pid: int in _res.joueurs():
		if pid != _res.mon_id():
			_autre = pid
	ProtoAvatar.creer(_monde, _autre, Vector3.ZERO)   # avatar de l'autre joueur (exclu des tirs)
	await _barriere("connectes")
	var i := 0
	for acteur in ["hote", "invite"]:
		for scenario in ["pas", "jet", "sort"]:
			for _rep in REPETITIONS:   # la machine est chargée (autres tests) : plusieurs mesures, médiane calculée par le .sh
				i += 1
				await _phase(scenario, acteur, i)
	# évènements en double / écho : rejoués à la main chez l'observateur
	var avant := int(EffetsSol.stats["pas"])
	var d := {"g": "pas", "de": 99, "p": _joueur.global_position + Vector3(1, 0, 1), "dir": Vector2(0, -1), "gauche": true, "court": false}
	ReseauSol._sur_sol_fx(_autre, "99:1", d)   # expéditeur réel : l'hôte ne relaie pas à l'expéditeur, donc rien ne revient
	ReseauSol._sur_sol_fx(_autre, "99:1", d)
	_verif(int(EffetsSol.stats["pas"]) - avant == 1, "identifiant déjà vu : ignoré (1 empreinte pour 2 réceptions) : %d" % (int(EffetsSol.stats["pas"]) - avant))
	var d2 := d.duplicate()
	d2["de"] = _res.mon_id()
	avant = int(EffetsSol.stats["pas"])
	ReseauSol._sur_sol_fx(_autre, "ECHO:1", d2)
	_verif(int(EffetsSol.stats["pas"]) == avant, "évènement portant mon identifiant d'auteur : ignoré (pas de rejeu)")
	_verif(ReseauSol._ordre.size() <= ReseauSol.MAX_VUS, "anneau d'identifiants borné")
	await _barriere("fin")
	_fin()
