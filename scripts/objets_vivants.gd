class_name ObjetsVivants
extends Node3D
## OBJETS DE DÉCOR VIVANTS (retours exe 5 : « faire vivre les verres, la nourriture… », comme dans Skyrim) : FABRIQUE UNIQUE et gestion.
##
## RECENSEMENT (2026-11-05) — petits objets du décor, tous des props Quaternius fondus dans les lots (aucun nœud par objet) :
##   - intérieurs (halle de Gunnar, maisons de Sigrún, des chasseurs, de Grima, forge de Brodd) : Interieurs.q / qf / nq et les
##     raccourcis chope, assiette, bol, cruche, livre, parchemin, mets, fromage ;
##   - marché (MobilierVillage.POSES_Q / POSES_L4) : primeurs, viandes, poissons, bouteilles des trois étals ;
##   - étals de Brodd et de Grima (EtalMarchand) : pièces du stock exposées (glb / primitives d'ObjetMonde).
## Les objets PENDUS (viandes, herbes, saucisses sous l'auvent : _q_xf), les bougies à flamme, les gros meubles et les jarres restent du décor.
##
## FABRIQUE : Interieurs / MobilierVillage demandent `capte(prop)` puis rangent une `spec` (prop, transformation, matières DÉJÀ résolues du
## décor) au lieu de fondre le prop ; `peupler(parent, specs, lieu)` crée, par apparence (prop + matières), UN MultiMesh (un appel de dessin
## par apparence et par pièce) et un ObjetVivant (corps rigide gelé) par objet. Même maillage, mêmes matériaux que le décor validé.
## Les fiches d'objet : data/objets/decor.json (prop_q / mats_q : ObjetMonde.visuel dessine le même prop, icônes et objets lâchés).
##
## VIE : ObjetVivant dort (gelé) ; réveil au contact du joueur, coup de lame, sort (souffle_a), voisin ; rendormi à l'arrêt ; au-delà de
## PORTEE_ACTIVE (25 m) de la caméra tout objet réveillé est rendormi sur place, et les MultiMesh ne sont plus dessinés.
## INTERACTION : regarder un objet (rayon depuis la caméra, ≤ PORTEE_PRISE) → invite « Prendre <nom> (valeur) », « Voler … » en rouge s'il
## a un propriétaire ; E bref = prendre (au sac, ButinTables.prendre) ; E maintenu = saisir (l'objet suit le regard), E relâché = lâcher,
## clic gauche pendant la saisie = lancer. PRENDRE un objet possédé : Conteneur.noter_vol + groupe « crime » → signaler_vol(objet,
## propriétaire, position) s'il existe (la réaction est l'affaire du lot crime).
## SAUVEGARDE (clé « objets_vivants » de Monde) : objets pris (heure de jeu, Marchand.heures) et objets déplacés (transformation locale).
## Les denrées d'un étal du marché (meta « reassort_jours ») reviennent à leur place après ce nombre de jours de jeu.
## `-- --sans-objets-vivants` : tout reste fondu dans le décor comme avant (captures « avant », mesures A/B).

const PORTEE_ACTIVE := 25.0
const PORTEE_PRISE := 2.6
const DUREE_SAISIE := 0.3
const DIST_TENU := 1.25
const VITESSE_LANCER := 9.0
const ROUGE := Color(0.93, 0.33, 0.27)
const PARCHEMIN := Color("#e9dcc0")

static var actif := not ("--sans-objets-vivants" in OS.get_cmdline_user_args())

## prop du décor -> objet du registre (data/objets/decor.json ; pain et potions existants).
const OBJETS := {"q_chope": "chope", "q_assiette": "assiette_etain", "q_ecuelle": "ecuelle", "q_ecuelle_2": "ecuelle", "q_marmite": "pot_argile",
	"q_vase_2": "cruche", "q_vase_4": "cruche", "q_couteau_f": "couteau_table", "q_fourchette_f": "fourchette", "q_cuillere_bois": "cuillere_bois",
	"q_livre_7": "livre_relie", "q_parchemin": "parchemin", "q_seau_bois": "seau_bois", "q_seau_fer": "seau_fer", "q_pierre_aiguiser": "pierre_aiguiser",
	"q_chandelier_table": "chandelier", "q_pomme": "pomme", "q_pomme_verte": "pomme", "q_chou": "chou", "q_navet": "navet", "q_carotte": "carotte",
	"q_pain": "pain_seigle", "q_tranche_pain": "tranche_pain", "q_cuisse": "cuisse_rotie", "q_viande": "viande_crue", "q_lard": "lard",
	"q_saucisse": "saucisse", "q_saucisse_crue": "saucisse", "q_poisson": "poisson", "q_oeuf": "oeuf", "q_oeuf_blanc": "oeuf",
	"q_champignon": "champignon", "q_bouteille_1": "hydromel", "q_bouteille_2": "hydromel", "q_bouteille": "hydromel",
	"q_potion_1": "potion_soin", "q_potion_4": "potion_mana", "fromage": "fromage",
	# props TEXTURÉS (PropsQuat, data/props_quaternius.json) : un décor posé en pq_* reste vivant (même objet du registre)
	"pq_chope": "chope", "pq_assiette": "assiette_etain", "pq_marmite": "pot_argile", "pq_vase_2": "cruche", "pq_vase_4": "cruche",
	"pq_couteau_table": "couteau_table", "pq_fourchette": "fourchette", "pq_cuillere": "cuillere_bois", "pq_livre_7": "livre_relie",
	"pq_parchemin": "parchemin", "pq_seau_bois": "seau_bois", "pq_seau_fer": "seau_fer", "pq_pierre_aiguiser": "pierre_aiguiser",
	"pq_chandelier_table": "chandelier", "pq_carotte": "carotte", "pq_bouteille": "hydromel", "pq_potion_1": "potion_soin", "pq_potion_4": "potion_mana"}
## Forme de collision (défaut : boîte de l'emprise du prop).
const FORMES := {"q_pomme": "sphere", "q_pomme_verte": "sphere", "q_chou": "sphere", "q_oeuf": "sphere", "q_oeuf_blanc": "sphere",
	"q_chope": "cyl", "q_bouteille_1": "cyl", "q_bouteille_2": "cyl", "q_bouteille": "cyl", "q_vase_2": "cyl", "q_vase_4": "cyl", "q_seau_bois": "cyl",
	"q_seau_fer": "cyl", "q_marmite": "cyl", "q_assiette": "cyl", "q_ecuelle": "cyl", "q_ecuelle_2": "cyl", "fromage": "cyl", "q_chandelier_table": "cyl",
	"q_potion_1": "cyl", "q_potion_4": "cyl",
	"pq_chope": "cyl", "pq_bouteille": "cyl", "pq_vase_2": "cyl", "pq_vase_4": "cyl", "pq_seau_bois": "cyl", "pq_seau_fer": "cyl", "pq_marmite": "cyl",
	"pq_assiette": "cyl", "pq_chandelier_table": "cyl", "pq_potion_1": "cyl", "pq_potion_4": "cyl"}

