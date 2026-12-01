extends Node
## CHARGEMENT LONG D'UN INVITÉ : l'invité bloque sa boucle principale 25 s (OS.delay_msec : construction du monde simulée) ; l'hôte,
## lui, continue d'envoyer des évènements fiables chaque seconde (accusés ENet attendus). Avec l'annonce (Resilience.annoncer_chargement)
## l'invité doit rester connecté ; avec --sans-annonce (AVANT le correctif) l'hôte le coupe (« pair muet depuis 12 s »).
##   godot --headless --path . res://outils/test_chargement_invite.tscn -- --role=hote|invite --port=N [--sans-annonce] [--duree=25]
## Imprime « TEST ok / ECHEC … » puis « TEST_CHARGEMENT <role> OK|ECHEC ».

var _role := "hote"
var _port := 25999
var _annonce := true
var _duree := 25.0
var _ok := true
var _res: Node
var _recu_apres := false
var _parti := false
var _t0 := 0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="):
			_role = a.substr(7)
		elif a.begins_with("--port="):
			_port = int(a.substr(7))
		elif a.begins_with("--duree="):
			_duree = float(a.substr(8))
		elif a == "--sans-annonce":
			_annonce = false
	_lancer.call_deferred()

func _v(c: bool, m: String) -> void:
	print(("TEST ok     " if c else "TEST ECHEC  ") + "[" + _role + "] " + m)
	if not c:
		_ok = false

func _attendre(cond: Callable, delai: float) -> bool:
	var t := 0.0
	while not cond.call() and t < delai:
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	return cond.call()

func _lancer() -> void:
	_res = get_node("/root/Reseau")
	_t0 = Time.get_ticks_msec()
	_res.abonner("apres", func(_e: int, _i: Variant, _d: Variant) -> void: _recu_apres = true)
	_res.abonner("tic", func(_e: int, _i: Variant, _d: Variant) -> void: pass)
	_res.joueur_deconnecte.connect(func(id: int) -> void:
		_parti = true
		print("TEST info   [%s] joueur %d déconnecté à t=%.1f s" % [_role, id, (Time.get_ticks_msec() - _t0) / 1000.0]))
	if _role == "hote":
		_v(_res.heberger(_port) == OK, "heberger() OK")
		print("HOTE_PRET")
		await _attendre(func() -> bool: return _res.joueurs().size() > 1, 240.0)
		_v(_res.joueurs().size() > 1, "invité connecté")
		var t := 0.0
		var fin := _duree + 20.0   # le blocage de l'invité + sa reprise
		while t < fin and not _parti and not (_annonce and _recu_apres):
			_res.envoyer_evenement("tic", int(t), null)   # fiable : ENet attend l'accusé de l'invité bloqué
			await get_tree().create_timer(1.0).timeout
			t += 1.0
		if _annonce:
			_v(not _parti, "invité TOUJOURS connecté après %.0f s de chargement simulé" % _duree)
			_v(_recu_apres, "l'invité répond de nouveau après son chargement (évènement reçu)")
			_v(_res.joueurs().size() > 1, "toujours 2 joueurs")
		else:
			_v(_parti, "CONTRÔLE (avant le correctif) : l'invité muet est coupé par l'hôte")
		print("TEST_CHARGEMENT hote %s" % ("OK" if _ok else "ECHEC"))
		get_tree().quit(0 if _ok else 1)
	else:
		_v(_res.rejoindre("127.0.0.1", _port) == OK, "rejoindre() OK")
		await _attendre(func() -> bool: return _res.joueurs().size() > 1 and _res.mon_id() > 1, 90.0)
		await get_tree().create_timer(1.5).timeout
		if _annonce:
			Resilience.annoncer_chargement(true)
		print("TEST info   [invite] blocage de %.0f s (annonce=%s)" % [_duree, str(_annonce)])
		OS.delay_msec(int(_duree * 1000.0))   # la construction du monde : plus rien ne tourne
		if _annonce:
			Resilience.annoncer_chargement(false)
		await get_tree().create_timer(3.0).timeout
		var encore: bool = _res.est_en_ligne() and _res.joueurs().size() > 1
		if _annonce:
			_v(encore and not _parti, "toujours en ligne avec l'hôte après le blocage (hôte non déclaré perdu)")
			_res.envoyer_evenement("apres", 1, null)
			await get_tree().create_timer(2.0).timeout
		else:
			print("TEST info   [invite] en ligne après blocage : %s" % str(encore))
		print("TEST_CHARGEMENT invite %s" % ("OK" if _ok else "ECHEC"))
		get_tree().quit(0 if _ok else 1)
