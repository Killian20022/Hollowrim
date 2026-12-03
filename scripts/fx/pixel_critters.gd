class_name PixelCritters
extends Node
## PETITES BÊTES D'AMBIANCE en sprites pixel (chantier fx/critters, 2026-12-02) : de quoi rendre le monde un peu habité, sans rien changer au jeu.
## Rattaché à PixelFX (PixelFx.charger, planches « monde » dessinées par la caméra du monde : même grain, même ps1_post, aucune couche fine).
##   corbeau   dehors, le jour : se POSE sur la neige (en arrivant du ciel), picore, s'ENVOLE à l'approche du joueur / d'un combat.
##   lièvre    dehors, le jour (pelage blanc d'hiver) : assis dans la neige, DÉTALE par bonds en zigzag si on approche.
##   rat       sous terre (crypte, grotte) : trotte et renifle sur le sol, FILE le long du sol si on approche, s'évanouit dans le mur.
##   phalène   la nuit, autour du feu du village : 3 au plus, orbite lente, se met à l'abri quand le vent forcit.
##   poisson   sur l'eau libre en vue, de temps en temps (toutes les 5-11 s) : un saut de ~0,9 s, une petite gerbe au départ et à la retombée.
## Règles : purement VISUEL et LOCAL (aucune réplication réseau, aucun CollisionObject, seulement des rayons de lecture du sol), POOL de PixelFx
## (PixelFx.jouer recycle ses nœuds), nombre PLAFONNÉ (MAX_BETES, plafonds par espèce) et rien quand PixelFx est déjà chargé (combat = peu de place).
## Jamais au milieu d'un combat : rien ne naît tant qu'un ennemi engagé est à moins de 25 m (ou qu'un coup a été reçu / donné récemment), et les bêtes
## déjà là prennent la fuite. Jamais d'effet permanent sur l'eau (le poisson est un événement ponctuel, comme le plouf d'une chute).
##
## Options : Options > Affichage > « Petites bêtes » (clé affichage/critters, ACTIVE PAR DÉFAUT, sous l'option « Effets PixelFX » qui coupe tout) ;
##   --sans-critters coupe ; --critters[=corbeau,lievre,rat,phalene,poisson] force (même en mode outil : tests, captures, films) ;
##   --critters-graine=N (aléa reproductible), --critters-densite=F (cadence des naissances x F : films / mesures).

const ExclusionsGroupes := preload("res://scripts/combat/exclusions_groupes.gd")   # lot R (HR-031) : listes d'exclusion en cache

const MAX_BETES := 10
const MAX_ESPECE := {"corbeau": 3, "lievre": 2, "rat": 3, "phalene": 3, "poisson": 1}
const MAX_FX_JEU := 22            # au-delà de ce nombre d'effets PixelFX actifs (combat, sorts), plus de naissance
## échelle de lecture par espèce (les sprites sont petits : un peu d'exagération pour qu'on les remarque à 10-15 m)
const ECHELLE := {"corbeau_pose": 2.0, "corbeau_vol": 2.1, "lievre_pose": 1.5, "lievre_court": 1.5, "rat_pose": 2.2, "rat_court": 2.2,
	"phalene": 2.6, "poisson_saut": 1.8}

class Bete:
	var esp := ""
	var etat := ""
	var pos := Vector3.ZERO
	var dir := Vector3.ZERO      # direction horizontale (unitaire)
	var vit := 0.0
	var vy := 0.0
	var t := 0.0                 # temps dans l'état
	var age := 0.0
	var fx: PixelFx
	var nom_fx := ""
	var cote := 1
	var op := 0.0                # opacité courante (fondu d'apparition / de sortie)
	var fin := false             # fondu de sortie en cours
	var mort := false
	var cible := Vector3.ZERO    # point d'atterrissage / centre d'orbite / départ du saut
	var phase := 0.0
	var plan := 0.0              # minuterie propre à l'espèce (prochain zigzag, prochaine trotte...)
	var sol_y := 0.0
	var t_sol := 0.0
	var feu: Node3D
	var fige := false            # essais / films : ne réagit à rien (reste posé)
	var op_pose := -1.0          # dernière opacité posée sur le sprite