## CASSABLES PARTOUT (2026-11-23) : MOBILIER LÉGER rendu physique par la même fabrique (corps gelé + MultiMesh partagé) :
## prop -> [matière (CasseObjets.MATIERES), masse kg, forme, contenu versé à la casse (table de butin ou ""), bloque le passage, liquide].
## Le gros mobilier (tables, lits, armoires, coffres, établis, étagères) reste du décor fixe (navigation des PNJ).
const MEUBLES_BASE := {
	"q_tonneau": ["tonneau", 40.0, "cyl", "tonneau", true, true], "q_tonneau_2": ["tonneau", 32.0, "cyl", "tonneau", true, true],
	"pq_tonneau": ["tonneau", 40.0, "cyl", "tonneau", true, true], "q_tonneau_pommes": ["tonneau", 35.0, "cyl", "tonneau", true, false],
	"pq_tonneau_pommes": ["tonneau", 35.0, "cyl", "tonneau", true, false],
	"q_caisse": ["bois", 16.0, "boite", "caisse", true, false], "q_caisse_2": ["bois_ferre", 22.0, "boite", "caisse", true, false],
	"pq_caisse": ["bois", 16.0, "boite", "caisse", true, false], "q_caisse_village": ["bois", 16.0, "boite", "caisse", true, false],
	"pq_caisse_village": ["bois", 16.0, "boite", "caisse", true, false],
	"q_caisse_fer": ["bois_ferre", 26.0, "boite", "caisse", true, false], "pq_caisse_fer": ["bois_ferre", 26.0, "boite", "caisse", true, false],
	"q_cageot_vide": ["cageot", 2.5, "boite", "", false, false], "pq_cageot_vide": ["cageot", 2.5, "boite", "", false, false],
	"q_cageot_pommes": ["cageot", 6.0, "boite", "", false, false], "pq_cageot_pommes": ["cageot", 6.0, "boite", "", false, false],
	"q_cageot_carottes": ["cageot", 6.0, "boite", "", false, false], "pq_cageot_carottes": ["cageot", 6.0, "boite", "", false, false],
	"q_tabouret": ["meuble_leger", 4.0, "cyl", "", true, false], "pq_tabouret": ["meuble_leger", 4.0, "cyl", "", true, false],
	"q_chaise": ["meuble_leger", 6.0, "boite", "", true, false], "q_chaise_2": ["meuble_leger", 6.0, "boite", "", true, false],
	"pq_chaise": ["meuble_leger", 6.0, "boite", "", true, false],
	"q_banc": ["meuble", 22.0, "boite", "", true, false], "pq_banc": ["meuble", 22.0, "boite", "", true, false],
	"q_jarre": ["poterie", 4.0, "cyl", "", false, true], "pq_jarre": ["poterie", 4.0, "cyl", "", false, true],
	"q_vase_5": ["poterie", 6.0, "cyl", "", false, false],
	"q_sac": ["tissu", 25.0, "boite", "", false, false], "q_sac_debout": ["tissu", 25.0, "boite", "", false, false],
	"pq_sac": ["tissu", 25.0, "boite", "", false, false],
}
## TÉLÉKINÉSIE PARTOUT (2026-11-23) : tout le reste du petit décor qu'on peut raisonnablement soulever (outils, armes murales, boucliers,
## seaux, marmites, bûches, rondins, ballots, récoltes, nourriture, vaisselle, livres, ossements, petits coffres, chaises de rechange…).
## base du prop (sans « q_ » ni « pq_ ») -> [matière, masse kg, forme, bloque le passage]. Les deux versions (q_ et pq_) entrent dans MEUBLES.
## Restent FIXES (décor) : étals, tables, lits, armoires, établis, comptoirs, étagères, coffres de quête, enclumes, râteliers, puits, tentes,
## chariots, bannières, portes, tapis, piliers, barrières, briques, poutres, rochers, souches, troncs, luminaires muraux et bougies (leur lumière
## ne suit pas).
const DIVERS := {
	"tronc": ["tronc", 40.0, "boite", true], "rondin": ["rondin", 12.0, "boite", false], "buche": ["buche", 4.0, "boite", false], "bucher": ["bucher", 18.0, "boite", false],
	"seau_bois": ["bois_leger", 3.0, "cyl", false], "seau_fer": ["fer", 3.0, "cyl", false], "seau_2": ["fer", 3.0, "cyl", false],
	"chaudron": ["fer", 12.0, "cyl", false], "chaudron_anse": ["fer", 9.0, "cyl", false], "marmite": ["fer", 3.0, "cyl", false],
	"marmite_couverte": ["fer", 3.5, "cyl", false], "marmite_camp": ["fer", 4.0, "cyl", false], "marmite_camp_petite": ["fer", 2.0, "cyl", false],
	"marmite_soupe": ["fer", 4.0, "cyl", false], "marmite_soupe_2": ["fer", 4.0, "cyl", false], "marmite_vide": ["fer", 5.0, "cyl", false],
	"poele": ["fer", 2.0, "boite", false], "poele_f": ["fer", 2.0, "boite", false],
	"hache_outil": ["fer", 2.5, "boite", false], "hache_camp": ["fer", 2.5, "boite", false], "hachette": ["fer", 1.0, "boite", false],
	"pioche": ["fer", 3.5, "boite", false], "pelle": ["bois_outil", 2.5, "boite", false], "epee_mur": ["fer", 1.5, "boite", false],
	"bouclier_bois": ["bouclier", 3.0, "boite", false], "couteau_camp": ["fer", 0.3, "boite", false],
	"piege_ours": ["fer", 6.0, "boite", false], "piege_ours_ferme": ["fer", 6.0, "boite", false],
	"coffre_ferme": ["bois_ferre", 14.0, "boite", false], "etabli_tiroirs": ["bois_leger", 3.0, "boite", false],
	"chaise_2": ["meuble_leger", 6.0, "boite", true], "chaise_echelle": ["meuble_leger", 6.0, "boite", true], "chaise_coussin": ["meuble_leger", 6.5, "boite", true],
	"chaise_fuseaux": ["meuble_leger", 6.0, "boite", true], "banc_dossier": ["meuble", 25.0, "boite", true], "banc_simple": ["meuble", 14.0, "boite", true],
	"caisse_2": ["bois_ferre", 22.0, "boite", true], "caisse_planches": ["bois", 16.0, "boite", true],
	"tonneau_cercle": ["tonneau", 35.0, "cyl", true], "tonneau_village": ["tonneau", 35.0, "cyl", true], "tonneau_2": ["tonneau", 32.0, "cyl", true],
	"ballot": ["tissu", 20.0, "boite", false], "ballot_2": ["tissu", 22.0, "boite", false], "sac_couche": ["tissu_leger", 12.0, "boite", false],
	"sac_ouvert": ["tissu_leger", 12.0, "boite", false], "sac_debout": ["tissu", 25.0, "boite", false], "gerbe": ["tissu_leger", 5.0, "boite", false],
	"chandelier_table": ["fer", 0.8, "cyl", false], "chandelier_pied": ["fer", 10.0, "cyl", false], "bougeoir_triple": ["fer", 1.0, "cyl", false],
	"calice": ["fer", 0.4, "cyl", false], "chope": ["bois_fin", 0.4, "cyl", false], "assiette": ["fer", 0.3, "cyl", false],
	"ecuelle": ["bois_fin", 0.3, "cyl", false], "ecuelle_2": ["bois_fin", 0.3, "cyl", false], "ecuelle_creuse": ["bois_fin", 0.3, "cyl", false],
	"cuillere": ["fer", 0.1, "boite", false], "cuillere_bois": ["bois_fin", 0.1, "boite", false], "fourchette": ["fer", 0.1, "boite", false],
	"couteau_table": ["fer", 0.1, "boite", false], "bouteille": ["verre", 0.6, "cyl", false], "bouteille_verte": ["verre", 0.6, "cyl", false],
	"bouteille_vin": ["verre", 0.6, "cyl", false], "bouteille_1": ["verre", 0.6, "cyl", false], "bouteille_2": ["verre", 0.6, "cyl", false],
	"vase_2": ["poterie", 4.0, "cyl", false], "vase_4": ["poterie", 4.0, "cyl", false], "vase_5": ["poterie", 6.0, "cyl", false],
	"potion_1": ["verre", 0.4, "cyl", false], "potion_2": ["verre", 0.4, "cyl", false], "potion_4": ["verre", 0.4, "cyl", false],
	"fiole_1": ["verre", 0.2, "cyl", false], "fiole_2": ["verre", 0.2, "cyl", false], "fiole_3": ["verre", 0.2, "cyl", false],
	"fioles_1": ["verre", 0.5, "boite", false], "petite_fiole": ["verre", 0.1, "cyl", false],
	"crane": ["os", 0.6, "boite", false], "os_tas": ["os", 1.0, "boite", false], "os_tas_2": ["os", 1.0, "boite", false],
	"os": ["os", 0.3, "boite", false], "tas_pieces": ["fer", 0.5, "boite", false], "tas_pieces_2": ["fer", 0.5, "boite", false],
	"sac_pieces": ["tissu_fin", 1.5, "boite", false], "bourse": ["tissu_fin", 0.4, "boite", false], "lingots": ["fer", 12.0, "boite", false],
	"cle_or": ["fer", 0.1, "boite", false], "cle_fer": ["fer", 0.1, "boite", false],
	"livre_5": ["papier", 0.6, "boite", false], "livre_7": ["papier", 0.6, "boite", false], "livre_simple": ["papier", 0.6, "boite", false],
	"livre_d1": ["papier", 0.6, "boite", false], "livre_d2": ["papier", 0.6, "boite", false], "livre_ouvert": ["papier", 0.6, "boite", false],
	"grimoire": ["papier", 1.0, "boite", false], "pile_livres": ["papier", 1.5, "boite", false], "pile_livres_2": ["papier", 1.2, "boite", false],
	"livres_petits_1": ["papier", 1.5, "boite", false], "livres_petits_2": ["papier", 1.0, "boite", false], "livres_petits_3": ["papier", 1.0, "boite", false],
	"livres_moyens_1": ["papier", 3.0, "boite", false], "livres_moyens_2": ["papier", 3.0, "boite", false], "livres_moyens_3": ["papier", 3.0, "boite", false],
	"parchemin": ["papier", 0.3, "boite", false], "parchemin_2": ["papier", 0.3, "boite", false],
	"carotte": ["nourriture", 0.2, "boite", false], "carotte_f": ["nourriture", 0.2, "boite", false], "navet": ["nourriture", 0.3, "sphere", false],
	"chou": ["nourriture", 0.8, "sphere", false], "citrouille": ["citrouille", 3.0, "sphere", false], "pomme": ["nourriture", 0.2, "sphere", false],
	"pomme_verte": ["nourriture", 0.2, "sphere", false], "pain": ["nourriture", 0.5, "boite", false], "tranche_pain": ["nourriture", 0.1, "boite", false],
	"cuisse": ["nourriture", 0.6, "boite", false], "oeuf": ["oeuf", 0.06, "sphere", false], "poisson": ["nourriture", 0.8, "boite", false],
	"aretes": ["nourriture", 0.1, "boite", false], "champignon": ["nourriture", 0.1, "boite", false], "saucisse": ["nourriture", 0.2, "boite", false],
	"saucisse_crue": ["nourriture", 0.2, "boite", false], "viande": ["nourriture", 0.6, "boite", false], "lard": ["nourriture", 0.5, "boite", false],
	"lard_cuit": ["nourriture", 0.5, "boite", false],
}
## `-- --sans-tk-partout` : seulement le mobilier d'avant (MEUBLES_BASE) est saisissable (comparaison avant/après de la couverture).
static var tk_partout := not ("--sans-tk-partout" in OS.get_cmdline_user_args())
static func _etendre() -> Dictionary:
	var r := MEUBLES_BASE.duplicate()
	if not tk_partout:
		return r
	for b: String in DIVERS:
		var d: Array = DIVERS[b]
		for pre in ["q_", "pq_"]:
			# un prop du registre (chope, pomme, bouteille…) reste un objet PRENABLE là où il l'était ; sa version « simple corps » a un genre à part
			var cle: String = "tk_" + pre + b if OBJETS.has(pre + b) else pre + b
			if not r.has(cle) and not r.has(pre + b):
				r[cle] = [d[0], d[1], d[2], "", d[3], false]
	return r
