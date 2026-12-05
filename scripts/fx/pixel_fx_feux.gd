class_name PixelFxFeux
extends Node
## PixelFX FEUX (fx/feux_pixel) : TOUTES les flammes du monde (feux de camp, braseros, foyers, torches murales et tenues en main,
## bougies, lustres) deviennent des sprites pixel du pack PixelFX (https://github.com/patch-gg/pixelfx, MIT) : planches « flamme seule »
## (SANS bûches, support, manche ni disque de halo : outils/pixelfx/fx_feux/, config_feux.json), recolorées aux rampes du jeu, avec
## langues, lèches, bouffées et braises qui montent. Les vrais foyers 3D du jeu (bûches, vasques, appliques) ne changent pas, ni les
## lumières (OmniLight) ni les halos : seule la flamme en gros pixels de shaders/flamme_*.gdshader est remplacée.
##
## Fonctionnement : chaque fabrique de flamme appelle `PixelFxFeux.poser(...)` (inscription d'une SOURCE : parent, position locale, échelle) et
## donne l'ancienne flamme (`anciens`) : elle est masquée (calques visuels = 0, sa visibilité reste celle de la logique du jeu) tant que
## PixelFX feux est actif. Un gestionnaire (nœud ajouté à la racine) classe les sources 4 fois par seconde et ne garde un sprite que pour
## les MAX_SPRITES plus proches, à moins de `portee` (hystérésis 15 %) : au village de nuit, des dizaines de torches ne coûtent que ~20 nœuds.
## Un sprite ne vit que si le témoin de la source (l'ancienne flamme) est visible dans l'arbre : torche rangée, brasero éteint, salle masquée.
##
## Coupure : `--sans-pixelfx-feux` (ou --sans-pixelfx, ou Options > Affichage > « Effets PixelFX ») : les anciennes flammes reviennent.
## Les sprites sont dans la caméra du monde (champ « monde » du catalogue, shader pixel_fx_monde) : ils ne réveillent jamais la couche fine magie.

const DOSSIER := "res://assets/fx/pixelfx_feux/"
const MAX_SPRITES := 16
const MAX_BOUGIES := 6         # les bougies sont minuscules : jamais plus de 6 sprites pour elles
const DEMI_CHAMP_MARGE := 22.0 # degrés ajoutés au demi-champ de la caméra (un sprite hors champ est rendu au pool ; la marge couvre un demi-tour rapide en 0,25 s)
const PROCHE_TOUJOURS := 4.0   # m : sous cette distance, la flamme garde son sprite même derrière le joueur (lumière, reflet, pas de pop au demi-tour)
const HYSTERESIS := 1.15
const PAS := 0.25            # s entre deux classements

