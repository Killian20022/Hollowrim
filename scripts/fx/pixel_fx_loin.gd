class_name PixelFxLoin
## PixelFX v2 (branche fx/pixelfx_v2) : les effets PixelFX là où un sprite 2D passe bien en 3D, c'est-à-dire À DISTANCE (vus de face,
## en petit), en STATUT au-dessus d'un ennemi, et pour le petit décor (eau : pixel_fx_eau.gd ; neige : pixel_fx_neige.gd).
## Le premier essai (gros plan devant la caméra) avait été décevant : anneaux debout, aucune profondeur (docs/PIXELFX.md).
##
## Choix par DISTANCE : en dessous de PROCHE (6 m) l'effet actuel du jeu seul ; au-delà de LOIN (8 m) PixelFX remplace l'effet du jeu ;
## entre les deux, fondu (PixelFX monte en opacité, l'effet du jeu rétrécit). Les effets tenus en main ne changent pas.
## Branché en TROIS points de EffetsMagie (impact, projectile_visuel, statut_cible) : tous les sorts, du joueur, des ennemis et du réseau.
## Activation : `--pixelfx` (ou le réglage Options > Affichage > « Effets lointains PixelFX »), `--sans-pixelfx` coupe. Défaut : actif.

## v3 passe 3 : PixelFX joue À TOUTE DISTANCE (le joueur voit ses propres sorts en pixel). PROCHE / LOIN ne servent plus qu'au fondu des sprites
## (quasi nul : 1 cm) ; JEU_PROCHE / JEU_LOIN règlent seulement de combien l'effet du jeu rétrécit au loin (poids()).
const PROCHE := 0.0
const LOIN := 0.01
const JEU_PROCHE := 6.0
const JEU_LOIN := 8.0
## De près (1re personne) les sprites sont réduits pour ne rien masquer : (distance de taille mini, distance de taille pleine, facteur mini).
const REDUIT := Vector3(1.0, 5.0, 0.35)

## école -> planche d'impact / de projectile (les autres écoles gardent l'effet du jeu).
const IMPACT := {"feu": "feu_gros", "glace": "eclat_glace", "electricite": "foudre_tonnerre", "soin": "soin_zone"}   # v3 : anneau électrique régulier (thunderclap) à la place du zap-hit bancal
const PROJECTILE := {"feu": "boule_feu", "glace": "lance_glace", "electricite": "foudre_boule"}
## statut du jeu -> planche (« corruption » : pas d'équivalent retenu).
const STATUT := {"brulure": "statut_feu", "choc": "statut_choc", "gel": "statut_gel", "corruption": "ombre_voile"}   # v4 : corruption (ombre) seulement si PixelFxV4.actif()   # v3 : gel = tourbillon de givre (ice/blizzard-vortex), plus le mannequin gelé de v2
## réglages par planche : echelle de base (1 = taille native de PixelFx.CATALOGUE).
const ECHELLE_IMPACT := {"feu_gros": 0.55, "eclat_glace": 1.0, "foudre_tonnerre": 1.0, "soin_zone": 0.6}

static var _etat := -1
static var _statuts := {}   # id de la cible -> PixelFx

static func actif() -> bool:
	if _etat < 0:
		var args := OS.get_cmdline_user_args()
		if args.has("--sans-pixelfx"):
			_etat = 0
		elif args.has("--pixelfx"):
			_etat = 1
		else:
			_etat = 1 if bool(Jeu.option("affichage", "pixelfx")) else 0
	return _etat == 1 and PixelFx.actif

## Flocons PixelFX à la place de la neige du jeu (--sans-pixelfx-neige : garder la neige du jeu avec le reste).
static func neige() -> bool:
	return actif() and not OS.get_cmdline_user_args().has("--sans-pixelfx-neige")

## Sorts PixelFX (impacts, zones, réactions, statuts) ; --sans-pixelfx-magie les coupe seuls (banc FPS A/B).
static func magie() -> bool:
	return actif() and not OS.get_cmdline_user_args().has("--sans-pixelfx-magie")

## Surface de l'eau en pixels (fx/eau_v2) : suit l'option PixelFX ; --sans-pixelfx-eau garde l'ancienne eau avec le reste.
static var eau_ancienne := false   # mesures A/B : bascule en cours de partie
static func eau_pixel() -> bool:
	return actif() and not eau_ancienne and not OS.get_cmdline_user_args().has("--sans-pixelfx-eau")

## Réglage du menu (Options) ; --pixelfx / --sans-pixelfx restent prioritaires au lancement seulement.
static func regler(v: bool) -> void:
	_etat = 1 if v else 0
	Jeu.regler("affichage", "pixelfx", v)
	if not v:
		PixelFx.tout_arreter()

## Grossissement des sprites posés de loin (lisibles à 10-15 m) : 1 jusqu'à 6 m, jusqu'à 1,7 à 14 m et plus.
static func boost(p: Vector3) -> float:
	return lerpf(1.0, 1.7, smoothstep(6.0, 14.0, distance(p)))