var monde: Node
var joueur: CharacterBody3D
var betes: Array[Bete] = []
var rng := RandomNumberGenerator.new()
var _limite := {}                  # espèces autorisées par --critters=a,b (vide = toutes)
var _densite := 1.0
var _delai := {"corbeau": 3.0, "lievre": 6.0, "rat": 2.0, "phalene": 4.0, "poisson": 5.0}
var _t_combat := 0.0
var _combat := false
var _espace: PhysicsDirectSpaceState3D
var _jour := 1.0
var _dedans := false
var _lum := 1.0
## compteurs (tests, mesures)
var nees := {}
var fuites := 0
var refus_plafond := 0

static var instance: PixelCritters

# ------------------------------------------------------------------------------------------------ options

static func _arg_critters() -> String:
	for a in OS.get_cmdline_user_args():
		if a == "--critters":
			return "1"
		if a.begins_with("--critters="):
			return a.substr(11)
	return ""

static func actif() -> bool:
	if not PixelFx.actif or not PixelFxLoin.actif():   # option principale « Effets PixelFX » / --sans-pixelfx
		return false
	if OS.get_cmdline_user_args().has("--sans-critters"):
		return false
	if _arg_critters() != "":
		return true
	if Jeu.mode_outil():   # tests, captures, mesures : rien sans --critters (comme EnvMaison)
		return false
	Jeu.option("affichage", "pixelfx")   # (charge les options)
	return bool((Jeu.options["affichage"] as Dictionary).get("critters", true))

## Valeur de l'option (menu) : indépendante des arguments de ligne de commande.
static func actif_option() -> bool:
	Jeu.option("affichage", "pixelfx")
	return bool((Jeu.options["affichage"] as Dictionary).get("critters", true))

static func regler(v: bool) -> void:
	Jeu.option("affichage", "pixelfx")
	Jeu.regler("affichage", "critters", v)   # pris en compte au prochain chargement du monde

## Appelé par monde.gd (après EnvMaison.installer) : rien n'est créé si l'option est coupée (coût nul).
static func installer(monde_: Node) -> PixelCritters:
	if not actif():
		return null
	var c := PixelCritters.new()
	c.name = "PixelCritters"
	c.monde = monde_
	monde_.add_child(c)
	instance = c
	return c

func _ready() -> void:
	joueur = monde.joueur if monde != null and "joueur" in monde else null
	var v := _arg_critters()
	if v != "" and v != "1":
		for e in v.split(",", false):
			_limite[e] = true
	var graine := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--critters-graine="):
			rng.seed = int(a.substr(18))
			graine = true
		elif a.begins_with("--critters-densite="):
			_densite = maxf(float(a.substr(19)), 0.1)
	if not graine:
		rng.randomize()
	print("PIXELCRITTERS actif : ", ",".join(_limite.keys()) if not _limite.is_empty() else "corbeau,phalene")   # preuve dans user://logs/godot.log

func _exit_tree() -> void:
	for b in betes:
		_lacher(b)
	if instance == self:
		instance = null

## Espèces écrites mais RETIRÉES par défaut (note < 7 à la relecture : le lièvre se lit comme un lapin de dessin animé, blanc sur blanc) : seulement avec --critters=...,lievre.
const RETIREES := ["lievre", "poisson", "rat"]   # rat retiré le 2026-12-02 (trop peu lisible en crypte, note 5-6) ;   # poisson : le lac du jeu est gelé, un saut y jure (opt-in --critters=...,poisson)

func _permis(esp: String) -> bool:
	return _limite.has(esp) if not _limite.is_empty() else not RETIREES.has(esp)

# ------------------------------------------------------------------------------------------------ boucle

func _process(dt: float) -> void:
	if joueur == null or not is_instance_valid(joueur) or not joueur.is_inside_tree():
		return
	dt = minf(dt, 0.1)
	var cam: Camera3D = joueur.get("camera") if "camera" in joueur else null
	if cam == null:
		cam = get_viewport().get_camera_3d()
	var heure: float = monde.cycle.heure if monde.cycle != null else 12.0
	_jour = smoothstep(7.5, 10.0, heure) * (1.0 - smoothstep(16.5, 18.5, heure))
	_dedans = bool(monde._sous_terre_actif)
	_lum = PixelFxMonde.lum
	_t_combat -= dt
	if _t_combat <= 0.0:
		_t_combat = 0.25
		_combat = _detecter_combat()
	_espace = joueur.get_world_3d().direct_space_state
	_naissances(dt, cam)
	var p := joueur.global_position
	var i := betes.size() - 1
	while i >= 0:
		var b := betes[i]
		_vivre(b, dt, p, cam)
		if b.mort:
			_lacher(b)
			betes.remove_at(i)
		i -= 1

