class_name PixelFx
extends MeshInstance3D
## Lecteur d'effets PixelFX (https://github.com/patch-gg/pixelfx, licence MIT, voir docs/PIXELFX.md et THIRD_PARTY.md) :
## lit une planche de sprites + son JSON (format Aseprite, assets/fx/pixelfx/<nom>.png|json) et l'affiche en billboard animé,
## recoloré en amont avec les rampes de la bible visuelle. ADDITIF : aucun effet existant n'est remplacé ni modifié.
##
## Rendu : carré de pixels entiers face à la caméra (shaders/pixel_fx_mix|add.gdshader), filtrage au plus proche voisin,
## calque de la couche fine des sorts (CoucheMagie.CALQUE : en 1280x720 un pixel de sprite = 1 à 3 pixels de l'écran, en rétro
## le même carré est dessiné dans le monde en 640x360) puis ps1_post comme tout le reste. Additif = convention du projet
## (premultiplié, ALPHA = 0), jamais blend_add avec ALPHA : c'est ce qui donnait la masse noire.
##
## Coût : un nœud + un appel de dessin par effet, aucune lumière, aucun script par particule ; planches chargées une fois
## (cache), matériau partagé par planche, nœuds recyclés (pool). Plafonds : MAX_ACTIFS effets à la fois.
##
## Exemples :
##   PixelFx.jouer("etincelles_lame", point, {"echelle": 1.0})                        # une fois, puis recyclé
##   var p := PixelFx.jouer("boule_feu", depart, {"boucle": true, "orienter_vitesse": true})   # projectile : la logique le déplace
##   p.arreter()                                                                        # ... puis le libère (retour au pool)
##   PixelFx.evenement("impact", "feu", point, normale, force)                          # depuis un message réseau (même signature qu'EffetsMagie.impact)

const DOSSIER := "res://assets/fx/pixelfx/"
const SH_MIX := preload("res://shaders/pixel_fx_mix.gdshader")
const SH_ADD := preload("res://shaders/pixel_fx_add.gdshader")
const SH_MONDE := preload("res://shaders/pixel_fx_monde.gdshader")   # combat : caméra du monde, sans couche fine

const MAX_ACTIFS := 32
const POOL_GARDE := 16

