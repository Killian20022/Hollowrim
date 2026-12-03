extends Node
## Autoload « Rejoindre » : instantané du monde pour un invité qui se connecte (lot 2a). Voir docs/reseau_lot2.md.
## Les systèmes branchent leurs exporter()/importer() via contributeur(). Hors ligne : inerte.

signal instantane_applique(noms: Array)

var _contrib := {}      # nom -> {exp: Callable, imp: Callable}
var _attente := {}      # nom -> données reçues avant l'enregistrement du contributeur
## Audit lot C (N1) : lancement depuis le salon, l'invité demandait l'instantané à la connexion, quand le monde de l'hôte n'existait pas
## encore (instantané sans « monde », jamais redemandé : monde par défaut chez l'invité). Désormais l'invité dont le contributeur « monde »
## existe redemande l'instantané tant qu'il n'en a pas reçu un qui contient « monde » (toutes les 2 s, 60 essais au plus).
var _monde_recu := false
var _snap_recu := false   # un instantané (complet) est déjà arrivé
var _relances := 0
const RELANCE_S := 2.0
const RELANCES_MAX := 60

func _ready() -> void:
	Reseau.abonner("rejoindre_demande", _sur_demande)
	Reseau.abonner("rejoindre_instantane", _sur_instantane)
	Reseau.connexion_reussie.connect(demander)

func contributeur(nom: String, exporter: Callable, importer: Callable) -> void:
	_contrib[nom] = {"exp": exporter, "imp": importer}
	if _attente.has(nom):
		var d: Dictionary = _attente[nom]
		_attente.erase(nom)
		importer.call(d)
		instantane_applique.emit([nom])
	if nom == "monde" and _invite() and _snap_recu and not _monde_recu:
		_demander_monde.call_deferred()

func _invite() -> bool:
	return Reseau.est_en_ligne() and not Reseau.est_hote()

## Invité : instantané reçu sans « monde » alors que le nôtre attend (monde de l'hôte pas encore construit) : on redemande plus tard.
func _relancer() -> void:
	if _relances >= RELANCES_MAX:
		return
	_relances += 1
	get_tree().create_timer(RELANCE_S).timeout.connect(func() -> void:
		if _invite() and not _monde_recu:
			_demander_monde())

## Relance : on ne redemande QUE « monde » (l'hôte n'exporte que lui ; rien d'autre n'est réappliqué chez l'invité).
func _demander_monde() -> void:
	if _invite():
		Reseau.envoyer_evenement("rejoindre_demande", 0, ["monde"])

func retirer_contributeur(nom: String) -> void:
	_contrib.erase(nom)
	_attente.erase(nom)

## Hôte : {nom: exporter()} de tous les contributeurs.
func instantane(filtre: Array = []) -> Dictionary:
	var r := {}
	for nom in _contrib:
		if not filtre.is_empty() and not filtre.has(nom):
			continue
		var c: Callable = _contrib[nom]["exp"]
		if c.is_valid():
			r[nom] = c.call()
	return r

## Invité : (re)demande l'instantané à l'hôte (appelé automatiquement à la connexion).
func demander() -> void:
	_monde_recu = false   # nouvelle connexion (ou reconnexion) : on repart de zéro
	_snap_recu = false
	_relances = 0
	if Reseau.est_en_ligne() and not Reseau.est_hote():
		Reseau.envoyer_evenement("rejoindre_demande", 0, null)

func appliquer(snap: Dictionary) -> void:
	_snap_recu = true
	if snap.has("monde"):
		_monde_recu = true
	elif _contrib.has("monde") and _invite():
		_relancer()      # audit lot C (N1)
	var noms: Array = []
	for nom in snap:
		if _contrib.has(nom):
			var c: Callable = _contrib[nom]["imp"]
			if c.is_valid():
				c.call(snap[nom])
				noms.append(nom)
		else:
			_attente[nom] = snap[nom]
	if not noms.is_empty():
		instantane_applique.emit(noms)

func _sur_demande(expediteur: int, _id: Variant, d: Variant) -> void:
	if not Reseau.est_hote():
		return
	var brut := var_to_bytes(instantane(d if d is Array else []))
	Reseau.envoyer_evenement("rejoindre_instantane", brut.size(), brut.compress(FileAccess.COMPRESSION_ZSTD), expediteur)

func _sur_instantane(expediteur: int, taille: Variant, donnees: Variant) -> void:
	if expediteur != Reseau.ID_HOTE:
		return
	var brut: PackedByteArray = (donnees as PackedByteArray).decompress(int(taille), FileAccess.COMPRESSION_ZSTD)
	var snap: Variant = bytes_to_var(brut)
	if snap is Dictionary:
		appliquer(snap)