## Combat : un ennemi ENGAGÉ à moins de 25 m (réveillé, traque, attaque, tir...) ou touché depuis moins de 5 s, ou beaucoup d'effets PixelFX en cours.
func _detecter_combat() -> bool:
	if int(PixelFx.stats()["actifs"]) >= 16:
		return true
	var p := joueur.global_position
	for n in get_tree().get_nodes_in_group("ennemis"):
		if not (n is Node3D) or not is_instance_valid(n) or n.get("est_mort") == true:
			continue
		if (n as Node3D).global_position.distance_squared_to(p) > 625.0:
			continue
		var sans_coup = n.get("_t_sans_coup")
		if sans_coup != null and float(sans_coup) < 5.0:
			return true
		var e = n.get("etat")
		if e != null and n.get("vigilance") != null and typeof(e) == TYPE_INT and int(e) in [1, 3, 4, 5, 8, 9, 10, 11]:   # draugr : réveil, traque, attaque, titube, vise, appel...
			return true
	return false

func _compte(esp: String) -> int:
	var n := 0
	for b in betes:
		if b.esp == esp and not b.fin:
			n += 1
	return n

func _naissances(dt: float, cam: Camera3D) -> void:
	if _combat or int(PixelFx.stats()["actifs"]) >= MAX_FX_JEU:
		return
	for esp: String in _delai.keys():
		_delai[esp] -= dt
		if _delai[esp] > 0.0 or not _permis(esp):
			continue
		_delai[esp] = _intervalle(esp)
		if betes.size() >= MAX_BETES or _compte(esp) >= int(MAX_ESPECE[esp]):
			refus_plafond += 1
			continue
		var b := _naitre(esp, cam)
		if b != null:
			betes.append(b)
			nees[esp] = int(nees.get(esp, 0)) + 1

func _intervalle(esp: String) -> float:
	match esp:
		"corbeau": return rng.randf_range(6.0, 14.0) / _densite
		"lievre": return rng.randf_range(12.0, 26.0) / _densite
		"rat": return rng.randf_range(4.0, 9.0) / _densite
		"phalene": return rng.randf_range(2.0, 5.0) / _densite
		_: return rng.randf_range(5.0, 11.0) / _densite

# ------------------------------------------------------------------------------------------------ naissances

func _devant(cam: Camera3D) -> Vector3:
	var f := -cam.global_transform.basis.z if cam != null else Vector3.FORWARD
	f.y = 0.0
	return f.normalized() if f.length() > 0.01 else Vector3.FORWARD

## Point autour du joueur : cap choisi dans un cône devant la caméra (la bête naît là où on la verra), distance dans [d0, d1].
func _point(cam: Camera3D, d0: float, d1: float, cone: float, devant_pref := 0.75) -> Vector2:
	var f := _devant(cam)
	var a := atan2(f.x, f.z)
	if rng.randf() < devant_pref:
		a += rng.randf_range(-cone, cone)
	else:
		a = rng.randf() * TAU
	var d := rng.randf_range(d0, d1)
	var p := joueur.global_position
	return Vector2(p.x + sin(a) * d, p.z + cos(a) * d)

func _exclusions() -> Array[RID]:
	var ex: Array[RID] = [joueur.get_rid()]
	ExclusionsGroupes.ajouter(ex, get_tree(), "ennemis")
	return ex

func _eau(x: float, z: float) -> bool:
	if PixelFxEau.instance != null and is_instance_valid(PixelFxEau.instance) and PixelFxEau.instance.surface.is_valid():
		return not is_nan(float(PixelFxEau.instance.surface.call(x, z)))
	return false

## Terre ferme dégagée au point (x, z) dehors : renvoie le sol (y), NAN sinon (eau, toit, rocher, tronc...).
func _sol_dehors(x: float, z: float) -> float:
	if _eau(x, z):
		return NAN
	var h := float(monde.hauteur(x, z))
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, h + 9.0, z), Vector3(x, h - 3.0, z))
	q.exclude = _exclusions()
	var r := _espace.intersect_ray(q)
	if r.is_empty() or absf(float((r["position"] as Vector3).y) - h) > 0.45:
		return NAN
	return h

func _naitre(esp: String, cam: Camera3D) -> Bete:
	match esp:
		"corbeau":
			return _naitre_corbeau(cam) if not _dedans and _jour > 0.25 else null
		"lievre":
			return _naitre_lievre(cam) if not _dedans and _jour > 0.3 else null
		"rat":
			return _naitre_rat(cam) if _dedans else null
		"phalene":
			return _naitre_phalene() if not _dedans and _jour < 0.3 else null
		"poisson":
			return _naitre_poisson(cam) if not _dedans and _jour > 0.2 else null
	return null

