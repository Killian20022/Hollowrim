class_name BeteQuat
extends EnnemiBase
## Bêtes et faune QUATERNIUS au rendu PS1 (persos/quaternius_jeu, 2026-11-04) : loup (hostile, en meute), araignée des cavernes
## (hostile, embuscade), cerf / biche / renard (faune NON hostile : broute, erre, fuit). Modèle : PersosQuat.creer (un maillage aux
## couleurs de la bible, AnimationPlayer « Animations », clips Idle / Walk / Run / Attack / Death / Hit (+ Eat, Idle_2 du pack
## « Ultimate Animated Animals ») et alias Jog_Fwd / Sword_Idle / Death01 / Hit_Chest du contrat des ennemis).
## Socle EnnemiBase : CombatEnnemi (dégâts, posture, sang), signal `mort` (sauvegarde : draugrs_morts), gel, butin.
## Différences avec les humanoïdes : pas de PiedsAuSol ni de ragdoll (squelettes d'animaux) : la mort joue le clip Death (l'araignée,
## une mort calculée : MortAraignee) ; pas de finisher ni de démembrement. Faction (data/factions.json) tirée de l'espèce ; une bête
## hostile combat les ennemis des factions hostiles qu'elle croise (Rivalites).
##
## Création : monde.creer_ennemi(load("res://scripts/bete_quat.gd"), pos, lacet, {"espece": "loup", "ident": "...", "meute": "m1"})
## ou, dans les données des lieux, {"ia": "loup" | "araignee" | "cerf" | "biche" | "renard"} (monde.SCRIPTS_IA ; l'espèce est
## reprise du nom d'IA, voir EnnemisNordiques._fabriquer_ia).
## Apparition par biome / heure : scripts/faune.gd lit `biomes`, `heures` et `groupe` d'ESPECES (graine ZoneBiome.graine("faune")) et
## crée les bêtes par monde.creer_ennemi. Il pilote aussi les domestiques (étable le soir, sommeil, husky suiveur) par les crochets
## `aller_a`, `coucher`, `reveiller` et `suit_joueur` ci-dessous.

enum { REPOS, ERRE, TRAQUE, ENCERCLE, ATTAQUE, TITUBE, FUITE, SUIT }

