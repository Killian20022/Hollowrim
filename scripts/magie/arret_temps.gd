class_name ArretTemps
extends Node
## SORT « ARRÊT DU TEMPS » (école esprit, data/sorts/arret_temps.tres, portée ARRET_TEMPS). Coûte TOUTE la mana (lançable seulement barre pleine),
## recharge 65 s (60 s après la fin de l'effet). Pendant DUREE secondes les ENNEMIS sont figés, pas le lanceur ni ses alliés (pas de time_scale global) :
##  - ennemis / créatures / bêtes (groupes « ennemis », « bete_quat », « faune ») : process_mode DISABLED (IA, animation, physique de pas, tweens, statuts) ;
##    leur collision est gardée (disable_mode KEEP_ACTIVE) : on peut les frapper. Les nouveaux ennemis apparus pendant l'arrêt sont figés aussi ;
##  - projectiles ENNEMIS (flèches, givre, sorts du mage) en vol : figés en l'air (les projectiles du joueur et des alliés continuent) ;
##  - ragdolls en mouvement (PhysicalBone3D), objets physiques en mouvement (RigidBody3D, hors objet tenu en télékinésie) : gelés sur place,
##    vitesses rendues à la reprise ; les objets qu'on lance après le début de l'arrêt sont libres ;
##  - particules (GPU/CPU, hors joueur et ses sorts), planches PixelFX en cours (flammes, poussières), sons 3D des figés : en pause.
## COUPS SUR UN ENNEMI FIGÉ : les dégâts s'appliquent tout de suite (PV, chiffres, mort immédiate avec ragdoll libre) ; l'élan de recul
## (`_recul` des draugr) est mémorisé par l'ennemi et le projette À LA REPRISE ; l'animation de réaction ne se joue qu'à la reprise.
## COOP : l'hôte décide (EV_DEMANDE d'un invité -> validation -> EV_DEBUT diffusé à tous, lanceur compris) ; chaque machine fige ses propres
## ennemis (marionnettes comprises) et copies de projectiles ennemis ; alliés libres. Solo : même code, sans réseau.
## VISUEL : planche PixelFX « arret_temps » (arcane/time-stop) devant le lanceur ; post-traitement (shaders/ps1_post.gdshader) : inversion brève,
## onde partie du centre qui « gèle » l'image en gris-bleu à paliers, flash blanc à la reprise. `--sans-pixelfx` ne coupe que la planche.
## SONS : assets/sons/arret_temps/ (lancement, bourdon + tic-tac 5 s, reprise, cri) ; le CRI est lu dans cri_arret_temps.ogg|wav s'il existe,
## sinon cri_arret_temps_provisoire.wav (voix de synthèse). Voir docs/ARRET_TEMPS.md.

const ID := "arret_temps"
const DUREE := 5.0
const EV_DEMANDE := "arret_demande"
const EV_DEBUT := "arret_debut"
const GROUPES_FIGES := ["ennemis", "bete_quat", "faune"]
const DIST_HORLOGE := 3.4          # m devant l'œil : l'horloge PixelFX
const DUREE_ONDE := 0.85           # s : l'onde traverse l'écran
const DUREE_INVERSION := 0.32
const DUREE_REPRISE := 0.3
const PERIODE_VERIF := 0.25
const DELAI_MIN_PAIR_MS := 4000

static var _inst: ArretTemps
## Journal (tests) : [instant ms, texte].
static var journal: Array = []
static var _abonne := false

var _reste := 0.0
var _t := 0.0
var _fin_t := -1.0                 # temps écoulé depuis la reprise (flash)
var _qui := 1
var _local := false
var _pos := Vector3.ZERO
var _gele := {}                    # instance_id -> {n, mode, col, part, son}
var _os := []                      # [{rid, mode, lin, ang}]
var _corps := []                   # [{n, lin, ang}]
var _fx := []                      # PixelFx mis en pause
var _particules := []              # [{n, v}]
var _horloge: Node
var _mat: ShaderMaterial
var _verif := 0.0
var _etiquette: Label
var _calque: CanvasLayer
var _sons: Array = []
var _derniere_demande := {}        # hôte : pair -> ms
var nb_figes := 0

# ------------------------------------------------------------------ API statique

static func obtenir() -> ArretTemps:
	if _inst != null and is_instance_valid(_inst) and not _inst.is_queued_for_deletion():
		return _inst
	var arbre := Engine.get_main_loop() as SceneTree
	if arbre == null:
		return null
	var n := ArretTemps.new()
	n.name = "ArretTemps"
	_inst = n
	var s: Node = arbre.current_scene if arbre.current_scene != null else arbre.root
	if s.is_node_ready():
		s.add_child(n)
	else:
		s.add_child.call_deferred(n)
	return n

