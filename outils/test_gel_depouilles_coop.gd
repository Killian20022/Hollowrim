extends SceneTree
## Audit, tests réseau (technical_audit/lots/LOT_N.md) : lots G (gel par distance) et D (retrait des dépouilles) en COOP, monde réel
## (foret_test) bâti des deux côtés, avatars réels. UNE instance, lancée deux fois par outils/test_gel_depouilles_coop.sh :
##   godot --headless --path . --script res://outils/test_gel_depouilles_coop.gd -- --nouvelle --role=hote|invite --port=N
## Hôte en (-100,-100), invité en (100,100) (283 m) ; l'hôte tourne le dos à l'invité (rien du côté de l'invité dans son cadre).
##   D1  dépouille à 2 m de l'invité, loin de l'hôte et hors de son cadre : l'hôte ne la retire PAS (même après DEPOUILLE_DELAI_MAX)
##   D2  dépouille loin des deux (100,-100) : l'hôte la retire (contre-épreuve) ET elle disparaît chez l'invité (retrait diffusé)
##   G1  draugr endormi à 40 m de l'invité (hors détection), à ~256 m de l'hôte : l'hôte ne le gèle PAS (distance à tous les joueurs).
##       (Premier essai à 5 m : l'invité le réveillait — état REVEIL, non gelable, donc le contrôle ne prouvait rien.)
##   G2  draugr endormi loin des deux (-100,100) : gelé (contre-épreuve) ; l'invité s'en approche → dégelé, et le premier est gelé
## Imprime « TEST ok / ECHEC … » puis « TEST_GEL_DEPOUILLES_COOP <role> OK|ECHEC ». Ne touche ni au jeu ni à user://sauvegarde.json.
const SCENE := preload("res://scenes/foret_test.tscn")
const BUTIN := preload("res://scripts/butin.gd")
const GEL := preload("res://scripts/gel_distance.gd")

const P_HOTE := Vector2(-100, -100)
const P_INVITE := Vector2(100, 100)
const P_INVITE2 := Vector2(-95, 100)       # phase 2 : l'invité va près du draugr « loin »
const P_DEP_PRES := Vector2(98, 100)       # dépouille à 2 m de l'invité
const P_DEP_LOIN := Vector2(100, -100)     # dépouille à 200 m des deux
const P_DR_PRES := Vector2(100, 60)        # draugr à 40 m de l'invité : hors de sa détection (17 m, il resterait endormi), sous DIST_REVEIL
const P_DR_LOIN := Vector2(-100, 100)      # draugr à 200 m des deux (phase 1)

var _role := "hote"
var _port := 25951
var _ok := true
var _R: Node
var m: Node
var _vus := {}
var _recu := {}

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

func _barriere(nom: String) -> void:
	_R.envoyer_evenement("sync", nom, null)
	if not await _attendre(func() -> bool: return _vus.has(nom), 120.0):
		_v(false, "barrière « %s » jamais atteinte" % nom)
		_finir()

func _echanger(cle: String, val: Variant) -> Variant:
	_R.envoyer_evenement("tres", cle, val)
	if not await _attendre(func() -> bool: return _recu.has(cle), 60.0):
		_v(false, "échange « %s » jamais reçu" % cle)
		return null
	return _recu[cle]

func _images(n: int) -> void:
	for i in n:
		await physics_frame

func _sol(p: Vector2) -> Vector3:
	return Vector3(p.x, m.hauteur(p.x, p.y), p.y)

func _placer(p: Vector2) -> void:
	m.joueur.global_position = _sol(p) + Vector3(0, 0.1, 0)
	m.joueur.velocity = Vector3.ZERO

func _parti(b: Variant) -> bool:
	return not is_instance_valid(b) or (b as Node).is_queued_for_deletion()

func _depouille(cle: String, p: Vector2) -> Node3D:
	var b := Node3D.new()
	b.set_script(BUTIN)
	b.joueur = m.joueur
	b.hud = m.hud
	b.contenu = {"os_draugr": 1}
	b.nom_corps = "Draugr d'essai"
	b.cle_sauvegarde = "ennemi:" + cle
	b.cle_reseau = "corps:" + cle
	b.depouille = true
	m.add_child(b)
	b.global_position = _sol(p) + Vector3(0, 0.05, 0)
	return b