## Fiche de chaque espèce. vitesses en m/s ; ref_* : vitesse que suppose le clip (pieds qui ne glissent pas) ; portee : morsure ;
## detection : il voit le joueur (hostile) ou s'effraie (faune) en deçà ; biomes / heures : pour le futur système d'apparition.
const ESPECES := {
	"loup": {"pq": "pq_loup2", "pq_v2": "pq_loup_v2", "nom": "Loup", "vie": 48.0, "degats": 9.0, "rayon": 0.32, "haut": 0.85, "profil": "loup", "hostile": true,
		"marche": 1.25, "course": 6.4, "ref_marche": 1.15, "ref_course": 5.6, "detection": 20.0, "portee": 1.6, "impact": 0.55, "meute": true,
		"biomes": ["foret", "plaine_neige"], "heures": "nuit+", "groupe": [3, 5]},
	"araignee": {"pq": "pq_araignee", "pq_v2": "pq_araignee_v2", "nom": "Araignée des cavernes", "vie": 40.0, "degats": 11.0, "rayon": 0.55, "haut": 0.7, "profil": "araignee",
		"hostile": true, "marche": 1.1, "course": 4.6, "ref_marche": 1.1, "ref_course": 2.4, "detection": 10.0, "portee": 1.9, "impact": 0.5,
		"embuscade": true, "biomes": ["grotte", "crypte"], "heures": "toujours", "groupe": [1, 3]},
	"cerf": {"pq": "pq_cerf2", "pq_v2": "pq_cerf_v2", "nom": "Cerf", "vie": 32.0, "degats": 0.0, "rayon": 0.38, "haut": 1.6, "profil": "gibier", "hostile": false,
		"marche": 1.0, "course": 8.5, "ref_marche": 1.1, "ref_course": 7.0, "detection": 16.0, "impact": 1.1,
		"biomes": ["clairiere", "foret"], "heures": "aube+crepuscule", "groupe": [1, 3]},
	"biche": {"pq": "pq_biche", "pq_v2": "pq_biche_v2", "nom": "Biche", "vie": 26.0, "degats": 0.0, "rayon": 0.34, "haut": 1.3, "profil": "gibier", "hostile": false,
		"marche": 1.0, "course": 8.0, "ref_marche": 1.05, "ref_course": 6.6, "detection": 18.0, "impact": 0.9,
		"biomes": ["clairiere", "foret"], "heures": "aube+crepuscule", "groupe": [1, 4]},
	"renard": {"pq": "pq_renard", "pq_v2": "pq_renard_v2", "nom": "Renard", "vie": 14.0, "degats": 0.0, "rayon": 0.22, "haut": 0.45, "profil": "gibier", "hostile": false,
		"marche": 0.9, "course": 6.5, "ref_marche": 0.8, "ref_course": 5.0, "detection": 10.0, "impact": 0.3,
		"biomes": ["foret", "abords_village"], "heures": "crepuscule+nuit", "groupe": [1, 1]},
	# animaux domestiques du village (gen/animaux 2026-11-04) : paisibles, ne fuient que s'ils sont blessés, restent dans leur zone
	"cheval": {"pq": "pq_cheval", "pq_v2": "pq_cheval_v2", "nom": "Cheval", "vie": 60.0, "degats": 0.0, "rayon": 0.42, "haut": 1.6, "profil": "gibier", "hostile": false,
		"domestique": true, "marche": 1.2, "course": 7.5, "ref_marche": 1.3, "ref_course": 7.0, "detection": 0.0, "impact": 1.2,
		"biomes": ["village"], "heures": "toujours", "groupe": [1, 2]},
	"cheval_blanc": {"pq": "pq_cheval_blanc", "pq_v2": "pq_cheval_blanc_v2", "nom": "Cheval blanc", "vie": 60.0, "degats": 0.0, "rayon": 0.42, "haut": 1.6, "profil": "gibier",
		"hostile": false, "domestique": true, "marche": 1.2, "course": 7.5, "ref_marche": 1.3, "ref_course": 7.0, "detection": 0.0, "impact": 1.2,
		"biomes": ["village"], "heures": "toujours", "groupe": [1, 1]},
	"ane": {"pq": "pq_ane", "pq_v2": "pq_ane_v2", "nom": "Âne", "vie": 40.0, "degats": 0.0, "rayon": 0.36, "haut": 1.3, "profil": "gibier", "hostile": false,
		"domestique": true, "marche": 1.0, "course": 5.5, "ref_marche": 1.1, "ref_course": 5.5, "detection": 0.0, "impact": 0.9,
		"biomes": ["village"], "heures": "toujours", "groupe": [1, 1]},
	"vache": {"pq": "pq_vache", "pq_v2": "pq_vache_v2", "nom": "Vache", "vie": 50.0, "degats": 0.0, "rayon": 0.45, "haut": 1.4, "profil": "gibier", "hostile": false,
		"domestique": true, "marche": 0.8, "course": 5.0, "ref_marche": 1.0, "ref_course": 5.0, "detection": 0.0, "impact": 0.9,
		"biomes": ["village"], "heures": "toujours", "groupe": [1, 3]},
	"taureau": {"pq": "pq_taureau", "pq_v2": "pq_taureau_v2", "nom": "Taureau", "vie": 70.0, "degats": 0.0, "rayon": 0.5, "haut": 1.5, "profil": "gibier", "hostile": false,
		"domestique": true, "marche": 0.8, "course": 5.5, "ref_marche": 1.0, "ref_course": 5.5, "detection": 0.0, "impact": 1.0,
		"biomes": ["village"], "heures": "toujours", "groupe": [1, 1]},
	"husky": {"pq": "pq_husky", "pq_v2": "pq_husky_v2", "nom": "Husky", "vie": 24.0, "degats": 0.0, "rayon": 0.27, "haut": 0.74, "profil": "gibier", "hostile": false,
		"domestique": true, "marche": 1.1, "course": 6.0, "ref_marche": 1.0, "ref_course": 5.5, "detection": 0.0, "impact": 0.4,
		"biomes": ["village"], "heures": "toujours", "groupe": [1, 2]},
}

var espece := ""
var meute := ""            # même valeur = même meute : une alerte réveille toute la meute
var rayon_errance := 7.0      # domestiques : posé par monde._betes (zone de l'enclos)
var etat := REPOS
var fiche: Dictionary = {}
var _cible_errance := Vector3.ZERO
var _t_choix := 0.0
var _cd_attaque := 0.0
var _coup_donne := false
var _angle_meute := 0.0
var _duree_titube := 0.4
var _repos := "Idle"
var _seuil_bond := 1.0
var attaques := 0          # morsures données (tests)
var dort := false             # domestique couché pour la nuit (posé par Faune.coucher) : tête basse, clip Eat au ralenti
var suit_joueur := false      # husky : suit le joueur tant que Faune l'autorise (état SUIT)
var _t_rival := 0.0

