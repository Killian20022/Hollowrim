class_name PixelFxCreatures
## PixelFX v3, famille CRÉATURES (branche fx/pixelfx_creatures) : effets de mort, de réveil, de souffle et de course des bêtes,
## de respawn du joueur et de butin, en sprites pixel (PixelFx : billboard ps1, pool, planches recolorées).
## Les effets du jeu (ragdoll, sang, éclats d'os, gerbes de pixels) ne changent pas : PixelFX AJOUTE la poussière, les cendres, l'âme et
## le souffle qui manquaient, et REMPLACE le nuage de particules du dragon quand PixelFX est actif.
##
## Coupure : la même que PixelFxLoin (`--pixelfx` / `--sans-pixelfx` / Options > Affichage > « Effets lointains PixelFX »).
## Coop : tout est posé là où l'événement du jeu se produit (mort : CombatEnnemi.effets_mort, aussi chez l'invité via les marionnettes ;
## bêtes : _process, marionnettes comprises). Aucun état à répliquer.

const NEIGE := Color(0.9, 0.93, 1.0, 0.95)      # poussière / neige soulevée (la nuit la neige est sombre : une teinte claire reste lisible)
const FROID := Color(0.85, 0.95, 1.1, 0.95)
## SOBRIÉTÉ (fx/sobriete_1202, retour de l'exe 10 : « trop d'effets gâchent le gameplay ») : interrupteurs par effet, code gardé.
## Gardé = information de gameplay (sort qui achève, réapparition, impact du dragon) ; coupé = bruit visuel.
const MORT_POUSSIERE_ACTIF := true    # nuage de neige / d'os à la chute d'un corps : GARDÉ (retour utilisateur : « laisse juste la poussière »)
const MORT_SORT_ACTIF := false        # mort par le feu (embrasement + cendres) ou la glace (éclat de givre) : effet pixel de mort, COUPÉ (retour utilisateur)
const MORT_ECLAT_ACTIF := false       # sprite PixelFX « combat_draugr » joué par effets_mort sur le coup qui tue un draugr (les esquilles de la gerbe restent)
const AME_ACTIF := false              # âme du draugr (colonne cyan de 1,4 s) : le ragdoll dit déjà qu'il est mort ; l'œil quittait le combat
const REVEIL_ACTIF := false           # éclats de neige + buée au réveil d'un draugr : il se lève déjà en grognant, l'effet masquait le corps
const COURSE_ACTIF := false           # poussière de neige derrière les bêtes qui courent : bouffées blanches à chaque foulée
const RESPAWN_ACTIF := true           # colonne de lueur de réapparition (rare, repère pour les autres joueurs)
const BUTIN_ACTIF := false            # éclat doré quand le butin jaillit d'un corps : la lueur de rareté (PixelFxPickups) suffit
const DRAGON_ACTIF := true            # nuage de neige de l'impact du dragon (REMPLACE ses particules, sinon elles reviennent)
const MAX_FX := 22          # au-delà, les petits effets d'ambiance (souffle, course) s'abstiennent : la place reste aux morts et aux sorts

## ACTIF PAR DÉFAUT (indépendant de l'option « lointains » de PixelFxLoin). Coupures : `--sans-pixelfx`, `--sans-pixelfx-creatures`,
## `PixelFx.actif = false`, ou Options > Affichage > « Effets de créatures PixelFX » (clé `pixelfx_creatures`, vraie si absente).
static var _coupe := -1       # --sans-pixelfx-creatures lu une fois (actif() est appelé par chaque bête à chaque image)
static var _reglage := -1     # option « créatures » (menu), lue une fois ; regler() la remet à jour

static func actif() -> bool:
	if not PixelFx.actif or not PixelFxLoin.actif():   # option principale « Effets PixelFX » / --sans-pixelfx / --pixelfx
		return false
	if _coupe < 0:
		_coupe = 1 if OS.get_cmdline_user_args().has("--sans-pixelfx-creatures") else 0
	if _coupe == 1:
		return false
	if _reglage < 0:
		Jeu.option("affichage", "pixelfx")   # (charge les options)
		_reglage = 1 if bool((Jeu.options["affichage"] as Dictionary).get("pixelfx_creatures", true)) else 0
	return _reglage == 1

static func regler(v: bool) -> void:
	Jeu.option("affichage", "pixelfx")
	Jeu.regler("affichage", "pixelfx_creatures", v)
	_reglage = 1 if v else 0

static func _place() -> bool:
	return int(PixelFx.stats()["actifs"]) < MAX_FX

# ------------------------------------------------------------------ morts

