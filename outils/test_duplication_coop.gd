extends Node
## Audit lot C (technical_audit/lots/LOT_C.md) : DUPLICATIONS et incohérences d'objets en coop. UNE instance (hôte ou invité), lancée deux fois
## par outils/test_duplication_coop.sh : godot --headless --path . res://outils/test_duplication_coop.tscn -- --role=hote|invite --port=25386
## Les deux instances déroulent le même scénario en lockstep (barrières). Imprime « TEST ok / ECHEC … » puis « TEST_DUPLICATION_COOP <role> OK|ECHEC ».
##   N1  quêtes finies par l'hôte avant l'arrivée de l'invité : AUCUNE récompense rejouée chez l'invité
##   N1  instantané « monde » : l'invité le redemande tant que le monde de l'hôte n'existe pas
##   B-03/N3 restes de coffre : ceux de l'hôte ne sont pas recopiés, ceux de l'invité survivent à un nouvel instantané
##   B-04 objet de décor pris par les deux en même temps : un seul l'obtient ; pièce d'étal : une seule, stock de l'hôte
##   B-05 double vente (deux clics) : un seul paiement, somme objets + or constante
##   N2  objet remis pour une quête rendue par l'invité : retiré de SON sac seulement
##   B-06/N3 hôte perdu (invité) : rien n'est accordé localement, commerce refusé, emplacement solo protégé, demandes et réservations rendues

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
	var dialogue: Control
	var quetes: Node

const JOUEUR := preload("res://scripts/joueur.gd")
const QUETES := preload("res://scripts/quetes.gd")
const MID := "forgeron"

var _role := "hote"
var _port := 25386
var _ok := true
var _res: Node
var _monde: FauxMonde
var _joueur: CharacterBody3D
var _hud: FauxHud
var _q: Node
var _ov: ObjetsVivants
var _vus := {}
var _bilans := {}
var _monde_importe := 0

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
		print("TEST_DUPLICATION_COOP %s ECHEC" % _role)
		get_tree().quit(1)

## Échange une valeur avec l'autre instance (clé `nom`) ; renvoie celle de l'autre.
func _echanger(nom: String, v: Variant) -> Variant:
	_res.envoyer_evenement("bilan", nom, v)
	await _attendre(func() -> bool: return _bilans.has(nom), 15.0)
	return _bilans.get(nom)

func _rj() -> Node:
	return get_node("/root/Rejoindre")

func _inv() -> Inventaire:
	return _joueur.inventaire

func _objet(ident: String, oid: String, marchand := "") -> ObjetVivant:
	var o := ObjetVivant.new()
	o.ident = ident
	o.oid = oid
	o.genre = "etal" if marchand != "" else "q_test"
	if marchand != "":
		o.set_meta("marchand", marchand)
	o.freeze = true
	_monde.add_child(o)
	o.position = Vector3(0, 0.5, 0)
	ObjetsVivants.tous.append(o)
	return o

func _etapes(qid: String) -> Array:
	var r: Array = []
	for qq: Dictionary in _q.donnees["quetes"]:
		if qq["id"] == qid:
			for e: Dictionary in qq["etapes"]:
				r.append(String(e["declencheur"]).split("|")[0])
	return r