static var MEUBLES: Dictionary = _etendre()

## Petits objets FRAGILES (fiche du registre -> matière) : ils cassent sous un choc ; les autres (étain, bois, nourriture) rebondissent.
const FRAGILES := {"cruche": "poterie", "pot_argile": "poterie", "hydromel": "verre", "potion_soin": "verre", "potion_mana": "verre",
	"oeuf": "oeuf", "chandelier": "fer", "assiette_etain": "fer", "seau_fer": "fer",
	# cassables partout (2026-11-24) : tout objet du registre saisissable casse, sauf le métal solide
	"chope": "bois_fin", "ecuelle": "bois_fin", "cuillere_bois": "bois_fin", "seau_bois": "bois_leger", "couteau_table": "fer", "fourchette": "fer",
	"livre_relie": "papier", "parchemin": "papier", "pierre_aiguiser": "poterie",
	"pomme": "nourriture", "chou": "nourriture", "navet": "nourriture", "carotte": "nourriture", "pain_seigle": "nourriture", "tranche_pain": "nourriture",
	"cuisse_rotie": "nourriture", "viande_crue": "nourriture", "lard": "nourriture", "saucisse": "nourriture", "poisson": "nourriture",
	"champignon": "nourriture", "fromage": "nourriture"}
## Matière d'un objet du registre (fiche d'inventaire) : table FRAGILES, sinon déduite de son nom ; "fer" = métal solide (sonne, ne casse pas).
static func matiere_registre(oid: String) -> String:
	if FRAGILES.has(oid):
		return String(FRAGILES[oid])
	for mot: String in ["tome", "livre", "parchemin", "grimoire", "carte", "lettre"]:
		if mot in oid:
			return "papier"
	for mot: String in ["pain", "viande", "champignon", "poussiere", "baie", "racine", "herbe", "fruit", "legume", "fromage", "poisson"]:
		if mot in oid:
			return "nourriture"
	for mot: String in ["fourrure", "capuche", "gants", "cuir", "toile", "tissu", "laine"]:
		if mot in oid:
			return "tissu_leger"
	for mot: String in ["arc_", "fleche", "baton", "manche"]:
		if oid.begins_with(mot) or mot in oid:
			return "bois_fin"
	for mot: String in ["cristal", "verre", "fiole", "potion"]:
		if mot in oid:
			return "verre"
	for mot: String in ["os_", "crane", "dent", "croc"]:
		if oid.begins_with(mot) or mot in oid:
			return "os"
	return "fer"

## Portée d'affichage du mobilier (le MultiMesh remplace un lot du décor visible plus loin que les petits objets).
const PORTEE_MEUBLES := 55.0
const EV_CASSE := "objet_casse"     ## réseau : (ident, {"p": point, "v": vitesse}) ; l'évènement ne revient pas à l'émetteur

static var tous: Array = []          ## ObjetVivant créés (les libérés sont retirés au passage)
static var _eveilles: Array = []
## État de la partie : ident -> {"pris": heure de jeu} ou {"p": [x, y, z, qx, qy, qz, qw]} (repère du parent).
static var etats := {}
static var _maillages := {}          ## apparence -> ArrayMesh
static var _boites := {}             ## genre -> AABB (repère du prop)
static var _mats_int := {}

var joueur: CharacterBody3D
var dialogue: Control
var hud: Control
var _visee: ObjetVivant
var _proxy: Visee
var _e_t := -1.0
var _tenu: ObjetVivant
var _dist_tenu := DIST_TENU
var _acc := 0.0

## Cible de l'invite « E » (boîte de dialogue) : posée sur l'objet visé ; toujours prioritaire sur le plus proche.
class Visee extends Node3D:
	var gestion: Node
	func nom_affiche() -> String:
		return gestion.call("_nom_visee")
	func texte_action() -> String:
		return gestion.call("_texte_visee")
	func prioritaire() -> bool:
		return true
	func couleur_invite() -> Color:
		return gestion.call("_couleur_visee")
	func parler() -> Array:      # manette (A) : la boîte de dialogue appelle parler() ; le clavier passe par _input (E bref / maintenu)
		gestion.call("_prendre_visee")
		return []

# ------------------------------------------------------------------------------------------------ fabrique (statique)

static func capte(nom: String) -> bool:
	return actif and OBJETS.has(nom) and Inventaire.connu(String(OBJETS[nom]))

## RÈGLE UNIQUE « MOBILE OU FIXE » (2026-11-24, monde/tk_partout) : tout chemin de pose de décor (village, abords, camps, intérieurs, crypte,
## grotte) demande `capte_meuble(nom)` (ou `mobile`) avant de fondre un prop dans un maillage statique. Mobile = ObjetVivant télékinésable
## ET cassable (corps gelé tant que personne n'y touche), sauf :
##   1. les props des tables MEUBLES / DIVERS : mobiles, toujours (décision explicite de la table) ;
##   2. sinon, FIXES / FIXES_EXACT : grosse ou structurelle (tables, étals, lits, armoires, établis, comptoirs, étagères, tentes, chariots,
##      puits, piliers, portes, barrières, rochers, souches, troncs ancrés, poutres, luminaires dont la lumière ne suit pas…) : fixe ;
##   3. sinon un prop inconnu des tables est mobile s'il tient dans SEUIL_TAILLE (plus grande dimension, m) : fiche déduite de son nom
##      et de son volume (voir `_fiche_auto`).
## `--sans-tk-partout` : seuls les meubles d'avant (MEUBLES_BASE) restent mobiles.
const FIXES := ["table", "etal", "lit", "etabli", "etagere", "porte", "banniere", "bougie", "bougeoir", "torche", "lanterne", "chaine", "planches",
	"poutre", "brique", "bordure", "roc", "souche", "tronc", "chariot", "charrette", "tente", "rack", "ratelier", "enclume", "billot", "mannequin", "lutrin", "chevalet",
	"cloche", "buffet", "bibliotheque", "commode", "support", "puits", "abri", "cage", "pieux", "trappe", "barreaux", "tapis", "grille", "pilier",
	"colonne", "piedestal", "bq", "cheminee", "cadre", "garde", "auvent", "aisselier", "poteau", "escalier", "barriere", "feu", "armoire", "comptoir",
	"autel", "statue", "sarcophage", "stele", "mur", "toit", "fenetre", "volet", "echelle", "toile", "foyer", "four", "meule", "grande"]
const FIXES_EXACT := ["coffre_or", "coffre_or_2", "coffre_d", "coffre_bombe", "coffre_lingots", "coffre", "coffre_2", "coffre_tiroirs", "tas_sacs", "urne_brisee"]
## Mobiles malgré un préfixe de FIXES (le prop est petit et libre) : base du prop (sans q_ / pq_).
const MOBILES_EXACT := ["etabli_tiroirs", "corde", "corde_1", "corde_2", "corde_3", "pierre_aiguiser", "tronc_banc", "tronc"]
const SEUIL_TAILLE := 1.7
## `-- --sans-regle-unique` : état d'AVANT (tables seules ; camp de départ et poses directes de la crypte / grotte restent fondus) : mesures A/B.
static var regle_unique := not ("--sans-regle-unique" in OS.get_cmdline_user_args())
static var _auto := {}                   ## nom -> fiche déduite (prop hors tables), ou [] (fixe) ; lu par plusieurs fils
static var _verrou_auto := Mutex.new()

static func base_de(nom: String) -> String:
	return nom.trim_prefix("pq_").trim_prefix("q_")