## Planches (mêmes clés que PixelFx.CATALOGUE) : monde = caméra du monde, feu = plafond à part (MAX_SPRITES), sans_gain = pas de gain de lieu (une flamme ne s'éclaire pas).
const CATALOGUE := {
	"feu_torche": {"mode": "mix", "monde": true, "feu": true, "sans_gain": true, "taille_fixe": true, "avance": 0.05, "priorite": 1, "m_px": 0.019, "eclat": 1.1},
	"feu_bougie": {"mode": "mix", "monde": true, "feu": true, "sans_gain": true, "taille_fixe": true, "avance": 0.05, "priorite": 1, "m_px": 0.011, "eclat": 1.1},
	"feu_brasero": {"mode": "mix", "monde": true, "feu": true, "sans_gain": true, "taille_fixe": true, "avance": 0.05, "priorite": 1, "m_px": 0.030, "eclat": 1.1},
	"feu_camp": {"mode": "mix", "monde": true, "feu": true, "sans_gain": true, "taille_fixe": true, "avance": 0.05, "haut_max": 1.3, "priorite": 1, "m_px": 0.036, "eclat": 1.1},
	# fx/feux_v2 passe 3 : langues du feu de camp (outils/gen_langues_feu.gd, palette de feu_camp), une par bûche latérale + la centrale
	"feu_langue_a": {"mode": "mix", "monde": true, "feu": true, "sans_gain": true, "taille_fixe": true, "avance": 0.05, "priorite": 1, "m_px": 0.036, "eclat": 1.1},
	"feu_langue_b": {"mode": "mix", "monde": true, "feu": true, "sans_gain": true, "taille_fixe": true, "avance": 0.05, "priorite": 1, "m_px": 0.036, "eclat": 1.1},
	"feu_langue_c": {"mode": "mix", "monde": true, "feu": true, "sans_gain": true, "taille_fixe": true, "avance": 0.05, "priorite": 1, "m_px": 0.036, "eclat": 1.1},
}
## Type -> planche, échelle de référence (l'échelle des anciennes flammes : 1 = torche, 1,7 = brasero, 0,4 = bougie), portée (m).
const TYPES := {
	"bougie": {"planche": "feu_bougie", "e_ref": 0.4, "portee": 11.0},
	"torche": {"planche": "feu_torche", "e_ref": 1.0, "portee": 32.0},
	"brasero": {"planche": "feu_brasero", "e_ref": 1.7, "portee": 40.0},
	"camp": {"planche": "feu_camp", "e_ref": 1.0, "portee": 80.0},
	"langue_a": {"planche": "feu_langue_a", "e_ref": 1.0, "portee": 80.0},
	"langue_b": {"planche": "feu_langue_b", "e_ref": 1.0, "portee": 80.0},
	"langue_c": {"planche": "feu_langue_c", "e_ref": 1.0, "portee": 80.0},
}

class Source:
	var id := 0
	var parent: Node3D
	var local := Vector3.ZERO
	var type := "torche"
	var ratio := 1.0
	var temoin: Node
	var phase := 0.0
	var vitesse := 1.0
	var fx: PixelFx
	var d2 := 0.0
	var fondu_oeil := false
	var penche := 0.0         # cisaillement de la langue vers le centre du parent (feu de camp : langues qui lèchent les bûches)
	var mobile := false       # le parent bouge (torche tenue) : le sprite le suit à chaque image ; sinon position posée au classement (4 fois par seconde)

static var _sources: Array[Source] = []
static var _anciens: Array = []          # [nœud, calques d'origine]
static var _en_attente: Array = []       # anciens à masquer (traités par le gestionnaire, fil principal)
static var _verrou := Mutex.new()
static var _gest: PixelFxFeux
static var _suivant := 1
static var _coupe := -1
static var _masque := false              # état appliqué aux anciennes flammes
static var _graine := 0
static var sans_sprites := false         # mesure FPS (outils/film_feux_pixel.gd --mesure --contre=rien) : anciennes flammes masquées ET aucun sprite = coût d'un monde sans flamme

static func actif() -> bool:
	if _coupe < 0:
		_coupe = 1 if OS.get_cmdline_user_args().has("--sans-pixelfx-feux") else 0
	return _coupe == 0 and PixelFxLoin.actif()

## Type de flamme d'après l'échelle de l'ancienne flamme.
static func type_de(echelle: float) -> String:
	if echelle < 0.6:
		return "bougie"
	return "torche" if echelle < 1.65 else "brasero"

