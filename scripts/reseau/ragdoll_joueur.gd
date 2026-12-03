class_name RagdollJoueur
extends Node
## RAGDOLL D'UN JOUEUR projeté par un autre joueur (télékinésie, Lévitation lâchée, Répulsion, Attraction, explosion… : PvpVictime.lancer).
## Même chaîne que les ennemis (scripts/magie/ragdoll_esprit.gd) : VOL (corps de corps_joueur.gd passé en Ragdoll depuis sa pose animée,
## impulsion + basculement) -> REPOS (posé et immobile, bassin à moins de HAUT_POSE du sol) -> RELEVÉ (clip capturé Releve_Dos / Releve_Ventre,
## fondu depuis la pose du ragdoll) -> contrôle rendu.
## Nœud enfant du joueur (« RagdollJoueur ») : le joueur LOCAL (victime) l'AUTORITÉ, les avatars distants une copie COSMÉTIQUE.
##  - VICTIME (autorité) : simule son corps ; sa capsule suit le bassin (la caméra la suit : vue à la 3e personne le temps de la chute, vue
##    d'avant rendue ensuite) ; dégâts d'impact limités et jamais mortels (PvpVictime._choc : mêmes règles que le vol balistique d'avant) ;
##    annonce `vol` {v, w} puis `releve` {pos, lacet, clip} (évènement fiable « ragdoll_joueur », relayé par l'hôte, voir avatars_coop.gd) ;
##    l'état compact porte le drapeau F_RAGDOLL tant que le corps vole (avatar_distant.gd).
##  - OBSERVATEURS : ragdoll local sans dégâts, rappelé vers la position répliquée du bassin (ressort), puis MÊME relevé que la victime
##    (place, lacet et clip annoncés). Repli : drapeau retombé sans annonce -> relevé local ; 12 s de vol -> relevé local.
## Mort / à terre pendant la chute : la gestion s'arrête (mort : le corps reste en ragdoll = cadavre de corps_joueur ; à terre : retour à l'animation).
## `-- --sans-ragdoll-joueur` : comportement d'avant (vol balistique de la capsule).

signal fini

static var actif := not ("--sans-ragdoll-joueur" in OS.get_cmdline_user_args()) and RagdollEsprit.actif

const EV := "ragdoll_joueur"
const TEMPS_MIN := 0.7
const TEMPS_MAX := 3.0
const TEMPS_FORCE := 10.0
const TEMPS_CALE := 2.5
const REPOS_V := 0.35
const REPOS_OS := 1.2
const REPOS_T := 0.2
const HAUT_POSE := 0.5
const FROTTEMENT := 0.45
const BASSIN_SOUS_TETE := 0.5     # la capsule (pieds) est posée 0,5 m sous le bassin pendant la chute
const ATTENTE_ANNONCE := 1.5      # observateur : drapeau retombé depuis ce temps sans « releve » reçu -> relevé local
const TEMPS_VOL_MAX_DISTANT := 12.0

var joueur: CharacterBody3D
var cosmetique := false
## "" (rien), "vol", "releve"
var phase := ""
var rd: Ragdoll
## Journal (tests) : {"op": "vol"|"releve"|"fini"|"abandon", ...}.
var journal: Array = []
## Taille max du journal (audit lot J) : anneau, les plus anciennes entrées sont retirées (seuls les tests et le débogage le lisent).
const JOURNAL_MAX := 256

func _noter(entree: Variant) -> void:
	Bornes.noter(journal, entree, JOURNAL_MAX)

var t_fin := -100.0            # heure (s) de la dernière fin de relevé (anti-redémarrage par un drapeau en retard)

var _h: RagdollEsprit          # outils de calcul partagés (centre de masse, tonus, poussée) : jamais dans l'arbre
var _fi := {}
var _t := 0.0
var _t_total := 0.0
var _t_repos := 0.0
var _t_cale := 0.0
var _t_choc := 0.0
var _t_sans_drapeau := 0.0
var _pose := false
var _au_sol := false
var _pousse := false
var _v_prec := Vector3.ZERO
var _v_air := Vector3.ZERO
var _y0 := 0.0
var _masque := 1
var _vue_avant := false
var _fondu: Node
var _duree_releve := 1.0
var _clip := ""