static func est_fixe(nom: String) -> bool:
	var b := base_de(nom)
	if b in MOBILES_EXACT:
		return false
	return b in FIXES_EXACT or b.get_slice("_", 0) in FIXES or b.begins_with("grande_") or b.begins_with("bq_")

## Fiche [matière, masse, forme, contenu, bloque, liquide] d'un prop hors tables d'après son nom et son emprise (ou [] : reste fixe).
static func _fiche_auto(nom: String) -> Array:
	if est_fixe(nom) or not (nom.begins_with("q_") or nom.begins_with("pq_")) or not PropsQuaternius.existe(nom):
		return []
	var t := PropsQuaternius.boite(nom).size
	if t.x > SEUIL_TAILLE or t.y > SEUIL_TAILLE or t.z > SEUIL_TAILLE or t.length() < 0.02:
		return []
	var b := base_de(nom)
	var mat := "bois_leger"
	for mot: String in ["pot", "vase", "jarre", "urne", "cruche", "amphore", "bol_terre"]:
		if mot in b:
			mat = "poterie"
	for mot: String in ["bouteille", "fiole", "potion", "verre", "flacon"]:
		if mot in b:
			mat = "verre"
	for mot: String in ["chaise", "tabouret", "banc", "fauteuil"]:
		if mot in b:
			mat = "meuble_leger" if mot != "banc" else "meuble"
	for mot: String in ["cageot", "panier"]:
		if mot in b:
			mat = "cageot"
	for mot: String in ["buche", "rondin", "tronc"]:
		if mot in b:
			mat = "tronc" if mot == "tronc" else ("rondin" if mot == "rondin" else "buche")
	for mot: String in ["sac", "ballot", "fourrure", "peau", "couverture", "bourse", "gerbe", "foin"]:
		if mot in b:
			mat = "tissu_leger"
	for mot: String in ["livre", "parchemin", "carte", "lettre", "rouleau", "papier"]:
		if mot in b:
			mat = "papier"
	for mot: String in ["os", "crane", "squelette"]:
		if b == mot or b.begins_with(mot + "_"):
			mat = "os"
	for mot: String in ["hache", "pioche", "pelle", "epee", "lame", "marmite", "chaudron", "seau_fer", "poele", "fer", "lingot", "piege", "cle", "cuillere", "fourchette", "couteau", "calice", "plat"]:
		if mot in b:
			mat = "fer"
	for mot: String in ["pain", "pomme", "poire", "carotte", "chou", "navet", "viande", "poisson", "oeuf", "fromage", "champignon", "saucisse", "citrouille", "legume", "fruit"]:
		if mot in b:
			mat = "nourriture"
	var vol := t.x * t.y * t.z
	var masse := clampf(vol * (900.0 if mat in ["fer", "poterie", "os"] else 260.0), 0.1, 40.0)
	var forme := "cyl" if (absf(t.x - t.z) < 0.25 * maxf(t.x, t.z) and t.y > 0.3 * t.x and mat in ["poterie", "verre", "fer", "bois_leger", "meuble_leger"]) else "boite"
	return [mat, masse, forme, "", t.length() > 0.9, false]

## Fiche physique du prop `nom` (tables d'abord, puis déduction) ; [] : non saisissable (reste du décor fixe).
static func fiche_meuble(nom: String, force := false) -> Array:
	if MEUBLES.has(nom):
		return MEUBLES[nom]
	if MEUBLES.has("tk_" + nom):
		return MEUBLES["tk_" + nom]
	if not tk_partout or not actif or not (regle_unique or force):
		return []
	_verrou_auto.lock()
	var f: Variant = _auto.get(nom)
	_verrou_auto.unlock()
	if f == null:
		f = _fiche_auto(nom)
		_verrou_auto.lock()
		_auto[nom] = f
		_verrou_auto.unlock()
	return f

## Fiche d'un genre TEL QUEL (spec déjà faite) : « tk_q_chope » est un meuble, « q_chope » un objet du registre (prenable, pas un meuble).
static func fiche_genre(genre: String) -> Array:
	if MEUBLES.has(genre):
		return MEUBLES[genre]
	if OBJETS.has(genre) or MEUBLES.has("tk_" + genre):
		return []
	return fiche_meuble(genre)

## Le prop `nom` est-il MOBILE (ObjetVivant télékinésable et cassable) ? Fonction de classement unique de tous les chemins de pose.
static func mobile(nom: String, force := false) -> bool:
	return actif and CasseObjets.actif and not fiche_meuble(nom, force).is_empty()

## Mobilier rendu physique et cassable ; rien avec `--sans-cassables-partout` ni `--sans-objets-vivants`.
static func capte_meuble(nom: String) -> bool:
	return mobile(nom)

## Spec d'un meuble : comme spec(), avec la portée d'affichage et l'ombre portée du lot qu'il remplace.
static func spec_meuble(genre: String, xf: Transform3D, morceaux: Array, portee := PORTEE_MEUBLES, ombre := true) -> Dictionary:
	if not MEUBLES.has(genre) and MEUBLES.has("tk_" + genre):
		genre = "tk_" + genre
	return {"genre": genre, "xf": xf, "morceaux": morceaux, "portee": portee, "ombre": ombre}

## Morceaux d'un prop en atlas texturé (pq_*) pour un contexte (« exterieur » : patine et neige v5 à l'échelle de la pose, sans
## position : tous les tonneaux d'un même modèle partagent un maillage) ; q_* sans pq_* : `choisir` (matière -> Material).
static var _morceaux_ctx := {}
static var _verrou_ctx := Mutex.new()
static func morceaux_contexte(nom: String, contexte: String, ech: Vector3, choisir: Callable, cle_sup := "") -> Array:
	var cle := nom + "|" + contexte + cle_sup      # un maillage par modèle, contexte (et teinte `cle_sup`) (le MultiMesh ne garde que le premier) : calculé une fois
	_verrou_ctx.lock()
	var r: Array = _morceaux_ctx.get(cle, [])
	_verrou_ctx.unlock()
	if not r.is_empty():
		return r
	var res := _morceaux_contexte(nom, contexte, ech, choisir)
	_verrou_ctx.lock()
	_morceaux_ctx[cle] = res
	_verrou_ctx.unlock()
	return res

## Meuble posé UN PAR UN par le village (PropsQuaternius.village : enclos, ferme, atelier, bancs) : spec faite tout de suite (fil de
## fond possible), corps et MultiMesh créés sur le fil principal (appel différé). Identifiant : position arrondie (stable). Vrai si capté.
static func meuble_differe(v: Object, parent: Node3D, nom: String, xf: Transform3D, mats := {}) -> bool:
	if not capte_meuble(nom) or parent == null:
		return false
	var mv: Dictionary = PropsQuaternius.mats_village(v) if v != null else {}
	var choisir := func(m: String) -> Material:
		var mm: String = mats.get(m, m)
		return mv[mm] if mv.has(mm) else (mv["bois"] if mv.has("bois") else PropsQuat.materiau("pq_bois", "exterieur"))
	var mo := morceaux_contexte(nom, "exterieur", xf.basis.get_scale(), choisir, "|" + str(mats) if not mats.is_empty() else "")
	if mo.is_empty():
		return false
	var lieu := "pv_%s_%d_%d_%d" % [nom, roundi(xf.origin.x * 10.0), roundi(xf.origin.y * 10.0), roundi(xf.origin.z * 10.0)]
	var sp := spec_meuble(nom, xf, mo, 55.0, true)
	(func() -> void:
		if is_instance_valid(parent):
			peupler(parent, [sp], lieu)).call_deferred()
	return true

static func _morceaux_contexte(nom: String, contexte: String, ech: Vector3, choisir: Callable) -> Array:
	var res := []
	var id := PropsQuaternius.pq_de(nom) if not nom.begins_with("pq_") else nom
	if id != "" and PropsQuaternius.existe(id):
		var patine := PropsQuaternius.v5 and contexte == "exterieur"
		for m: Array in PropsQuaternius.morceaux(id):
			var a: Array = m[1]
			if patine and PropsQuaternius.est_pq(String(m[0])):
				a = PropsQuaternius.patine_v5(a, String(m[0]), Transform3D(Basis.from_scale(ech), Vector3.ZERO), not PropsQuaternius.SANS_NEIGE_V5.has(id))
			var mt: Material = PropsQuat.materiau(String(m[0]), contexte) if PropsQuaternius.est_pq(String(m[0])) else choisir.call(String(m[0]))
			if String(m[0]) == "pq_fer":
				CasseObjets.noter_fer(mt)
			res.append([a, mt])
		if patine:
			PropsQuat.neige_exterieur()
		return res
	for m: Array in PropsQuaternius.morceaux(nom, {}, false):
		var mq: Material = choisir.call(String(m[0]))
		if String(m[0]) == "fer":
			CasseObjets.noter_fer(mq)
		res.append([m[1], mq])
	return res

## Spec d'un objet : `genre` (prop), `xf` (repère du futur parent, échelle comprise), `morceaux` = [[arrays, Material]] (repère du prop).
static func spec(genre: String, xf: Transform3D, morceaux: Array) -> Dictionary:
	return {"genre": genre, "xf": xf, "morceaux": morceaux}

