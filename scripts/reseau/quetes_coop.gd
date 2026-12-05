class_name QuetesCoop
extends Node
## LOT 5a — quêtes PARTAGÉES en réseau (enfant de Quetes ; inerte hors ligne). Décision : progression d'équipe, état par l'hôte, récompense à
## chacun, une quête acceptée par un joueur l'est pour tous.
##  - L'invité ne modifie JAMAIS son état de quêtes : signaler / avancer_index / echouer sont routés à l'hôte (évènement `quete_op`, avec le
##    contenu du sac de l'invité pour les conditions « objet:… »). L'hôte applique, puis diffuse l'état complet (`quete_etat`, coalescé à
##    l'image suivante) : index, évènements vus, dates du journal, échecs.
##  - L'invité qui reçoit l'état montre les annonces des étapes franchies et reçoit la récompense de fin de quête dans SON sac
##    (Quetes.appliquer_partage). Instantané de connexion : contributeur « quetes » de Rejoindre (sans récompense rejouée).
## Limite connue : une réplique de quête dite par un invité lit l'état avant le retour de l'hôte (la ligne « pendant » suit au dialogue suivant).
## Lot Q (COOP #5) : invité ORPHELIN (hôte perdu, reconnexion en cours) : les opérations restent jouées localement (rien ne change à l'écran)
## mais sont gardées dans `_file`, avec le sac du moment, et renvoyées à l'hôte quand la reconnexion est confirmée (l'hôte les arbitre :
## la quête n'est plus perdue ni bloquée). Une récompense créditée pendant la coupure est inscrite au registre de Quetes
## (`recompenses_avancees`) : quand l'hôte finit cette quête, elle n'est pas créditée une deuxième fois.

var quetes: Node
var _sale := false
var _vu_etat := 0
## Audit lot C (N1) : invité, un état complet de l'hôte a déjà servi de référence. Le PREMIER état reçu (instantané ou « quete_etat ») est
## adopté SANS récompense : avant, un invité arrivé avec un monde par défaut recevait au premier « quete_etat » les récompenses de toutes
## les quêtes déjà finies chez l'hôte.
var synchro := false
## Lot Q : opérations jouées localement pendant la coupure, à renvoyer à l'hôte à la reprise ([{op, args, inv}], dans l'ordre).
var _file: Array = []

static func installer(q: Node) -> QuetesCoop:
	var n := QuetesCoop.new()
	n.name = "QuetesCoop"
	n.quetes = q
	q.add_child(n)
	return n

func _r() -> Node:
	return PauseCoop.R()

## Invité en ligne (l'hôte détient l'état).
func invite() -> bool:
	var r := _r()
	return r != null and r.est_en_ligne() and not r.est_hote()

## Lot Q : invité qui a perdu l'hôte (monde miroir orphelin) : ce qu'il fait n'est pas arbitré.
func orphelin() -> bool:
	var r := _r()
	return r != null and bool(r.get("monde_miroir_orphelin"))

func _ready() -> void:
	var r := _r()
	if r == null:
		return
	r.abonner("quete_op", Callable(self, "_sur_op"))
	r.abonner("quete_etat", Callable(self, "_sur_etat"))
	r.joueur_connecte.connect(func(id: int) -> void:
		if r.est_hote() and id != 1:
			_sale = true)
	var rj := get_node_or_null("/root/Rejoindre")
	if rj != null:
		rj.contributeur("quetes", Callable(quetes, "exporter_partage"), Callable(self, "_importer_instantane"))

func _exit_tree() -> void:
	var r := _r()
	if r != null:
		r.desabonner("quete_op", Callable(self, "_sur_op"))
		r.desabonner("quete_etat", Callable(self, "_sur_etat"))
	var res := get_node_or_null("/root/Resilience")
	if res != null and res.is_connected("reconnexion_reussie", _sur_reprise):
		res.disconnect("reconnexion_reussie", _sur_reprise)
		res.disconnect("reconnexion_abandonnee", _sur_abandon)