static func pour(j: Node) -> RagdollJoueur:
	var n := j.get_node_or_null("RagdollJoueur") as RagdollJoueur
	if n == null:
		n = RagdollJoueur.new()
		n.name = "RagdollJoueur"
		n.joueur = j as CharacterBody3D
		n.process_priority = 60          # après joueur.gd (0) et PvpVictime (50) : la position du bassin l'emporte
		n.process_physics_priority = 60
		j.add_child(n)
	return n

static func de(j: Node) -> RagdollJoueur:
	return j.get_node_or_null("RagdollJoueur") as RagdollJoueur if j != null else null

## Le joueur est-il en plein vol (drapeau F_RAGDOLL de l'état répliqué) ?
static func en_vol(j: Node) -> bool:
	var r := de(j)
	return r != null and r.phase == "vol"

## Corps humain complet : squelette du joueur + les deux clips de relevé.
static func compatible(j: Node) -> bool:
	if not actif or j == null:
		return false
	var c: Variant = j.get("corps")
	if not (c is Node) or c.get("modele") == null or c.get("anim") == null:
		return false
	var m := c.get("modele") as Node3D
	var a := c.get("anim") as AnimationPlayer
	if m == null or a == null or not a.has_animation(RagdollEsprit.CLIP_DOS) or not a.has_animation(RagdollEsprit.CLIP_VENTRE):
		return false
	var sq := m.find_child("Skeleton3D", true, false) as Skeleton3D
	return sq != null and sq.find_bone("pelvis") >= 0 and sq.find_bone("spine_03") >= 0 and sq.find_bone("Head") >= 0

func _ready() -> void:
	set_physics_process(false)
	_h = RagdollEsprit.new()

func _exit_tree() -> void:
	if _h != null and is_instance_valid(_h):
		_h.free()
	_h = null

func _corps() -> Node:
	return joueur.get("corps")

# ====================================================================== VOL

## Projette le joueur à la vitesse `v` (m/s). Faux si impossible (interrupteur, pas de squelette complet) : l'appelant garde son vol balistique.
func demarrer(v: Vector3, cosm := false, w_impose := Vector3.INF) -> bool:
	if not compatible(joueur):
		return false
	if _h == null:
		_h = RagdollEsprit.new()
	if phase == "vol":
		# déjà en l'air : l'impulsion s'ajoute (sans dépasser la plus forte des deux : pas d'emballement)
		var v_avant: Vector3 = _h._centre_masse(rd)[1]
		_h._pousser(_fi, v, true)
		var plafond := maxf(v.length(), v_avant.length()) * 1.1
		var v_apres: Vector3 = _h._centre_masse(rd)[1]
		if v_apres.length() > plafond:
			for pb: PhysicalBone3D in rd.os.values():
				pb.linear_velocity *= plafond / v_apres.length()
		_t = minf(_t, 0.2)
		_t_repos = 0.0
		_pose = false
		_t_cale = 0.0
		_pousse = false
		return true
	var corps := _corps()
	var modele := corps.get("modele") as Node3D
	var reprise := phase == "releve"
	if reprise:
		_retirer_fondu()
	rd = Ragdoll.equiper(modele) as Ragdoll
	if rd == null:
		return false
	cosmetique = cosm
	phase = "vol"
	_t = 0.0
	_t_total = 0.0 if not reprise else _t_total
	_t_repos = 0.0
	_t_cale = 0.0
	_t_choc = 0.0
	_t_sans_drapeau = 0.0
	_pose = false
	_pousse = false
	_au_sol = false
	_v_air = Vector3.ZERO
	_y0 = joueur.global_position.y
	if not reprise:
		_masque = joueur.collision_mask
	joueur.collision_mask = 0        # la capsule ne bute plus : elle suit le bassin
	joueur.velocity = Vector3.ZERO
	corps.set("ragdoll_joueur", self)
	corps.set("_action", "")
	corps.set("_lacet", 0.0)
	modele.rotation.y = PI           # repère du relevé : modèle de face = -Z du joueur
	if not cosmetique and bool(joueur.get("est_local")) and not reprise:
		_vue_avant = bool(joueur.get("troisieme"))
		joueur.basculer_vue(true)   # caméra à la 3e personne le temps de la chute (elle suit la capsule = le bassin)
	rd.ignorer(joueur)
	rd.declencher(Vector3.ZERO, Vector3.ZERO, "pelvis", Vector3.ZERO, true)
	for pb: PhysicalBone3D in rd.os.values():
		pb.linear_damp = 0.15
		pb.angular_damp = 3.0
		pb.friction = FROTTEMENT
		pb.can_sleep = false
		PhysicsServer3D.body_set_enable_continuous_collision_detection(pb.get_rid(), pb.name.begins_with("hand") or pb.name.begins_with("lowerarm") or pb.name.begins_with("foot") or pb.name == "Head")
	_fi = {"rd": rd, "t": 0.0, "au_sol": false, "pose_ref": _h._pose_relative(rd)}
	_h._pousser(_fi, v, false, w_impose)
	_v_prec = v
	_noter({"op": "vol", "v": v})
	if not cosmetique:
		_annoncer({"op": "vol", "v": v, "w": _fi.get("w", Vector3.ZERO)})
	set_physics_process(true)
	return true

