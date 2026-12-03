extends RefCounted
## MondeLeger — lot L (audit 2026-12-03) : MONDE LÉGER pour les tests automatisés. Outillage seulement, aucun effet sur le jeu.
##
## Préchargé (const MONDE_LEGER := preload("res://scripts/monde_leger.gd")), sans class_name : rien à enregistrer dans le cache des classes.
## Sans argument, `construit()` répond TOUJOURS vrai : monde.gd bâtit tout, dans le même ordre, avec le même RNG (graine 1234).
## Avec `-- --monde=leger`, monde._ready ne bâtit que le SOCLE (textures, environnement, lune, terrain et sa collision,
## joueur, neige, météo, interface, dialogue et quêtes, musique, audio) plus les sous-systèmes demandés par `--construire=a,b,c`. Les autres restent ABSENTS
## (leurs variables valent null / vides) : le code qui les appelle est gardé par `!= null`.
##
##   godot --headless --path . --script res://outils/test_x.gd -- --nouvelle --monde=leger
##   godot --headless --path . --script res://outils/test_x.gd -- --nouvelle --monde=leger --construire=ennemis,feu
##
## Sous-systèmes (un nom = un bloc de monde._ready, bâti seul, sans rien exiger d'un autre sauf mention) :
##   arriere_plan  montagnes et château lointains (ArrierePlan)
##   foret         sapins, rochers, sous-bois, touffes et rochers v2, cercle runique (consomment le RNG global dans cet ordre),
##                 carte de sol et cailloux (Sol / SolV2.appliquer, DetailsSol : leur cache est signé par les arbres ; sans forêt,
##                 le sol reste celui de l'ancien biome, état déjà prévu par Sol.appliquer quand ZoneBiome.actif est faux)
##   village       abords, rues, mobilier, bâti, eau du village, PNJ, gardes, vie, sommeil, crime, services, objets vivants
##   feu           feu de camp (bivouac de départ, sa lumière, ses bancs)
##   ennemis       draugrs de surface (dont monde.sbire, le rôdeur du premier combat guidé)
##   faune         bêtes et faune vivante
##   tertre        tertre de Svanhild et crypte (donjon)
##   grotte        entrée et grotte des bandits
##   abords        abords du tertre, dallages, compositions des abords (gardés seuls : utiles surtout avec tertre et village)
## Profil : « leger » = socle seul ; « complet » (ou pas d'argument) = tout.
const SOUS_SYSTEMES := ["arriere_plan", "foret", "village", "feu", "ennemis", "faune", "tertre", "grotte", "abords"]

static var _lu := false
static var _actif := false
static var _demandes := {}

## Lit la ligne de commande (une fois par processus ; `relire()` pour les tests de cet outil).
static func relire() -> void:
	_lu = true
	_actif = false
	_demandes = {}
	var profil := ""
	var liste := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--monde="):
			profil = a.substr(8)
		elif a.begins_with("--construire="):
			liste = a.substr(13)
	if profil == "" or profil == "complet":
		return
	if profil != "leger":
		push_warning("MondeLeger : profil inconnu « %s » (leger | complet) : monde complet" % profil)
		return
	_actif = true
	for s in liste.split(",", false):
		var n := s.strip_edges()
		if n in SOUS_SYSTEMES:
			_demandes[n] = true
		else:
			push_warning("MondeLeger : sous-système inconnu « %s » (attendus : %s)" % [n, ", ".join(SOUS_SYSTEMES)])

## Vrai en monde léger (`--monde=leger`).
static func actif() -> bool:
	if not _lu:
		relire()
	return _actif

## Le sous-système `nom` doit-il être bâti ? Toujours vrai hors monde léger.
static func construit(nom: String) -> bool:
	if not _lu:
		relire()
	return not _actif or _demandes.has(nom)

## Résumé lisible (journal des tests) : « complet » ou « leger : socle + … ».
static func resume() -> String:
	if not actif():
		return "complet"
	var l: Array = _demandes.keys()
	return "leger : socle" + ("" if l.is_empty() else " + " + ", ".join(l))
