class_name MarchandCoop
extends RefCounted
## LOT 5a — commerce en coop. Le STOCK et l'OR de chaque marchand sont uniques (ceux de l'hôte) ; l'argent et le sac sont ceux du joueur LOCAL.
##  - Hôte / solo : Marchand.acheter / vendre inchangés ; après un échange réussi, `diffuser(id)` envoie l'état du marchand aux invités.
##  - Invité : Marchand.acheter_coop / vendre_coop contrôlent ce qu'il peut (pièces, place, ce que le marchand rachète) puis DEMANDENT à
##    l'hôte une quantité (`demander`). L'hôte, seul à toucher au stock, accorde min(demandé, disponible) — le premier arrivé l'obtient — et
##    répond avec l'état à jour ; l'invité règle alors ses pièces et son sac. Un objet unique ne peut donc être obtenu que par un seul.
## Évènements : march_demande (invité -> hôte), march_reponse (hôte -> demandeur), march_etat (hôte -> tous). Instantané « marchands » (Rejoindre).

const EV_DEMANDE := "march_demande"
const EV_REPONSE := "march_reponse"
const EV_ETAT := "march_etat"

static var _pret := false
static var _req := 0
static var _attente := {}      # numéro de demande -> Callable(accorde: int)
## Audit lot C (B-05, B-06) : chaque demande porte un JETON unique (sel de session + numéro). L'hôte garde la réponse de chaque jeton : une
## demande reçue deux fois (renvoi après une reconnexion) reçoit la MÊME réponse sans nouvel échange (idempotence). L'invité qui perd l'hôte
## garde ses demandes en cours et les renvoie à la reconnexion ; s'il abandonne, les réservations locales sont rendues (`annuler`).
static var _demandes := {}     # invité : numéro -> données envoyées (renvoyées telles quelles après une reconnexion)
static var _annuler := {}      # invité : numéro -> Callable() : défait une réservation locale si la transaction est abandonnée
static var _a_renvoyer := false
## Audit lot C2 (STABILITE_COOP §2) : invité, numéro -> {oid: n} objets RÉSERVÉS (retirés du sac) par une vente en attente. La sauvegarde du
## personnage les compte encore au sac (avec_reserves) : une partie coupée puis abandonnée ne les perd plus.
static var _reserves := {}
## Audit lot C2 : des transactions étaient en cours quand l'hôte a été perdu (l'abandon doit réécrire le personnage, ApportPersonnage).
static var _coupees := false
static var _sel := 0
static var _journal := {}      # hôte : jeton -> quantité accordée
static var _journal_ordre: Array = []
const JOURNAL_MAX := 512

const TEXTE_ORPHELIN := "Connexion à l'hôte perdue : commerce impossible."

static func R() -> Node:
	return PauseCoop.R()

## Invité en ligne : le stock est celui de l'hôte.
static func invite() -> bool:
	var r := R()
	return r != null and r.est_en_ligne() and not r.est_hote()

## Audit lot C (B-06) : invité qui a perdu l'hôte (reconnexion) : le stock local n'est qu'un miroir, aucun échange ne doit s'y faire.
static func orphelin() -> bool:
	var r := R()
	return r != null and bool(r.get("monde_miroir_orphelin"))

static func brancher() -> void:
	var r := R()
	if _pret or r == null:
		return
	_pret = true
	r.abonner(EV_DEMANDE, MarchandCoop._sur_demande)
	r.abonner(EV_REPONSE, MarchandCoop._sur_reponse)
	r.abonner(EV_ETAT, MarchandCoop._sur_etat)
	if r.has_signal("hote_perdu") and not r.is_connected("hote_perdu", MarchandCoop._sur_hote_perdu):
		r.connect("hote_perdu", MarchandCoop._sur_hote_perdu)
	if r.has_signal("connexion_reussie") and not r.is_connected("connexion_reussie", MarchandCoop._sur_reconnexion):
		r.connect("connexion_reussie", MarchandCoop._sur_reconnexion)
	var rj := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Rejoindre")
	if rj != null:
		rj.contributeur("marchands", Callable(MarchandCoop, "exporter"), Callable(MarchandCoop, "importer"))

static func reinitialiser() -> void:
	_attente.clear()
	_demandes.clear()
	_annuler.clear()
	_reserves.clear()
	_a_renvoyer = false
	_coupees = false
	_journal.clear()
	_journal_ordre.clear()
	_req = 0

## Audit lot C : l'hôte est perdu. Les demandes en cours sont GARDÉES (renvoyées à la reconnexion, l'hôte répond par jeton) ; si la
## reconnexion est abandonnée, les réservations sont rendues.
static func _sur_hote_perdu(_raison: String) -> void:
	if _demandes.is_empty():
		return
	_a_renvoyer = true
	_coupees = true
	var res := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Resilience")
	if res != null and res.has_signal("reconnexion_abandonnee") and not res.is_connected("reconnexion_abandonnee", MarchandCoop._sur_abandon):
		res.connect("reconnexion_abandonnee", MarchandCoop._sur_abandon, CONNECT_ONE_SHOT)
	if res != null and res.has_signal("reconnexion_reussie") and not res.is_connected("reconnexion_reussie", MarchandCoop._sur_reprise_confirmee):
		res.connect("reconnexion_reussie", MarchandCoop._sur_reprise_confirmee, CONNECT_ONE_SHOT)

