extends "res://outils/session_longue_solo.gd"
## LOT E3 — reproduction des invariants « pause_bloquee » et « sortie_lieu_ratee » de la session 8 h (s8h_521dc198) avec le VRAI code
## du bot (outils/session_longue_solo.gd : ce script en hérite et appelle ses actions telles quelles ; seul _go est remplacé).
##   godot --headless --path . --script res://outils/test_lot_e3_outil.gd -- --nouvelle --test-butin --scenario-e3=porte_butin|lieu_hors_outil
##
## porte_butin : un sac lâché par le joueur gît entre la porte du tertre et le point où le bot se pose (~1,6 m devant) (Lacher.lacher, le vrai chemin).
##   1. Jeu : à la pose du bot, E ouvre la fenêtre de butin du sac (E prend l'interactif LE PLUS PROCHE, Dialogue._plus_proche ; la porte,
##      à 2,5 m de porte_dehors pour un rayon de 2,3 m, n'est pas proposée) → arbre en pause ; Échap la referme → le joueur repart.
##   2. Bot : _a_crypte(). Sans le correctif, le bot attendait l'entrée sous la fenêtre ouverte (le fondu de _passer est un tween de
##      l'arbre : figé en pause) → « pause_bloquee » au bout de 30 s. Avec : E_FENETRE, fenêtre refermée par Échap, entrée normale.
## lieu_hors_outil : voir _scenario_lieu (la crypte est entrée par une action qui n'est pas celle du bot pour la crypte, puis le bot fait
##   l'action « interieur ») : sans le correctif, « sortie_lieu_ratee » ; avec, la bascule est suivie et la sortie se fait par la crypte.
## Sortie : « E3O OK » / « E3O ECHEC … » ; code 0 / 1 (3 = monde non prêt).

var _echecs_e3: Array[String] = []

func _go() -> void:
	sans = []
	rng.seed = int(LT.arg("graine", "5"))
	csv = FileAccess.open("user://test_lot_e3_outil.csv", FileAccess.WRITE)   # _ecrire / _verdict n'y passent pas ; ouvert par sûreté
	m = await LT.construire_monde(self)
	if m == null:
		quit(3)
		return
	j = m.joueur
	if has_method("_brancher_lieux"):
		call("_brancher_lieux")
	process_frame.connect(_image)
	await LT.secondes(self, 3.0)
	_t0_ms = Time.get_ticks_msec()
	var sc := LT.arg("scenario-e3", "porte_butin")
	print("E3O scénario %s (outil : %s)" % [sc, "corrigé" if has_method("_brancher_lieux") else "d'origine"])
	if sc == "porte_butin":
		await _scenario_porte_butin()
	elif sc == "lieu_hors_outil":
		await _scenario_lieu()
	else:
		_echecs_e3.append("scénario inconnu")
	for a in anomalies:
		_echecs_e3.append("invariant %s ×%d (%s)" % [a, anomalies[a][0], anomalies[a][2]])
	print("E3O actions %s" % compte_actions)
	if _echecs_e3.is_empty():
		print("E3O OK")
		quit(0)
	else:
		for e in _echecs_e3:
			print("E3O ECHEC ", e)
		quit(1)

## Pose du bot devant la porte (identique à _donjon).
func _pose_porte(acces: Node3D) -> void:
	j.global_position = acces.porte_dehors + Vector3(0, 0.2, 0)
	j.rotation.y = acces.orientation + PI
	j.tete.rotation.x = 0.0
	j.velocity = Vector3.ZERO

func _scenario_porte_butin() -> void:
	var t: Node3D = m.tertre
	# le joueur, 0,5 m devant la pose du bot et tourné vers la porte, lâche une potion : le sac tombe à 1,1 m devant lui, soit ~1,6 m
	# devant la pose, entre elle et la porte (à 0,4 m sous les pieds, il sortirait du cône de la caméra : produit scalaire > 0,7)
	_pose_porte(t)
	var vers_porte := -j.global_basis.z
	vers_porte.y = 0.0
	j.global_position += vers_porte.normalized() * 0.5
	await LT.images(self, 5)
	if j.inventaire.nombre("potion_soin") < 1:
		j.inventaire.ajouter("potion_soin", 2)
	var r := Lacher.lacher(j, m.hud, "potion_soin", 1)
	if r != "":
		_echecs_e3.append("Lacher refusé : " + r)
		return
	await LT.images(self, 20)
	# 1. jeu : E à la pose du bot
	_pose_porte(t)
	await LT.secondes(self, 0.6)
	await _taper(KEY_E)
	await LT.images(self, 6)
	var ouvert: bool = m.fenetre_butin.ouvert
	print("E3O jeu : après E à la pose du bot, pause=%s fenêtre de butin=%s crypte.dedans=%s" % [paused, ouvert, t.dedans])
	if not (paused and ouvert):
		_echecs_e3.append("mise en place : E n'a pas ouvert la fenêtre de butin du sac (pause=%s, butin=%s)" % [paused, ouvert])
		return
	await _taper(KEY_ESCAPE)
	await LT.images(self, 6)
	print("E3O jeu : après Échap, pause=%s fenêtre de butin=%s" % [paused, m.fenetre_butin.ouvert])
	if paused or m.fenetre_butin.ouvert:
		_echecs_e3.append("Échap ne referme pas la fenêtre de butin : VRAI blocage du jeu")
		return
	# 2. bot : l'action « crypte » telle quelle
	action = "crypte"
	await _a_crypte()
	await _rendre_la_main()
	print("E3O bot : fin de l'action crypte, lieu=%s crypte.dedans=%s pause=%s" % [lieu, t.dedans, paused])

## Session 8 h, t=2743-2756 : pendant l'action « menus » (touches au hasard, dont E et les flèches, joueur resté à la sortie de la crypte),
## la crypte s'est rallumée (ligne « ENVNUEE colonie posée en (…, -137, …) » : la nuée ne se pose que sous terre) alors que l'outil
## croyait lieu=dehors ; l'action « interieur » qui suivait n'a donc pas fait sortir de la crypte → « sortie_lieu_ratee ».
## Ici : le joueur est mis à portée de la porte du tertre, face à elle, et E est pressé hors d'une action « crypte » ; puis _a_interieur().
func _scenario_lieu() -> void:
	var t: Node3D = m.tertre
	action = "menus"
	_pose_porte(t)
	var vers_porte := -j.global_basis.z
	vers_porte.y = 0.0
	j.global_position += vers_porte.normalized() * 1.0       # porte_dehors est à ~2,5 m de l'objet « porte » (rayon 2,3) : 1 m plus près
	await LT.secondes(self, 0.6)
	var it: Node3D = m.dialogue._plus_proche()
	print("E3O jeu : invite la plus proche = %s" % (String(it.get("verbe")) if it != null else "aucune"))
	await _taper(KEY_E)
	var t0 := Time.get_ticks_msec()
	while not t.dedans and Time.get_ticks_msec() - t0 < 10000:
		await process_frame
	print("E3O jeu : après E hors action crypte, crypte.dedans=%s ; lieu de l'outil=%s" % [t.dedans, lieu])
	if not t.dedans:
		_echecs_e3.append("mise en place : E à portée de la porte n'a pas fait entrer dans la crypte")
		return
	await LT.secondes(self, 1.5)
	action = "interieur"
	await _a_interieur()
	await _rendre_la_main()
	print("E3O bot : fin de l'action interieur, lieu=%s crypte.dedans=%s" % [lieu, t.dedans])
	if t.dedans:
		_echecs_e3.append("toujours dans la crypte après l'action interieur")