func _physics_process(dt: float) -> void:
	if phase == "" or not is_instance_valid(joueur) or not joueur.is_inside_tree():
		return
	_t += dt
	_t_total += dt
	_t_choc = maxf(0.0, _t_choc - dt)
	if phase == "vol":
		_vol(dt)
	else:
		_suivre_releve()

func _vol(dt: float) -> void:
	var cm: Array = _h._centre_masse(rd)
	var com: Vector3 = cm[0]
	var vc: Vector3 = cm[1]
	var pel := (rd.os["pelvis"] as PhysicalBone3D).global_position
	var tour := Engine.get_physics_frames() % 12
	_fi["t"] = _t
	if not cosmetique:
		# la capsule suit le bassin : la caméra, la cible des sorts et la position répliquée suivent le corps
		joueur.global_position = pel - Vector3(0.0, BASSIN_SOUS_TETE, 0.0)
		joueur.velocity = vc
		# choc contre un mur / un objet : perte brutale de vitesse (le sol se chiffre à l'arrivée, plus bas)
		var vp := _v_prec
		var perte := (vp - vc).length()
		if vp.length() > PvpVictime.VITESSE_CHOC and perte > 2.5 and perte > PvpVictime.VITESSE_CHOC * 0.8 and _t_choc <= 0.0 and not _au_sol:
			_t_choc = 0.35
			_degats_choc(perte)
	else:
		_ressort(pel, vc, dt)
	_v_prec = vc
	if not _au_sol and vc.y < 0.0 and vc.length() > _v_air.length():
		_v_air = vc
	# au sol (bassin bas, plus de montée) : il glisse puis s'arrête
	if not _au_sol and _t > 0.35 and vc.y < 1.0 and tour % 3 == 0 and pel.y - _h._sol(joueur, pel, pel.y - 99.0) < 0.4:
		_au_sol = true
		_fi["au_sol"] = true
		if not cosmetique:
			var vn := -_v_air.y
			if vn > PvpVictime.VITESSE_CHOC:
				_degats_choc(vn)
		for pb: PhysicalBone3D in rd.os.values():
			pb.linear_damp = 0.9
			pb.angular_damp = 5.0
	if tour % 2 == 0:
		_h._tonus(_fi, dt * 2.0)
	if _t > TEMPS_MIN and vc.length() < REPOS_V and float(cm[2]) < REPOS_OS:
		_t_repos += dt
	else:
		_t_repos = 0.0
	if cosmetique:
		if _t > TEMPS_VOL_MAX_DISTANT:
			relever()   # filet : l'annonce de la victime n'est jamais venue
		return
	var pret := _t_repos >= REPOS_T or _t > TEMPS_MAX
	if pret:
		# JAMAIS de relevé en l'air : le bassin doit être posé ; sinon on attend (calé : coup de pouce puis relevé forcé)
		if tour % 3 == 0:
			_pose = pel.y - _h._sol(joueur, pel, pel.y - 99.0, 80.0) < HAUT_POSE
		if not _pose:
			if vc.length() < REPOS_V:
				_t_cale += dt
			else:
				_t_cale = 0.0
			if _t_cale > TEMPS_CALE and not _pousse:
				_pousse = true
				(rd.os["pelvis"] as PhysicalBone3D).apply_central_impulse(Vector3(randf_range(-1, 1), 0.2, randf_range(-1, 1)).normalized() * 6.0)
			pret = _t > TEMPS_FORCE or _t_cale > TEMPS_CALE * 2.0
	# filet : corps passé sous le sol -> relevé tout de suite
	if com.y < _y0 - 4.0 and tour % 3 == 1 and _h._sol(joueur, com, INF, 80.0) == INF:
		pret = true
	if pret:
		relever()