## Modèle de l'espèce : v2 (fourrure) si livré, sinon le v1 (PersosQuat.id_bete, --animaux-anciens).
static func modele_pq(esp: String) -> String:
	var f: Dictionary = ESPECES.get(esp, ESPECES["loup"])
	return PersosQuat.id_bete(String(f["pq"]), String(f.get("pq_v2", "")))

static func espece_de(nom_ia: String) -> String:
	return nom_ia if ESPECES.has(nom_ia) else "loup"

func _ready() -> void:
	if espece == "" or not ESPECES.has(espece):
		espece = espece_de(ident.get_slice("_", 0))
	fiche = ESPECES[espece]
	nom_affiche = String(fiche["nom"])
	vie_max = float(fiche["vie"])
	degats = float(fiche["degats"])
	taille = float(fiche["haut"]) / 1.8
	var mod := EnnemisNordiques.modele_ia(espece, ident)
	if mod == null:
		mod = PersosQuat.creer(modele_pq(espece))
	_equiper(mod, ProfilCible.pour(String(fiche["profil"])), float(fiche["rayon"]), float(fiche["haut"]), false)
	add_to_group("bete_quat")
	if not bool(fiche["hostile"]):
		add_to_group("faune")
	_angle_meute = randf() * TAU
	_cible_errance = origine
	_t_choix = randf_range(2.0, 8.0)
	_jouer("Idle", 0.0)
	anim.seek(randf() * 2.0, true)
	if not OS.get_cmdline_user_args().has("--sans-opti-anim-betes"):
		AnimLod.inscrire(self, anim)     # opti 2026-11-20 : hors du champ, animée 1 image sur 4 comme les PNJ (la logique ne lit pas l'animation : minuteries)

# ------------------------------------------------------------------ contrat

func en_combat() -> bool:
	return bool(fiche.get("hostile", false)) and etat in [TRAQUE, ENCERCLE, ATTAQUE, TITUBE]

func alerter() -> void:
	degeler()
	reveiller()
	if etat in [REPOS, ERRE]:
		_changer(TRAQUE if bool(fiche["hostile"]) else FUITE)

func point_impact() -> Vector3:
	return global_position + Vector3(0, float(fiche.get("impact", 0.6)), 0)

func finisher_possible(_j: Node3D) -> String:
	return ""      # aucune animation d'exécution pour les quadrupèdes

## Crochets de Faune (domestiques) : le nouveau « chez soi » est `pos` (rayon d'errance réduit), la bête s'y rend à pied.
func aller_a(pos: Vector3, rayon := 0.8) -> void:
	dort = false
	origine = pos
	rayon_errance = rayon
	_cible_errance = pos
	if etat in [REPOS, ERRE]:
		_changer(ERRE)

func coucher() -> void:
	if est_mort or dort or etat in [FUITE, SUIT]:
		return
	dort = true
	_changer(REPOS)
	_choisir_repos()

func reveiller() -> void:
	if not dort:
		return
	dort = false
	anim.speed_scale = 1.0
	_t_choix = 0.0

func _changer(e: int) -> void:
	etat = e
	_t = 0.0

func _contenu_butin() -> Dictionary:
	return {"pieces": randi_range(0, 3)} if bool(fiche["hostile"]) else {}

func _etat_coup() -> Dictionary:
	return {"peut_bloquer": false, "en_attaque": etat == ATTAQUE, "coup_donne": _coup_donne}

func _apres_degats(_r: Dictionary) -> void:
	reveiller()
	if bool(fiche["hostile"]):
		_alerter_meute()
		if etat in [REPOS, ERRE]:
			_changer(TRAQUE)
	else:
		_changer(FUITE)

func _reagir(r: Dictionary, vers: Vector3) -> void:
	if not bool(fiche["hostile"]):
		return
	var reaction := String(r["reaction"])
	if reaction in ["lourd", "recul", "chute", "etourdi", "moyen"]:
		_recul = -vers.normalized() * (3.0 if reaction != "moyen" else 1.6) / maxf(combat.profil.poids, 0.3)
		_duree_titube = 0.55 if reaction != "moyen" else 0.35
		_changer(TITUBE)
		_jouer("Hit" if anim.has_animation("Hit") else "Idle", 0.05, true)