## Avatar (côté local) de l'autre joueur, ou null.
func _avatar_autre() -> Node3D:
	for id in _R.registre.ids():
		var n := _R.registre.noeud(id) as Node3D
		if n != null and n != m.joueur and n.is_inside_tree():
			return n
	return null

func _finir() -> void:
	print("TEST_GEL_DEPOUILLES_COOP %s %s" % [_role, "OK" if _ok else "ECHEC"])
	_R.deconnecter()
	quit(0 if _ok else 1)

func _lancer() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="):
			_role = a.substr(7)
		elif a.begins_with("--port="):
			_port = int(a.substr(7))
	_R = root.get_node("/root/Reseau")
	_R.nom_joueur = "AuditGelH" if _role == "hote" else "AuditGelI"
	SauvegardeMulti.effacer_personnage(String(_R.nom_joueur))   # fichier personnage de TEST de cette copie (personnages_test_<hash>)
	ButinTables.reinitialiser()
	Jeu.nouvelle_partie = true
	Jeu.chargement_etale = true
	paused = true
	m = SCENE.instantiate()
	root.add_child(m)
	var pret := await _attendre(func() -> bool: return m.pret, 400.0)
	paused = false
	Jeu.chargement_etale = false
	_v(pret, "monde prêt (hors ligne)")
	_R.abonner("sync", func(_e: int, id: Variant, _d: Variant) -> void: _vus[String(id)] = true)
	_R.abonner("tres", func(_e: int, id: Variant, d: Variant) -> void: _recu[String(id)] = d)
	if _role == "hote":
		_v(_R.heberger(_port) == OK, "heberger (monde déjà bâti)")
		print("HOTE_PRET")
		_v(await _attendre(func() -> bool: return _R.joueurs().size() >= 2, 600.0), "l'invité est connecté")
	else:
		_v(_R.rejoindre("127.0.0.1", _port) == OK, "rejoindre")
		_v(await _attendre(func() -> bool: return _R.est_en_ligne() and _R.mon_id() > 1, 90.0), "connecté")
	_v(await _attendre(func() -> bool: return _avatar_autre() != null, 60.0), "avatar de l'autre joueur présent dans le registre")
	await _barriere("connectes")
	var gel: Node = m.get_node_or_null("GelDistance")
	_v(gel != null and gel.get_script() == GEL, "gel par distance en place (%s)" % gel)
	if gel != null:
		gel.process_mode = Node.PROCESS_MODE_DISABLED     # passes à la main (déterministe), des deux côtés
	m.joueur.set_physics_process(false)                    # le joueur reste où on le pose (la position est tout de même diffusée)

	# ===== mise en place : hôte en (-100,-100), invité en (100,100) =====
	_placer(P_HOTE if _role == "hote" else P_INVITE)
	await _images(10)
	if _role == "hote":
		var cible := _sol(P_INVITE)
		var arrive := await _attendre(func() -> bool: return _avatar_autre() != null and _avatar_autre().global_position.distance_to(cible) < 3.0, 30.0)
		var av := _avatar_autre()
		_v(arrive, "hôte : avatar de l'invité arrivé en (100,100) (%.1f m de la cible)" % (av.global_position.distance_to(cible) if av else -1.0))
		var d_reg := ReseauMondeVivant.distance_joueurs(_sol(P_DR_PRES), m.joueur.global_position)
		_v(d_reg < 45.0, "hôte : distance_joueurs(draugr près de l'invité) = %.1f m (attendu ~40 : l'invité compte)" % d_reg)
		# l'hôte tourne le dos à l'invité : ni le coin de l'invité ni la dépouille lointaine dans son cadre
		var cam: Camera3D = m.joueur.camera
		var trouve := false
		for k in 16:
			m.joueur.rotation.y = k * TAU / 16.0
			await _images(3)
			if not BUTIN._dans_cadre(cam, _sol(P_DEP_PRES)) and not BUTIN._dans_cadre(cam, _sol(P_DEP_LOIN)):
				trouve = true
				break
		_v(trouve, "hôte : orientation trouvée où les deux dépouilles sont hors du cadre")
	await _barriere("places")

	# ===== D : dépouilles =====
	var dep_pres := _depouille("audit_n_pres_invite", P_DEP_PRES)
	var dep_loin := _depouille("audit_n_loin", P_DEP_LOIN)
	await _images(5)
	await _barriere("depouilles_posees")
	if _role == "hote":
		_v(m.joueur.global_position.distance_to(dep_pres.global_position) > BUTIN.DEPOUILLE_LOIN, "hôte : dépouille près de l'invité à %.0f m de l'hôte (> %.0f)" % [m.joueur.global_position.distance_to(dep_pres.global_position), BUTIN.DEPOUILLE_LOIN])
		for i in 3:
			BUTIN.entretenir_depouilles(m, m.joueur, BUTIN.DEPOUILLE_DELAI_MAX + 1.0)
			await _images(2)
		_v(not _parti(dep_pres), "D1 : dépouille à 2 m de l'invité, loin de l'hôte et hors de son cadre : PAS retirée par l'hôte")
		_v(_parti(dep_loin), "D2 : dépouille loin des deux, hors du cadre : retirée par l'hôte (contre-épreuve)")
	else:
		_v(await _attendre(func() -> bool: return _parti(dep_loin), 15.0), "D2 : retrait de l'hôte reçu, la dépouille lointaine a disparu chez l'invité")
		await create_timer(1.0).timeout
		_v(not _parti(dep_pres), "D1 : la dépouille près de l'invité est toujours là chez l'invité")
		BUTIN.entretenir_depouilles(m, m.joueur, BUTIN.DEPOUILLE_DELAI_MAX + 1.0)
		await _images(2)
		_v(not _parti(dep_pres) and float(dep_pres.get("_age_depouille")) == 0.0, "invité : n'entretient pas les dépouilles (âge %.1f)" % float(dep_pres.get("_age_depouille")))
	var pres_autre: Variant = await _echanger("dep_pres_la", not _parti(dep_pres))
	_v(bool(pres_autre) and not _parti(dep_pres), "D1 : dépouille près de l'invité présente des deux côtés (moi %s, l'autre %s)" % [not _parti(dep_pres), pres_autre])
	await _barriere("d_fin")

	# ===== G : gel par distance (l'hôte seul gèle) =====
	var dr_pres: Node = null
	var dr_loin: Node = null
	if _role == "hote":
		dr_pres = m.creer_draugr("sbire", _sol(P_DR_PRES) + Vector3(0, 0.05, 0), 0.0, true, {"ident": "audit_n_gel_pres"})
		dr_pres.set_meta("exterieur", true)
		dr_loin = m.creer_draugr("sbire", _sol(P_DR_LOIN) + Vector3(0, 0.05, 0), 0.0, true, {"ident": "audit_n_gel_loin"})
		dr_loin.set_meta("exterieur", true)
		await _images(20)
		var calme := GEL._gelable(dr_pres)
		_v(calme, "G1 : mise en place, le draugr près de l'invité est calme et gelable (état %d, combat %s)" % [int(dr_pres.get("etat")), dr_pres.en_combat()])
		gel.passe()
		_v(not dr_pres.est_gele() and dr_pres.can_process(), "G1 : draugr à 40 m de l'invité / %.0f m de l'hôte : PAS gelé" % m.joueur.global_position.distance_to(dr_pres.global_position))
		_v(dr_loin.est_gele(), "G2 : draugr à 200 m des deux joueurs : gelé (contre-épreuve)")
	await _barriere("g_phase1")
	if _role != "hote":
		_placer(P_INVITE2)
		await _images(10)
	else:
		var cible2 := _sol(P_INVITE2)
		_v(await _attendre(func() -> bool: return _avatar_autre() != null and _avatar_autre().global_position.distance_to(cible2) < 3.0, 30.0), "hôte : avatar de l'invité arrivé en (-95,100)")
		gel.passe()
		_v(not dr_loin.est_gele() and dr_loin.can_process(), "G2 : l'invité à 5 m du draugr gelé : dégelé par l'hôte")
		_v(dr_pres.est_gele(), "G1 : l'invité parti, le draugr laissé (à ~205 m de l'invité, ~256 m de l'hôte) est gelé (gelé %s, état %d)" % [dr_pres.est_gele(), int(dr_pres.get("etat"))])
	await _barriere("g_fin")
	await create_timer(1.0).timeout
	_finir()