## Invité : envoie l'opération à l'hôte (vrai = routée, l'appelant ne fait rien). Hôte / solo : faux, l'appelant applique.
## Lot Q : invité orphelin : faux (l'appelant applique localement, comme avant) mais l'opération est gardée pour la reprise.
func router(op: String, args: Array) -> bool:
	var orph := orphelin()
	if not invite() and not orph:
		return false
	var inv: Dictionary = quetes.joueur.inventaire.objets.duplicate() if quetes.joueur != null else {}
	if orph:
		_file.append({"op": op, "args": args.duplicate(), "inv": inv})
		_brancher_resilience()
		return false
	_r().envoyer_evenement("quete_op", 0, {"op": op, "args": args, "inv": inv})
	return true

## Lot Q : Resilience n'existe qu'après la première connexion (Resilience.preparer) : branchée à la première opération gardée.
func _brancher_resilience() -> void:
	var res := get_node_or_null("/root/Resilience")
	if res != null and res.has_signal("reconnexion_reussie") and not res.is_connected("reconnexion_reussie", _sur_reprise):
		res.connect("reconnexion_reussie", _sur_reprise)
		res.connect("reconnexion_abandonnee", _sur_abandon)

## Lot Q : reconnexion confirmée : l'hôte rejoue les opérations faites pendant la coupure (avec le sac de l'invité À CE MOMENT-LÀ, pour les
## conditions « objet:… » : les objets remis ont pu quitter le sac depuis). Les récompenses déjà créditées ne le sont pas une seconde fois.
func _sur_reprise(_ancien: int, _nouvel: int) -> void:
	if _file.is_empty() or not invite():
		return
	var a_envoyer := _file
	_file = []
	for d: Dictionary in a_envoyer:
		_r().envoyer_evenement("quete_op", 0, d)

## Lot Q : reconnexion abandonnée (retour au titre) : plus rien à renvoyer. Le registre des récompenses avancées, lui, reste (il est écrit
## avec le personnage si celui-ci est réécrit).
func _sur_abandon(_texte: String) -> void:
	_file.clear()

## Hôte : l'état a changé, à diffuser (à l'image suivante : plusieurs changements = un seul envoi).
func marquer() -> void:
	var r := _r()
	if r != null and r.est_en_ligne() and r.est_hote():
		_sale = true

func _process(_dt: float) -> void:
	if not _sale:
		return
	_sale = false
	var r := _r()
	if r != null and r.est_en_ligne() and r.est_hote() and r.joueurs().size() > 1:
		_vu_etat += 1
		r.envoyer_evenement("quete_etat", _vu_etat, quetes.exporter_partage())

## Hôte : une opération d'un invité (signaler, avancer, echouer) ; les conditions d'objet se jugent sur SON sac.
func _sur_op(_exp: int, _id: Variant, d: Variant) -> void:
	var r := _r()
	if r == null or not r.est_hote() or not (d is Dictionary):
		return
	quetes._objets_test = (d.get("inv", {}) as Dictionary) if d.get("inv") is Dictionary else {}
	quetes._op_de = _exp      # audit lot C (N2) : la quête rendue pendant cette opération l'est par CE joueur
	var a: Array = d.get("args", [])
	match String(d.get("op", "")):
		"signaler":
			quetes.signaler(String(a[0]))
		"avancer":
			quetes.avancer_index(String(a[0]), int(a[1]))
		"echouer":
			quetes.echouer(String(a[0]))
	quetes._objets_test = {}
	quetes._op_de = 0

## Invité : état de l'hôte en direct.
func _sur_etat(exp: int, _id: Variant, d: Variant) -> void:
	if exp != 1 or not invite() or not (d is Dictionary):
		return
	quetes.appliquer_partage(d, synchro)
	synchro = true

func _importer_instantane(d: Dictionary) -> void:
	var r := _r()
	if r != null and r.est_hote():
		return
	quetes.appliquer_partage(d, false)
	synchro = true