func _alerter_meute() -> void:
	if meute == "":
		return
	for b in get_tree().get_nodes_in_group("bete_quat"):
		if b != self and b.get("meute") == meute and b.vivant():
			b.alerter()

# ------------------------------------------------------------------ IA

func _ia(dt: float) -> void:
	if get_parent() != null and get_parent().get("pret") == false:      # monde en chargement : la bête attend au repos
		_bouger(dt, Vector3.ZERO, 0.0, "", Vector3.ZERO, 0.0, _repos)
		return
	_cd_attaque -= dt
	_t_choix -= dt
	var hostile := bool(fiche["hostile"])
	var det := float(fiche["detection"])
	# cible : le joueur, ou une bête / un ennemi d'une faction hostile plus proche que lui (Rivalites : araignée contre pillard…)
	var c := _cible_du_moment(dt, hostile, det)
	var vj := _vers(c)
	var dist: float = vj["dist"]
	var dir: Vector3 = vj["dir"]
	var mort_j: bool = (joueur.get("mort") == true) if c == joueur else not Rivalites.vivant(c)
	var mv := Vector3.ZERO
	var vitesse := 0.0
	var loco := ""
	var face := Vector3.ZERO
	match etat:
		REPOS, ERRE:
			if hostile and not mort_j and dist < det * (0.6 if fiche.get("embuscade", false) else 1.0) and (c != joueur or _voit(dt)):
				_changer(TRAQUE)
				_alerter_meute()
				if espece == "loup":
					Sons.jouer_a(self, ["ambiance_loup"], global_position + Vector3.UP, -6.0, 0.15)
			elif not hostile and dist < det and (dist < det * 0.5 or _voit(dt)):
				_changer(FUITE)
			elif suit_joueur:
				reveiller()
				_changer(SUIT)
			elif etat == REPOS:
				if _t_choix <= 0.0:
					_choisir_repos()
			else:
				var v := _cible_errance - global_position
				v.y = 0.0
				if v.length() < 0.6 or _t > 14.0:
					_changer(REPOS)
					_choisir_repos()
				else:
					mv = v.normalized()
					vitesse = float(fiche["marche"])
					loco = "Walk"
		TRAQUE:
			if mort_j or dist > det * 2.2:
				_retour()
			else:
				mv = dir
				face = dir
				vitesse = float(fiche["course"])
				loco = "Jog_Fwd" if anim.has_animation("Jog_Fwd") else "Walk"
				if fiche.get("meute", false) and _nb_meute() > 1 and dist < 5.0 and _cd_attaque > 0.0:
					_changer(ENCERCLE)
					_seuil_bond = randf_range(0.6, 1.8)
				elif dist < float(fiche["portee"]) + 0.3 and _cd_attaque <= 0.0:
					_attaquer()
		ENCERCLE:
			# meute : chacun tient un angle autour du joueur (≈ 3,2 m), puis bondit quand sa recharge est finie
			face = dir
			if mort_j or dist > det * 2.2:
				_retour()
			elif _cd_attaque <= 0.0 and _t > _seuil_bond:
				_changer(TRAQUE)
				_cd_attaque = 0.0
				if dist < float(fiche["portee"]) + 0.3:
					_attaquer()
			else:
				_angle_meute += dt * 0.45
				var autour := c.global_position + Vector3(sin(_angle_meute), 0, cos(_angle_meute)) * 3.2
				var v := autour - global_position
				v.y = 0.0
				if v.length() > 0.4:
					mv = v.normalized()
					vitesse = clampf(v.length() * 1.5, 0.8, 3.5)
					loco = "Walk" if vitesse < 2.2 else ("Jog_Fwd" if anim.has_animation("Jog_Fwd") else "Walk")
		ATTAQUE:
			face = dir
			var duree := _duree("Attack")
			if not _coup_donne and _t > duree * 0.42:
				_coup_donne = true
				var avant := global_transform.basis.z
				if dist < float(fiche["portee"]) + 0.5 and avant.dot(dir) > 0.4 and not mort_j:
					attaques += 1
					if c == joueur:
						joueur.recevoir_coup(degats, global_position, {"recul": 3.0, "secousse": 0.35, "type": "physique"})
					else:
						Rivalites.frapper(self, c, degats)
			if _t > duree:
				_cd_attaque = randf_range(1.2, 2.2) * (1.0 + 0.35 * (_nb_meute() - 1))   # meute : chacun son tour
				if fiche.get("meute", false) and _nb_meute() > 1:
					_changer(ENCERCLE)
					_seuil_bond = randf_range(0.6, 1.8)
				else:
					_changer(TRAQUE)
		TITUBE:
			if _t > _duree_titube:
				_changer(TRAQUE)
		FUITE:
			var loin := global_position - joueur.global_position
			loin.y = 0.0
			mv = loin.normalized() if loin.length() > 0.1 else -global_transform.basis.z
			vitesse = float(fiche["course"])
			loco = "Jog_Fwd" if anim.has_animation("Jog_Fwd") else "Walk"
			if dist > float(fiche["detection"]) * 2.5 and _t > 4.0:
				if not bool(fiche.get("domestique", false)):
					origine = global_position      # il se calme là où il s'est enfui (un domestique rentre chez lui)
				else:
					_cible_errance = origine
				_changer(REPOS)
				_choisir_repos()
		SUIT:
			# husky : rejoint le joueur (marche de près, trot de loin), s'arrête à ~2,5 m, rentre chez lui quand Faune le renvoie
			if not suit_joueur or mort_j:
				_cible_errance = origine
				_changer(ERRE)
			elif dist > 2.6:
				mv = dir
				face = dir
				vitesse = maxf(float(fiche["marche"]), float(fiche["course"]) * minf(dist / 10.0, 1.0)) if dist > 5.0 else float(fiche["marche"])
				loco = "Walk" if vitesse < 2.4 else ("Jog_Fwd" if anim.has_animation("Jog_Fwd") else "Walk")
			else:
				face = dir
	_bouger(dt, mv, vitesse, loco, face, 6.0 if hostile else 4.0, _repos)
	_vitesse_clip(loco)