## Inscrit une flamme. `parent` : nœud 3D qui porte la flamme (suivi : torche tenue = le pilote) ; `local` : position du PIED de la flamme dans son repère ;
## `echelle` : celle de l'ancienne flamme (1 = torche) ; `anciens` : nœuds de l'ancienne flamme à masquer ; `opts` : type (force), temoin (nœud dont la
## visibilité commande le sprite ; sinon le premier ancien), ratio (taille du sprite par rapport à la référence du type).
## Appelable depuis un fil de construction (intérieurs, crypte) : tout ce qui touche au rendu est fait plus tard par le gestionnaire.
static func poser(parent: Node3D, local: Vector3, echelle: float, anciens: Array = [], opts: Dictionary = {}) -> void:
	var s := Source.new()
	s.parent = parent
	s.local = local
	s.type = String(opts.get("type", type_de(echelle)))
	var t: Dictionary = TYPES[s.type]
	var r := echelle / float(t["e_ref"])
	if (s.type == "brasero" or s.type == "torche") and r > 1.0:
		r = 1.0 + (r - 1.0) * 0.6      # les grands foyers (échelle 2,3-2,4) et les grandes appliques (1,5) : la flamme PixelFX est plus haute que l'ancienne, on la ramène
	s.ratio = float(opts.get("ratio", r))
	s.temoin = opts.get("temoin", anciens[0] if not anciens.is_empty() else null)
	s.fondu_oeil = bool(opts.get("fondu_oeil", false))
	s.mobile = bool(opts.get("mobile", false))
	s.penche = float(opts.get("penche", 0.0))
	_verrou.lock()
	s.id = _suivant
	_suivant += 1
	_graine = (_graine * 1103515245 + 12345) & 0x7fffffff
	s.phase = float(_graine % 1000) / 1000.0 * 3.0
	s.vitesse = 0.9 + float((_graine >> 10) % 100) / 100.0 * 0.2
	_sources.append(s)
	for n in anciens:
		if n != null:
			_en_attente.append(n)
	_verrou.unlock()
	_assurer.call_deferred()

## Masque (ou rend) une ancienne flamme sans toucher à sa visibilité logique (le jeu y allume / éteint : brasero, torche rangée, distance).
static func masquer_ancien(n: Node) -> void:
	if n == null:
		return
	_verrou.lock()
	_en_attente.append(n)
	_verrou.unlock()
	_assurer.call_deferred()

static func _assurer() -> void:
	if _gest != null and is_instance_valid(_gest):
		return
	var arbre := Engine.get_main_loop() as SceneTree
	if arbre == null or arbre.root == null:
		return
	_gest = PixelFxFeux.new()
	_gest.name = "PixelFxFeux"
	arbre.root.add_child(_gest)

## Nombre de sources et de sprites en vie (tests, mesures).
static func stats() -> Dictionary:
	var n := 0
	for s in _sources:
		if s.fx != null and is_instance_valid(s.fx) and s.fx.cle == s.id and s.fx.en_cours():
			n += 1
	return {"sources": _sources.size(), "sprites": n, "anciens": _anciens.size(), "masque": _masque}

## Remet à zéro (tests, changement de monde).
static func vider() -> void:
	for s in _sources:
		_lacher(s)
	_sources.clear()
	for e in _anciens:
		if is_instance_valid(e[0]):
			(e[0] as VisualInstance3D).layers = int(e[1])
	_anciens.clear()
	_en_attente.clear()
	_masque = false

# ---------------------------------------------------------------- gestionnaire

var _t := 0.0

func _ready() -> void:
	process_priority = 120
	set_process(true)

func _process(dt: float) -> void:
	var on := actif()
	# anciennes flammes : masquées / rendues quand l'état change, et à l'arrivée de nouvelles
	_verrou.lock()
	var neuves := _en_attente.duplicate()
	_en_attente.clear()
	_verrou.unlock()
	if not neuves.is_empty():
		_oublier_liberes()
	for n in neuves:
		if is_instance_valid(n) and n is VisualInstance3D:
			var vi := n as VisualInstance3D
			_anciens.append([vi, vi.layers])
			if on:
				vi.layers = 0
	if on != _masque:
		_masque = on
		for i in range(_anciens.size() - 1, -1, -1):
			var e: Array = _anciens[i]
			if not is_instance_valid(e[0]):
				_anciens.remove_at(i)
			else:
				(e[0] as VisualInstance3D).layers = 0 if on else int(e[1])
	_t += dt
	if _t < PAS:
		return
	_t = 0.0
	_classer(on)

## (lot M2) Les anciennes flammes des lieux bâtis puis libérés (intérieurs, crypte : chaque visite en inscrit de nouvelles)
## restaient dans `_anciens` jusqu'au prochain changement d'état du masque, c.-à-d. presque à vie (+~1 400 entrées en 8 h).
## Purge à l'arrivée de nouvelles flammes (une fois par lieu bâti) : la liste reste bornée par les flammes vivantes. L'ordre
## des entrées restantes est gardé (une flamme inscrite deux fois retrouve toujours les calques de sa PREMIÈRE inscription).
static func _oublier_liberes() -> void:
	for i in range(_anciens.size() - 1, -1, -1):
		if not is_instance_valid(_anciens[i][0]):
			_anciens.remove_at(i)