func _neuve(esp: String, etat: String, pos: Vector3) -> Bete:
	var b := Bete.new()
	b.esp = esp
	b.etat = etat
	b.pos = pos
	return b

func _naitre_corbeau(cam: Camera3D) -> Bete:
	for essai in 4:
		var v := _point(cam, 9.0, 19.0, 0.9)
		var y := _sol_dehors(v.x, v.y)
		if is_nan(y):
			continue
		var site := Vector3(v.x, y, v.y)
		if rng.randf() < 0.65:   # il arrive du ciel, vient se poser (de loin, à contre-jour de la caméra : aucun surgissement)
			var d := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized()
			var b := _neuve("corbeau", "arrive", site - d * 34.0 + Vector3(0, 11.0, 0))
			b.cible = site
			b.dir = d
			b.vit = rng.randf_range(6.0, 7.5)
			return b
		# déjà posé, loin (>= 15 m) : apparition en fondu
		if joueur.global_position.distance_to(site) < 15.0:
			continue
		var b := _neuve("corbeau", "pose", site)
		b.cote = 1 if rng.randf() < 0.5 else -1
		return b
	return null

func _naitre_lievre(cam: Camera3D) -> Bete:
	for essai in 4:
		var v := _point(cam, 12.0, 21.0, 0.7)
		var y := _sol_dehors(v.x, v.y)
		if is_nan(y) or (Sol.matiere_en(v.x, v.y) != -1 and not Sol.est_neige(v.x, v.y)):   # sur la neige (carte de sol absente : accepté)
			continue
		var b := _neuve("lievre", "pose", Vector3(v.x, y, v.y))
		b.cote = 1 if rng.randf() < 0.5 else -1
		return b
	return null

func _naitre_rat(cam: Camera3D) -> Bete:
	var p := joueur.global_position
	for essai in 6:
		var a := rng.randf() * TAU
		if rng.randf() < 0.7:
			var f := _devant(cam)
			a = atan2(f.x, f.z) + rng.randf_range(-0.9, 0.9)
		var d := rng.randf_range(5.0, 10.5)
		var x := p.x + sin(a) * d
		var z := p.z + cos(a) * d
		var s := _sol_sous(Vector3(x, p.y + 1.4, z), p.y)
		if is_nan(s.y):
			continue
		# en vue : rien d'opaque entre l'œil et la bête
		var oeil := p + Vector3(0, 1.4, 0)
		var q := PhysicsRayQueryParameters3D.create(oeil, s + Vector3(0, 0.25, 0))
		q.exclude = _exclusions()
		if not _espace.intersect_ray(q).is_empty():
			continue
		var b := _neuve("rat", "pose", s)
		b.cote = 1 if rng.randf() < 0.5 else -1
		b.plan = rng.randf_range(1.5, 4.0)
		b.sol_y = s.y
		return b
	return null

## Sol sous `haut` (sous terre) : un point à plat dans 1,3 m de `y_ref`, sinon (NAN).
func _sol_sous(haut: Vector3, y_ref: float) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(haut, haut - Vector3(0, 3.2, 0))
	q.exclude = _exclusions()
	var r := _espace.intersect_ray(q)
	if r.is_empty() or (r["normal"] as Vector3).y < 0.85 or absf(float((r["position"] as Vector3).y) - y_ref) > 1.3:
		return Vector3(0, NAN, 0)
	return r["position"]

func _naitre_phalene() -> Bete:
	var feu := _feu_proche()
	if feu == null or _vent_fort():
		return null
	var b := _neuve("phalene", "orbite", feu.global_position + Vector3(2.0, 1.6, 0))
	b.feu = feu
	b.phase = rng.randf() * TAU
	b.dir = Vector3(1, 0, 0)
	b.plan = 1.0 if rng.randf() < 0.5 else -1.0   # sens de l'orbite
	return b

func _vent_fort() -> bool:
	return Vector3(FeuFixe.vent.x, 0, FeuFixe.vent.z).length() > 0.6