## Cible de l'image (Rivalites) : seules les bêtes hostiles ont un rival ; la faune fuit le joueur et ignore le reste.
func _cible_du_moment(dt: float, hostile: bool, det: float) -> Node3D:
	if not hostile:
		return joueur
	_t_rival -= dt
	if _t_rival <= 0.0:
		_t_rival = Rivalites.PERIODE
		if rival != null and (not Rivalites.vivant(rival) or global_position.distance_to(rival.global_position) > det * 2.2):
			rival = null
		if rival == null:
			rival = Rivalites.chercher(self, det * (0.6 if fiche.get("embuscade", false) else 1.0) if etat in [REPOS, ERRE] else det)
	return Rivalites.cible(self, rival, joueur)

## Vitesse des clips selon l'espèce (EnnemiBase règle Walk / Jog_Fwd sur les références humaines).
func _vitesse_clip(loco: String) -> void:
	if loco == "" or _vit < 0.05:
		return
	var ref := float(fiche["ref_course"]) if loco == "Jog_Fwd" or (loco == "Walk" and _vit > 2.0) else float(fiche["ref_marche"])
	anim.speed_scale = clampf(_vit / ref, 0.5, 2.0) * Statuts.facteur_vitesse(self)

func _retour() -> void:
	_cible_errance = origine
	_changer(ERRE)

func _attaquer() -> void:
	_changer(ATTAQUE)
	_coup_donne = false
	_vit = 0.0
	_jouer("Attack", 0.1, true)

func _nb_meute() -> int:
	if meute == "":
		return 1
	var n := 0
	for b in get_tree().get_nodes_in_group("bete_quat"):
		if b.get("meute") == meute and b.vivant():
			n += 1
	return n

## Au repos : regarde, broute (Eat) ou se gratte (Idle_2) ; de temps en temps il erre dans son rayon.
func _choisir_repos() -> void:
	_t_choix = randf_range(4.0, 11.0)
	if dort:                    # couché : tête basse (Eat) au quart de vitesse, ne bouge plus
		_t_choix = randf_range(15.0, 25.0)
		_repos = "Eat" if anim.has_animation("Eat") else "Idle"
		_jouer(_repos, 0.6)
		anim.speed_scale = 0.25
		return
	anim.speed_scale = 1.0
	var r := randf()
	if r < 0.35:
		var a := randf() * TAU
		_cible_errance = origine + Vector3(sin(a), 0, cos(a)) * randf_range(1.5, rayon_errance)
		_changer(ERRE)
		return
	if r < 0.65 and anim.has_animation("Eat") and not bool(fiche["hostile"]):
		_repos = "Eat"
	elif r < 0.8 and anim.has_animation("Idle_2"):
		_repos = "Idle_2"
	else:
		_repos = "Idle"
	_jouer(_repos, 0.4)