func _lancer() -> void:
	_res = get_node("/root/Reseau")
	_res.abonner("sync", func(_e: int, id: Variant, _d: Variant) -> void: _vus[String(id)] = true)
	_res.abonner("bilan", func(_e: int, id: Variant, d: Variant) -> void: _bilans[String(id)] = d)
	# --- monde minimal : joueur local, quêtes, marchands, objets de décor ---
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
	MarchandCoop.brancher()
	ReseauLieux.poser_quetes(_q, ["crypte:"])
	_ov = ObjetsVivants.creer(_monde)
	_ov.set_process(false)
	_ov.set_physics_process(false)
	_ov.set_process_input(false)
	await get_tree().create_timer(0.3).timeout
	_joueur.set("est_local", true)
	_inv().ajouter("pieces", 1000)

	# ===== N1 (préparation) : l'hôte, SEUL, termine une quête à récompense avant l'arrivée de l'invité =====
	var qn1 := "repaire_hrafn"
	if _role == "hote":
		for e: String in _etapes(qn1):
			_q.signaler(e)
		_verif(_q.fini(qn1), "N1 : hôte, quête « %s » finie hors ligne" % qn1)

	# ===== connexion =====
	var pieces_avant: int = _inv().pieces
	if _role == "hote":
		_verif(_res.heberger(_port) == OK, "heberger() OK")
		print("HOTE_PRET")
		await _attendre(func() -> bool: return _res.joueurs().size() > 1, 240.0)
	else:
		_verif(_res.rejoindre("127.0.0.1", _port) == OK, "rejoindre() OK")
		await _attendre(func() -> bool: return _res.joueurs().size() > 1 and _res.mon_id() > 1, 90.0)
	_verif(_res.joueurs().size() == 2, "2 joueurs en ligne")
	await _barriere("connectes")

	# ===== N1 : état de quêtes reçu, AUCUNE récompense rejouée =====
	if _role != "hote":
		_verif(await _attendre(func() -> bool: return _q.fini(qn1), 8.0), "N1 : invité, la quête finie chez l'hôte est finie chez lui")
		await get_tree().create_timer(1.5).timeout      # laisse passer « quete_etat » ET l'instantané
		_verif(_inv().pieces == pieces_avant, "N1 : invité, aucune récompense des quêtes déjà finies (pièces %d -> %d)" % [pieces_avant, _inv().pieces])
	await _barriere("n1")

	# ===== N1 : instantané « monde » redemandé quand le monde de l'hôte existe + B-03/N3 restes =====
	ButinTables.reinitialiser()
	if _role == "hote":
		ButinTables.restes["crypte:cof_hote"] = {"lame_antique": 1}       # coffre ouvert par l'hôte, objet laissé dedans
		ButinTables.restes["ennemi:d_test"] = {"os_draugr": 1}           # corps d'ennemi (état de l'hôte, transmis comme avant)
	else:
		ButinTables.restes["crypte:cof_invite"] = {"poussiere_tombe": 2}   # coffre gagné par l'invité
		_rj().contributeur("monde", func() -> Dictionary: return {}, func(d: Dictionary) -> void:
			ButinTables.importer_instantane_coop(d.get("butin", {}))     # comme le contributeur « monde » de monde.gd
			_monde_importe += 1)
	await _barriere("monde_invite")
	if _role == "hote":
		await get_tree().create_timer(1.0).timeout       # le monde de l'hôte « se construit » : l'invité a déjà demandé, sans « monde »
		_rj().contributeur("monde", func() -> Dictionary: return {"butin": ButinTables.exporter()}, func(_d: Dictionary) -> void: pass)
	else:
		_verif(await _attendre(func() -> bool: return _monde_importe > 0, 12.0), "N1 : invité, instantané « monde » reçu après coup (relance)")
		_verif(not ButinTables.restes.has("crypte:cof_hote"), "B-03 : restes du coffre de l'hôte NON recopiés chez l'invité")
		_verif(ButinTables.a_reste("crypte:cof_invite"), "N3 : restes du coffre gagné par l'invité gardés")
		_verif(ButinTables.a_reste("ennemi:d_test"), "corps d'ennemi : état de l'hôte reçu comme avant")
		var n0 := _monde_importe
		_rj().demander()                                 # reconnexion = nouvel instantané
		_verif(await _attendre(func() -> bool: return _monde_importe > n0, 8.0) and ButinTables.a_reste("crypte:cof_invite") and not ButinTables.restes.has("crypte:cof_hote"), "N3 : second instantané (reconnexion), restes de l'invité intacts")
	await _barriere("restes")
	_rj().retirer_contributeur("monde")

	# ===== B-04 : objet de décor pris par les deux en même temps =====
	var oid := "potion_soin"
	var o := _objet("test_chope_auberge", oid)
	var n0o: int = _inv().nombre(oid)
	await _barriere("decor")
	_ov.prendre(o)
	await get_tree().create_timer(1.5).timeout
	var a_moi: int = _inv().nombre(oid) - n0o
	var a_lui: int = int(await _echanger("decor", a_moi))
	_verif(a_moi + a_lui == 1, "B-04 : objet de décor, un seul joueur l'obtient (moi %d, l'autre %d)" % [a_moi, a_lui])
	_verif(o.has_meta("pris"), "B-04 : l'objet a disparu chez les deux")
	await _barriere("decor_fin")

	# ===== B-04 : pièce d'étal, une seule, stock de l'hôte =====
	Marchand.etats[MID] = {"periode": Marchand.periode_de(MID), "or": 600, "stock": {oid: 1}}
	var p := _objet("etal_%s:%s" % [MID, oid], oid, MID)
	var n0e: int = _inv().nombre(oid)
	await _barriere("etal")
	_ov.prendre(p)
	await get_tree().create_timer(1.5).timeout
	var e_moi: int = _inv().nombre(oid) - n0e
	var e_lui: int = int(await _echanger("etal", e_moi))
	_verif(e_moi + e_lui == 1, "B-04 : pièce d'étal, une seule prise (moi %d, l'autre %d)" % [e_moi, e_lui])
	_verif(int((Marchand.etat(MID)["stock"] as Dictionary).get(oid, 0)) == 0, "B-04 : stock du marchand à 0 chez les deux")
	await _barriere("etal_fin")

	# ===== B-05 : double vente (deux clics rapides sur UN objet) =====
	var vo := "minerai_fer"
	Marchand.etats[MID] = {"periode": Marchand.periode_de(MID), "or": 600, "stock": {}}
	await _barriere("vente")
	if _role != "hote":
		_inv().ajouter(vo, 1)
		var pc0: int = _inv().pieces
		var r1 := ["?"]
		var r2 := ["?"]
		Marchand.vendre_coop(MID, _inv(), vo, 1, null, func(r: String) -> void: r1[0] = r)
		Marchand.vendre_coop(MID, _inv(), vo, 1, null, func(r: String) -> void: r2[0] = r)
		await _attendre(func() -> bool: return r1[0] != "?" and r2[0] != "?", 8.0)
		await get_tree().create_timer(0.6).timeout
		var prix := Marchand.prix_vente(MID, vo)
		_verif(r1[0] == "" and r2[0] != "", "B-05 : première vente acceptée, la seconde refusée (« %s » / « %s »)" % [r1[0], r2[0]])
		_verif(_inv().nombre(vo) == 0 and _inv().pieces == pc0 + prix, "B-05 : un seul paiement (+%d, attendu +%d), objet vendu une fois" % [_inv().pieces - pc0, prix])
		var e: Dictionary = Marchand.etat(MID)
		_verif(int((e["stock"] as Dictionary).get(vo, 0)) == 1 and int(e["or"]) == 600 - prix, "B-05 : marchand : 1 objet, or %d (attendu %d)" % [int(e["or"]), 600 - prix])
		_verif(int(e["or"]) + _inv().pieces == 600 + pc0, "B-05 : somme or du marchand + pièces de l'invité constante")
	else:
		await get_tree().create_timer(2.5).timeout
	await _barriere("vente_lue")
	if _role == "hote":
		var prix2 := Marchand.prix_vente(MID, vo)
		var eh: Dictionary = Marchand.etat(MID)
		_verif(int((eh["stock"] as Dictionary).get(vo, 0)) == 1 and int(eh["or"]) == 600 - prix2, "B-05 : hôte : un seul objet reçu, une seule vente payée (stock %d, or %d)" % [int((eh["stock"] as Dictionary).get(vo, 0)), int(eh["or"])])
	await _barriere("vente_fin")

	# ===== N2 : objet remis pour une quête rendue par l'invité =====
	var qn2 := "frere_ylva"
	var et: Array = _etapes(qn2)
	_inv().ajouter("amulette_eirik", 1)
	await get_tree().create_timer(0.3).timeout
	await _barriere("n2")
	if _role != "hote":
		_q.signaler(et[0])
		await _attendre(func() -> bool: return _q.index(qn2) >= 1, 8.0)
		_q.signaler(et[1])
		await _attendre(func() -> bool: return _q.index(qn2) >= 2, 8.0)
		_q.signaler(et[2])
	_verif(await _attendre(func() -> bool: return _q.fini(qn2), 10.0), "N2 : quête « %s » rendue par l'invité, finie chez les deux" % qn2)
	await get_tree().create_timer(0.8).timeout
	if _role == "hote":
		_verif(_inv().nombre("amulette_eirik") == 1, "N2 : hôte, son amulette n'est PAS retirée (%d)" % _inv().nombre("amulette_eirik"))
	else:
		_verif(_inv().nombre("amulette_eirik") == 0, "N2 : invité (celui qui a rendu), amulette remise (%d)" % _inv().nombre("amulette_eirik"))
	await _barriere("n2_fin")
	await get_tree().create_timer(1.0).timeout   # laisse partir le « sync n2_fin » avant que l'invité coupe la connexion

	# ===== B-06 / N3 : l'invité perd l'hôte, puis se reconnecte =====
	var prix3 := Marchand.prix_vente(MID, vo)
	if _role != "hote":
		var res := get_tree().root.get_node_or_null("Resilience")
		if res != null:
			res.set("retour_titre_auto", false)      # jamais de retour au titre ; la reconnexion automatique (vraie, Resilience) est gardée
			res.set("pause_essais", 1.0)
		_inv().ajouter(vo, 1)
		var nv: int = _inv().nombre(vo)
		var pc_avant: int = _inv().pieces
		var rvente := ["?"]
		Marchand.vendre_coop(MID, _inv(), vo, 1, null, func(r: String) -> void: rvente[0] = r)   # réponse attendue APRÈS la reconnexion
		ReseauLieux.reclamer("crypte:cof_attente", func() -> void: pass, Callable(), "coffre")   # demande en cours
		_verif(_inv().nombre(vo) == nv - 1 and MarchandCoop.en_cours() == 1, "B-05 : vente en cours = objet réservé (retiré du sac), 1 transaction en attente")
		_res.call("_serveur_perdu")                 # même chemin que la perte détectée (ENet ou silence)
		_verif(not _res.est_en_ligne() and _res.est_hote(), "B-06 : après la perte, Reseau se croit en solo (état d'origine)")
		_verif(bool(_res.get("monde_miroir_orphelin")) and not _res.autorite_locale() and _res.monde_d_un_hote(), "B-06 : monde miroir orphelin : pas d'autorité locale, monde d'un hôte (emplacement solo protégé)")
		_verif(_inv().nombre(vo) == nv - 1 and MarchandCoop.en_cours() == 1, "B-05 : hôte perdu, la vente en cours est gardée pour être renvoyée (ni rendue ni perdue)")
		_verif(ReseauLieux._attente.is_empty(), "N3 : demandes de coffre en attente oubliées (plus figées)")
		var gagne := [false]
		ReseauLieux.reclamer("crypte:cof_orphelin", func() -> void: gagne[0] = true)
		_verif(not gagne[0] and ReseauLieux.coop_actif(), "B-06 : coffre non accordé localement pendant la reconnexion")
		var o2 := _objet("test_assiette_orphelin", oid)
		var n2: int = _inv().nombre(oid)
		_verif(not _ov.prendre(o2) and _inv().nombre(oid) == n2 and not o2.has_meta("pris"), "B-06 : objet de décor non pris localement")
		var rv := ["?"]
		Marchand.vendre_coop(MID, _inv(), vo, 1, null, func(r: String) -> void: rv[0] = r)
		var ra := ["?"]
		Marchand.acheter_coop(MID, _inv(), vo, 1, func(r: String) -> void: ra[0] = r)
		_verif(rv[0] == MarchandCoop.TEXTE_ORPHELIN and ra[0] == MarchandCoop.TEXTE_ORPHELIN and _inv().nombre(vo) == nv - 1, "B-06 : commerce refusé (« %s »)" % rv[0])
		var mon := load("res://scripts/monde.gd") as GDScript
		_verif(mon != null and mon.source_code.contains("monde_miroir_orphelin"), "B-06 : Monde._invite_coop lit le drapeau (sauvegarde = personnage seul)")
		# reconnexion automatique (Resilience._reconnecter : rejoindre, ping confirmé, drapeau levé)
		if res == null:
			_verif(false, "Resilience absente : reconnexion impossible à tester")
		_verif(await _attendre(func() -> bool: return _res.est_en_ligne() and not bool(_res.get("monde_miroir_orphelin")) and _res.joueurs().size() > 1, 45.0), "B-06 : reconnexion confirmée : de nouveau invité en ligne, drapeau levé")
		_verif(await _attendre(func() -> bool: return MarchandCoop.en_cours() == 0, 10.0), "B-05 : vente en cours renvoyée et réglée après la reconnexion (« %s »)" % rvente[0])
		_verif(_inv().pieces == pc_avant + prix3 and _inv().nombre(vo) == nv - 1, "B-05 : renvoi idempotent, UN seul paiement (+%d, attendu +%d)" % [_inv().pieces - pc_avant, prix3])
		await _barriere("retour")
	else:
		_verif(await _attendre(func() -> bool: return _res.joueurs().size() == 1, 30.0), "hôte : l'invité est parti")
		_verif(not bool(_res.get("monde_miroir_orphelin")) and _res.autorite_locale(), "hôte : garde son autorité")
		_verif(await _attendre(func() -> bool: return _res.joueurs().size() >= 2, 60.0), "hôte : l'invité est revenu")
		await _barriere("retour")
		var eh2: Dictionary = Marchand.etat(MID)
		_verif(int((eh2["stock"] as Dictionary).get(vo, 0)) == 2 and int(eh2["or"]) == 600 - 2 * prix3, "B-05 : hôte : la vente renvoyée n'est payée qu'UNE fois (stock %d, or %d, attendu 2 / %d)" % [int((eh2["stock"] as Dictionary).get(vo, 0)), int(eh2["or"]), 600 - 2 * prix3])
	print("TEST_DUPLICATION_COOP %s %s" % [_role, "OK" if _ok else "ECHEC"])
	get_tree().quit(0 if _ok else 1)