## Réglages par planche : mode « mix » (mélange alpha : fumée, poussière, ombre) ou « add » (lumière), mètres par pixel de
## sprite (m), éclat (HDR, glow du dehors). Le pivot, la cadence et la boucle viennent du JSON de la planche.
const CATALOGUE := {
	"boule_feu": {"mode": "mix", "m_px": 0.026, "eclat": 1.2},
	"arret_temps": {"mode": "mix", "m_px": 0.02, "eclat": 1.15},   # sort « Arrêt du temps » (arcane/time-stop, scripts/magie/arret_temps.gd)
	"explosion_feu": {"mode": "mix", "m_px": 0.024, "eclat": 1.2},
	"lance_glace": {"mode": "mix", "m_px": 0.024, "eclat": 1.1},
	"eclat_glace": {"mode": "mix", "m_px": 0.016, "eclat": 1.1},
	"foudre_impact": {"mode": "add", "m_px": 0.02, "eclat": 1.2},
	"rayon_noir": {"mode": "mix", "m_px": 0.018, "eclat": 1.0},
	"explosion_obscure": {"mode": "mix", "m_px": 0.02, "eclat": 1.1},
	"orbe_esprit": {"mode": "add", "m_px": 0.0055, "eclat": 1.1},
	"flamme_esprit": {"mode": "add", "m_px": 0.0075, "eclat": 1.1},
	"soin_zone": {"mode": "mix", "m_px": 0.014, "eclat": 0.95},
	"etincelles_lame": {"mode": "add", "m_px": 0.012, "eclat": 1.2},
	"parade_lames": {"mode": "add", "m_px": 0.012, "eclat": 1.2},
	"poussiere_sol": {"mode": "mix", "m_px": 0.016, "eclat": 1.0},
	# v2 (fx/pixelfx_v2) : effets de DISTANCE (impact / projectile / statut vus de loin, de face), eau, voir pixel_fx_loin.gd
	"feu_gros": {"mode": "mix", "m_px": 0.011, "eclat": 1.2},
	"statut_feu": {"mode": "add", "m_px": 0.065, "eclat": 1.2},
	"statut_gel": {"mode": "mix", "m_px": 0.04, "eclat": 1.2},
	"statut_choc": {"mode": "mix", "m_px": 0.065, "eclat": 1.2},
	"foudre_boule": {"mode": "mix", "m_px": 0.012, "eclat": 1.2},
	"eau_gerbe": {"mode": "mix", "monde": true, "m_px": 0.02, "eclat": 1.1},
	"eau_ondes": {"mode": "mix", "m_px": 0.04, "eclat": 1.1},
	"eau_gouttes": {"mode": "mix", "m_px": 0.04, "eclat": 1.1},
	"eau_cascade": {"mode": "mix", "m_px": 0.03, "eclat": 1.1},
	# monde (fx/pixelfx_monde) : bouffées de neige / poussière / pierre, voir pixel_fx_monde.gd
	"puff_neige": {"mode": "mix", "monde": true, "m_px": 0.011, "eclat": 1.0},
	"puff_poussiere": {"mode": "mix", "monde": true, "m_px": 0.011, "eclat": 1.0},
	"puff_pierre": {"mode": "mix", "monde": true, "m_px": 0.011, "eclat": 1.0},
	# monde passe 2 : sprites procéduraux contrastés (outils/pixelfx/gen_monde_v2.gd) : eau (pas, plouf, sortie), casse, crypte
	"eau_pas": {"mode": "mix", "monde": true, "m_px": 0.04, "eclat": 1.0},
	"eau_plouf": {"mode": "mix", "monde": true, "m_px": 0.04, "eclat": 1.0},
	"eau_sortie": {"mode": "mix", "monde": true, "m_px": 0.04, "eclat": 1.0},
	"casse_poussiere": {"mode": "mix", "monde": true, "m_px": 0.034, "eclat": 1.0},
	"casse_gravats": {"mode": "mix", "monde": true, "m_px": 0.036, "eclat": 1.0},
	"poussiere_crypte": {"mode": "mix", "monde": true, "m_px": 0.034, "eclat": 1.0},
	"poussiere_tombe": {"mode": "mix", "monde": true, "m_px": 0.034, "eclat": 1.0},
	# v3 créatures (fx/pixelfx_creatures) : morts, réveils, souffle des bêtes, respawn, butin, voir pixel_fx_creatures.gd
	"poussiere_os": {"mode": "mix", "monde": true, "m_px": 0.016, "eclat": 1.4},
	"cendres": {"mode": "mix", "monde": true, "m_px": 0.016, "eclat": 1.0},
	"souffle": {"mode": "mix", "monde": true, "m_px": 0.012, "eclat": 1.4},
	"respawn_pilier": {"mode": "add", "monde": true, "m_px": 0.012, "eclat": 2.2},
	"colonne_esprit": {"fichier": "flamme_esprit", "mode": "add", "monde": true, "m_px": 0.0075, "eclat": 1.8},   # même planche que flamme_esprit, dessinée par le monde (respawn, âme)
	"butin_eclat": {"mode": "add", "monde": true, "m_px": 0.02, "eclat": 1.1},
	# v3 passe 3 (planches maison, outils/pixelfx/gen_creatures_v3.py) : gros pixels bien lisibles
	"neige_gerbe": {"mode": "mix", "monde": true, "m_px": 0.02, "eclat": 0.95},
	"eclats_sol": {"mode": "mix", "monde": true, "m_px": 0.02, "eclat": 0.95},
	"buee_froide": {"mode": "mix", "monde": true, "m_px": 0.014, "eclat": 1.0},
	"butin_or": {"mode": "add", "monde": true, "m_px": 0.03, "eclat": 1.7},
	"respawn_lueur": {"mode": "add", "monde": true, "m_px": 0.03, "eclat": 1.5},
	# météo (fx/meteo_v2) : la planche foudre_impact du pack, vue de très loin, sert d'éclair « araignée » qui court sous les nuages au moment du trait
	"foudre_ciel": {"fichier": "foudre_impact", "mode": "mix", "monde": true, "m_px": 0.02, "eclat": 1.5},
	# petites bêtes d'ambiance (fx/critters, outils/pixelfx/gen_critters.py + config_critters.json) : chaque planche existe en deux sens (« nom » = vers la droite
	# de l'écran, « nom_g » = vers la gauche), voir pixel_critters.gd
	"corbeau_pose": {"mode": "mix", "monde": true, "m_px": 0.021, "eclat": 1.0},
	"corbeau_pose_g": {"mode": "mix", "monde": true, "m_px": 0.021, "eclat": 1.0},
	"corbeau_vol": {"mode": "mix", "monde": true, "m_px": 0.015, "eclat": 1.0},
	"corbeau_vol_g": {"mode": "mix", "monde": true, "m_px": 0.015, "eclat": 1.0},
	"lievre_pose": {"mode": "mix", "monde": true, "m_px": 0.022, "eclat": 1.0},
	"lievre_pose_g": {"mode": "mix", "monde": true, "m_px": 0.022, "eclat": 1.0},
	"lievre_court": {"mode": "mix", "monde": true, "m_px": 0.02, "eclat": 1.0},
	"lievre_court_g": {"mode": "mix", "monde": true, "m_px": 0.02, "eclat": 1.0},
	"rat_pose": {"mode": "mix", "monde": true, "m_px": 0.014, "eclat": 1.0},
	"rat_pose_g": {"mode": "mix", "monde": true, "m_px": 0.014, "eclat": 1.0},
	"rat_court": {"mode": "mix", "monde": true, "m_px": 0.014, "eclat": 1.0},
	"rat_court_g": {"mode": "mix", "monde": true, "m_px": 0.014, "eclat": 1.0},
	"phalene": {"mode": "mix", "monde": true, "m_px": 0.01, "eclat": 1.0},
	"poisson_saut": {"mode": "mix", "monde": true, "m_px": 0.02, "eclat": 1.0},
	"poisson_saut_g": {"mode": "mix", "monde": true, "m_px": 0.02, "eclat": 1.0},
	# pickups (fx/pickups, catégorie « pick ups » du pack, sobre) : lueur de butin au sol, étincelles de coffre, pop et orbe de ramassage ; planches neutres teintées par rareté
	"pk_lueur": {"mode": "mix", "monde": true, "m_px": 0.034, "eclat": 1.35},
	"pk_coffre": {"mode": "mix", "monde": true, "m_px": 0.017, "eclat": 1.45},
	"pk_eclat": {"mode": "mix", "monde": true, "m_px": 0.011, "eclat": 1.45},
	"pk_orbe": {"mode": "mix", "monde": true, "m_px": 0.016, "eclat": 1.35},
}

