class_name IdsMonde
## IDENTIFIANTS DE DONNÉES (étape 2 de l'agrandissement, P-2, technical_audit/WORLD_EXPANSION_READINESS.md) : un ennemi (ou tout
## objet dont l'état est sauvegardé) porte un identifiant tiré de ses DONNÉES — le lieu ou le morceau qui le définit, et son index
## local dans ce lieu — et non de son rang de création (« type_<n> », qui change dès que l'ordre de chargement change : avec des
## morceaux chargés selon le trajet du joueur, les morts sauvegardés désigneraient d'autres ennemis).
## Les identifiants existants sont déjà des données et ne changent pas (« bandit_4 » de grotte_donnees, « cr_g4_mage » de la crypte,
## « guerrier_0 »… de monde.DRAUGRS_SURFACE, « loup_bois_a »…) : l'identifiant sert aussi de graine (apparence, arme, bourse) et de clé
## de sauvegarde. Les NOUVEAUX ennemis (morceaux, lieux ajoutés) prennent ident(lieu, local) ou ident_morceau(cle, local).
## Un renommage passe par ALIAS_ENNEMIS (ancien -> nouveau) : Migration.normaliser_morts l'applique à toute sauvegarde lue.
## Pas d'état : constantes et fonctions pures (aucune `static var`).

const SEPARATEUR := ":"
## Alias d'identifiants d'ennemis renommés : ancien -> nouveau. Vide : aucun identifiant n'a changé à l'étape 2.
const ALIAS_ENNEMIS := {}

## Identifiant de donnée d'un ennemi défini par un lieu : « <lieu>:<local> » (local = index ou nom dans les données du lieu).
static func ident(lieu: String, local: Variant) -> String:
	return "%s%s%s" % [lieu, SEPARATEUR, str(local)]

## Identifiant de donnée d'un ennemi défini par un morceau du monde (EtendueMonde.cle_morceau) : « m<x>_<z>:<local> ».
static func ident_morceau(cle: Vector2i, local: Variant) -> String:
	return ident("m%d_%d" % [cle.x, cle.y], local)

## Lieu (ou morceau) d'un identifiant « lieu:local » ; "" pour un identifiant d'avant l'étape 2 (« bandit_4 »).
static func lieu_de(id: String) -> String:
	return id.get_slice(SEPARATEUR, 0) if id.contains(SEPARATEUR) else ""

## Identifiant courant d'un ancien identifiant (suit la chaîne d'alias, 8 renommages au plus).
static func alias(id: String, table: Dictionary = ALIAS_ENNEMIS) -> String:
	var r := id
	for i in 8:
		if not table.has(r):
			break
		r = String(table[r])
	return r