## Feu fixe (camp du village) le plus proche, visible, à 6-30 m du joueur.
func _feu_proche() -> Node3D:
	var meilleur: Node3D = null
	var dm := 900.0
	var p := joueur.global_position
	var feux: Array = []
	if "feu_pixels" in monde and is_instance_valid(monde.feu_pixels):
		feux.append(monde.feu_pixels)   # le feu de camp (FeuFixe.camp ne s'inscrit pas dans _actifs)
	feux.append_array(FeuFixe._actifs)
	for f in feux:
		if not is_instance_valid(f) or not f.is_inside_tree() or not f.is_visible_in_tree():
			continue
		var d2: float = f.global_position.distance_squared_to(p)
		if d2 < dm and d2 > 25.0:
			dm = d2
			meilleur = f
	return meilleur

func _naitre_poisson(cam: Camera3D) -> Bete:
	if PixelFxEau.instance == null or not is_instance_valid(PixelFxEau.instance) or not PixelFxEau.instance.surface.is_valid():
		return null
	var surf: Callable = PixelFxEau.instance.surface
	for essai in 8:
		var v := _point(cam, 8.0, 24.0, 0.45, 0.95)
		var y: float = surf.call(v.x, v.y)
		if is_nan(y):
			continue
		var libre := true   # eau libre sur 2 m autour (pas au bord, pas sous le pont)
		for o: Vector2 in [Vector2(1.8, 0), Vector2(-1.8, 0), Vector2(0, 1.8), Vector2(0, -1.8)]:
			if is_nan(float(surf.call(v.x + o.x, v.y + o.y))):
				libre = false
		if not libre:
			continue
		var b := _neuve("poisson", "saut", Vector3(v.x, y, v.y))
		var a := rng.randf() * TAU
		b.dir = Vector3(cos(a), 0, sin(a))
		b.cible = Vector3(v.x, y, v.y)
		return b
	return null

## Mise en scène (films, essais) : fait naître `esp` à `pos` sans passer par les règles de naissance (ni plafond d'espèce, ni combat).
## etat : "arrive" (corbeau : vient de `dir` inversé, 24 m avant) ; sinon posé / en orbite / au saut ; `dir` : cap du saut du poisson ou de l'arrivée.
func forcer(esp: String, pos: Vector3, etat := "", dir := Vector3.ZERO) -> Bete:
	var b: Bete = null
	var d := dir if dir != Vector3.ZERO else Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized()
	match esp:
		"corbeau":
			if etat == "arrive":
				b = _neuve("corbeau", "arrive", pos - d * 24.0 + Vector3(0, 9.0, 0))
				b.cible = pos
				b.dir = d
				b.vit = 7.0
			else:
				b = _neuve("corbeau", "pose", pos)
				b.cote = 1 if rng.randf() < 0.5 else -1
		"lievre":
			b = _neuve("lievre", "pose", pos)
			b.cote = 1 if rng.randf() < 0.5 else -1
		"rat":
			var s := _sol_sous(pos + Vector3(0, 1.4, 0), pos.y)
			b = _neuve("rat", "pose", s if not is_nan(s.y) else pos)
			b.sol_y = b.pos.y
			b.plan = rng.randf_range(1.0, 2.5)
			b.cote = 1 if rng.randf() < 0.5 else -1
		"phalene":
			var feu := _feu_proche()
			if feu == null:
				return null
			b = _neuve("phalene", "orbite", feu.global_position + Vector3(2.0, 1.6, 0))
			b.feu = feu
			b.phase = rng.randf() * TAU
			b.plan = 1.0 if rng.randf() < 0.5 else -1.0
		"poisson":
			b = _neuve("poisson", "saut", pos)
			b.dir = d
			b.cible = pos
	if b == null:
		return null
	betes.append(b)
	nees[esp] = int(nees.get(esp, 0)) + 1
	return b

# ------------------------------------------------------------------------------------------------ vie des bêtes

func _lacher(b: Bete) -> void:
	if b.fx != null and is_instance_valid(b.fx) and b.fx.joue(b.nom_fx, null):
		b.fx.arreter()
	b.fx = null

func _teinte() -> Color:
	var l := maxf(_lum, 0.8) if _dedans else _lum   # sous terre : les bêtes restent lisibles (la pierre est sombre)
	return Color(l, l, l * 1.04, 1.0)

## Pose le sprite `nom` (le sens gauche = « nom_g » selon `b.cote`) ; ne refait rien si c'est déjà lui.
func _sprite(b: Bete, nom: String, vitesse := 1.0) -> void:
	var plein := nom + ("_g" if b.cote < 0 and nom != "phalene" else "")
	if b.fx != null and b.nom_fx == plein and is_instance_valid(b.fx) and b.fx.joue(plein, null):
		return
	_lacher(b)
	b.nom_fx = plein
	b.fx = PixelFx.jouer(plein, b.pos, {"parent": self, "boucle": true, "echelle": float(ECHELLE.get(nom, 1.0)), "vitesse": vitesse,
		"teinte": _teinte(), "fondu_oeil": true})
	if b.fx == null:
		b.mort = true
		return
	b.op_pose = b.op
	b.fx.opacite(b.op)