## Passerelle réseau / sorts : école (EffetsMagie.ECOLES + « esprit ») -> planche d'impact et de projectile.
const IMPACT_ECOLE := {
	"feu": "explosion_feu", "glace": "eclat_glace", "electricite": "foudre_impact", "tenebres": "explosion_obscure",
	"soin": "soin_zone", "protection": "parade_lames", "esprit": "orbe_esprit",
}
const PROJECTILE_ECOLE := {"feu": "boule_feu", "glace": "lance_glace", "tenebres": "rayon_noir", "esprit": "orbe_esprit"}

## Coupe tout (comparaison A/B : --sans-pixelfx).
static var actif := true
static var _planches := {}        # nom -> Planche
static var _libres: Array[PixelFx] = []
static var _en_cours: Array[PixelFx] = []
static var _crees := 0
static var _refus := 0
static var _quad: QuadMesh

## Une planche chargée : texture, cases (UV), cadence, boucle, pivot, matériau partagé.
class Planche:
	var nom := ""
	var cadres := PackedVector4Array()
	var cadence := 30.0
	var boucle := false
	var taille := Vector2.ONE       # cadre en pixels de sprite
	var pivot := Vector2.ZERO       # px de sprite depuis le haut gauche
	var m_px := 0.012
	var eclat0 := 1.0               # éclat de base (le gain de lieu : PixelFxLoin.gain_sur le multiplie)
	var plafond := 0.0              # v4 : éclat maximal après le gain de lieu (0 = aucun) ; les sprites « monde » ne sont pas plafonnés par le shader
	var feu := false                # feux : plafond à part (PixelFxFeux.MAX_SPRITES), voir jouer()
	var sans_gain := false          # feux : une flamme ne s'éclaire pas, pas de gain de lieu (PixelFxLoin.gain_sur)
	var monde := false              # combat : calque 1, la couche fine de la magie n'est pas réveillée
	var mat: ShaderMaterial
	func duree() -> float:
		return cadres.size() / cadence