## Dégâts d'impact (mêmes règles que le vol balistique : jamais mortels, plafonnés) chez la victime seulement.
func _degats_choc(vn: float) -> void:
	var v := PvpVictime.pour(joueur)
	v._choc(vn)

## Observateur : le ragdoll local est rappelé vers le bassin répliqué (ressort sur la vitesse de tous les os).
func _ressort(pel: Vector3, vc: Vector3, dt: float) -> void:
	var cible := joueur.global_position + Vector3(0.0, BASSIN_SOUS_TETE, 0.0)
	var err := cible - pel
	if err.length() < 0.15:
		return
	var dv := (err * 10.0 + (joueur.velocity - vc) * 4.0) * dt
	dv = dv.limit_length(1.0)
	for pb: PhysicalBone3D in rd.os.values():
		pb.linear_velocity += dv

# ====================================================================== RELEVÉ

## Le ragdoll est posé : pose capturée, corps replacé sous le clip de relevé (dos ou ventre), fondu vers le clip. `impose` (observateurs) :
## {pos, lacet, clip} choisis par la victime.
func relever(impose := {}) -> void:
	if phase != "vol" or rd == null:
		return
	var corps := _corps()
	var a := corps.get("anim") as AnimationPlayer
	var modele := corps.get("modele") as Node3D
	var sq := rd.squelette
	var ordre := RagdollEsprit._ordre(sq)
	var n := sq.get_bone_count()
	# 1. pose affichée (monde) de chaque os : physique = son corps, sinon parent affiché × pose locale animée
	var W: Array[Transform3D] = []
	W.resize(n)
	var G := sq.global_transform
	for i in ordre:
		var pw: Variant = rd.pose_monde(sq.get_bone_name(i))
		if pw != null:
			W[i] = pw
		else:
			var p := sq.get_bone_parent(i)
			W[i] = (W[p] if p >= 0 else G) * sq.get_bone_pose(i)
	var ventre := RagdollEsprit.sur_le_ventre(rd, modele)
	var clip := RagdollEsprit.CLIP_VENTRE if ventre else RagdollEsprit.CLIP_DOS
	if impose.has("clip"):
		clip = String(impose["clip"])
	# 2. fin de la physique, 1re image du clip
	rd.arreter()
	for pb: PhysicalBone3D in rd.os.values():
		pb.friction = 1.0
		pb.can_sleep = true
		pb.linear_damp = 0.15
		pb.angular_damp = 3.0
		PhysicsServer3D.body_set_enable_continuous_collision_detection(pb.get_rid(), false)
	a.play(clip, 0.0)
	a.seek(0.0, true)
	a.speed_scale = RagdollEsprit.VITESSE_RELEVE
	corps.set("_action", clip)
	corps.set("_fin_action", INF)
	var ip := sq.find_bone("pelvis")
	var ih := sq.find_bone("Head")
	var p0 := sq.get_bone_global_pose(ip).origin
	var h0 := sq.get_bone_global_pose(ih).origin
	var K := joueur.global_transform.affine_inverse() * G
	# 3. place : lacet du clip aligné sur l'axe bassin -> tête du corps couché, bassin du clip sous celui du ragdoll, pieds au sol
	var axe_clip := K.basis * (h0 - p0)
	axe_clip.y = 0.0
	var axe_rd := W[ih].origin - W[ip].origin
	axe_rd.y = 0.0
	var lacet := joueur.rotation.y
	if axe_clip.length() > 0.15 and axe_rd.length() > 0.15:
		lacet = axe_clip.signed_angle_to(axe_rd, Vector3.UP)
	var B := Basis(Vector3.UP, lacet)
	var pos := W[ip].origin - B * (K * p0)
	pos.y = _h._sol(joueur, W[ip].origin, W[ip].origin.y - 0.2, 80.0)
	var decale := 0.0
	if not impose.has("pos"):
		var vers := W[ip].origin - pos
		vers.y = 0.0
		var d0 := vers.length()
		var k := 0.0
		while k <= d0 + 0.01 and not _place_libre(pos + vers.normalized() * k if d0 > 0.01 else pos, W[ip].origin):
			k += 0.1
		if k > 0.0 and d0 > 0.01:
			decale = minf(k, d0)
			pos += vers.normalized() * decale
			pos.y = _h._sol(joueur, pos + Vector3.UP * 0.3, pos.y, 80.0)
	else:
		pos = impose["pos"]
		lacet = float(impose["lacet"])
		B = Basis(Vector3.UP, lacet)
	joueur.global_transform = Transform3D(B, pos)
	joueur.velocity = Vector3.ZERO
	joueur.collision_mask = _masque   # la capsule redevient solide et se tient debout à `pos`
	var G2 := sq.global_transform
	# 4. poses locales capturées dans le nouveau repère
	var poses := {}
	for i in ordre:
		var p := sq.get_bone_parent(i)
		var physique := rd.os.has(sq.get_bone_name(i))
		var loc: Transform3D
		if p < 0:
			if not physique:
				W[i] = G2 * sq.get_bone_global_pose(i)
				continue
			loc = G2.affine_inverse() * W[i]
		else:
			loc = W[p].affine_inverse() * W[i]
		poses[i] = [loc.origin, loc.basis.orthonormalized().get_rotation_quaternion()]
	var fondu := RagdollEsprit.FonduPose.new()
	fondu.name = "FonduReleveJoueur"
	fondu.poses = poses
	fondu.duree = RagdollEsprit.FONDU + clampf(decale, 0.0, 1.2) * 0.3
	sq.add_child(fondu)
	_fondu = fondu
	phase = "releve"
	_clip = clip
	_duree_releve = a.get_animation(clip).length / RagdollEsprit.VITESSE_RELEVE
	_t = 0.0
	_noter({"op": "releve", "clip": clip, "ventre": ventre, "pos": pos, "lacet": lacet, "t_vol": _t_total})
	if not cosmetique:
		_annoncer({"op": "releve", "pos": pos, "lacet": lacet, "clip": clip})