func _cote_de(dir: Vector3, cam: Camera3D, actuel: int) -> int:
	if cam == null:
		return actuel
	var s := dir.dot(cam.global_transform.basis.x)
	return actuel if absf(s) < 0.2 else (1 if s > 0.0 else -1)

func _vivre(b: Bete, dt: float, p: Vector3, cam: Camera3D) -> void:
	b.age += dt
	b.t += dt
	# fondus : apparition 0,5 s, sortie 0,6 s
	var op_cible := 0.0 if b.fin else 1.0
	b.op = move_toward(b.op, op_cible, dt / (0.6 if b.fin else 0.5))
	if b.fin and b.op <= 0.0:
		b.mort = true
		return
	var dh := Vector2(b.pos.x - p.x, b.pos.z - p.z).length()
	# lieux : une bête de dehors ne survit pas à l'entrée sous terre (et inversement) ; le feu / le vent chassent les phalènes
	if (b.esp == "rat") != _dedans and b.esp != "poisson":
		_partir(b)
	match b.esp:
		"corbeau": _corbeau(b, dt, p, dh, cam)
		"lievre": _lievre(b, dt, p, dh, cam)
		"rat": _rat(b, dt, p, dh, cam)
		"phalene": _phalene(b, dt, p, dh, cam)
		"poisson": _poisson(b, dt, p, dh, cam)
	if b.mort or b.fx == null or not is_instance_valid(b.fx):
		return
	b.fx.global_position = b.pos
	if absf(b.op_pose - b.op) > 0.02 or (b.op != b.op_pose and (b.op >= 1.0 or b.op <= 0.0)):
		b.op_pose = b.op
		b.fx.opacite(b.op)

func _partir(b: Bete) -> void:
	b.fin = true

## Menace : le joueur approche (course : de plus loin), ou un combat se déclenche près de la bête.
func _menace(b: Bete, p: Vector3, dh: float, rayon: float, rayon_course: float) -> bool:
	if b.fige:
		return false
	if dh < rayon:
		return true
	if dh < rayon_course and joueur.velocity.length() > 4.8:
		return true
	return _combat and dh < 28.0

func _loin_de(b: Bete, p: Vector3, ecart: float) -> Vector3:
	var d := Vector3(b.pos.x - p.x, 0, b.pos.z - p.z)
	d = d.normalized() if d.length() > 0.05 else Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized()
	return d.rotated(Vector3.UP, rng.randf_range(-ecart, ecart))

# ---- corbeau

func _corbeau(b: Bete, dt: float, p: Vector3, dh: float, cam: Camera3D) -> void:
	match b.etat:
		"pose":
			b.pos.y = float(monde.hauteur(b.pos.x, b.pos.z))
			_sprite(b, "corbeau_pose")
			if _menace(b, p, dh, 7.0, 11.0):
				b.etat = "vol"
				b.t = 0.0
				b.dir = _loin_de(b, p, 0.6)
				b.vit = rng.randf_range(5.0, 6.5)
				b.vy = 4.0
				b.cote = _cote_de(b.dir, cam, b.cote)
				fuites += 1
			elif dh > 42.0 or b.age > 70.0:
				b.fin = true
		"arrive":
			var v := Vector3(b.cible.x - b.pos.x, 0, b.cible.z - b.pos.z)
			var reste := v.length()
			b.dir = v.normalized() if reste > 0.01 else b.dir
			b.cote = _cote_de(b.dir, cam, b.cote)
			_sprite(b, "corbeau_vol")
			b.pos += b.dir * b.vit * dt
			var ratio := clampf(reste / 34.0, 0.0, 1.0)   # descente douce jusqu'au sol, freinage à la fin
			b.pos.y = b.cible.y + 0.45 + 11.0 * ratio * ratio
			if reste < 4.0:
				b.vit = maxf(b.vit * (1.0 - dt * 1.2), 2.0)
			if _menace(b, p, dh, 6.0, 8.0) or dh < 5.0:
				b.etat = "vol"
				b.t = 0.0
				b.dir = _loin_de(b, p, 0.5)
				b.vy = 3.0
			elif reste < 0.7:
				b.etat = "pose"
				b.t = 0.0
				b.pos = b.cible
				b.cote = 1 if rng.randf() < 0.5 else -1
		"vol":
			_sprite(b, "corbeau_vol")
			b.cote = _cote_de(b.dir, cam, b.cote)
			b.pos += b.dir * b.vit * dt
			var sol := float(monde.hauteur(b.pos.x, b.pos.z))
			var haut := b.pos.y - sol
			b.vy = lerpf(b.vy, 3.0 if haut < 9.0 else 0.0, minf(dt * 2.0, 1.0))
			b.pos.y += b.vy * dt + sin(b.age * 5.0) * 0.012
			b.vit = minf(b.vit + dt * 0.8, 8.0)
			if b.t > 6.5 or dh > 46.0:
				b.fin = true