# ---------------------------------------------------------------- chargement

static func existe(nom: String) -> bool:
	return CATALOGUE.has(nom) or PixelFxMagie.CATALOGUE.has(nom) or PixelFxCombat.CATALOGUE.has(nom) or PixelFxFeux.CATALOGUE.has(nom)

## Charge (une fois) la planche et son matériau ; null si inconnue ou illisible.
static func charger(nom: String) -> Planche:
	if _planches.has(nom):
		return _planches[nom]
	if not existe(nom):
		push_warning("PixelFx : planche inconnue « %s »" % nom)
		return null
	# magie (fx/pixelfx_v2) : catalogue dans pixel_fx_magie.gd ; combat (fx/pixelfx_combat) : catalogue et dossier à part, pixel_fx_combat.gd
	var dossier := DOSSIER
	var cfg: Dictionary
	if CATALOGUE.has(nom):
		cfg = CATALOGUE[nom]
	elif PixelFxMagie.CATALOGUE.has(nom):
		cfg = PixelFxMagie.CATALOGUE[nom]
	elif PixelFxFeux.CATALOGUE.has(nom):
		cfg = PixelFxFeux.CATALOGUE[nom]       # feux (fx/feux_pixel) : flammes seules, dossier à part
		dossier = PixelFxFeux.DOSSIER
	else:
		cfg = PixelFxCombat.CATALOGUE[nom]
		dossier = PixelFxCombat.DOSSIER
	var fichier := String(cfg.get("fichier", nom))   # creatures : une planche peut en réutiliser une autre (colonne_esprit)
	var f := FileAccess.open(dossier + fichier + ".json", FileAccess.READ)
	var tex := load(dossier + fichier + ".png") as Texture2D
	if f == null or tex == null:
		push_warning("PixelFx : planche illisible « %s » (JSON ou PNG manquant)" % nom)
		return null
	var j: Variant = JSON.parse_string(f.get_as_text())
	if not (j is Dictionary) or not (j as Dictionary).has("frames"):
		push_warning("PixelFx : JSON invalide « %s »" % nom)
		return null
	var p := Planche.new()
	p.nom = nom
	var meta: Dictionary = j["meta"]
	var px: Dictionary = meta.get("pixelfx", {})
	var sz := Vector2(float(meta["size"]["w"]), float(meta["size"]["h"]))
	for fr in j["frames"]:
		var r: Dictionary = fr["frame"]
		# demi-pixel de marge : le plus proche voisin n'attrape pas la case voisine
		p.cadres.append(Vector4((float(r["x"]) + 0.01) / sz.x, (float(r["y"]) + 0.01) / sz.y, (float(r["w"]) - 0.02) / sz.x, (float(r["h"]) - 0.02) / sz.y))
	if p.cadres.is_empty():
		return null
	var d0: float = maxf(float(j["frames"][0].get("duration", 33)), 1.0)
	p.cadence = 1000.0 / d0
	p.boucle = bool(px.get("loop", false))
	var fs: Array = px.get("frameSize", [j["frames"][0]["frame"]["w"], j["frames"][0]["frame"]["h"]])
	p.taille = Vector2(float(fs[0]), float(fs[1]))
	var pv: Array = px.get("pivot", [p.taille.x * 0.5, p.taille.y * 0.5])
	p.pivot = Vector2(float(pv[0]), float(pv[1]))
	p.m_px = float(cfg.get("m_px", 0.012))
	p.mat = ShaderMaterial.new()
	p.monde = bool(cfg.get("monde", false))
	p.feu = bool(cfg.get("feu", false))
	p.sans_gain = bool(cfg.get("sans_gain", false))
	p.mat.shader = SH_MONDE if p.monde else (SH_ADD if String(cfg.get("mode", "mix")) == "add" else SH_MIX)
	p.mat.render_priority = int(cfg.get("priorite", 0))   # feux : 1 = dessiné APRÈS la distorsion de chaleur du camp (qui relit l'image sans les transparents)
	p.mat.set_shader_parameter("planche", tex)
	if p.monde and bool(cfg.get("taille_fixe", false)):
		p.mat.set_shader_parameter("taille_fixe", 1.0)   # feux : même hauteur en mètres à toute distance (voir pixel_fx_monde.gdshaderinc)
	if p.monde and cfg.has("haut_max"):
		p.mat.set_shader_parameter("haut_max", float(cfg["haut_max"]))   # feux de camp (fx/feux_v2 passe 2) : braises plafonnées
	if p.monde and cfg.has("avance"):
		p.mat.set_shader_parameter("avance", float(cfg["avance"]))   # feux (fx/feux_v2) : 0,05 m au lieu de 0,3 : le bois devant le pied de la flamme le cache
	p.eclat0 = float(cfg.get("eclat", 1.0))
	p.plafond = float(cfg.get("plafond", 0.0))
	p.mat.set_shader_parameter("eclat", p.eclat0)
	_planches[nom] = p
	return p