static func actif() -> bool:
	return _inst != null and is_instance_valid(_inst) and _inst._reste > 0.0

static func reste() -> float:
	return maxf(_inst._reste, 0.0) if actif() else 0.0

## Un nœud figé par le sort ? (tests, HUD)
static func est_fige(n: Node) -> bool:
	return actif() and _inst._gele.has(n.get_instance_id())

## "" = lançable ; sinon la raison du refus (HUD / MainSort).
static func refus(joueur: Node) -> String:
	if joueur == null:
		return "Impossible maintenant."
	if actif():
		return "Le temps est déjà arrêté."
	if float(joueur.get("mana")) < float(joueur.get("mana_max")) - 0.01:
		return "Pas assez de mana : la barre doit être pleine."
	return ""

## Lancement par le joueur LOCAL (MainSort._lancer) : la mana est déjà payée. `oeil` / `avant` = caméra du lanceur.
static func lancer(oeil: Vector3, avant: Vector3, joueur: Node = null) -> void:
	var a := obtenir()
	if a == null:
		return
	var r: Node = ReseauProjectiles.reseau()
	if ReseauProjectiles.en_ligne() and not ReseauProjectiles.est_hote():
		r.envoyer_evenement(EV_DEMANDE, r.mon_id(), {"p": oeil, "d": avant})
		return
	var qui: int = r.mon_id() if r != null else 1
	a._demarrer(qui, oeil, avant, DUREE, joueur)
	if ReseauProjectiles.en_ligne():
		r.envoyer_evenement(EV_DEBUT, qui, {"p": oeil, "d": avant, "duree": DUREE})

static func _noter(t: String) -> void:
	journal.append([Time.get_ticks_msec(), t])
	if journal.size() > 200:
		journal.pop_front()

# ------------------------------------------------------------------ cycle de vie

func _ready() -> void:
	process_priority = 50
	if not _abonne:
		var r: Node = ReseauProjectiles.reseau()
		if r != null and r.has_method("abonner"):
			r.abonner(EV_DEMANDE, _sur_demande)
			r.abonner(EV_DEBUT, _sur_debut)
			_abonne = true

func _exit_tree() -> void:
	if _reste > 0.0:
		_liberer(false)
	if _inst == self:
		_inst = null
		_abonne = false

func _sur_demande(expediteur: int, _id: Variant, d: Variant) -> void:
	if not ReseauProjectiles.est_hote() or not (d is Dictionary):
		return
	var r: Node = ReseauProjectiles.reseau()
	if r == null or not r.registre.a(expediteur):
		return
	var maintenant := Time.get_ticks_msec()
	if _reste > 0.0 or maintenant - int(_derniere_demande.get(expediteur, -100000)) < DELAI_MIN_PAIR_MS:
		return
	_derniere_demande[expediteur] = maintenant
	var oeil: Vector3 = d.get("p", Vector3.ZERO)
	var avant: Vector3 = d.get("d", Vector3.FORWARD)
	_demarrer(expediteur, oeil, avant, DUREE, null)
	r.envoyer_evenement(EV_DEBUT, expediteur, {"p": oeil, "d": avant, "duree": DUREE})

func _sur_debut(expediteur: int, id: Variant, d: Variant) -> void:
	if expediteur != 1 or not (d is Dictionary) or _reste > 0.0:
		return   # seul l'hôte déclenche
	_demarrer(int(id), d.get("p", Vector3.ZERO), d.get("d", Vector3.FORWARD), clampf(float(d.get("duree", DUREE)), 1.0, 8.0), null)

# ------------------------------------------------------------------ déclenchement

func _demarrer(qui: int, oeil: Vector3, avant: Vector3, duree: float, joueur: Node) -> void:
	if _reste > 0.0:
		return
	var arbre := get_tree()
	if arbre == null:
		return
	_qui = qui
	var r: Node = ReseauProjectiles.reseau()
	_local = (r == null or not r.est_en_ligne()) or qui == r.mon_id()
	_pos = oeil
	_reste = duree
	_t = 0.0
	_fin_t = -1.0
	_verif = 0.0
	nb_figes = 0
	_mat = null
	_figer_tout(joueur if _local else null)
	arbre.node_added.connect(_noeud_ajoute)
	_effets_debut(oeil, avant)
	_noter("début qui=%d local=%s figés=%d os=%d corps=%d fx=%d particules=%d" % [qui, _local, nb_figes, _os.size(), _corps.size(), _fx.size(), _particules.size()])