## Audit lot C2 : reconnexion confirmée (pong reçu) : les demandes sont renvoyées sur une liaison sûre, la coupure ne compte plus pour un
## abandon ultérieur.
static func _sur_reprise_confirmee(_ancien: int, _nouvel: int) -> void:
	_coupees = false

## Audit lot C2 (STABILITE_COOP §3) : `connexion_reussie` part à la poignée de main, AVANT la confirmation par ping de Resilience ; un essai
## qui échoue ensuite repart sans réémettre `hote_perdu`. Le drapeau n'est donc plus baissé ici : chaque nouvelle liaison renvoie les demandes
## encore sans réponse (l'hôte répond par jeton, un double envoi est sans effet). Baissé quand plus rien n'attend, ou à l'abandon.
static func _sur_reconnexion() -> void:
	if not _a_renvoyer or not invite():
		return
	if _demandes.is_empty():
		_a_renvoyer = false
		return
	var r := R()
	for req in _demandes:
		r.envoyer_evenement(EV_DEMANDE, req, _demandes[req])

static func _sur_abandon(_texte: String) -> void:
	abandonner_en_cours()

## Transactions en cours abandonnées (reconnexion impossible) : réservations rendues, réponses oubliées.
static func abandonner_en_cours() -> void:
	for req in _annuler.keys():
		var c: Callable = _annuler[req]
		if c.is_valid():
			c.call()
	_annuler.clear()
	_attente.clear()
	_demandes.clear()
	_reserves.clear()
	_a_renvoyer = false

## Audit lot C2 : des transactions ont été coupées par la perte de l'hôte (lu, puis oublié, par ApportPersonnage à l'abandon).
static func transactions_coupees(oublier := false) -> bool:
	var v := _coupees
	if oublier:
		_coupees = false
	return v

## Audit lot C2 (STABILITE_COOP §2) : copie de `perso` (Monde.exporter_personnage) où les objets réservés par une vente sans réponse sont
## encore au sac. Rien en attente (solo, hôte, invité sans vente en cours) : `perso` tel quel.
static func avec_reserves(perso: Dictionary) -> Dictionary:
	if _reserves.is_empty() or not (perso.get("inventaire") is Dictionary):
		return perso
	var p := perso.duplicate()
	var inv: Dictionary = (perso["inventaire"] as Dictionary).duplicate()
	var objets: Dictionary = (inv.get("objets", {}) as Dictionary).duplicate()
	for req in _reserves:
		var r: Dictionary = _reserves[req]
		for oid: String in r:
			objets[oid] = int(objets.get(oid, 0)) + int(r[oid])
	inv["objets"] = objets
	p["inventaire"] = inv
	return p

## Nombre de transactions en attente de réponse (tests).
static func en_cours() -> int:
	return _demandes.size()

## Invité : demande à l'hôte `k` exemplaires de `oid` (op « acheter », « vendre », « rendre_achat » ou « etal ») au prix unitaire `prix`.
## `rappel.call(accorde)` à la réponse (0 = refusé). `annuler` (facultatif) : appelé à la place si la transaction est abandonnée.
## `reserve` (facultatif) : {oid: n} retirés du sac pour cette demande, comptés par avec_reserves tant qu'elle attend sa réponse.
static func demander(op: String, id: String, oid: String, k: int, prix: int, rappel: Callable, annuler := Callable(), reserve := {}) -> void:
	brancher()
	if _sel == 0:
		_sel = randi_range(1, 0x7fffffff)
	_req += 1
	_attente[_req] = rappel
	if annuler.is_valid():
		_annuler[_req] = annuler
	if not reserve.is_empty():
		_reserves[_req] = reserve.duplicate()
	var d := {"op": op, "id": id, "oid": oid, "k": k, "prix": prix, "jeton": "%d:%d" % [_sel, _req]}
	_demandes[_req] = d
	R().envoyer_evenement(EV_DEMANDE, _req, d)

## Hôte : envoie l'état du marchand `id` (stock, or, période) à tous les invités.
static func diffuser(id: String) -> void:
	brancher()
	var r := R()
	if r != null and r.est_en_ligne() and r.est_hote():
		r.envoyer_evenement(EV_ETAT, id, _charge(id))
	_rafraichir(id)

static func _charge(id: String) -> Dictionary:
	var e: Dictionary = Marchand.etat(id)
	return {"heures": Marchand.heures, "etat": {"periode": int(e.get("periode", 0)), "or": int(e.get("or", 0)), "stock": (e.get("stock", {}) as Dictionary).duplicate()}}