## À appeler au chargement d'un niveau : charge les planches (textures, matériaux) pour que le premier effet ne saccade pas.
static func prechauffer(noms: Array = []) -> void:
	for n in (noms if not noms.is_empty() else CATALOGUE.keys() + PixelFxMagie.CATALOGUE.keys()):
		charger(String(n))

# ---------------------------------------------------------------- API statique

## Joue une planche à `position` (monde). opts : parent (Node, scène courante par défaut), echelle (1), vitesse (1),
## boucle (force la boucle ; sinon celle de la planche), duree (s, 0 = une passe, ou pour une boucle jusqu'à arreter()),
## teinte (Color, multiplie ; alpha = opacité), fondu_oeil (false : pas de fondu près de la caméra, pour un effet tenu en main), axe (Vector3 : direction de l'axe +x du sprite), orienter_vitesse (bool :
## l'axe suit le déplacement du nœud), suit (Node3D : colle l'effet), decalage (Vector3, avec suit), retard (s).
## Renvoie le nœud (le garder pour arreter() une boucle) ou null (refusé : coupé, planche inconnue, plafond atteint).
static func jouer(nom: String, position: Vector3, opts: Dictionary = {}) -> PixelFx:
	if not actif:
		return null
	var p := charger(nom)
	if p == null:
		return null
	# feux : plafond propre (le gestionnaire PixelFxFeux borne déjà) pour ne pas voler la place des sorts ; le reste : MAX_ACTIFS hors feux
	var n_feux := 0
	for e in _en_cours:
		if e._p != null and e._p.feu:
			n_feux += 1
	if (n_feux >= PixelFxFeux.MAX_SPRITES) if p.feu else (_en_cours.size() - n_feux >= MAX_ACTIFS):
		_refus += 1
		return null
	var parent: Node = opts.get("parent", null)
	if parent == null:
		var arbre := Engine.get_main_loop() as SceneTree
		if arbre == null:
			return null
		parent = arbre.current_scene if arbre.current_scene != null else arbre.root
	var n := _prendre()
	if n.get_parent() != parent:
		if n.get_parent() != null:
			n.get_parent().remove_child(n)
		parent.add_child(n)
	n._demarrer(p, position, opts)
	_en_cours.append(n)
	return n

