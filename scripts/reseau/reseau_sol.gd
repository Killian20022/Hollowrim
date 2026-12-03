class_name ReseauSol
extends RefCounted
## Coop : monde réactif sur la neige (traces de pas, saut, atterrissage, neige fondue / brûlures d'un jet canalisé) vu par TOUS les joueurs.
## Tout est statique et paresseux (comme ReseauProjectiles) ; hors ligne (solo) chaque appel est un no-op. Voir docs/reseau_neige.md.
##
## PRÉDICTION LOCALE : le joueur qui agit écrit l'effet dans son propre masque IMMÉDIATEMENT (EffetsSol, même image que l'action), PUIS
## annonce `sol_fx` (fiable, ordonné) ; l'hôte relaie aux autres invités. Les observateurs rejouent l'effet à la réception.
## PAS DE DOUBLON : chaque évènement porte un identifiant « pair:n » et l'auteur (`de`). L'auteur ignore tout évènement qui porte son
## identifiant (écho éventuel) ; un identifiant déjà vu (relais en double) est ignoré (anneau de MAX_VUS identifiants).
## Impacts de sorts, éclairs, zones : déjà répliqués par ReseauProjectiles (sort_spawn / sort_fx) ; seuls les effets SANS message jusqu'ici
## (pas des joueurs, jet canalisé) passent ici. Aucun effet sur l'eau : EffetsSol.est_neige reste le seul juge, côté récepteur.

const EV := "sol_fx"
const MAX_VUS := 256
const PORTEE := 40.0   # m : au-delà de cette distance du joueur local, l'effet distant est ignoré (hors fenêtre du masque)

static var actif := true      # faux = ancien comportement (mesures « avant »)
static var _pret := false
static var _n := 0
static var _vus := {}         # identifiant -> vrai (anneau)
static var _ordre: Array = []
## Journal des évènements reçus et appliqués (tests) : [{id, kind, de}].
static var journal: Array = []
## Taille max du journal (audit lot J) : anneau, les plus anciennes entrées sont retirées (seuls les tests et le débogage le lisent).
const JOURNAL_MAX := 512

static func _noter(entree: Variant) -> void:
	Bornes.noter(journal, entree, JOURNAL_MAX)

## Compteurs (tests) : envoyés, appliqués, ignorés (écho / doublon / trop loin).
static var stats := {"envoyes": 0, "appliques": 0, "ignores": 0}

static func reseau() -> Node:
	return ReseauLieux.reseau()

static func en_ligne() -> bool:
	var r := reseau()
	return actif and r != null and r.est_en_ligne()

static func mon_id() -> int:
	var r := reseau()
	return r.mon_id() if r != null else 1

static func installer() -> void:
	if _pret:
		return
	var r := reseau()
	if r == null:
		return
	_pret = true
	r.abonner(EV, ReseauSol._sur_sol_fx)

static func reinitialiser() -> void:
	_vus.clear()
	_ordre.clear()
	journal.clear()
	stats = {"envoyes": 0, "appliques": 0, "ignores": 0}

## Annonce un effet déjà appliqué chez le joueur local (prédiction). `d` : champs propres au genre (pos, dir…).
static func annoncer(genre: String, d: Dictionary) -> void:
	if not en_ligne():
		return
	installer()
	_n += 1
	var id := "%d:%d" % [mon_id(), _n]
	d["g"] = genre
	d["de"] = mon_id()
	_retenir(id)   # l'écho de ce message ne sera pas rejoué
	stats["envoyes"] = int(stats["envoyes"]) + 1
	reseau().envoyer_evenement(EV, id, d)

static func _retenir(id: String) -> void:
	_vus[id] = true
	_ordre.append(id)
	if _ordre.size() > MAX_VUS:
		_vus.erase(_ordre.pop_front())

## Hôte : renvoie aux AUTRES invités ce qui vient d'un invité. Invité : n'accepte que ce qui vient de l'hôte.
static func _relais(expediteur: int, id: Variant, d: Variant) -> bool:
	var r := reseau()
	if r == null:
		return false
	if r.est_hote():
		if expediteur != 1:
			for p: int in r.joueurs():
				if p != 1 and p != expediteur:
					r.envoyer_evenement(EV, id, d, p)
		return true
	return expediteur == 1

static func _sur_sol_fx(expediteur: int, id: Variant, d: Variant) -> void:
	if not (d is Dictionary) or not _relais(expediteur, id, d):
		return
	var dd := d as Dictionary
	var ident := String(id)
	if int(dd.get("de", 0)) == mon_id() or _vus.has(ident):
		stats["ignores"] = int(stats["ignores"]) + 1
		return   # mon propre effet (déjà affiché par prédiction) ou relais en double
	_retenir(ident)
	var e := EffetsSol.obtenir()
	var loc := ReseauProjectiles.joueur_local()
	var p: Vector3 = dd.get("p", Vector3.ZERO)
	if e == null or not e.is_node_ready() or (loc != null and loc.global_position.distance_to(p) > PORTEE):
		stats["ignores"] = int(stats["ignores"]) + 1
		return
	match String(dd.get("g", "")):
		"pas":
			e.pas_distant(p, dd["dir"], bool(dd.get("gauche", true)), bool(dd.get("court", false)))
		"saut":
			e.saut_distant(p, dd["dir"])
		"atterrissage":
			e.atterrissage_distant(p, float(dd.get("v", 0.0)))
		"jet":
			e.jet_distant(String(dd.get("ecole", "")), int(dd.get("de", 0)), p, float(dd.get("largeur", 1.0)))
		_:
			return
	stats["appliques"] = int(stats["appliques"]) + 1
	_noter({"id": ident, "kind": String(dd.get("g", "")), "de": int(dd.get("de", 0))})