## Morceaux d'un prop Quaternius, matière du prop -> Material par `choisir` (Callable(matière: String) -> Material).
static func morceaux_q(nom: String, choisir: Callable) -> Array:
	var res := []
	if nom.begins_with("pq_"):           # prop texturé : ses matériaux partagés d'intérieur (PropsQuat), `choisir` sans objet
		var mq := PropsQuat.maillage(nom, "interieur")
		if mq != null:
			for k in mq.get_surface_count():
				res.append([mq.surface_get_arrays(k), mq.surface_get_material(k)])
		return res
	for m: Array in PropsQuaternius.morceaux(nom, {}, false):      # objets ramassables : modèle q_* (leurs modèles sont l'affaire de data/objets/)
		res.append([m[1], choisir.call(String(m[0]))])
	return res

## Meule de fromage entamée (même géométrie que Interieurs.fromage : meule de 22 cm, quartier), repère du prop (pivot au sol).
static func morceaux_fromage(mat: Material) -> Array:
	var meule := _deplacer(PrimGeo.cylindre(0.11, 0.11, 0.09, 8), Transform3D(Basis(), Vector3(0, 0.045, 0)))
	var quartier := _deplacer(PrimGeo.boite(Vector3(0.09, 0.06, 0.06)), Transform3D(Basis(Vector3.UP, 0.5), Vector3(0.17, 0.03, 0.02)))
	return [[meule, mat], [quartier, mat]]

static func _deplacer(a: Array, xf: Transform3D) -> Array:
	var r := a.duplicate()
	var v: PackedVector3Array = (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
	var n: PackedVector3Array = (a[Mesh.ARRAY_NORMAL] as PackedVector3Array).duplicate()
	for k in v.size():
		v[k] = xf * v[k]
		n[k] = (xf.basis * n[k]).normalized()
	r[Mesh.ARRAY_VERTEX] = v
	r[Mesh.ARRAY_NORMAL] = n
	return r

## Matières des intérieurs (Interieurs.materiaux), une seule copie (objets lâchés, icônes) ; le village prête les siennes s'il existe.
static func materiaux_interieur() -> Dictionary:
	if _mats_int.is_empty():
		_mats_int = Interieurs.materiaux()
	return _mats_int

## Morceaux d'un objet du registre par sa fiche (prop_q, mats_q) ; [] sans prop.
static func morceaux_objet(oid: String) -> Array:
	var f := Inventaire.objet(oid)
	var M := materiaux_interieur()
	if oid == "fromage":
		return morceaux_fromage(M["fromage_q"])
	var nom := String(f.get("prop_q", ""))
	if nom == "" or not PropsQuaternius.existe(nom):
		return []
	var mats: Dictionary = f.get("mats_q", {})
	return morceaux_q(nom, func(m: String) -> Material: return M.get(String(mats.get(m, Interieurs.MATS_Q.get(m, "bois"))), M["bois"]))

## Boîte du prop (repère du prop) d'après ses morceaux.
static func boite_morceaux(morceaux: Array) -> AABB:
	var bb := AABB()
	var premier := true
	for m: Array in morceaux:
		for p: Vector3 in (m[0] as Array)[Mesh.ARRAY_VERTEX]:
			if premier:
				bb = AABB(p, Vector3.ZERO)
				premier = false
			else:
				bb = bb.expand(p)
	return bb

static func _cle(genre: String, morceaux: Array) -> String:
	var c := genre
	for m: Array in morceaux:
		c += "|%d" % (m[1] as Object).get_instance_id()
	return c

static func maillage(cle: String, morceaux: Array) -> ArrayMesh:
	if _maillages.has(cle):
		return _maillages[cle]
	var am := ArrayMesh.new()
	for m: Array in morceaux:
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, m[0])
		am.surface_set_material(am.get_surface_count() - 1, m[1])
	_maillages[cle] = am
	return am

## Contexte de matériau des props texturés d'un lieu : étals du marché (« marche_* ») dehors, le reste dans un intérieur.
static func contexte_lieu(lieu: String) -> String:
	return "exterieur" if lieu.begins_with("marche") else "interieur"