# ---- lièvre

func _lievre(b: Bete, dt: float, p: Vector3, dh: float, cam: Camera3D) -> void:
	match b.etat:
		"pose":
			b.pos.y = float(monde.hauteur(b.pos.x, b.pos.z))
			_sprite(b, "lievre_pose")
			if _menace(b, p, dh, 8.5, 13.0):
				b.etat = "fuite"
				b.t = 0.0
				b.dir = _loin_de(b, p, 0.45)
				b.vit = 8.5
				b.plan = rng.randf_range(0.8, 1.4)
				b.cote = _cote_de(b.dir, cam, b.cote)
				fuites += 1
			elif dh > 40.0 or b.age > 90.0:
				b.fin = true
		"fuite":
			b.cote = _cote_de(b.dir, cam, b.cote)
			_sprite(b, "lievre_court", 1.0)
			b.plan -= dt
			if b.plan <= 0.0:   # zigzag : change de cap de temps en temps
				b.plan = rng.randf_range(0.8, 1.5)
				b.dir = b.dir.rotated(Vector3.UP, rng.randf_range(-0.7, 0.7))
			# un tronc ou un rocher devant : on contourne ; encerclé : le lièvre disparaît derrière
			var ahead := b.pos + b.dir * 1.3 + Vector3(0, 0.35, 0)
			var q := PhysicsRayQueryParameters3D.create(b.pos + Vector3(0, 0.35, 0), ahead)
			q.exclude = _exclusions()
			var essais := 0
			while not _espace.intersect_ray(q).is_empty() and essais < 4:
				b.dir = b.dir.rotated(Vector3.UP, 0.9 * (1.0 if essais % 2 == 0 else -1.7))
				ahead = b.pos + b.dir * 1.3 + Vector3(0, 0.35, 0)
				q.to = ahead
				essais += 1
			if essais >= 4 or _eau(ahead.x, ahead.z):
				b.fin = true
			b.pos += b.dir * b.vit * dt
			b.phase += dt * TAU / 0.42
			var bond := maxf(sin(b.phase), 0.0)
			b.pos.y = float(monde.hauteur(b.pos.x, b.pos.z)) + bond * 0.55
			if b.t > 5.5 or dh > 30.0:
				b.fin = true

# ---- rat

func _rat(b: Bete, dt: float, p: Vector3, dh: float, cam: Camera3D) -> void:
	# suit le sol (rayon 10 fois par seconde, lissé)
	b.t_sol -= dt
	if b.t_sol <= 0.0:
		b.t_sol = 0.1
		var s := _sol_sous(Vector3(b.pos.x, b.sol_y + 0.6, b.pos.z), b.sol_y)
		if is_nan(s.y):
			b.fin = true   # plus de sol (bord, marche) : le rat file dans l'ombre
			b.op = minf(b.op, 0.5)
		else:
			b.sol_y = s.y
	b.pos.y = lerpf(b.pos.y, b.sol_y, minf(dt * 14.0, 1.0))
	match b.etat:
		"pose":
			_sprite(b, "rat_pose")
			b.plan -= dt
			if _menace(b, p, dh, 3.6, 6.0):
				_rat_fuir(b, p, cam)
			elif b.plan <= 0.0:
				b.etat = "trotte"
				b.t = 0.0
				b.dir = Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU)
				b.vit = 2.3
				b.plan = rng.randf_range(0.7, 1.6)   # durée de la trotte
		"trotte":
			b.cote = _cote_de(b.dir, cam, b.cote)
			_sprite(b, "rat_court")
			if _menace(b, p, dh, 3.6, 6.0):
				_rat_fuir(b, p, cam)
			elif not _rat_avancer(b, dt) or b.t > b.plan:
				b.etat = "pose"
				b.t = 0.0
				b.plan = rng.randf_range(1.5, 4.5)
		"fuite":
			b.cote = _cote_de(b.dir, cam, b.cote)
			_sprite(b, "rat_court", 1.0)
			if not _rat_avancer(b, dt):
				# acculé : il tourne, sinon il s'évanouit au pied du mur
				var ok := false
				for ang: float in [0.9, -0.9, 1.7, -1.7]:
					var d2 := b.dir.rotated(Vector3.UP, ang)
					if _rat_libre(b, d2):
						b.dir = d2
						ok = true
						break
				if not ok:
					b.fin = true
			if b.t > 3.2 or (dh > 9.0 and b.t > 1.0):
				b.fin = true

