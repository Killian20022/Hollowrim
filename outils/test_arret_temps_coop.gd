extends SceneTree
## Sort « Arrêt du temps » en COOP RÉELLE : l'hôte et l'invité (VRAIS mondes, foret_test.tscn, headless) ; chacun a un draugr local.
## Manche 1 : l'INVITÉ lance (ArretTemps.lancer -> demande -> l'hôte valide -> début diffusé) : l'hôte et l'invité figent leur draugr, aucun ne
## fige son propre joueur ; manche 2 : l'HÔTE lance, l'invité fige le sien. Deux Godot lancés par outils/test_arret_temps_coop.sh :
##   godot --headless --path . --script res://outils/test_arret_temps_coop.gd -- --nouvelle --test-butin --role=hote|invite --port=N
## Imprime « TEST_ARRET_COOP <role> OK|ECHEC ».
const SCENE := preload("res://scenes/foret_test.tscn")
const DRAUGR := preload("res://scripts/draugr.gd")

var _role := "hote"
var _port := 25952
var _ok := true
var _R: Node
var _m: Node

func _init() -> void:
	_lancer.call_deferred()

func _v(cond: bool, msg: String) -> void:
	print(("TEST ok     " if cond else "TEST ECHEC  ") + "[" + _role + "] " + msg)
	if not cond:
		_ok = false

func _attendre(cond: Callable, delai: float) -> bool:
	var t := 0.0
	while not cond.call() and t < delai:
		await create_timer(0.1).timeout
		t += 0.1
	return cond.call()

func _draugr() -> CharacterBody3D:
	var d := CharacterBody3D.new()
	d.set_script(DRAUGR)
	d.joueur = _m.joueur
	d.ident = "draugr_coop_test"
	_m.add_child(d)
	d.global_position = _m.joueur.global_position + Vector3(0, 0, -7)
	d.vie_max = 300.0
	d.vie = 300.0
	return d

func _manche(num: int, je_lance: bool, d: CharacterBody3D) -> void:
	var j: CharacterBody3D = _m.joueur
	if je_lance:
		await create_timer(2.0).timeout
		j.mana = j.mana_max
		ArretTemps.lancer(j.camera.global_position, -j.camera.global_transform.basis.z, j)
		_v(true, "manche %d : j'ai lancé" % num)
	var vu := await _attendre(func() -> bool: return ArretTemps.actif(), 60.0)
	_v(vu, "manche %d : l'arrêt est actif chez moi" % num)
	await create_timer(0.5).timeout
	_v(ArretTemps.est_fige(d) and d.process_mode == Node.PROCESS_MODE_DISABLED, "manche %d : mon draugr est figé" % num)
	_v(not ArretTemps.est_fige(j) and j.process_mode != Node.PROCESS_MODE_DISABLED, "manche %d : mon joueur est libre" % num)
	_v(ArretTemps.reste() > 3.5 and ArretTemps.reste() <= 5.0, "manche %d : reste %.1f s" % [num, ArretTemps.reste()])
	var fin := await _attendre(func() -> bool: return not ArretTemps.actif(), 15.0)
	_v(fin and d.process_mode != Node.PROCESS_MODE_DISABLED, "manche %d : reprise, draugr libéré" % num)
	await create_timer(2.0).timeout

func _lancer() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="):
			_role = a.substr(7)
		elif a.begins_with("--port="):
			_port = int(a.substr(7))
	_R = root.get_node("/root/Reseau")
	_R.nom_joueur = "Hote" if _role == "hote" else "Astrid"
	if _role == "hote":
		SauvegardeMulti.effacer_personnage("Hote")
		_v(_R.heberger(_port) == OK, "heberger")
	else:
		SauvegardeMulti.effacer_personnage("Astrid")
	Jeu.nouvelle_partie = true   # comme « Nouvelle partie » de l'écran titre : c'est ce qui déclenche la période de test
	Jeu.chargement_etale = true
	paused = true
	var m: Node = SCENE.instantiate()
	_m = m
	root.add_child(m)
	var pret := await _attendre(func() -> bool: return m.pret, 300.0)
	paused = false
	Jeu.chargement_etale = false
	_v(pret, "monde prêt")
	if _role == "hote":
		print("HOTE_PRET")
		_v(await _attendre(func() -> bool: return _R.joueurs().size() >= 2, 400.0), "l'invité est connecté")
	else:
		# l'invité bâtit son monde HORS LIGNE (une charge CPU de la machine de test coupait sinon la connexion), puis rejoint et apporte son personnage
		_v(_R.rejoindre("127.0.0.1", _port) == OK, "rejoindre")
		_v(await _attendre(func() -> bool: return _R.est_en_ligne() and _R.mon_id() > 1, 60.0), "connecté")
		_v(await _attendre(func() -> bool: return String(_R.registre.infos(1).get("nom", "")) != "" and _R.joueurs().size() == 2, 30.0), "poignée de main terminée (l'hôte écoute ce pair)")
		await create_timer(1.0).timeout
		var app: ApportPersonnage = ApportPersonnage.installer(m)   # le monde de l'invité, bâti hors ligne, n'a posé qu'un nœud inerte
		_v(await _attendre(func() -> bool: return app.etat in ["ok", "refuse", "sans_reponse"], 40.0) and app.etat == "ok", "apport accepté (%s, en ligne : %s)" % [app.etat, _R.est_en_ligne()])
	await create_timer(2.0).timeout
	var d := _draugr()
	await create_timer(1.0).timeout
	await _manche(1, _role == "invite", d)
	await _manche(2, _role == "hote", d)
	await create_timer(1.0).timeout
	print("TEST_ARRET_COOP %s %s" % [_role, "OK" if _ok else "ECHEC"])
	_R.deconnecter()
	quit(0 if _ok else 1)