## La capsule tient debout à `pos` (rien du décor dedans) et on y va depuis le bassin couché sans traverser de mur.
func _place_libre(pos: Vector3, bassin: Vector3) -> bool:
	var espace := joueur.get_world_3d().direct_space_state
	var ex: Array[RID] = [joueur.get_rid()]
	var q := PhysicsRayQueryParameters3D.create(bassin + Vector3.UP * 0.35, pos + Vector3.UP * 0.6, 1, ex)
	var r := espace.intersect_ray(q)
	if not r.is_empty() and not (r["collider"] is CharacterBody3D):
		return false
	var forme := CapsuleShape3D.new()
	forme.radius = 0.3
	forme.height = 1.5
	var qs := PhysicsShapeQueryParameters3D.new()
	qs.shape = forme
	qs.transform = Transform3D(Basis(), pos + Vector3.UP * 0.9)
	qs.collision_mask = 1
	qs.exclude = ex
	for h in espace.intersect_shape(qs, 4):
		if not (h["collider"] is CharacterBody3D):
			return false
	return true

func _suivre_releve() -> void:
	var a := _corps().get("anim") as AnimationPlayer
	if a != null and String(a.current_animation) == _clip:
		a.speed_scale = RagdollEsprit.VITESSE_RELEVE
	if _t >= _duree_releve * 0.97:
		_finir()