## PixelFX v3 (scripts/fx/pixel_fx_creatures.gd) : souffle froid à l'arrêt, poussière de neige à la course ; sans effet si PixelFX est coupé.
func _process(dt: float) -> void:
	PixelFxCreatures.bete(self, dt)

# ------------------------------------------------------------------ mort (sans ragdoll : clip Death, ou MortAraignee)

## Mort : clip Death (loup, gibier, domestiques) ; l'araignée bascule sur le dos, pattes repliées, par une animation calculée sur sa pose
## (MortAraignee : le clip Death du pack la laissait ventre en l'air, perchée sur des pattes tendues). Le corps glisse un peu dans le sens
## du coup puis se POSE : la destination est prise sur le sol (rayon) et le corps s'aligne sur la pente ; ensuite plus rien ne le bouge
## (EnnemiBase._physics_process s'arrête au cadavre). Jamais de ragdoll, de finisher ni de démembrement sur une bête.
func _mourir(origine_coup := Vector3.ZERO, _quantite := 20.0, _puissant := false, r: Dictionary = {}, sorte := "") -> void:
	if est_mort:
		return
	CombatCoop.noter_mort(self, origine_coup, _quantite, _puissant, sorte)   # coop : les marionnettes meurent aussi
	degeler()
	est_mort = true
	_t_mort = 0.0
	_sur_mort()
	mort.emit(ident)
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	var dir := global_position - origine_coup
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else -global_transform.basis.z
	anim.speed_scale = 1.0
	var sq := modele.find_child("Skeleton3D", true, false) as Skeleton3D
	if espece == "araignee" and sq != null and anim.has_animation("Death"):
		var chemin := String(anim.get_animation("Death").track_get_path(0).get_concatenated_names())
		var local := modele.global_transform.basis.inverse() * dir
		var lib := AnimationLibrary.new()
		lib.add_animation("araignee", MortAraignee.animation(sq, chemin, 1.0 if local.x < 0.0 else -1.0, modele))
		if anim.has_animation_library("mort"):
			anim.remove_animation_library("mort")
		anim.add_animation_library("mort", lib)
		_anim = "mort/araignee"
		anim.stop()
		anim.play("mort/araignee", 0.0)
	else:
		_jouer("Death" if anim.has_animation("Death") else "Death01", 0.1, true)
	# un peu de poids : poussé dans le sens du coup, il glisse en ralentissant puis se pose sur le sol (et sur la pente)
	var glisse := (0.7 if _puissant else 0.35) * clampf(float(fiche.get("haut", 1.0)), 0.5, 1.6)
	var but := global_position + dir * glisse
	var sol := _sol_normale(but)
	if sol.is_empty():
		sol = _sol_normale(global_position)
		but = global_position
	var arrivee := global_position
	var cible_base := global_basis
	if not sol.is_empty():
		arrivee = Vector3(but.x, (sol["p"] as Vector3).y, but.z)
		var n: Vector3 = sol["n"]
		var av := global_basis.z - n * global_basis.z.dot(n)
		if av.length() > 0.01 and n.dot(Vector3.UP) > 0.5:
			cible_base = Basis.looking_at(-av.normalized(), n).orthonormalized().scaled(global_basis.get_scale())
	var q0 := global_basis.get_rotation_quaternion()
	var q1 := cible_base.get_rotation_quaternion()
	var echelle := global_basis.get_scale()
	var p0 := global_position
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void:
		if is_instance_valid(self):
			global_position = p0.lerp(arrivee, t)
			global_basis = Basis(q0.slerp(q1, t)).scaled(echelle), 0.0, 1.0, 0.55).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	var point := point_impact()
	combat.effets_mort(r if not r.is_empty() else {"info": {"point": point, "direction": dir, "normale": -dir}}, sorte if sorte != "" else "legere", joueur)
	if bool(fiche["hostile"]) or not _contenu_butin().is_empty():
		_laisser_butin()

## Sol sous `p` (rayon vertical qui ignore les créatures et le joueur) : {"p": point, "n": normale}, {} si rien.
func _sol_normale(p: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.2, 0), p - Vector3(0, 3.0, 0))
	var ex: Array[RID] = [get_rid()]
	if joueur != null:
		ex.append(joueur.get_rid())
	for e in get_tree().get_nodes_in_group("ennemis"):
		if e is CollisionObject3D:
			ex.append((e as CollisionObject3D).get_rid())
	q.exclude = ex
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	return {} if h.is_empty() else {"p": h["position"], "n": h["normal"]}