## Version « école » : impact d'un sort (mêmes arguments qu'EffetsMagie.impact), pour un message réseau ou un sort.
static func evenement(type: String, ecole: String, point: Vector3, normale := Vector3.UP, force := 1.0) -> PixelFx:
	var nom := ""
	match type:
		"impact", "zone":
			nom = String(IMPACT_ECOLE.get(ecole, ""))
		"projectile":
			nom = String(PROJECTILE_ECOLE.get(ecole, ""))
	if nom == "":
		return null
	var o := {"echelle": clampf(force, 0.4, 2.0), "decalage": normale * 0.05}
	if type == "projectile":
		o = {"boucle": true, "orienter_vitesse": true, "echelle": clampf(force, 0.4, 2.0)}
	return jouer(nom, point + normale * 0.05 if type != "projectile" else point, o)

static func tout_arreter() -> void:
	for n in _en_cours.duplicate():
		n._liberer()

static func stats() -> Dictionary:
	_nettoyer()
	return {"actifs": _en_cours.size(), "libres": _libres.size(), "crees": _crees, "refus": _refus, "planches": _planches.size()}

static func _nettoyer() -> void:
	_en_cours = _en_cours.filter(func(n: PixelFx) -> bool: return is_instance_valid(n) and n.is_inside_tree())
	_libres = _libres.filter(func(n: PixelFx) -> bool: return is_instance_valid(n))

static func _prendre() -> PixelFx:
	while not _libres.is_empty():
		var n: PixelFx = _libres.pop_back()
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			return n
	_crees += 1
	return PixelFx.new()

# ---------------------------------------------------------------- nœud

var _p: Planche
var _t := 0.0
var _retard := 0.0
var _i := -1
var _vitesse := 1.0
var _boucle := false
var _duree := 0.0
var _suit: Node3D
var _a_suivre := false
var _decalage := Vector3.ZERO
var _oriente_vitesse := false
var _prec := Vector3.INF
var _axe_lisse := Vector3.ZERO
var _loin := Vector2.ZERO        # fondu de DISTANCE (v2) : invisible à moins de x m de la caméra, plein au-delà de y m
var _alpha := 1.0
var _teinte_base := Color.WHITE
var _alpha_pose := -1.0
var _e0 := 1.0                   # échelle demandée
var _reduit := Vector3.ZERO      # v3 passe 3 : (d0, d1, fmin) : de près l'effet est réduit (x fmin à d0, taille pleine à d1) pour ne pas masquer la visée
var cle := 0                     # feux : identifiant de la source qui possède ce nœud (le pool réutilise les nœuds)
var _fondu_fin := 0.0            # fondu de sortie (s) sur la fin d'une passe (v3 créatures : pilier de respawn)
var _op_ext := 1.0               # opacité posée par l'appelant (fx/critters : fondus d'apparition / de sortie des petites bêtes)

func _init() -> void:
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2.ONE
	mesh = _quad
	layers = CoucheMagie.CALQUE   # (monde : calque 1, posé à chaque _demarrer)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	extra_cull_margin = 6.0   # le carré est placé dans le shader : la boîte du maillage ne dit rien de l'écran
	visible = false
	set_process(false)
	process_priority = 110   # après GestionMagie (100) : la couche fine est réveillée dans la même image