## Debout : contrôle rendu (la victime : PvpVictime ; le fondu est retiré, les pieds reprennent le sol, la vue d'avant est rendue).
func _finir() -> void:
	var corps := _corps()
	_retirer_fondu()
	phase = ""
	t_fin = Time.get_ticks_msec() / 1000.0
	var a := corps.get("anim") as AnimationPlayer
	if a != null:
		a.speed_scale = 1.0
	_rendre_corps(corps)
	if not cosmetique and bool(joueur.get("est_local")):
		joueur.basculer_vue(_vue_avant)
	_noter({"op": "fini", "t_total": _t_total})
	set_physics_process(false)
	fini.emit()

func _rendre_corps(corps: Node) -> void:
	corps.set("ragdoll_joueur", null)
	corps.set("_action", "")
	corps.set("_cle", "")
	var pieds: Variant = corps.get("_pieds")
	if pieds is PiedsAuSol and is_instance_valid(pieds):
		(pieds as PiedsAuSol).actif = true
		(pieds as PiedsAuSol)._decal = [0.0, 0.0]

func _retirer_fondu() -> void:
	if is_instance_valid(_fondu):
		_fondu.get_parent().remove_child(_fondu)
		_fondu.queue_free()
	_fondu = null

## Mort ou « à terre » pendant la chute / le relevé : la gestion s'arrête. Mort : le ragdoll reste (cadavre de corps_joueur, qui le reprend) ;
## sinon retour à l'animation. La capsule retrouve son masque ; le contrôle est rendu par l'appelant (PvpVictime / réapparition).
func abandonner(mort := false) -> void:
	if phase == "":
		return
	var corps := _corps()
	_retirer_fondu()
	if rd != null and not mort and rd.actif:
		rd.arreter()
	if rd != null:
		for pb: PhysicalBone3D in rd.os.values():
			pb.friction = 1.0
			pb.can_sleep = true
			pb.linear_damp = 0.15
			pb.angular_damp = 3.0
			PhysicsServer3D.body_set_enable_continuous_collision_detection(pb.get_rid(), false)
	phase = ""
	joueur.collision_mask = _masque
	var a := corps.get("anim") as AnimationPlayer
	if a != null:
		a.speed_scale = 1.0
	if mort:
		corps.set("ragdoll_joueur", null)
	else:
		_rendre_corps(corps)
	if not cosmetique and bool(joueur.get("est_local")) and joueur.get("troisieme") != _vue_avant:
		joueur.basculer_vue(_vue_avant)
	_noter({"op": "abandon", "mort": mort})
	set_physics_process(false)

# ====================================================================== réseau

func _annoncer(d: Dictionary) -> void:
	var r := PauseCoop.R()
	if r != null and r.est_en_ligne():
		r.envoyer_evenement(EV, r.mon_id(), d)

## Observateur : annonce de la victime (évènement « ragdoll_joueur »).
func recevoir(d: Dictionary) -> void:
	match String(d.get("op", "")):
		"vol":
			if phase != "" and not cosmetique:
				return
			demarrer(d.get("v", Vector3.ZERO), true, d.get("w", Vector3.INF))
		"releve":
			if phase == "vol" and cosmetique:
				relever(d)

## Observateur : appelé à chaque image par AvatarDistant.avancer avec le drapeau F_RAGDOLL de l'état répliqué. Repli sans annonce.
func suivre_drapeau(rag: bool, dt: float) -> void:
	if phase != "vol" or not cosmetique:
		return
	if rag:
		_t_sans_drapeau = 0.0
	else:
		_t_sans_drapeau += dt
		if _t_sans_drapeau > ATTENTE_ANNONCE:
			relever()