## Appelé par CombatEnnemi.effets_mort (solo, hôte ET marionnettes) : r = résultat du coup, mat = matière de gerbe, sorte = type de mort.
static func mort(corps: Node3D, profil: Object, mat: String, r: Dictionary, sorte: String) -> void:
	if not actif() or corps == null or not corps.is_inside_tree():
		return
	var i: Dictionary = r.get("info", {})
	var ecole := String(i.get("ecole", i.get("type", "")))
	var k: float = clampf(float(corps.get("taille") if corps.get("taille") != null else 1.0), 0.4, 2.5)
	var nom := String(profil.get("nom")) if profil != null and profil.get("nom") != null else ""
	var gros := sorte in ["puissant", "recul", "lourde", "finisher"]
	var troll := nom.begins_with("troll")
	var retard := (0.75 if troll else 0.5) if sorte != "titubante" else 0.9
	var ref: WeakRef = weakref(corps)
	var echelle := (0.42 if not gros else 0.55) * k
	if troll:
		echelle = 0.6
	# effets de sort (retour utilisateur 2026-12-02 : « à la mort, enlève les effets pixel, laisse juste la poussière ») : coupés par défaut
	var feu := ecole == "feu"
	var glace := ecole == "glace" or ecole == "givre"
	if MORT_SORT_ACTIF and feu:
		_plus_tard(ref, 0.5, "feu_gros", echelle * 0.7, 0.1, Color.WHITE)   # le corps s'embrase un instant
		_plus_tard(ref, 0.9, "cendres", echelle * 1.5, 0.0, Color.WHITE)
	elif MORT_SORT_ACTIF and glace:
		_plus_tard(ref, retard, "eclat_glace", 0.55 * k, 0.5, Color.WHITE)
	# poussière / neige soulevée quand le corps touche le sol : GARDÉE, quelle que soit l'arme ou le sort (pas si le feu le consume et l'embrasement joue)
	if MORT_POUSSIERE_ACTIF and not (feu and MORT_SORT_ACTIF):
		if glace:
			_plus_tard(ref, retard, "poussiere_os", echelle * 0.8, 0.0, NEIGE)
		elif mat == "os":
			_plus_tard(ref, retard, "poussiere_os", echelle * 1.1, 0.0, Color(1.0, 0.95, 0.85, 0.95))
		elif troll:
			_plus_tard(ref, retard, "poussiere_os", echelle, 0.0, FROID)
		else:
			_plus_tard(ref, retard, "poussiere_os", echelle * (0.8 if mat == "draugr" else 0.6), 0.0, NEIGE)
	# l'âme du draugr : une lueur d'esprit monte du corps (pas si le feu le consume)
	if AME_ACTIF and mat == "draugr" and ecole != "feu":
		_plus_tard(ref, retard + 0.1, "colonne_esprit", 3.4 * clampf(k, 0.8, 1.3), 0.7, Color(1, 1, 1, 0.9), 1.8)

## Pose (après `retard` s) un sprite sur le corps tombé : x/z du bassin, y du sol sous le modèle. `haut` > 0 : l'effet est à cette hauteur ;
## `monte` > 0 : il s'élève de `monte` m pendant sa durée.
static func _plus_tard(ref: WeakRef, retard: float, planche: String, echelle: float, haut: float, teinte: Color, monte := 0.0) -> void:
	var c: Node3D = ref.get_ref()
	if c == null or not c.is_inside_tree():
		return
	c.get_tree().create_timer(retard).timeout.connect(func() -> void:
		var corps: Node3D = ref.get_ref()
		if corps == null or not corps.is_inside_tree() or not actif():
			return
		var p := corps.global_position
		var mc: Variant = corps.get("combat")
		var bassin: Node3D = mc._accroche("pelvis") if mc != null and mc.has_method("_accroche") else null
		if is_instance_valid(bassin):
			p = Vector3(bassin.global_position.x, minf(corps.global_position.y, bassin.global_position.y) + 0.05, bassin.global_position.z)
		p.y += haut
		var opts := {"echelle": echelle, "teinte": teinte, "fondu_oeil": true}
		if monte > 0.0:
			opts["duree"] = 1.4   # planche en boucle (lueur d'esprit) : durée bornée
		var fx := _fx(planche, p, opts)
		if fx != null and monte > 0.0:
			var d := 1.4
			fx.create_tween().tween_property(fx, "global_position:y", p.y + monte, d).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT))

# ------------------------------------------------------------------ réveil

## Un draugr se relève : neige et poussière soulevées autour du corps, buée froide au premier souffle.
static func reveil(corps: Node3D) -> void:
	if not REVEIL_ACTIF or not actif() or corps == null or not corps.is_inside_tree():
		return
	var k := clampf(float(corps.get("taille") if corps.get("taille") != null else 1.0), 0.6, 2.0)
	var fwd := -corps.global_transform.basis.z
	var cote := fwd.cross(Vector3.UP).normalized()
	var sol := corps.global_position + Vector3(0, 0.05, 0)
	# éclats de neige / terre qui jaillissent du sol autour du corps, puis retombent (~0,6 s)
	_fx("eclats_sol", sol, {"echelle": 1.6 * k, "teinte": Color.WHITE})
	_fx("eclats_sol", sol + cote * 0.3 * k, {"echelle": 1.2 * k, "teinte": Color.WHITE, "retard": 0.15})
	# fine buée froide bleutée au niveau du corps qui se lève
	_fx("buee_froide", sol + Vector3(0, 0.9 * k, 0) + fwd * 0.2, {"echelle": 1.3 * k, "axe": fwd, "teinte": Color.WHITE, "retard": 0.2})
	_fx("buee_froide", sol + Vector3(0, 1.4 * k, 0), {"echelle": 1.0 * k, "axe": (fwd + cote * 0.6).normalized(), "teinte": Color.WHITE, "retard": 0.35})

