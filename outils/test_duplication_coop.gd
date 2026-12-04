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
## Audit lot C2 (technical_audit/lots/LOT_C2.md, constats de technical_audit/contradictoire/STABILITE_COOP.md) :
##   §6  clé « corps:<ident> » reprise par un nouveau corps (identifiant réutilisé) : de nouveau fouillable (hôte)
##   §3  essai de reconnexion raté APRÈS la poignée de main (pas de pong) : la vente en attente est renvoyée à l'essai suivant
##   §4  demandes « premier arrivé » coupées (objet de décor, pièces d'un corps) : de nouveau prenables après la reconnexion
##   §7  invité orphelin : n'entretient pas les dépouilles
##   §2  vente en attente + reconnexion abandonnée : la sauvegarde du personnage compte les objets réservés, l'abandon les rend et réécrit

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
	## Audit lot C2 : personnages « écrits » (en mémoire, jamais sur le disque) par ApportPersonnage, comme Monde.sauvegarder_personnage :
	## refus pendant une reconnexion, objets réservés comptés (MarchandCoop.avec_reserves, si le correctif est là).
	var sauvegardes: Array = []
	func sauvegarder_personnage() -> bool:
		var res := get_tree().root.get_node_or_null("Resilience")
		if res != null and bool(res.get("reconnexion_en_cours")):
			return false
		var p := {"inventaire": joueur.inventaire.exporter()}
		for m: Dictionary in (MarchandCoop as GDScript).get_script_method_list():
			if String(m["name"]) == "avec_reserves":
				p = Callable(MarchandCoop, "avec_reserves").call(p)
		sauvegardes.append(p)
		return true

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
	await _lot_c2(vo, oid)
	print("TEST_DUPLICATION_COOP %s %s" % [_role, "OK" if _ok else "ECHEC"])
	get_tree().quit(0 if _ok else 1)


# ==================================================================================================== audit lot C2
func _butin(cle: String, contenu: Dictionary, pos: Vector3) -> Node3D:
	var b := Node3D.new()
	b.set_script(preload("res://scripts/butin.gd"))
	b.set("joueur", _joueur)
	b.set("hud", _hud)
	b.set("contenu", contenu)
	b.set("cle_reseau", cle)
	_monde.add_child(b)
	b.global_position = pos
	return b

## Hôte : les demandes (commerce, premier arrivé) venues des pairs `bannis` restent sans réponse (liaison « coupée » côté hôte).
var _bannis := {}
var _bannir_suivant := false
func _filtre_lieux(e: int, c: Variant, d: Variant) -> void:
	if not _bannis.has(e):
		ReseauLieux._sur_demande(e, c, d)
func _filtre_march(e: int, c: Variant, d: Variant) -> void:
	if not _bannis.has(e):
		MarchandCoop._sur_demande(e, c, d)
func _sur_connecte_hote(id: int) -> void:
	if _bannir_suivant:
		_bannir_suivant = false
		_bannis[id] = true
		print("TEST info  [hote] essai de reconnexion %d sans réponse (banni)" % id)
func _filtrer(actif: bool) -> void:
	if actif:
		_res.desabonner(ReseauLieux.EV_DEMANDE, ReseauLieux._sur_demande)
		_res.desabonner(MarchandCoop.EV_DEMANDE, MarchandCoop._sur_demande)
		_res.abonner(ReseauLieux.EV_DEMANDE, _filtre_lieux)
		_res.abonner(MarchandCoop.EV_DEMANDE, _filtre_march)
	else:
		_res.desabonner(ReseauLieux.EV_DEMANDE, _filtre_lieux)
		_res.desabonner(MarchandCoop.EV_DEMANDE, _filtre_march)
		_res.abonner(ReseauLieux.EV_DEMANDE, ReseauLieux._sur_demande)
		_res.abonner(MarchandCoop.EV_DEMANDE, MarchandCoop._sur_demande)
	_bannis.clear()