static func _adopter(id: String, d: Dictionary) -> void:
	Marchand.heures = float(d.get("heures", Marchand.heures))
	var e: Variant = d.get("etat")
	if e is Dictionary:
		var s := {}
		for oid: String in (e.get("stock", {}) as Dictionary):
			if int(e["stock"][oid]) > 0:
				s[oid] = int(e["stock"][oid])
		Marchand.etats[id] = {"periode": int(e.get("periode", 0)), "or": int(e.get("or", 0)), "stock": s}

## La fenêtre de commerce ouverte sur ce marchand se redessine (stock changé par un autre joueur).
static func _rafraichir(id: String) -> void:
	var arbre := Engine.get_main_loop() as SceneTree
	if arbre == null:
		return
	var m := arbre.get_first_node_in_group(Marchand.GROUPE) as Marchand
	if m != null and m.ouvert and m.id_marchand == id:
		m._remplir()

# ---------------------------------------------------------------------------------------------------- hôte
## Arbitre une demande d'invité : seul l'hôte touche au stock. Renvoie la quantité accordée.
static func arbitrer(op: String, id: String, oid: String, k: int, prix: int) -> int:
	if not Marchand.est_marchand(id) or k <= 0:
		return 0
	var e: Dictionary = Marchand.etat(id)
	var s: Dictionary = e["stock"]
	match op:
		"acheter":
			var accorde := mini(k, int(s.get(oid, 0)))
			if accorde <= 0:
				return 0
			s[oid] = int(s[oid]) - accorde
			if int(s[oid]) <= 0:
				s.erase(oid)
			e["or"] = int(e["or"]) + accorde * prix
			return accorde
		"vendre":
			var accorde2 := mini(k, int(e["or"]) / maxi(1, prix))
			if accorde2 <= 0:
				return 0
			e["or"] = int(e["or"]) - accorde2 * prix
			s[oid] = int(s.get(oid, 0)) + accorde2
			return accorde2
		"etal":                  # audit lot C (B-04) : pièce exposée sur l'étal, prise à la main (volée) : une pièce du stock, sans or
			if int(s.get(oid, 0)) < 1:
				return 0
			s[oid] = int(s[oid]) - 1
			if int(s[oid]) <= 0:
				s.erase(oid)
			return 1
		"rendre_achat":          # l'invité n'a finalement pas pu payer : le stock revient
			s[oid] = int(s.get(oid, 0)) + k
			e["or"] = maxi(0, int(e["or"]) - k * prix)
			return k
	return 0

static func _sur_demande(exp: int, req: Variant, d: Variant) -> void:
	var r := R()
	if r == null or not r.est_hote() or not (d is Dictionary):
		return
	var id := String(d["id"])
	var jeton := String(d.get("jeton", ""))
	var accorde := 0
	if jeton != "" and _journal.has(jeton):
		accorde = int(_journal[jeton])      # déjà traitée (renvoi après reconnexion) : même réponse, aucun nouvel échange
	else:
		accorde = arbitrer(String(d["op"]), id, String(d["oid"]), int(d["k"]), int(d["prix"]))
		if jeton != "":
			_journal[jeton] = accorde
			_journal_ordre.append(jeton)
			if _journal_ordre.size() > JOURNAL_MAX:
				_journal.erase(_journal_ordre.pop_front())
	var rep := _charge(id)
	rep["k"] = accorde
	rep["id"] = id
	r.envoyer_evenement(EV_REPONSE, req, rep, exp)
	diffuser(id)

# ---------------------------------------------------------------------------------------------------- invité
static func _sur_reponse(exp: int, req: Variant, d: Variant) -> void:
	if exp != 1 or not (d is Dictionary):
		return
	var rappel: Variant = _attente.get(req)
	_attente.erase(req)
	_annuler.erase(req)
	_demandes.erase(req)
	_reserves.erase(req)
	if _demandes.is_empty():
		_a_renvoyer = false
	if rappel is Callable and (rappel as Callable).is_valid():
		# l'état à jour d'abord (sinon la liste affichée garde l'ancien stock), puis le règlement chez l'invité
		_adopter(String(d.get("id", "")), d)
		(rappel as Callable).call(int(d.get("k", 0)))

static func _sur_etat(exp: int, id: Variant, d: Variant) -> void:
	if exp != 1 or R() == null or R().est_hote() or not (d is Dictionary):
		return
	_adopter(String(id), d)
	_rafraichir(String(id))

## Instantané « rejoindre » : l'état de tous les marchands de l'hôte.
static func exporter() -> Dictionary:
	var r := {}
	for id: String in Marchand.etats:
		r[id] = _charge(id)
	return r

static func importer(d: Dictionary) -> void:
	var r := R()
	if r != null and r.est_hote():
		return
	for id: String in d:
		if d[id] is Dictionary:
			_adopter(id, d[id])

## Monde quitté : lâche les rappels statiques (lambdas du monde), libérés sinon après leur script à la sortie (plantage).
static func vider_rappels() -> void:
	_attente.clear()
	_annuler.clear()
	_demandes.clear()
	_reserves.clear()
	_coupees = false