func _process(dt: float) -> void:
	if _fin_t >= 0.0:
		_fin_t += dt
		_poser_post(0.0, -1.0, 0.0, clampf(1.0 - _fin_t / DUREE_REPRISE, 0.0, 1.0) * 0.55)
		if _fin_t >= DUREE_REPRISE:
			_fin_t = -1.0
			_poser_post(0.0, -1.0, 0.0, 0.0)
		return
	if _reste <= 0.0:
		return
	_t += dt
	_reste -= dt
	var gel := clampf(_t / 0.12, 0.0, 1.0)
	if _reste < 0.35:
		gel = clampf(_reste / 0.35, 0.0, 1.0)   # le gris se retire juste avant la reprise
	var onde := clampf(_t / DUREE_ONDE, 0.0, 1.0) * 1.7
	var inv := clampf(1.0 - _t / DUREE_INVERSION, 0.0, 1.0)
	_poser_post(gel, onde if onde < 1.65 else -1.0, inv * inv, 0.0)
	if _etiquette != null:
		_etiquette.text = "TEMPS ARRÊTÉ  %.1f s" % maxf(_reste, 0.0)
	_verif += dt
	if _verif >= PERIODE_VERIF:
		_verif = 0.0
		_reverifier()
	if _reste <= 0.0:
		_liberer(true)

func _poser_post(gel: float, onde: float, inv: float, flash: float) -> void:
	if _mat == null or not is_instance_valid(_mat):
		_mat = RetourImpact.post(self)
	if _mat == null:
		return
	_mat.set_shader_parameter("arret_gel", gel)
	_mat.set_shader_parameter("arret_onde", onde)
	_mat.set_shader_parameter("arret_inv", inv)
	_mat.set_shader_parameter("arret_flash", flash)

# ------------------------------------------------------------------ figer

func _figer_tout(joueur: Node) -> void:
	var arbre := get_tree()
	var tenus: Array = []
	if joueur != null:
		var m: Variant = joueur.get("mains")
		var mg: Variant = m.get("magie") if m != null else null
		var tk: Variant = mg.get("tk") if mg != null else null
		if tk != null:
			for c in ["gauche", "droite"]:
				var o: Variant = tk.objet_tenu(c)
				if o != null:
					tenus.append(o)
	# ennemis, créatures
	for g in GROUPES_FIGES:
		for n in arbre.get_nodes_in_group(g):
			if n is Node3D and not _est_mort(n):
				_figer_noeud(n)
	# projectiles ennemis en vol
	var racine: Node = arbre.current_scene if arbre.current_scene != null else arbre.root
	for p in racine.find_children("*", "Projectile", true, false):
		_figer_projectile(p)
	# ragdolls et objets physiques en mouvement
	for b in racine.find_children("*", "PhysicalBone3D", true, false):
		_figer_os(b)
	for rb in racine.find_children("*", "RigidBody3D", true, false):
		if not tenus.has(rb):
			_figer_corps(rb)
	# particules (hors joueur et ses sorts), planches PixelFX (hors l'horloge du sort)
	for t in ["GPUParticles3D", "CPUParticles3D"]:
		for pa in racine.find_children("*", t, true, false):
			_figer_particules(pa)
	for fx in PixelFx._en_cours:
		if is_instance_valid(fx) and fx.is_processing():
			(fx as Node).set_process(false)
			_fx.append(fx)

func _est_mort(n: Node) -> bool:
	var v: Variant = n.get("est_mort")
	if v is bool and v:
		return true
	if n.has_method("vivant") and not n.vivant():
		return true
	var e: Variant = n.get("etat")
	var m: Variant = n.get("MORT")
	return e != null and m != null and e == m

func _figer_noeud(n: Node) -> void:
	var id := n.get_instance_id()
	if _gele.has(id) or n.process_mode == Node.PROCESS_MODE_DISABLED:
		return   # déjà figé ; ou gelé par SalleActive (hors de la salle active) : on n'y touche pas
	var e := {"n": n, "mode": n.process_mode, "col": [], "part": [], "son": []}
	var tous: Array = [n]
	tous.append_array(n.find_children("*", "", true, false))
	for c in tous:
		if c is CollisionObject3D:
			e["col"].append([c, (c as CollisionObject3D).disable_mode])
			(c as CollisionObject3D).disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE   # reste frappable
		elif c is GPUParticles3D or c is CPUParticles3D:
			e["part"].append([c, float(c.speed_scale)])
			c.speed_scale = 0.0
		elif c is AudioStreamPlayer3D or c is AudioStreamPlayer:
			e["son"].append([c, bool(c.stream_paused)])
			c.stream_paused = true
	n.process_mode = Node.PROCESS_MODE_DISABLED
	_gele[id] = e
	nb_figes += 1