func _lot_c2(vo: String, oid: String) -> void:
	var res := get_tree().root.get_node_or_null("Resilience")
	# ===== §6 : clé « corps:<ident> » réutilisée par un nouveau corps (hôte) =====
	await _barriere("c2_corps")
	if _role == "hote":
		var cle := "corps:c2_loup_000"
		var loin := _joueur.global_position + Vector3(300, 0, 0)
		var b1 := _butin(cle, {"pieces": 3, vo: 1}, loin)
		ReseauCorps.diffuser_retrait(cle)                       # lot D : dépouille retirée hors de la vue, fouille + pièces marquées prises
		_verif(ReseauLieux.deja_pris(cle), "§6 : dépouille retirée, sa clé est marquée prise (lot D)")
		ReseauCorps.enregistrer_butin(cle, b1)                  # même corps réenregistré : rien n'est oublié
		_verif(ReseauLieux.deja_pris(cle), "§6 : réenregistrer le MÊME corps ne libère pas sa clé")
		b1.queue_free()
		await get_tree().process_frame
		var n0: int = _inv().nombre(vo)
		var b2 := _butin(cle, {"pieces": 3, vo: 1}, loin)       # même identifiant (faune repeuplée, gardien réapparu)
		b2.call("fouiller")
		await get_tree().create_timer(0.3).timeout
		_verif(_inv().nombre(vo) == n0 + 1, "§6 : le corps suivant du même identifiant est fouillable (%d objet reçu)" % (_inv().nombre(vo) - n0))
		_verif(ReseauLieux.deja_pris(cle), "§6 : sa fouille est de nouveau arbitrée (clé prise)")
		if is_instance_valid(b2):
			b2.queue_free()
	await _barriere("c2_corps_fin")

	# ===== §3 + §4 + §7 : demandes coupées, premier essai de reconnexion raté après la poignée de main =====
	var prix := Marchand.prix_vente(MID, vo)
	if _role == "hote":
		_filtrer(true)
		for id in _res.joueurs():
			if int(id) != 1:
				_bannis[int(id)] = true
		_bannir_suivant = true                                  # l'essai de reconnexion n°1 non plus (pas de réponse)
		_res.joueur_connecte.connect(_sur_connecte_hote)
	var stock0: int = int((Marchand.etat(MID)["stock"] as Dictionary).get(vo, 0))
	await _barriere("c2_coupe")
	if _role != "hote":
		res.set("pause_essais", 1.0)
		res.set("delai_confirmation", -1.0)                     # essai n°1 : poignée de main faite, confirmation (pong) ratée d'office
		var retablir := func(n: int, _m: int) -> void:
			if n >= 2:
				res.set("delai_confirmation", 4.0)
		res.connect("reconnexion_tentative", retablir)
		var essais := [0]
		var compter := func() -> void: essais[0] += 1
		_res.connexion_reussie.connect(compter)
		_inv().ajouter(vo, 1)
		var nv: int = _inv().nombre(vo)
		var pc: int = _inv().pieces
		var rv := ["?"]
		Marchand.vendre_coop(MID, _inv(), vo, 1, null, func(r: String) -> void: rv[0] = r)
		var o3 := _objet("test_c2_chope_coupee", oid)
		var n3: int = _inv().nombre(oid)
		_ov.prendre(o3)
		var bo := _butin("corps:c2_bourse_coupee", {"pieces": 9}, _joueur.global_position + Vector3(0.3, -0.5, 0))
		_verif(await _attendre(func() -> bool: return bool(bo.get("or_demande")), 6.0), "§4 : pièces du corps demandées à l'hôte (sans réponse)")
		var bd := _butin("corps:c2_depouille", {"pieces": 3}, _joueur.global_position + Vector3(500, 0, 0))
		bd.set("depouille", true)
		bd.add_to_group("depouille_butin")
		await get_tree().create_timer(0.4).timeout
		_verif(MarchandCoop.en_cours() == 1 and o3.has_meta("demande_reseau") and _inv().nombre(vo) == nv - 1, "§3/§4 : vente, objet de décor et pièces en attente au moment de la coupure")
		_res.call("_serveur_perdu")
		_verif(not o3.has_meta("demande_reseau"), "§4 : hôte perdu, l'objet de décor n'est plus marqué « demande envoyée »")
		_verif(not bool(bo.get("or_demande")), "§4 : hôte perdu, les pièces du corps ne sont plus marquées demandées")
		preload("res://scripts/butin.gd").entretenir_depouilles(_monde, _joueur, 5.0)
		var age := float(bd.get("_age_depouille")) if is_instance_valid(bd) and not bd.is_queued_for_deletion() else -1.0
		_verif(age == 0.0, "§7 : invité orphelin, les dépouilles ne sont PAS entretenues (âge %.1f, -1 = retirée)" % age)
		_verif(await _attendre(func() -> bool: return _res.est_en_ligne() and not bool(_res.get("monde_miroir_orphelin")) and _res.joueurs().size() > 1, 45.0), "§3 : reconnexion confirmée")
		print("TEST info  [invite] liaisons établies depuis la coupure : %d (attendu 2 : la première sans pong)" % essais[0])
		_verif(essais[0] >= 2, "§3 : le premier essai a bien échoué APRÈS la poignée de main (%d liaisons)" % essais[0])
		_verif(await _attendre(func() -> bool: return MarchandCoop.en_cours() == 0, 10.0), "§3 : vente renvoyée après l'essai raté, réglée (« %s », %d en attente)" % [rv[0], MarchandCoop.en_cours()])
		_verif(_inv().pieces >= pc + prix and _inv().nombre(vo) == nv - 1, "§3 : vente payée (+%d sur %d attendus avec les pièces)" % [_inv().pieces - pc, prix + 9])
		_verif(await _attendre(func() -> bool: return bool(bo.get("_verse")), 10.0), "§4 : pièces du corps de nouveau demandées et reçues après la reconnexion")
		_verif(_inv().pieces == pc + prix + 9, "§3/§4 : pièces = vente une fois + bourse une fois (+%d, attendu +%d)" % [_inv().pieces - pc, prix + 9])
		_verif(_ov.prendre(o3) and await _attendre(func() -> bool: return _inv().nombre(oid) == n3 + 1, 8.0), "§4 : objet de décor de nouveau prenable, obtenu (%d)" % (_inv().nombre(oid) - n3))
		res.disconnect("reconnexion_tentative", retablir)
		if is_instance_valid(bd):
			bd.queue_free()
		await _barriere("c2_retour")
	else:
		_verif(await _attendre(func() -> bool: return _res.joueurs().size() == 1, 30.0), "hôte : l'invité est parti (§3)")
		_verif(await _attendre(func() -> bool: return _res.joueurs().size() >= 2 and not _bannir_suivant, 60.0), "hôte : un essai de reconnexion sans réponse puis l'invité revenu")
		_verif(await _attendre(func() -> bool: return _vus.has("c2_retour"), 60.0), "hôte : invité de nouveau là")
		await _barriere("c2_retour")
		_verif(int((Marchand.etat(MID)["stock"] as Dictionary).get(vo, 0)) == stock0 + 1, "§3 : hôte : la vente renvoyée n'est comptée qu'UNE fois (stock %d, attendu %d)" % [int((Marchand.etat(MID)["stock"] as Dictionary).get(vo, 0)), stock0 + 1])
		_res.joueur_connecte.disconnect(_sur_connecte_hote)
		_filtrer(false)

	# ===== §2 : vente en attente, reconnexion ABANDONNÉE =====
	if _role == "hote":
		_filtrer(true)
		for id in _res.joueurs():
			if int(id) != 1:
				_bannis[int(id)] = true
	var stock1: int = int((Marchand.etat(MID)["stock"] as Dictionary).get(vo, 0))
	await _barriere("c2_abandon")
	if _role != "hote":
		res.set("auto_reconnexion", false)
		var app := ApportPersonnage.new()
		app.name = "ApportPersonnage"
		app.monde = _monde
		app.set("_fait", true)                                  # rien n'est envoyé à l'hôte (personnage du test)
		app.etat = "ok"
		_monde.add_child(app)
		if MarchandCoop.en_cours() > 0:                         # reste d'un §3 en échec : nettoyé, le §2 est mesuré seul
			print("TEST info  [invite] §2 : %d transaction(s) restée(s) du §3 abandonnée(s) avant la mesure" % MarchandCoop.en_cours())
			MarchandCoop.abandonner_en_cours()
		_inv().ajouter(vo, 2)
		var nv: int = _inv().nombre(vo)
		Marchand.vendre_coop(MID, _inv(), vo, 2, null, func(_r: String) -> void: pass)
		await get_tree().create_timer(0.4).timeout
		_verif(MarchandCoop.en_cours() == 1 and _inv().nombre(vo) == nv - 2, "§2 : vente de 2 en attente, objets réservés (sac %d)" % _inv().nombre(vo))
		var abandon := [false]
		res.connect("reconnexion_abandonnee", func(_t: String) -> void: abandon[0] = true)
		_monde.sauvegardes.clear()
		_res.call("_serveur_perdu")
		var s0: Dictionary = _monde.sauvegardes[0] if not _monde.sauvegardes.is_empty() else {}
		var n_s0 := int(((s0.get("inventaire", {}) as Dictionary).get("objets", {}) as Dictionary).get(vo, 0))
		_verif(app.get("hote_perdu_sauvegarde") == true and n_s0 == nv, "§2 : sauvegarde à la perte de l'hôte : objets réservés comptés (%d, attendu %d)" % [n_s0, nv])
		_verif(await _attendre(func() -> bool: return abandon[0], 10.0), "§2 : reconnexion abandonnée (auto_reconnexion faux)")
		await get_tree().process_frame
		var sd: Dictionary = _monde.sauvegardes.back() if not _monde.sauvegardes.is_empty() else {}
		var n_sd := int(((sd.get("inventaire", {}) as Dictionary).get("objets", {}) as Dictionary).get(vo, 0))
		_verif(_inv().nombre(vo) == nv and MarchandCoop.en_cours() == 0, "§2 : abandon, les objets réservés reviennent au sac (%d, attendu %d)" % [_inv().nombre(vo), nv])
		_verif(app.get("abandon_sauvegarde") == true and n_sd == nv, "§2 : abandon, personnage réécrit avec les objets, comptés une seule fois (%d, attendu %d)" % [n_sd, nv])
	else:
		_verif(await _attendre(func() -> bool: return _res.joueurs().size() == 1, 30.0), "hôte : l'invité est parti (§2)")
		await get_tree().create_timer(1.0).timeout
		_verif(int((Marchand.etat(MID)["stock"] as Dictionary).get(vo, 0)) == stock1, "§2 : hôte : aucune vente faite (stock %d)" % stock1)
		_filtrer(false)