## Visuel pq_* de l'objet `oid` (ObjetsQuat : modele_quat de sa fiche) recalé dans le repère de l'ancien prop : même pied (bas de sa
## boîte, centre de l'emprise), donc même place sur la table / l'étagère ; la collision garde la boîte de l'ancien prop.
static func morceaux_quat(oid: String, contexte: String, anciens: Array, pq := "") -> Array:
	var nv := ObjetsQuat.morceaux(oid, contexte, pq)
	if nv.is_empty():
		return anciens
	var bb := boite_morceaux(anciens)
	var dec := Vector3(bb.get_center().x, bb.position.y, bb.get_center().z)
	var res := []
	for m: Array in nv:
		var a: Array = (m[0] as Array).duplicate()
		var v: PackedVector3Array = (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
		for i in v.size():
			v[i] += dec
		a[Mesh.ARRAY_VERTEX] = v
		res.append([a, m[1]])
	return res

## Crée les objets de `specs` sous `parent` (pièce d'un intérieur, étal…) ; `lieu` préfixe les identifiants (sauvegarde). Fil principal.
static func peupler(parent: Node3D, specs: Array, lieu: String) -> Array:
	var res := []
	for f: Callable in peupler_par_lots(parent, specs, lieu, 1 << 30, res):
		f.call()
	return res

## Même travail que `peupler`, découpé en tâches à appeler dans l'ordre (une par image, ou sous un budget) : une tâche par groupe crée son MultiMesh
## (maillage compris) (instances masquées : visible_instance_count = 0), chacune des suivantes `par_lot` objets (corps, forme, état sauvegardé)
## et montre leurs instances. Opti saccades (2026-11-20) : la pose d'un intérieur créait d'un coup ses ~30 objets (61 nœuds, 122 objets
## moteur) dans UNE tâche de Village._planifier_pose. `res` (facultatif) reçoit les ObjetVivant créés.
static func peupler_par_lots(parent: Node3D, specs: Array, lieu: String, par_lot := 4, res: Array = []) -> Array[Callable]:
	var taches: Array[Callable] = []
	if specs.is_empty() or parent == null:
		return taches
	# groupes (apparence) : clés seules ici (recherches de table) ; le visuel texturé (morceaux_quat, copie des sommets) et le maillage
	# sont faits dans la tâche de son groupe
	var groupes := {}          # clé -> [morceaux, [[spec, ident]], oid, pq « même modèle », quat]
	var mms := {}              # clé -> MultiMesh (créé par la tâche de son groupe)
	var compte := {}
	var ctx := contexte_lieu(lieu)
	for s: Dictionary in specs:
		var g := String(s["genre"])
		var k := int(compte.get(g, 0))
		compte[g] = k + 1
		var cle := _cle(g, s["morceaux"])
		var oid := String(OBJETS.get(g, g))
		var quat := ObjetsQuat.a(oid) and not g.begins_with("pq_")
		var meme := ""
		if quat:
			meme = ObjetsQuat.pq_de_ancien(g)       # prop texturé du même modèle que le décor posé (q_vase_4 -> pq_vase_4), sinon celui de la fiche
			cle = "%s|quat:%s:%s" % [cle, meme if meme != "" else ObjetsQuat.id_de(oid), ctx]
		if not fiche_genre(g).is_empty():
			quat = false
			cle = _cle(g, s["morceaux"]) + "|meuble"
		if not groupes.has(cle):
			groupes[cle] = [s["morceaux"], [], oid, meme, quat, float(s.get("portee", PORTEE_ACTIVE)), bool(s.get("ombre", false))]
		(groupes[cle][1] as Array).append([s, "%s:%s:%d" % [lieu, g, k]])
	for cle: String in groupes:
		taches.append(func() -> void:
			var gr: Array = groupes[cle]
			var vis: Array = morceaux_quat(gr[2], ctx, gr[0], gr[3]) if gr[4] and not _maillages.has(cle) else gr[0]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = maillage(cle, vis)
			var g0 := String(((gr[1] as Array)[0][0] as Dictionary)["genre"])      # découpe de casse préparée dans un fil de fond
			var fm0 := fiche_genre(g0)
			var mat_c := String(fm0[0]) if not fm0.is_empty() else String(FRAGILES.get(gr[2], ""))
			if CasseObjets.actif and mat_c != "":
				CasseObjets.preparer(mm.mesh, vis, mat_c)
			mm.instance_count = (gr[1] as Array).size()
			mm.visible_instance_count = 0
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "Vivants_" + cle.get_slice("|", 0)
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if gr[6] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = gr[5]
			parent.add_child(mmi)
			mms[cle] = mm)
	# objets : dans l'ordre des groupes (ordre des clés du dictionnaire, comme avant), `par_lot` par tâche
	var n := specs.size()
	for debut in range(0, n, maxi(1, par_lot)):
		taches.append(func() -> void:
			var rang := 0
			for cle: String in groupes:
				var morceaux: Array = groupes[cle][0]
				var liste: Array = groupes[cle][1]
				var mm: MultiMesh = mms[cle]
				for i in liste.size():
					if rang >= debut and rang < debut + par_lot:
						var s: Dictionary = liste[i][0]
						var o := _corps(s, morceaux)
						o.ident = liste[i][1]
						o.mm = mm
						o.idx = i
						o.name = "Vivant_%s_%d" % [String(s["genre"]), i]
						parent.add_child(o)
						mm.set_instance_transform(i, o.transform * o.visuel_local)
						tous.append(o)
						_version += 1
						_appliquer(o)
						res.append(o)
						mm.visible_instance_count = maxi(mm.visible_instance_count, i + 1)
					rang += 1)
	taches.append(func() -> void:
		for cle: String in mms:
			(mms[cle] as MultiMesh).visible_instance_count = -1)   # toutes visibles (valeur d'origine)
	return taches

## Pièce exposée sur l'étal d'un marchand (EtalMarchand, visuel d'ObjetMonde déjà posé) : enveloppée d'un corps gelé à sa place.
## La prendre la retire du STOCK du marchand (le réassort de Marchand la ramène) ; pas d'état propre dans la sauvegarde.
static func piece_d_etal(v: Node3D, marchand: String) -> ObjetVivant:
	var oid := String(v.get_meta("oid", ""))
	var parent := v.get_parent() as Node3D
	if oid == "" or parent == null or not Inventaire.connu(oid):
		return null
	var bb := ObjetMonde.boite(v, v.transform)
	var o := ObjetVivant.new()
	o.genre = "etal"
	o.oid = oid
	o.ident = "etal_%s:%s" % [marchand, oid]
	o.set_meta("marchand", marchand)
	o.mass = clampf(float(Inventaire.objet(oid).get("poids", 1.0)), 0.1, 6.0)
	if CasseObjets.actif:      # cassables partout : pièce de l'étal brisable (gerbe, son ; pas d'éclats : son visuel n'est pas un MultiMesh)
		o.matiere = matiere_registre(oid)
		o.seuil_casse = CasseObjets.seuil(o.matiere)
	o.transform = Transform3D(Basis(), bb.get_center())
	o.depart = o.transform
	o.monter_forme("boite", bb.size * 0.94)
	parent.add_child(o)
	v.reparent(o, true)
	return o

static func _corps(s: Dictionary, morceaux: Array) -> ObjetVivant:
	var g := String(s["genre"])
	if not _boites.has(g):
		_boites[g] = boite_morceaux(morceaux)
	var bb: AABB = _boites[g]
	var xf: Transform3D = s["xf"]
	var sc := xf.basis.get_scale().abs()
	var r := xf.basis.orthonormalized()
	var c := bb.get_center() * sc
	var o := ObjetVivant.new()
	o.genre = g
	o.oid = String(OBJETS.get(g, g))
	o.mass = clampf(float(Inventaire.objet(o.oid).get("poids", 0.3)), 0.05, 4.0)
	var forme := String(FORMES.get(g, "boite"))
	var d: Array = fiche_genre(g)
	if not d.is_empty():
		o.meuble = true
		o.oid = ""
		o.matiere = String(d[0])
		o.mass = float(d[1]) * clampf(sc.x * sc.y * sc.z, 0.4, 2.5)
		forme = String(d[2])
		o.contenu = String(d[3])
		o.bloque = bool(d[4])
		o.liquide = bool(d[5])
		o.angular_damp = 3.0
		o.linear_damp = 0.4
		if o.bloque:
			o.collision_layer = Cassable.CALQUE | 1
	elif CasseObjets.actif:
		o.matiere = matiere_registre(o.oid)
	if CasseObjets.actif:
		o.seuil_casse = CasseObjets.seuil(o.matiere)
	o.visuel_local = Transform3D(Basis.from_scale(sc), -c)
	o.depart = Transform3D(r, xf.origin + r * c)
	o.transform = o.depart
	o.monter_forme(forme, bb.size * sc * 0.94)
	return o

# ------------------------------------------------------------------------------------------------ état (sauvegarde)

static func exporter() -> Dictionary:
	var d := {}
	var vivants := {}
	for o: ObjetVivant in _vivants():
		vivants[o.ident] = true
	for ident: String in etats:      # objets pris, et états d'objets pas encore créés (intérieurs posés après le chargement)
		if (etats[ident] as Dictionary).has("pris") or (etats[ident] as Dictionary).has("casse") or not vivants.has(ident):
			d[ident] = etats[ident]
	for o: ObjetVivant in _vivants():
		if o.has_meta("pris") or o.casse:
			continue
		if not o.freeze:
			o.endormir()
		if o.deplace:
			var t := o.transform
			var q := t.basis.get_rotation_quaternion()
			d[o.ident] = {"p": [t.origin.x, t.origin.y, t.origin.z, q.x, q.y, q.z, q.w]}
	return d

static func importer(d: Dictionary) -> void:
	etats = {}
	for k in d:   # audit E-06 : seuls les états lisibles sont gardés ({"pris": h} | {"casse": …} | {"p": [7 nombres]})
		var st: Variant = d[k]
		if not st is Dictionary:
			continue
		var p: Variant = (st as Dictionary).get("p")
		if p != null and not (p is Array and (p as Array).size() == 7 and (p as Array).all(func(x: Variant) -> bool: return Sauvegardes.nombre_fini(x))):
			continue
		if (st as Dictionary).has("pris") and not Sauvegardes.nombre_fini(st["pris"]):
			continue
		etats[String(k)] = (st as Dictionary).duplicate(true)
	for o: ObjetVivant in _vivants():
		_appliquer(o)

## Nouvelle partie : aucun objet pris ni déplacé (les objets déjà créés de cette scène sont remis à leur place).
static func reinitialiser() -> void:
	etats = {}
	for o: ObjetVivant in _vivants():
		_appliquer(o)

## Contenu d'un intérieur à la demande libéré (Interieur.decharger) : les objets déplacés de `parent` gardent leur place dans `etats`
## (les pris y sont déjà), puis ils sortent de la liste ; `peupler` les recrée à l'identique (mêmes identifiants) au rechargement.
static func liberer(parent: Node) -> void:
	var r := []
	for o in tous:
		if not is_instance_valid(o):
			continue
		if not parent.is_ancestor_of(o):
			r.append(o)
			continue
		_eveilles.erase(o)
		if o.has_meta("pris") or o.casse:
			continue
		if not o.freeze:
			o.endormir()
		if o.deplace:
			var t: Transform3D = o.transform
			var q := t.basis.get_rotation_quaternion()
			etats[o.ident] = {"p": [t.origin.x, t.origin.y, t.origin.z, q.x, q.y, q.z, q.w]}
	tous = r
	_version += 1

static func _vivants() -> Array:
	var r := []
	for o in tous:
		if is_instance_valid(o):
			r.append(o)
	tous = r
	return r

## Applique l'état connu (pris, déplacé, ou à sa place d'origine) à un objet créé.
static func _appliquer(o: ObjetVivant) -> void:
	var st: Dictionary = etats[o.ident] if etats.get(o.ident) is Dictionary else {}
	if st.has("casse"):
		if not o.casse:
			o.casser(false, o.global_position if o.is_inside_tree() else o.position)
		return
	if o.casse:      # partie neuve / autre sauvegarde : l'objet brisé revient entier
		o.casse = false
		o.process_mode = Node.PROCESS_MODE_INHERIT
		o.visible = true
		o.collision_mask = 1 | Cassable.CALQUE
		o.collision_layer = Cassable.CALQUE | (1 if o.bloque else 0)
		o.transform = o.depart
		o.deplace = false
	if st.has("pris"):
		if _revient(o, float(st["pris"])):
			etats.erase(o.ident)
			ReseauLieux.oublier(CLE_RESEAU + o.ident)      # audit lot C : denrée revenue, de nouveau « à prendre » en coop
			_restaurer(o)
		else:
			_retirer(o)
		return
	if o.has_meta("pris"):
		_restaurer(o)
	if not o.freeze:
		o.endormir()
	if st.has("p"):
		var p: Array = st["p"]
		o.transform = Transform3D(Basis(Quaternion(p[3], p[4], p[5], p[6])), Vector3(p[0], p[1], p[2]))
		o.deplace = true
	elif o.deplace:
		o.transform = o.depart
		o.deplace = false
	if o.mm != null:
		o.mm.set_instance_transform(o.idx, o.transform * o.visuel_local)

## Denrée d'un étal (meta « reassort_jours » sur un ancêtre) prise depuis assez longtemps : elle revient.
static func _revient(o: ObjetVivant, h_pris: float) -> bool:
	var n: Node = o
	while n != null:
		if n.has_meta("reassort_jours"):
			return Marchand.heures - h_pris >= float(n.get_meta("reassort_jours")) * 24.0
		n = n.get_parent()
	return false

static func _retirer(o: ObjetVivant) -> void:
	if not o.freeze:
		o.endormir()
	if o.is_inside_tree() and o.process_mode != Node.PROCESS_MODE_DISABLED:
		o.reveiller_voisins()      # ce qui reposait dessus (cuisse dans l'assiette) retombe
	o.set_meta("pris", true)
	o.collision_layer = 0
	o.collision_mask = 0
	o.process_mode = Node.PROCESS_MODE_DISABLED
	o.visible = false
	if o.mm != null:
		o.mm.set_instance_transform(o.idx, Transform3D(Basis.from_scale(Vector3.ZERO), o.transform.origin))

static func _restaurer(o: ObjetVivant) -> void:
	o.remove_meta("pris")
	o.collision_layer = Cassable.CALQUE | (1 if o.bloque else 0)
	o.collision_mask = 1 | Cassable.CALQUE
	o.process_mode = Node.PROCESS_MODE_INHERIT
	o.visible = true
	o.transform = o.depart
	o.deplace = false
	if o.mm != null:
		o.mm.set_instance_transform(o.idx, o.transform * o.visuel_local)

## Objet brisé : retenu par la sauvegarde (il ne revient pas), retiré des objets éveillés.
static func noter_casse(o: ObjetVivant) -> void:
	if o.ident != "" and not o.has_meta("marchand"):
		etats[o.ident] = {"casse": true}
	_eveilles.erase(o)

## Coop : la casse est un évènement (l'hôte le relaie aux autres invités) ; les morceaux et effets sont rejoués chez chacun.
static func diffuser_casse(o: ObjetVivant, point: Vector3, vitesse: Vector3) -> void:
	var r := ReseauLieux.reseau()
	if r == null or not r.est_en_ligne() or o.ident == "":
		return
	_abonner_reseau()
	r.envoyer_evenement(EV_CASSE, o.ident, {"p": point, "v": vitesse})

static var _abonne := false
static var _petits: Array = []
static var _petits_n := -1
static var _version := 0      ## +1 à chaque ajout / retrait dans `tous`
static func _abonner_reseau() -> void:
	var r := ReseauLieux.reseau()
	if _abonne or r == null:
		return
	_abonne = true
	r.abonner(EV_CASSE, ObjetsVivants._sur_casse)

static func _sur_casse(expediteur: int, ident: Variant, d: Variant) -> void:
	var dd: Dictionary = d if d is Dictionary else {}
	for o: ObjetVivant in _vivants():
		if o.ident == String(ident):
			if not o.casse:
				o.casser(o.is_inside_tree(), dd.get("p", o.global_position), dd.get("v", Vector3.ZERO), true)
			break
	if not (String(ident) in etats):
		etats[String(ident)] = {"casse": true}
	var r := ReseauLieux.reseau()
	if r != null and r.est_hote() and expediteur != r.mon_id():      # l'hôte relaie aux autres invités (l'émetteur ignore : déjà brisé)
		r.envoyer_evenement(EV_CASSE, ident, d)

static func eveille(o: ObjetVivant) -> void:
	if not _eveilles.has(o):
		_eveilles.append(o)

## Souffle d'un sort au point `p` : les objets à moins de `rayon` m sont réveillés et projetés.
static func souffle_a(p: Vector3, rayon := 1.4, force := 4.0) -> int:
	var n := 0
	for o: ObjetVivant in _vivants():
		if o.has_meta("pris") or not o.is_inside_tree():
			continue
		if o.global_position.distance_to(p) < rayon:
			o.souffle(p, force, rayon)
			n += 1
	return n

# ------------------------------------------------------------------------------------------------ gestion (nœud du monde)

static func creer(monde: Node) -> ObjetsVivants:
	var g := ObjetsVivants.new()
	g.name = "ObjetsVivants"
	g.joueur = monde.get("joueur")
	g.dialogue = monde.get("dialogue")
	g.hud = monde.get("hud")
	monde.add_child(g)
	_abonner_reseau()
	if ReseauLieux.reseau() != null:
		ReseauLieux.sur_pris(ObjetsVivants._sur_pris_reseau)              # audit lot C (B-04) : objet pris par un autre joueur
		ReseauLieux.juger_pris(CLE_RESEAU, ObjetsVivants._deja_pris_reseau)  # hôte : déjà pris dans une session précédente
	return g

func _ready() -> void:
	_proxy = Visee.new()
	_proxy.name = "Visee"
	_proxy.gestion = self
	add_child(_proxy)

func _camera() -> Camera3D:
	return get_viewport().get_camera_3d()

func _process(dt: float) -> void:
	_acc += dt
	if _acc > 5.0:      # réassort des étals pendant la partie
		_acc = 0.0
		for o: ObjetVivant in _vivants():
			if o.has_meta("pris") and etats.has(o.ident) and _revient(o, float((etats[o.ident] as Dictionary).get("pris", 0.0))):
				etats.erase(o.ident)
				_restaurer(o)
	if joueur == null or dialogue == null:
		return
	_viser()
	if _e_t >= 0.0:
		_e_t += dt
		if _e_t >= DUREE_SAISIE:
			_e_t = -1.0
			if _visee != null:
				saisir(_visee)

## Objet sous le réticule (rayon caméra, décor compris : un mur devant l'objet le cache).
func _viser() -> void:
	var v: ObjetVivant = null
	var cam := _camera()
	if cam != null and _tenu == null and not joueur.mort and not joueur.en_dialogue:
		var o := cam.global_position
		var q := PhysicsRayQueryParameters3D.create(o, o - cam.global_transform.basis.z * PORTEE_PRISE, 1 | Cassable.CALQUE, [joueur.get_rid()])
		var r := get_world_3d().direct_space_state.intersect_ray(q)
		if not r.is_empty() and r["collider"] is ObjetVivant and not (r["collider"] as Node).has_meta("pris") and not (r["collider"] as ObjetVivant).meuble:
			v = r["collider"]
	_visee = v
	if v != null:
		_proxy.global_position = v.global_position
		dialogue.inviter(_proxy)
	else:
		dialogue.retirer_invite(_proxy)
		_e_t = -1.0

func _nom_visee() -> String:
	return _visee.nom_objet() if _visee != null else ""

func _texte_visee() -> String:
	if _visee == null:
		return ""
	return "%s %s (%d)" % ["Voler" if _visee.proprietaire() != "" else "Prendre", _visee.nom_objet(), _visee.valeur()]

func _couleur_visee() -> Color:
	return ROUGE if _visee != null and _visee.proprietaire() != "" else PARCHEMIN

func _prendre_visee() -> void:
	if _visee != null:
		prendre(_visee)

func _est_e(e: InputEvent) -> bool:
	return (e is InputEventKey and (e as InputEventKey).physical_keycode == KEY_E) or e.is_action("interagir")

func _input(e: InputEvent) -> void:
	if joueur == null or joueur.mort or joueur.en_dialogue:
		return
	if e is InputEventKey and (e as InputEventKey).echo:
		return
	if _est_e(e):
		if e.is_pressed():
			if _tenu != null:
				lacher()
				get_viewport().set_input_as_handled()
			elif _visee != null and dialogue.invite_courante() == _proxy:
				_e_t = 0.0
				get_viewport().set_input_as_handled()
		else:
			if _tenu != null:
				lacher()
				get_viewport().set_input_as_handled()
			elif _e_t >= 0.0:
				_e_t = -1.0
				if _visee != null:
					prendre(_visee)
				get_viewport().set_input_as_handled()
	elif _tenu != null and ((e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and e.is_pressed()) \
			or (Manette.est_manette(e) and e.is_action_pressed("main_droite"))):   # manette : RT
		lancer()
		get_viewport().set_input_as_handled()

## Met l'objet au sac. Objet possédé : marqué volé au sac et signalé au lot crime (groupe « crime », signaler_vol) s'il existe.
## Audit lot C (B-04) : en coop la prise est arbitrée par l'hôte (avant : chacun prenait en local, l'objet allait dans le sac de TOUS) :
##   - objet de décor : « premier arrivé » sur la clé « ov:<ident> » (ReseauLieux.reclamer) ; le perdant le voit disparaître ;
##   - pièce d'un étal : l'hôte, seul maître du stock, accorde la pièce (MarchandCoop, op « etal ») ; l'hôte qui prend diffuse le stock.
## Vrai = pris tout de suite, ou demande envoyée (invité : l'objet arrive à la réponse).
func prendre(o: ObjetVivant) -> bool:
	if o == null or o.has_meta("pris") or o.has_meta("demande_reseau") or joueur == null:
		return false
	if o.ident != "" and ReseauLieux.coop_actif():
		if o.has_meta("marchand"):
			if MarchandCoop.orphelin():
				if hud != null and hud.has_method("avis"):
					hud.avis(MarchandCoop.TEXTE_ORPHELIN)
				return false
			if MarchandCoop.invite():
				var reponse := func(accorde: int) -> void:
					if not is_instance_valid(o):
						return
					o.remove_meta("demande_reseau")
					if accorde > 0:
						_prendre_local(o)
					elif not o.has_meta("pris"):
						_retirer(o)      # plus en stock chez l'hôte : la pièce n'est plus exposée
				var annule := func() -> void:
					if is_instance_valid(o):
						o.remove_meta("demande_reseau")
				o.set_meta("demande_reseau", true)
				MarchandCoop.demander("etal", String(o.get_meta("marchand")), o.oid, 1, 0, reponse, annule)
				return true
			return _prendre_local(o)
		var gagne := func() -> void:
			if is_instance_valid(o):
				o.remove_meta("demande_reseau")
				_prendre_local(o)
		var perdu := func() -> void:
			if is_instance_valid(o):
				o.remove_meta("demande_reseau")
				_pris_ailleurs(o)
		var annule_ov := func() -> void:      # audit lot C2 : hôte perdu avant la réponse, l'objet redevient prenable
			if is_instance_valid(o):
				o.remove_meta("demande_reseau")
		o.set_meta("demande_reseau", true)
		ReseauLieux.reclamer(CLE_RESEAU + o.ident, gagne, perdu, "objet", annule_ov)
		if not ReseauLieux.reseau().est_en_ligne():
			o.remove_meta("demande_reseau")      # hôte perdu : rien n'est accordé (B-06), l'objet reste où il est
			return false
		return true
	return _prendre_local(o)

## Audit lot C (B-04) : préfixe des clés « premier arrivé » des objets de décor.
const CLE_RESEAU := "ov:"

## Un autre joueur a pris l'objet (l'hôte l'a attribué) : il disparaît ici aussi, noté pris comme si on l'avait pris.
static func _pris_ailleurs(o: ObjetVivant) -> void:
	if o == null or o.has_meta("pris"):
		return
	if not o.has_meta("marchand"):
		etats[o.ident] = {"pris": Marchand.heures}
	o.tenu = false
	_retirer(o)

## Rappel ReseauLieux.sur_pris : clé « ov:<ident> » gagnée par un autre joueur.
static func _sur_pris_reseau(cle: String, _type: String, _qui: int) -> void:
	if not cle.begins_with(CLE_RESEAU):
		return
	var ident := cle.substr(CLE_RESEAU.length())
	for o: ObjetVivant in _vivants():
		if o.ident == ident:
			_pris_ailleurs(o)
			return
	if not etats.has(ident):
		etats[ident] = {"pris": Marchand.heures}     # objet d'un intérieur pas encore construit : il naîtra pris

## Hôte : l'objet « ov:<ident> » est-il déjà pris (sauvegarde d'une session précédente, ou brisé) ? Complète ReseauLieux.deja_pris.
static func _deja_pris_reseau(cle: String) -> bool:
	var st: Variant = etats.get(cle.substr(CLE_RESEAU.length()))
	return st is Dictionary and ((st as Dictionary).has("pris") or (st as Dictionary).has("casse"))

func _prendre_local(o: ObjetVivant) -> bool:
	if o == null or o.has_meta("pris") or joueur == null:
		return false
	if o.has_meta("marchand") and not MarchandCoop.invite() and ReseauLieux.coop_actif() \
			and int(Marchand.stock(String(o.get_meta("marchand"))).get(o.oid, 0)) <= 0:
		_retirer(o)      # coop (hôte) : un invité a déjà eu la dernière pièce ; l'étal affiché n'était pas à jour (lot C)
		return false
	var inv: Inventaire = joueur.inventaire
	var proprio := o.proprietaire()
	var res := ButinTables.prendre(inv, [{"id": o.oid, "n": 1, "rarete": ButinTables.rarete_de(o.oid)}])
	if res.is_empty():
		return false
	if proprio != "":
		inv.noter_vol(o.oid, 1)
		var crime := get_tree().get_first_node_in_group("crime")
		if crime != null and crime.has_method("signaler_vol"):
			crime.signaler_vol(o, proprio, o.global_position)
	if o.has_meta("marchand"):      # pièce d'étal : sort du stock du marchand
		if not MarchandCoop.invite():      # invité : l'hôte a déjà retiré la pièce, son stock à jour est arrivé avec la réponse (lot C)
			var st := Marchand.stock(String(o.get_meta("marchand")))
			st[o.oid] = int(st.get(o.oid, 0)) - 1
			if int(st[o.oid]) <= 0:
				st.erase(o.oid)
			MarchandCoop.diffuser(String(o.get_meta("marchand")))      # coop (hôte) : le stock part chez les invités ; solo : sans effet
	else:
		etats[o.ident] = {"pris": Marchand.heures}
	if _tenu == o:
		_tenu = null
	o.tenu = false
	_retirer(o)
	Sons.interface(get_tree().current_scene if get_tree().current_scene != null else get_tree().root, ["ui_ramasse"], -9.0)
	if hud != null and hud.has_method("avis"):
		hud.avis(("Volé : %s" if proprio != "" else "%s ajouté") % o.nom_objet())
	return true

## Saisie (E maintenu) : l'objet suit le regard à DIST_TENU m, sans gravité.
func saisir(o: ObjetVivant) -> bool:
	if o == null or o.has_meta("pris") or not o.reveiller(true):
		return false
	_tenu = o
	o.tenu = true
	o.gravity_scale = 0.0
	o.add_collision_exception_with(joueur)      # tenu devant soi : ne bute pas contre son porteur
	var cam := _camera()      # tenu à la distance où on l'a saisi (comme dans Skyrim), dans des bornes de bras
	_dist_tenu = clampf(cam.global_position.distance_to(o.global_position), 0.7, DIST_TENU) if cam != null else DIST_TENU
	dialogue.retirer_invite(_proxy)
	return true

func lacher() -> void:
	if _tenu == null:
		return
	var o := _tenu
	_tenu = null
	if is_instance_valid(o):
		o.tenu = false
		o.gravity_scale = 1.0
		o.remove_collision_exception_with(joueur)
		o.linear_velocity = o.linear_velocity.limit_length(2.5)

func lancer() -> void:
	if _tenu == null:
		return
	var o := _tenu
	lacher()
	var cam := _camera()
	if cam != null and is_instance_valid(o):
		o.linear_velocity = -cam.global_transform.basis.z * clampf(VITESSE_LANCER / sqrt(maxf(o.mass, 0.1)), 4.0, 10.0) + Vector3.UP * 0.8
		o.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-3, 3), randf_range(-6, 6))
		Sons.jouer_a(self, ["cloth1"], o.global_position, -12.0)