func _demarrer(p: Planche, position: Vector3, opts: Dictionary) -> void:
	_p = p
	PixelFxLoin.gain_sur(p)   # v3 : lieux sombres (crypte, nuit) plus lumineux, même lisibilité qu'en plein jour
	material_override = p.mat
	layers = 1 if p.monde else CoucheMagie.CALQUE
	_t = float(opts.get("t0", 0.0))   # feux : départ décalé (les torches ne battent pas toutes ensemble)
	cle = int(opts.get("cle", 0))
	_i = -1
	_retard = float(opts.get("retard", 0.0))
	_vitesse = maxf(float(opts.get("vitesse", 1.0)), 0.05)
	_boucle = bool(opts.get("boucle", p.boucle))
	_duree = float(opts.get("duree", 0.0))
	_suit = opts.get("suit", null)
	_a_suivre = _suit != null
	_decalage = opts.get("decalage", Vector3.ZERO)
	_oriente_vitesse = bool(opts.get("orienter_vitesse", false))
	_loin = opts.get("loin", Vector2.ZERO)
	_fondu_fin = float(opts.get("fondu_fin", 0.0))
	process_mode = Node.PROCESS_MODE_ALWAYS if bool(opts.get("toujours", false)) else Node.PROCESS_MODE_INHERIT   # pickups : l'éclat d'un coffre continue sous la fenêtre de butin (jeu en pause)
	layers = 1 if p.monde else CoucheMagie.CALQUE
	_alpha = 1.0
	_alpha_pose = -1.0
	_op_ext = 1.0
	_prec = Vector3.INF
	var e := float(opts.get("echelle", 1.0))
	_e0 = e
	_reduit = opts.get("reduit_proche", Vector3.ZERO)
	scale = Vector3.ONE * e
	global_position = position + (_decalage if _suit == null else Vector3.ZERO)
	set_instance_shader_parameter("geom", Vector4(p.taille.x, p.taille.y, p.pivot.x, p.pivot.y))
	set_instance_shader_parameter("m_par_px", p.m_px)
	# fondu de proximité : effet collé à l'œil (main du joueur) -> {"fondu_oeil": false} ; sinon invisible à moins de 0,6 m
	set_instance_shader_parameter("oeil", Vector2(0.6, 1.6) if bool(opts.get("fondu_oeil", true)) else Vector2.ZERO)
	var c: Color = opts.get("teinte", Color.WHITE)
	_teinte_base = c
	set_instance_shader_parameter("teinte", Vector4(c.r, c.g, c.b, c.a))
	_axe_lisse = opts.get("axe", Vector3.ZERO)
	set_instance_shader_parameter("axe", _axe_lisse)
	set_instance_shader_parameter("penche", opts.get("penche", Vector4.ZERO))   # feux : langue couchée vers le centre du foyer (remis à zéro pour le pool)
	visible = _retard <= 0.0
	set_process(true)
	_maj_loin()
	if visible:
		_poser_case(0)
		_reveiller_couche()

## Opacité 0..1 posée par l'appelant (multiplie l'alpha de la teinte) : fondus des petites bêtes d'ambiance (PixelCritters).
func opacite(a: float) -> void:
	_op_ext = clampf(a, 0.0, 1.0)
	var c: Color = _teinte_base
	set_instance_shader_parameter("teinte", Vector4(c.r, c.g, c.b, c.a * _op_ext))

## Fin anticipée (projectile arrivé, sort interrompu) : l'effet est rendu au pool.
func arreter() -> void:
	_liberer()

## Vrai si ce nœud joue encore cette planche sur cette cible (le pool réutilise les nœuds : une référence ancienne peut mentir).
func joue(nom: String, cible: Node3D) -> bool:
	return _p != null and _p.nom == nom and _suit == cible and _en_cours.has(self)

