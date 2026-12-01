extends SceneTree
## Monde bâti HORS LIGNE puis connecté : les avatars doivent s'afficher (hôte ET invité bâtissent leur monde avant d'héberger / rejoindre).
##   godot --headless --path . --script res://outils/test_avatars_connexion.gd -- --nouvelle --role=hote|invite --port=N
## Vérifie sur chaque instance : AvatarsCoop absent avant connexion, posé après, et l'avatar de l'autre joueur existe (nœud visible dans le monde).
## Imprime « TEST_AVATARS <role> OK|ECHEC ».
const SCENE := preload("res://scenes/foret_test.tscn")

var _role := "hote"
var _port := 25951
var _ok := true
var _R: Node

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

func _lancer() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="):
			_role = a.substr(7)
		elif a.begins_with("--port="):
			_port = int(a.substr(7))
	_R = root.get_node("/root/Reseau")
	_R.nom_joueur = "Hote" if _role == "hote" else "Astrid"
	SauvegardeMulti.effacer_personnage("Hote" if _role == "hote" else "Astrid")
	Jeu.nouvelle_partie = true
	Jeu.chargement_etale = true
	paused = true
	var m: Node = SCENE.instantiate()
	root.add_child(m)
	var pret := await _attendre(func() -> bool: return m.pret, 300.0)
	paused = false
	Jeu.chargement_etale = false
	_v(pret, "monde prêt (hors ligne)")
	_v(not _R.est_en_ligne() and m.get_node_or_null("AvatarsCoop") == null, "hors ligne : pas d'avatars")
	if _role == "hote":
		_v(_R.heberger(_port) == OK, "heberger (monde déjà bâti)")
		print("HOTE_PRET")
		_v(await _attendre(func() -> bool: return _R.joueurs().size() >= 2, 400.0), "l'invité est connecté")
	else:
		_v(_R.rejoindre("127.0.0.1", _port) == OK, "rejoindre")
		_v(await _attendre(func() -> bool: return _R.est_en_ligne() and _R.mon_id() > 1, 60.0), "connecté")
	_v(await _attendre(func() -> bool: return m.get_node_or_null("AvatarsCoop") != null, 20.0), "gestionnaire d'avatars posé après la connexion")
	var ac: Node = m.get_node_or_null("AvatarsCoop")
	_v(await _attendre(func() -> bool: return m.get_node_or_null("AvatarsCoop") != null and not m.get_node("AvatarsCoop").avatars.is_empty(), 30.0), "un avatar distant existe (%d)" % (ac.avatars.size() if ac != null else -1))
	if ac != null and not ac.avatars.is_empty():
		var av: Node3D = (ac.avatars.values()[0] as AvatarDistant).noeud
		_v(av.is_inside_tree() and av.visible, "avatar de l'autre joueur dans le monde et visible")
		var d := av.global_position.distance_to(m.joueur.global_position)
		_v(d < 500.0, "avatar placé près du joueur (%.1f m)" % d)
	await create_timer(1.0).timeout
	print("TEST_AVATARS %s %s" % [_role, "OK" if _ok else "ECHEC"])
	_R.deconnecter()
	quit(0 if _ok else 1)