func _projectile_hostile(p: Node) -> bool:
	if p is ProjectileSort:
		return (p as ProjectileSort).vise == "joueur"
	return String(p.get("genre")) != "fleche_joueur"

func _figer_projectile(p: Node) -> void:
	if not (p is Projectile) or bool(p.get("plantee")) or not _projectile_hostile(p):
		return
	var id := p.get_instance_id()
	if _gele.has(id) or p.process_mode == Node.PROCESS_MODE_DISABLED:
		return
	_gele[id] = {"n": p, "mode": p.process_mode, "col": [], "part": [], "son": []}
	p.process_mode = Node.PROCESS_MODE_DISABLED
	nb_figes += 1

func _figer_os(b: PhysicalBone3D) -> void:
	var rid := b.get_rid()
	if not rid.is_valid() or PhysicsServer3D.body_get_mode(rid) != PhysicsServer3D.BODY_MODE_RIGID:
		return
	var lin: Vector3 = PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY)
	var ang: Vector3 = PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY)
	if lin.length() < 0.15 and ang.length() < 0.3:
		return   # déjà au repos
	_os.append({"b": b, "rid": rid, "lin": lin, "ang": ang})
	PhysicsServer3D.body_set_mode(rid, PhysicsServer3D.BODY_MODE_STATIC)

func _figer_corps(rb: RigidBody3D) -> void:
	if rb.freeze or rb.sleeping or _protege(rb):
		return
	if rb.linear_velocity.length() < 0.15 and rb.angular_velocity.length() < 0.3:
		return
	_corps.append({"n": rb, "lin": rb.linear_velocity, "ang": rb.angular_velocity, "mode": rb.freeze_mode})
	rb.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	rb.freeze = true

func _figer_particules(pa: Node) -> void:
	if _protege(pa) or float(pa.get("speed_scale")) <= 0.0:
		return
	_particules.append({"n": pa, "v": float(pa.get("speed_scale"))})
	pa.set("speed_scale", 0.0)

## Joueur, avatars, projectiles du joueur, magie : jamais figés (arbre au-dessus du nœud).
func _protege(n: Node) -> bool:
	var p: Node = n
	var prof := 0
	while p != null and prof < 24:
		if p.is_in_group("joueur_local") or p.is_in_group("projectiles_joueur") or p is GestionMagie or p is PixelFx:
			return true
		if p is CharacterBody3D and "est_local" in p:
			return true   # joueur local ou avatar d'un allié
		if p is Projectile and not _projectile_hostile(p):
			return true
		p = p.get_parent()
		prof += 1
	return false

func _noeud_ajoute(n: Node) -> void:
	if n is Projectile:
		_figer_nouveau.call_deferred(n)
	elif n is CharacterBody3D:
		_figer_nouveau.call_deferred(n)

func _figer_nouveau(n: Node) -> void:
	if _reste <= 0.0 or not is_instance_valid(n) or not n.is_inside_tree():
		return
	if n is Projectile:
		_figer_projectile(n)
		return
	for g in GROUPES_FIGES:
		if n.is_in_group(g) and not _est_mort(n):
			_figer_noeud(n)
			return

## Un ennemi dégelé par SalleActive / réveillé pendant l'arrêt est refigé ; les nœuds libérés sont oubliés.
func _reverifier() -> void:
	for id in _gele.keys():
		var e: Dictionary = _gele[id]
		var n: Node = e["n"]
		if not is_instance_valid(n):
			_gele.erase(id)
		elif n.process_mode != Node.PROCESS_MODE_DISABLED and n.get("_gele") != true:
			n.process_mode = Node.PROCESS_MODE_DISABLED

# ------------------------------------------------------------------ reprise