## Distance de la caméra active (m) ; 0 si aucune.
static func distance(p: Vector3) -> float:
	var arbre := Engine.get_main_loop() as SceneTree
	var cam := arbre.root.get_viewport().get_camera_3d() if arbre != null else null
	return p.distance_to(cam.global_position) if cam != null else 0.0

## Poids du retrait de l'effet DU JEU à cet endroit : 0 près (le jeu garde tout), 1 loin (PixelFX remplace). PixelFX, lui, joue partout.
static func poids(p: Vector3) -> float:
	return smoothstep(JEU_PROCHE, JEU_LOIN, distance(p))

## Impact d'un sort. Renvoie le poids de PixelFX : l'appelant réduit d'autant l'effet du jeu (EffetsMagie.impact).
static func impact(ecole: String, point: Vector3, normale: Vector3, force: float) -> float:
	if actif() and PixelFxV4.actif():
		if ecole == "tenebres":
			PixelFxV4.impact_tenebres(point, normale, force)
			return 0.0
		if ecole == "electricite":
			var c := PixelFxV4.corps_proche(point, 0.75)
			if c != null:
				PixelFxV4.corps_foudre(c, point, force)
				return 0.0   # sur un corps : arcs le long du squelette à la place de l'anneau
	if not IMPACT.has(ecole) or not actif():
		return 0.0
	var k := poids(point)
	var nom: String = IMPACT[ecole]
	var e := clampf(force, 0.5, 1.8) * float(ECHELLE_IMPACT.get(nom, 1.0)) * boost(point)
	PixelFx.jouer(nom, point + normale * 0.15, {"echelle": e, "reduit_proche": REDUIT})
	return k

## Projectile vu de loin : un sprite PixelFX suit le visuel du jeu (qui garde la main et la proximité).
static func projectile(visuel: Node3D, ecole: String, taille: float) -> void:
	if visuel == null or not PROJECTILE.has(ecole) or not actif():
		return
	var nom: String = PROJECTILE[ecole]
	var o := {"suit": visuel, "boucle": true, "echelle": clampf(taille, 0.7, 1.6) * (1.6 if nom == "foudre_boule" else 1.0),
		"reduit_proche": REDUIT, "orienter_vitesse": nom != "foudre_boule"}   # fondu de l'œil : rien dans la main ni devant la visée
	PixelFx.jouer(nom, Vector3.ZERO, o)

## Statut sur une cible (rappelé par EffetsMagie.statut_cible) : flammes, gel, arcs autour du corps, visibles de loin.
## duree <= 0 : retire. Rappeler prolonge.
static func statut(cible: Node3D, nom: String, duree: float) -> void:
	if cible == null or not is_instance_valid(cible) or not STATUT.has(nom) or (nom == "corruption" and not PixelFxV4.actif()):
		return
	var planche: String = STATUT[nom]
	var cle := "%d_%s" % [cible.get_instance_id(), nom]
	var ex_v: Variant = _statuts.get(cle, null)   # Variant : l'effet a pu être libéré (changement de scène), un type PixelFx refuserait l'assignation
	var ex: PixelFx = ex_v if is_instance_valid(ex_v) else null
	var vivant := ex != null and ex.joue(planche, cible)
	if duree <= 0.0:
		if vivant:
			ex.arreter()
		_statuts.erase(cle)
		return
	if not actif():
		return
	if vivant:
		ex.prolonger(duree)
		return
	var p := PixelFx.jouer(planche, cible.global_position, {"suit": cible, "boucle": true, "duree": duree,
		"reduit_proche": Vector3(1.5, 5.0, 0.6), "fondu_oeil": false, "echelle": 1.2 if nom == "corruption" else 1.0})
	if p != null:
		_statuts[cle] = p


# ---------------------------------------------------------------- v3 : luminosité des lieux sombres

static var _lum := 1.0
static var _lum_t := -10.0

## Gain d'éclat selon la lumière ambiante du lieu (caméra active) : 1 en plein jour, jusqu'à GAIN_MAX en crypte / de nuit.
## Les sprites sont non éclairés : sans gain, leurs tons moyens se noient dans le noir du ps1_post et paraissent minuscules.
const GAIN_MAX := 2.6
static func gain_lieu() -> float:
	var t := Time.get_ticks_msec() / 1000.0
	if t - _lum_t > 0.5:
		_lum_t = t
		var arbre := Engine.get_main_loop() as SceneTree
		var cam := arbre.root.get_viewport().get_camera_3d() if arbre != null else null
		var env: Environment = null
		if cam != null:
			env = cam.environment if cam.environment != null else (cam.get_world_3d().environment if cam.get_world_3d() != null else null)
		var l := 0.5
		if env != null and env.ambient_light_source != Environment.AMBIENT_SOURCE_SKY:
			var c := env.ambient_light_color
			l = env.ambient_light_energy * (0.3 * c.r + 0.59 * c.g + 0.11 * c.b)
		elif env != null:
			l = env.ambient_light_energy * 0.4
		_lum = lerpf(GAIN_MAX, 1.0, smoothstep(0.03, 0.4, l))
	return _lum