func objet_tenu() -> ObjetVivant:
	return _tenu

func objet_vise() -> ObjetVivant:
	return _visee

func _physics_process(dt: float) -> void:
	var cam := _camera()
	var oeil := cam.global_position if cam != null else Vector3(1e5, 0, 1e5)
	# objet saisi : suit le regard (vitesse vers la cible, rotation amortie) ; trop loin (coincé derrière le décor) : lâché
	if _tenu != null:
		if not is_instance_valid(_tenu) or cam == null:
			_tenu = null
		else:
			var cible := oeil - cam.global_transform.basis.z * _dist_tenu
			var d := cible - _tenu.global_position
			if d.length() > 2.4:
				lacher()
			else:
				_tenu.linear_velocity = (d * 14.0).limit_length(9.0)
				_tenu.angular_velocity *= 0.8
	# objets réveillés : visuel suivi, rendormis à l'arrêt, au loin, ou rappelés s'ils sont tombés sous le sol
	var i := _eveilles.size() - 1
	while i >= 0:
		var o: ObjetVivant = _eveilles[i] if is_instance_valid(_eveilles[i]) else null
		if o == null or o.freeze:
			_eveilles.remove_at(i)
		elif o.global_position.distance_to(oeil) > PORTEE_ACTIVE:
			o.endormir()
			_eveilles.remove_at(i)
		elif o.get_parent() is Node3D and o.position.y < o.depart.origin.y - 3.0:
			o.endormir()
			o.transform = o.depart
			o.deplace = false
			o.actualiser_visuel()
			_eveilles.remove_at(i)
		elif o.veiller(dt):
			o.endormir()
			_eveilles.remove_at(i)
		i -= 1
	# le joueur marche dans un objet endormi : il est poussé (le joueur ne le voit pas, masque 1)
	if joueur != null and not joueur.mort:
		var v: Vector3 = joueur.velocity
		var pj := joueur.global_position
		if Vector2(v.x, v.z).length() > 0.6:
			if _petits_n != _version:      # cassables partout : le mobilier n'est jamais poussé ; liste des petits objets refaite si `tous` change
				_petits_n = _version
				_petits = tous.filter(func(x) -> bool: return is_instance_valid(x) and not (x as ObjetVivant).meuble)
			for x in _petits:
				if not is_instance_valid(x):
					continue
				var o: ObjetVivant = x
				if not o.freeze or o.coince or o.meuble or o.has_meta("pris"):
					continue
				var p := o.global_position
				var h := p.y - pj.y
				if h < -0.2 or h > 0.9:
					continue
				if Vector2(p.x - pj.x, p.z - pj.z).length() < 0.42:
					o.pousser(v)