func _liberer(avec_effets: bool) -> void:
	_reste = 0.0
	var arbre := get_tree()
	if arbre != null and arbre.node_added.is_connected(_noeud_ajoute):
		arbre.node_added.disconnect(_noeud_ajoute)
	for id in _gele.keys():
		var e: Dictionary = _gele[id]
		var n: Node = e["n"]
		if not is_instance_valid(n):
			continue
		for c in e["col"]:
			if is_instance_valid(c[0]):
				(c[0] as CollisionObject3D).disable_mode = c[1]
		for c in e["part"]:
			if is_instance_valid(c[0]):
				c[0].speed_scale = c[1]
		for c in e["son"]:
			if is_instance_valid(c[0]):
				c[0].stream_paused = c[1]
		if n.get("_gele") == true and n.get("_mode_avant") != null:
			n.set("_mode_avant", e["mode"])   # SalleActive l'a gelé pendant l'arrêt : c'est elle qui rendra le mode
		else:
			n.process_mode = e["mode"]
	_gele.clear()
	for o in _os:
		if is_instance_valid(o["b"]):
			PhysicsServer3D.body_set_mode(o["rid"], PhysicsServer3D.BODY_MODE_RIGID)
			PhysicsServer3D.body_set_state(o["rid"], PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, o["lin"])
			PhysicsServer3D.body_set_state(o["rid"], PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, o["ang"])
	_os.clear()
	for c in _corps:
		var rb: RigidBody3D = c["n"] if is_instance_valid(c["n"]) else null
		if rb != null:
			rb.freeze = false
			rb.freeze_mode = c["mode"]
			rb.linear_velocity = c["lin"]
			rb.angular_velocity = c["ang"]
	_corps.clear()
	for p in _particules:
		if is_instance_valid(p["n"]):
			p["n"].set("speed_scale", p["v"])
	_particules.clear()
	for fx in _fx:
		if is_instance_valid(fx):
			(fx as Node).set_process(true)
	_fx.clear()
	if _calque != null and is_instance_valid(_calque):
		_calque.queue_free()
	_calque = null
	_etiquette = null
	for s in _sons:
		if is_instance_valid(s) and s.has_method("stop"):
			s.stop()
	_sons.clear()
	_horloge = null
	if avec_effets:
		_fin_t = 0.0
		_poser_post(0.0, -1.0, 0.0, 0.55)
		var son := Sons.jouer(self, ["arret_temps/reprise"], -2.0, 0.0)
		if son != null:
			_sons.append(son)
		_noter("reprise")
	else:
		_poser_post(0.0, -1.0, 0.0, 0.0)

# ------------------------------------------------------------------ effets (visuel, sons, cri)

func _effets_debut(oeil: Vector3, avant: Vector3) -> void:
	var plat := Vector3(avant.x, 0.0, avant.z)
	plat = plat.normalized() if plat.length() > 0.01 else Vector3.FORWARD
	if PixelFx.actif:
		var p := oeil + plat * DIST_HORLOGE + Vector3(0, -0.55, 0)
		_horloge = PixelFx.jouer("arret_temps", p, {"echelle": 1.0, "fondu_oeil": true, "parent": get_parent()})
	if _local:
		_calque = CanvasLayer.new()
		_calque.layer = 40
		add_child(_calque)
		_etiquette = Label.new()
		_etiquette.add_theme_font_override("font", Palette.police())
		_etiquette.add_theme_font_size_override("font_size", Palette.TAILLE_POLICE)
		_etiquette.add_theme_color_override("font_color", Color(0.78, 0.92, 1.0))
		_etiquette.add_theme_color_override("font_shadow_color", Color(0.02, 0.05, 0.12))
		_etiquette.add_theme_constant_override("shadow_offset_x", 1)
		_etiquette.add_theme_constant_override("shadow_offset_y", 1)
		_etiquette.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_etiquette.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_etiquette.position = Vector2(-60, 28)
		_etiquette.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_calque.add_child(_etiquette)
	_poser_post(0.0, 0.0, 1.0, 0.0)
	# sons : tout est « dans la tête » pour le lanceur ; pour un allié, le cri vient de sa position
	var a := Sons.jouer(self, ["arret_temps/lancement"], 0.0, 0.0)
	if a != null:
		_sons.append(a)
	var b := Sons.jouer(self, ["arret_temps/bourdon"], -7.0, 0.0)
	if b != null:
		_sons.append(b)
	var cri := _nom_cri()
	if _local:
		var c := Sons.jouer(self, [cri], 2.0, 0.0)
		if c != null:
			_sons.append(c)
	else:
		Sons.jouer_a(self, [cri], oeil, 4.0, 0.0)

## Le fichier du joueur (cri_arret_temps.ogg / .wav) l'emporte sur le cri provisoire.
static func _nom_cri() -> String:
	for ext in [".wav", ".ogg"]:
		if ResourceLoader.exists("res://assets/sons/arret_temps/cri_arret_temps" + ext):
			return "arret_temps/cri_arret_temps"
	return "arret_temps/cri_arret_temps_provisoire"