## Pose l'éclat de la planche d'après le lieu (appelé au départ de chaque effet).
static func gain_sur(p: PixelFx.Planche) -> void:
	if p.sans_gain:
		return   # flammes (PixelFxFeux) : émissives, pas de gain de lieu
	var e := p.eclat0 * gain_lieu()
	if p.mat.shader == PixelFx.SH_MIX:
		e = minf(e, 1.45)   # mélange alpha : au-delà, les blancs (eau, glace) saturent en aplat
	if p.plafond > 0.0:
		e = minf(e, p.plafond)   # v4 : planches « monde » (non plafonnées par le shader) : pas de surexposition de nuit
	p.mat.set_shader_parameter("eclat", e)


# ---------------------------------------------------------------- v3 passe 2 : enchantement d'arme vu de loin

const ENCHANT := {"feu": "statut_feu", "glace": "statut_gel", "electricite": "statut_choc"}   # ténèbres : exclu
static var _enchants := {}

## Enchantement d'une arme (EffetsMagie.enchant_arme) : petit sprite qui suit l'arme, visible de loin (autre joueur, ennemi) ;
## en main (< 6 m) c'est l'enchantement du jeu qui reste seul. Retiré à la désactivation.
static func enchant(arme: Node3D, ecole: String, actif: bool) -> void:
	if arme == null or not is_instance_valid(arme) or not ENCHANT.has(ecole):
		return
	var cle := arme.get_instance_id()
	var ex: PixelFx = _enchants.get(cle, null)
	if ex != null and is_instance_valid(ex):
		ex.arreter()
	_enchants.erase(cle)
	if not actif or not actif():
		return
	var p := PixelFx.jouer(ENCHANT[ecole], arme.global_position, {"suit": arme, "boucle": true, "echelle": 0.8,
		"reduit_proche": Vector3(0.8, 12.0, 0.45), "fondu_oeil": false})   # ~0,4 à 4 m, 0,8 à 12 m
	if p != null:
		_enchants[cle] = p


# ---------------------------------------------------------------- v3 passe 3 : mains (préparation du sort)

const AURA := {"feu": "boule_feu", "glace": "eclat_glace", "electricite": "foudre_boule"}   # soin, ombre, force, protection : rien
const ECHELLE_AURA := {"feu": 0.28, "glace": 0.45, "electricite": 0.55}
static var _auras := {}
## Retour exe 10 v2 (2026-12-02) : l'utilisateur GARDE l'effet de main original fait à la main (GestionMagie : aura, runes, fils,
## noyau 3D, reformation glace/élec), cohérent avec ombre, force et protection. false = aucune aura PixelFX dans les mains ;
## true = l'aura PixelFX remplace l'effet original (essai v1, code gardé).
static var AURA_MAINS := false

## Petit sprite pixel dans la main pendant la préparation du sort (EffetsMagie.aura_main ; intensité 0 = éteint). Suit la paume, taille
## liée à la charge, assez petit pour ne pas cacher la visée.
## Retour exe 10 (2026-12-02) : une école SANS aura PixelFX (ténèbres, soin, protection, esprit, "" = mains nues / arme / rengainé)
## ÉTEINT l'aura de cette main au lieu d'être ignorée : la flamme restait dans la main après un changement de sort ou d'arme.
static func aura(main: Node3D, ecole: String, intensite: float) -> void:
	if main == null or not is_instance_valid(main):
		return
	var cle := main.get_instance_id()
	var ex: PixelFx = _auras.get(cle, null)
	var vivant := AURA_MAINS and AURA.has(ecole) and _a_main(ex, main) and ex.joue(AURA[ecole], main)
	if not AURA_MAINS or not AURA.has(ecole) or intensite <= 0.01 or not actif():
		if _a_main(ex, main):
			ex.arreter()
		_auras.erase(cle)
		return
	var e := float(ECHELLE_AURA[ecole]) * clampf(0.5 + intensite * 0.6, 0.5, 1.2)
	if vivant:
		ex.scale = Vector3.ONE * e
		return
	if _a_main(ex, main):
		ex.arreter()
	var p := PixelFx.jouer(AURA[ecole], main.global_position, {"suit": main, "boucle": true, "echelle": e, "fondu_oeil": false})
	if p != null:
		_auras[cle] = p
	else:
		_auras.erase(cle)

## Vrai si `ex` est encore l'aura de cette main (le pool recycle les nœuds : ne jamais arrêter l'effet d'un autre).
static func _a_main(ex: PixelFx, main: Node3D) -> bool:
	return ex != null and is_instance_valid(ex) and ex.en_cours() and ex._suit == main

## Vrai quand l'aura PixelFX de cette école REMPLACE l'ancien effet de main (flamme / noyau / runes de RunesOrbite, aura de
## GestionMagie) : feu, glace, électricité avec PixelFX actif. Retour exe 10 : les deux ensemble rendaient mal.
static func aura_remplace(ecole: String) -> bool:
	return AURA_MAINS and AURA.has(ecole) and actif()

## Nombre d'auras de main PixelFX en cours (tests).
static func auras_actives() -> int:
	var n := 0
	for k in _auras.keys():
		var ex: PixelFx = _auras[k]
		if ex != null and is_instance_valid(ex) and ex.en_cours():
			n += 1
	return n