# ------------------------------------------------------------------ bêtes

## Souffle froid à l'arrêt (toutes les 4 à 7 s) et poussière de neige à la course. Appelé chaque image par BeteQuat (marionnettes aussi :
## la vitesse est mesurée sur la position, pas sur `velocity`). Bête à plus de 26 m : rien.
static func bete(b: Node3D, dt: float) -> void:
	# sobriété : COURSE_ACTIF faux -> aucun calcul par image (le souffle est déjà retiré, il ne reste rien à suivre)
	if not COURSE_ACTIF or not actif() or not b.is_inside_tree() or bool(b.get("est_mort")):
		return
	var etat: Dictionary = b.get_meta("_pfxc", {"p": b.global_position, "souffle": randf_range(1.0, 5.0), "course": 0.0, "v": 0.0})
	var vit: float = (b.global_position - (etat["p"] as Vector3)).length() / maxf(dt, 0.001)
	etat["v"] = lerpf(float(etat["v"]), minf(vit, 12.0), minf(dt * 8.0, 1.0))
	etat["p"] = b.global_position
	etat["souffle"] = float(etat["souffle"]) - dt
	etat["course"] = float(etat["course"]) - dt
	b.set_meta("_pfxc", etat)
	if float(etat["souffle"]) > 0.0 and float(etat["course"]) > 0.0:
		return
	if PixelFxLoin.distance(b.global_position) > 26.0 or not _place():
		return
	var fiche: Dictionary = b.get("fiche") if b.get("fiche") != null else {}
	var haut := float(fiche.get("haut", 1.0))
	var fwd := -b.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	if float(etat["course"]) <= 0.0 and float(etat["v"]) > 3.0:
		etat["course"] = randf_range(0.22, 0.34)
		_fx("neige_gerbe", b.global_position - fwd * 0.35 * haut + Vector3(0, 0.04, 0),
			{"echelle": 0.3 + 0.25 * minf(haut, 1.6), "vitesse": 1.4})
	if float(etat["souffle"]) <= 0.0:
		etat["souffle"] = randf_range(3.5, 6.5)
		if float(etat["v"]) < 2.0 or float(etat["v"]) > 3.0:   # à l'arrêt, ou à l'effort
			pass   # souffle du cerf supprimé en passe 4 (pas assez beau / illisible) ; la buée reste utilisée au réveil

# ------------------------------------------------------------------ joueur, butin, dragon

## Le joueur reparaît : colonne de lueur d'esprit (anneau au sol + esprits qui montent), haute de ~4,5 m. Local : posée 3 m DEVANT lui, devant
## l'œil (pas d'aplat sur la caméra) ; avatar distant (`lacet` = NAN) : sur lui, vue de 5 à 8 m par les autres.
static func respawn(lieu: Vector3, lacet := NAN) -> void:
	if not RESPAWN_ACTIF or not actif():
		return
	var p := lieu
	var o := {"echelle": 1.0, "teinte": Color.WHITE, "fondu_oeil": false}
	if not is_nan(lacet):
		p += Vector3(-sin(lacet), 0.0, -cos(lacet)) * 3.0
	_fx("respawn_lueur", p, o)
	_fx("neige_gerbe", p + Vector3(0, 0.05, 0), {"echelle": 1.0, "teinte": Color(0.85, 0.95, 1.0, 0.9), "retard": 0.15})

## Le butin jaillit du corps : éclat doré franc (étoile, anneau, étincelles) au point d'ouverture.
static func butin(point: Vector3) -> void:
	if not BUTIN_ACTIF or not actif():
		return
	_fx("butin_or", point, {"echelle": 1.2, "teinte": Color.WHITE})
	_fx("butin_or", point + Vector3(0, 0.25, 0), {"echelle": 0.8, "teinte": Color(1, 0.9, 0.6, 1), "retard": 0.12})

## Remplace le nuage de particules du dragon (impact au sol) : un gros nuage de neige poussiéreuse. `nombre` (14 à 60) donne la taille.
static func poudre(pos: Vector3, nombre: int) -> bool:
	if not DRAGON_ACTIF or not actif():
		return false
	var e := remap(float(nombre), 14.0, 60.0, 0.6, 1.5)
	_fx("poussiere_os", pos - Vector3(0, 0.2, 0), {"echelle": e, "teinte": NEIGE})
	return true

## Les planches de cette famille portent `"monde": true` (CATALOGUE) : dessinées par la caméra du monde (shaders/pixel_fx_monde, repris de
## fx/pixelfx_combat 3e8bf071), la couche fine de la magie n'est jamais réveillée.
static func _fx(nom: String, pos: Vector3, opts: Dictionary) -> PixelFx:
	return PixelFx.jouer(nom, pos, opts)