func _rat_fuir(b: Bete, p: Vector3, cam: Camera3D) -> void:
	b.etat = "fuite"
	b.t = 0.0
	b.vit = 5.0
	var d := _loin_de(b, p, 0.5)
	for ang: float in [0.0, 0.6, -0.6, 1.2, -1.2, 2.0, -2.0]:
		var d2 := d.rotated(Vector3.UP, ang)
		if _rat_libre(b, d2):
			b.dir = d2
			break
	b.cote = _cote_de(b.dir, cam, b.cote)
	fuites += 1

## Rien d'opaque à 0,7 m devant le rat (rayon à hauteur de museau).
func _rat_libre(b: Bete, dir: Vector3) -> bool:
	var o := b.pos + Vector3(0, 0.18, 0)
	var q := PhysicsRayQueryParameters3D.create(o, o + dir * 0.7)
	q.exclude = _exclusions()
	return _espace.intersect_ray(q).is_empty()

func _rat_avancer(b: Bete, dt: float) -> bool:
	if not _rat_libre(b, b.dir):
		return false
	b.pos += b.dir * b.vit * dt
	return true

# ---- phalène

func _phalene(b: Bete, dt: float, p: Vector3, dh: float, cam: Camera3D) -> void:
	if b.feu == null or not is_instance_valid(b.feu) or _jour > 0.45 or _vent_fort():
		b.fin = true
	_sprite(b, "phalene")
	if b.feu != null and is_instance_valid(b.feu):
		var c := b.feu.global_position + Vector3(0, 1.5, 0)
		b.phase += dt * (1.1 + 0.5 * sin(b.age * 0.7)) * b.plan
		var r := 0.9 + 0.45 * sin(b.age * 0.9 + b.phase * 0.3) + 0.15 * sin(b.age * 3.1)
		var cible := c + Vector3(cos(b.phase) * r, 0.45 * sin(b.age * 1.3 + 1.0) + 0.1 * sin(b.age * 7.0), sin(b.phase) * r)
		b.pos = b.pos.lerp(cible, minf(dt * 4.0, 1.0))
	if dh > 36.0:
		b.fin = true

# ---- poisson

const SAUT_T := 0.9
const SAUT_L := 1.7
const SAUT_H := 0.8

func _poisson(b: Bete, dt: float, p: Vector3, dh: float, cam: Camera3D) -> void:
	b.op = 1.0 if not b.fin else b.op
	var u := clampf(b.t / SAUT_T, 0.0, 1.0)
	if b.phase == 0.0:   # départ : gerbe
		b.phase = 1.0
		PixelFxMonde.eau_pas(b.cible, 1.0)
	b.cote = _cote_de(b.dir, cam, b.cote) if b.t < 0.05 else b.cote
	if b.fx == null:
		# 5 images (0,5 s) étalées sur la durée du saut : nez en haut -> à l'horizontale -> nez en bas
		var plein := "poisson_saut" + ("_g" if b.cote < 0 else "")
		b.nom_fx = plein
		b.fx = PixelFx.jouer(plein, b.pos, {"parent": self, "boucle": false, "echelle": float(ECHELLE["poisson_saut"]), "vitesse": 0.5 / SAUT_T,
			"teinte": _teinte(), "fondu_oeil": true})
		if b.fx == null:
			b.mort = true
			return
	b.pos = b.cible + b.dir * (SAUT_L * (u - 0.5)) + Vector3(0, 0.1 + 4.0 * SAUT_H * u * (1.0 - u), 0)
	if b.t >= SAUT_T:
		PixelFxMonde.eau_pas(b.cible + b.dir * (SAUT_L * 0.5), 1.1)
		b.mort = true