func _classer(on: bool) -> void:
	var cam := get_viewport().get_camera_3d()
	var candidats: Array[Source] = []
	var fwd := Vector3.ZERO
	var cos_champ := -2.0
	var cpos := Vector3.ZERO
	if cam != null:
		fwd = -cam.global_transform.basis.z
		cpos = cam.global_position
		# demi-diagonale du champ (fov vertical, 16/9 par défaut) + marge
		var vp := get_viewport().get_visible_rect().size
		var demi_v := deg_to_rad(cam.fov) * 0.5
		var demi_h := atan(tan(demi_v) * vp.x / maxf(vp.y, 1.0))
		cos_champ = cos(minf(PI, atan(sqrt(tan(demi_v) * tan(demi_v) + tan(demi_h) * tan(demi_h))) + deg_to_rad(DEMI_CHAMP_MARGE)))
	for i in range(_sources.size() - 1, -1, -1):
		var s := _sources[i]
		if not is_instance_valid(s.parent):
			_lacher(s)
			_sources.remove_at(i)
			continue
		if not on or sans_sprites or cam == null or not s.parent.is_inside_tree():
			_lacher(s)
			continue
		# 1) distance et champ d'abord (peu coûteux : la crypte compte ~900 sources), 2) témoin visible seulement pour les retenues
		var pos := s.parent.global_transform * s.local
		var vec := pos - cpos
		s.d2 = vec.length_squared()
		var p: float = float(TYPES[s.type]["portee"])
		var vit := s.fx != null and is_instance_valid(s.fx) and s.fx.cle == s.id and s.fx.en_cours()
		if s.d2 > p * p * (HYSTERESIS * HYSTERESIS if vit else 1.0):
			_lacher(s)
			continue
		if s.d2 > PROCHE_TOUJOURS * PROCHE_TOUJOURS and vec.dot(fwd) < sqrt(s.d2) * cos_champ:
			_lacher(s)
			continue
		if not (s.temoin == null or (is_instance_valid(s.temoin) and (s.temoin as Node3D).is_visible_in_tree())):
			_lacher(s)
			continue
		candidats.append(s)
		if vit and not s.mobile and is_instance_valid(s.fx):
			s.fx.global_position = pos   # sprite sans suivi : position remise à jour ici (un foyer qui bouge, un lot déplacé)
	candidats.sort_custom(func(a: Source, b: Source) -> bool: return a.d2 < b.d2)
	var n := 0
	var bougies := 0
	for c in candidats:
		var garde := n < MAX_SPRITES
		if garde and c.type == "bougie":
			bougies += 1
			garde = bougies <= MAX_BOUGIES
		if garde:
			n += 1
			if not (c.fx != null and is_instance_valid(c.fx) and c.fx.cle == c.id and c.fx.en_cours()):
				_prendre(c)
		else:
			_lacher(c)

func _prendre(s: Source) -> void:
	var pos := s.parent.global_transform * s.local
	var t: Dictionary = TYPES[s.type]
	s.fx = PixelFx.jouer(String(t["planche"]), pos, {"boucle": true, "echelle": s.ratio, "suit": (s.parent if s.mobile else null), "decalage": (pos - s.parent.global_position if s.mobile else Vector3.ZERO),
		"t0": s.phase, "vitesse": s.vitesse, "fondu_oeil": s.fondu_oeil, "cle": s.id,
		"penche": (Vector4(s.parent.global_position.x, pos.y + 0.6, s.parent.global_position.z, s.penche) if s.penche > 0.0 else Vector4.ZERO)})

static func _lacher(s: Source) -> void:
	if s.fx != null and is_instance_valid(s.fx) and s.fx.cle == s.id and s.fx.en_cours():
		s.fx.arreter()
	s.fx = null
