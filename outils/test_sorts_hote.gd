extends SceneTree
## Chantier net/sorts_hote (2026-12-01) : l'hôte et l'invité suivent la MÊME règle pour les sorts connus. VRAI monde (foret_test.tscn) sur chaque
## instance, nouvelle partie + --test-butin (= période de test de l'exe : sac plein, tomes) ; deux Godot headless lancés par outils/test_sorts_hote.sh :
##   godot --headless --path . --script res://outils/test_sorts_hote.gd -- --nouvelle --test-butin --role=hote|invite --port=N
## Vérifie, sur chaque instance : sorts connus == sorts de départ (inventaire.json) ; les tomes sont dans le sac (le butin reste) ; lire un tome apprend le sort ;
## puis les deux instances échangent leurs listes (hôte et invité identiques, avant lecture du tome). Imprime « TEST_SORTS_HOTE <role> OK|ECHEC ».
const SCENE := preload("res://scenes/foret_test.tscn")

var _role := "hote"
var _port := 25951
var _ok := true
var _R: Node
var _autre := {}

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
	_R.abonner("t_sorts", func(_e: int, _i: Variant, d: Variant) -> void: _autre = {"d": d})
	if _role == "hote":
		SauvegardeMulti.effacer_personnage("Hote")
		_v(_R.heberger(_port) == OK, "heberger")
	else:
		SauvegardeMulti.effacer_personnage("Astrid")
	Jeu.nouvelle_partie = true   # comme « Nouvelle partie » de l'écran titre : c'est ce qui déclenche la période de test
	Jeu.chargement_etale = true
	paused = true
	var m: Node = SCENE.instantiate()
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
	var eq = m.joueur.mains.magie.eq
	var depart: Array = eq.catalogue.get("sorts_depart", [])
	var connus: Array = eq.sorts_connus.duplicate()
	_v(Jeu.test_butin() and m.joueur.inventaire.pieces >= 5000, "période de test active : sac de test rempli (%d pièces)" % m.joueur.inventaire.pieces)
	_v(not connus.has("boule_feu") and not connus.has("orage_runique"), "sorts hors départ NON connus (boule_feu : %s)" % connus.has("boule_feu"))
	var attendu: Array = []
	for id in depart:
		if eq.sort_par_id(String(id)) != null and connus.has(String(id)):
			attendu.append(String(id))
	_v(connus.size() == attendu.size() and connus.size() <= depart.size() and connus.size() > 0, "sorts connus = sorts de départ (%d sur %d)" % [connus.size(), depart.size()])
	_R.envoyer_evenement("t_sorts", 0, {"s": connus})
	_v(await _attendre(func() -> bool: return not _autre.is_empty(), 90.0), "liste de l'autre joueur reçue")
	var ma: Array = connus.duplicate()
	var sa: Array = ((_autre.get("d", {}) as Dictionary).get("s", []) as Array).duplicate()
	ma.sort()
	sa.sort()
	_v(ma == sa, "hôte et invité ont exactement les mêmes sorts (%d / %d)" % [ma.size(), sa.size()])
	_v(m.joueur.inventaire.nombre("tome_boule_feu") == 1, "le tome de boule de feu est dans le sac")
	_v(Consommables.utiliser(m.joueur, "tome_boule_feu") == "" and eq.sorts_connus.has("boule_feu"), "lire le tome apprend la boule de feu")
	await create_timer(1.0).timeout
	print("TEST_SORTS_HOTE %s %s" % [_role, "OK" if _ok else "ECHEC"])
	_R.deconnecter()
	quit(0 if _ok else 1)