## Vrai tant que ce nœud joue (pas rendu au pool).
func en_cours() -> bool:
	return _p != null and _en_cours.has(self)

## Prolonge un effet à durée (statut renouvelé) : il s'arrêtera `d` s à partir de maintenant.
func prolonger(d: float) -> void:
	_duree = _t + d

func _liberer() -> void:
	set_process(false)
	visible = false
	_suit = null
	_a_suivre = false
	_en_cours.erase(self)
	if is_inside_tree() and _libres.size() < POOL_GARDE:
		_libres.append(self)
	else:
		if get_parent() != null:
			get_parent().remove_child(self)
		queue_free()

func _exit_tree() -> void:
	_en_cours.erase(self)
	_libres.erase(self)

func _poser_case(i: int) -> void:
	_i = i
	set_instance_shader_parameter("cadre", _p.cadres[i])

func _reveiller_couche() -> void:
	if _p != null and _p.monde:
		return
	var g := GestionMagie.obtenir()
	if g != null and g.couche != null:
		g.couche.demander()

## Fondu de distance : le jeu garde son effet près de l'œil, PixelFX prend le relais au-delà de _loin.x (plein à _loin.y).
func _maj_loin() -> void:
	if _loin == Vector2.ZERO and _reduit == Vector3.ZERO:
		return
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	if _reduit != Vector3.ZERO:
		scale = Vector3.ONE * _e0 * lerpf(_reduit.z, 1.0, smoothstep(_reduit.x, _reduit.y, global_position.distance_to(cam.global_position)))
	if _loin == Vector2.ZERO:
		return
	var k := smoothstep(_loin.x, _loin.y, global_position.distance_to(cam.global_position))
	if absf(k - _alpha_pose) > 0.01:
		_alpha_pose = k
		var c: Color = _teinte_base
		set_instance_shader_parameter("teinte", Vector4(c.r, c.g, c.b, c.a * k))
	if k <= 0.005 and _retard <= 0.0:
		visible = false
	elif _retard <= 0.0:
		visible = true

func _process(dt: float) -> void:
	if _p == null:
		return
	_maj_loin()
	if _a_suivre:
		if not is_instance_valid(_suit):   # (un objet libéré n'est pas toujours == null : toujours is_instance_valid)
			_liberer()
			return
		if not _suit.is_inside_tree():   # projectile pas encore posé dans la scène par la logique du sort
			visible = false
			return
		global_position = _suit.global_position + _decalage
	if _retard > 0.0:
		_retard -= dt
		if _retard > 0.0:
			return
		visible = true
		dt = -_retard
	if _oriente_vitesse:
		if _prec != Vector3.INF and global_position.distance_squared_to(_prec) > 0.000001:
			var d := (global_position - _prec).normalized()
			_axe_lisse = (_axe_lisse.lerp(d, 0.6) if _axe_lisse != Vector3.ZERO else d)
			set_instance_shader_parameter("axe", _axe_lisse)
		_prec = global_position
	_t += dt * _vitesse
	var n := _p.cadres.size()
	var i := int(_t * _p.cadence)
	if _duree > 0.0 and _t >= _duree:
		_liberer()
		return
	if i >= n:
		if _boucle:
			i = i % n
		else:
			_liberer()
			return
	if i != _i:
		_poser_case(i)
	if _fondu_fin > 0.0 and (not _boucle or _duree > 0.0):
		# boucle à durée (flammes d'ombre du rayon noir) : fondu sur la fin de `duree` ; une passe : sur la fin de la planche
		var reste := (_duree - _t) if (_boucle and _duree > 0.0) else (float(n) / _p.cadence - _t)
		var k := clampf(reste / _fondu_fin, 0.0, 1.0)
		var c: Color = _teinte_base
		set_instance_shader_parameter("teinte", Vector4(c.r, c.g, c.b, c.a * k))
	_reveiller_couche()
