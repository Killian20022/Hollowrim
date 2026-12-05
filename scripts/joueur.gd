extends CharacterBody3D
## Joueur à la première personne : marche, course, saut, balancement de tête,
## vie, vigueur, coups reçus. Les touches sont physiques : ZQSD sur AZERTY = WASD sur QWERTY.

signal touche(degats: float)
signal deces
## Magie (scripts/magie/, docs/MAGIE.md) — contrat avec le HUD (agent effets) : contenu des deux mains (Dictionary :
## genre "sort" / "arme" / "bouclier" / "torche" / "vide", id, nom, ecole, type, cout…) à chaque changement.
signal etat_mains_change(gauche: Dictionary, droite: Dictionary)
## Action refusée (main "gauche" / "droite", raison lisible : « Pas assez de mana », « Recharge », …).
signal action_refusee(main: String, raison: String)

const MAINS := preload("res://scripts/mains.gd")
const CORPS := preload("res://scripts/corps_joueur.gd")
const CAMERA_TP := preload("res://scripts/camera_tp.gd")

const VITESSE := 3.2
const COURSE := 6.5
const SAUT := 4.4
const GRAVITE := 13.0
const SENSIBILITE := 0.0022
const LIMITE := EtendueMonde.LIMITE_JOUEUR  # bord du terrain jouable (108 m, EtendueMonde)
const COUT_COURSE := 12.0  # vigueur par seconde
const ACCROUPI_VITESSE := 0.5   # facteur de vitesse accroupi (marche 3,2 -> 1,6 m/s)
const ACCROUPI_CAPSULE := 1.1   # hauteur de la capsule accroupi (1,8 debout)
const ACCROUPI_TETE := 1.0      # hauteur des yeux accroupi (1,62 debout)
const ACCROUPI_CORPS := 0.78    # écrasement vertical du corps visible en 3e personne
const ACCROUPI_TRANSITION := 9.0   # vitesse (1/s) du passage debout <-> accroupi
const CHUTE_DEHORS := 25.0   # filet anti-chute : sous le terrain de plus de 25 m (dehors)
const CHUTE_SOUS_TERRE := -260.0   # sous terre (la grotte descend à -228,4 m)

var vie := 100.0
var vie_max := 100.0
const VIE_BASE := 100.0
const BONUS_BENEDICTION := 10.0
var benediction := false

## Bénédiction des ancêtres (choix « respecter les offrandes », quetes.gd) : +10 vie max permanents, jamais cumulés.
func regler_benediction(active: bool, soigner := false) -> void:
	benediction = active
	recalculer_stats()
	if soigner and active:
		vie = minf(vie_max, vie + BONUS_BENEDICTION)
	vie = minf(vie, vie_max)
var vigueur := 100.0
# --- esquive (ReglagesCombat.ESQUIVE_*, docs/COMBAT.md « Esquive »)
var esquive_t := -1.0              # temps écoulé depuis le début de l'esquive (s) ; -1 = pas d'esquive en cours
var esquives := 0                  # nombre d'esquives lancées (tests)
var esquives_evitees := 0          # coups annulés par l'invulnérabilité (tests)
var _esquive_dir := Vector3.ZERO
var _esquive_cote := 0.0           # -1 gauche, +1 droite, 0 en arrière (inclinaison de la caméra)
var _esquive_attente := 0.0
var vigueur_max := 100.0
## Mana (magie) : payé par les sorts, régénéré REGEN_MANA/s après DELAI_MANA s sans dépense ni incantation (« en combat » :
## un mage qui temporise entre deux salves), puis REGEN_MANA_CALME/s après DELAI_CALME_MANA s sans lancer de sort
## (« hors combat » : le réservoir se remplit en ~6 s au lieu de ~14 s ; docs/MAGIE.md « Équilibrage »).
var mana := 100.0
var mana_max := 100.0
const REGEN_MANA := 7.0
const DELAI_MANA := 1.2
const REGEN_MANA_CALME := 18.0
const DELAI_CALME_MANA := 4.0
var _repos_mana := 0.0
var _calme_mana := 0.0
## Lus par le HUD (agent effets) : charge 0..1 de chaque main, recharges {id_sort: s restantes}, effets actifs du
## joueur [{nom, duree, ecole}] (protection, enchantement, lenteur…). Tenus par mains.magie (MainSort).
var charge_gauche: float:
	get:
		return mains.magie.charge("gauche") if mains != null and mains.get("magie") != null else 0.0
var charge_droite: float:
	get:
		return mains.magie.charge("droite") if mains != null and mains.get("magie") != null else 0.0
var recharges: Dictionary:
	get:
		return mains.magie.recharges if mains != null and mains.get("magie") != null else {}
var statuts_actifs: Array:
	get:
		var st: Array = mains.magie.statuts_actifs() if mains != null and mains.get("magie") != null else []
		return st + potions.statuts() if not potions.actifs.is_empty() else st
## Barre de raccourcis du HUD (8 cases) : une icône par raccourci de data/magie/raccourcis.json (main gauche, sinon droite).
var raccourcis: Array:
	get:
		var r: Array = []
		var eq: Variant = mains.magie.eq if mains != null and mains.get("magie") != null else null
		if eq != null:
			for e: Dictionary in eq.raccourcis:
				var id := String(e.get("gauche", "vide"))
				if id == "vide":
					id = String(e.get("droite", ""))
				r.append("" if id == "vide" else id)
		r.resize(8)
		for i in 8:
			if r[i] == null:
				r[i] = ""
		return r
## FURTIVITÉ (scripts/furtivite.gd, docs/COMBAT.md « Furtivité ») : accroupi (Ctrl, bascule), progression 0..1 du passage,
## `detection` 0..1 = vigilance la plus haute parmi les ennemis et PNJ proches (œil du HUD), `est_court` = course de l'image.
var accroupi := false
var accroupi_k := 0.0
var detection := 0.0
var est_court := false
var _det_acc := 0.0
var _forme: CollisionShape3D
var _capsule: CapsuleShape3D
var mort := false
var a_terre := false      # coop (lot 3) : à terre, relevable par un allié (scripts/reseau/a_terre.gd) ; sinon toujours faux
var en_dialogue := false  # posé par la boîte de dialogue : ni marche ni combat
var secousse := 0.0
## Tassement de la caméra (coup 3, coup lourd : mains.gd) : 1 → 0 en ~0,18 s, la vue plonge un instant puis revient.
var tassement := 0.0
var ennemi_vise: Node = null
## Dernier coup subi (pour la chute du corps à la mort) : origine de l'attaquant et dégâts.
var origine_dernier_coup := Vector3.ZERO
var degats_dernier_coup := 0.0
## Ralentissement (givre du mage, onde du troll) : durée restante (s) et facteur de vitesse (le plus fort l'emporte).
var lenteur := 0.0
var lenteur_facteur := 1.0
var progression := Progression.new()   # RPG (docs/RPG.md) : niveau, points, attributs, perks, compétences
var competences: Competences = progression.competences   # alias historique (mains.gd, hud.gd…)
var inventaire := Inventaire.new()
var equipement_corps := EquipementCorps.new(inventaire)   # tete, torse, mains, pieds, cou, anneau (lot A : effets)
## Potions et nourriture en cours (effets progressifs, délais) : scripts/effets_potions.gd.
var potions := EffetsPotions.new()
## Poids du sac au-dessus de la capacité : marche lente, pas de course. `avis` : texte pour le HUD (branché par le monde).
signal avis(texte: String)
const LENTEUR_SURCHARGE := 0.6
var surcharge := false
var _t_avis_surcharge := 0.0

var tete: Node3D
var camera: Camera3D
var mains: Node3D
var corps: Node3D  # corps visible à la troisième personne
var camera_tp: Node3D
var arc: ArcJoueur
var troisieme := false  # V : bascule première / troisième personne
## Matériau du sol au dernier pas / à la dernière réception (MateriauSol : neige, terre, pierre, bois, eau).
var materiau_sol := MateriauSol.NEIGE
var _pas := 0.0
var _dernier_pas := 0
var _dist_trace := 0.0
var _pied_trace := false
var _etait_au_sol := true
var _repos_vigueur := 0.0
var _recul := Vector3.ZERO
var _bruit_secousse := FastNoiseLite.new()
## Caméra « corps » (scripts/combat/camera_corps.gd) : balancement de tête, saut / atterrissage, accompagnement des
## attaques, micro-secousse des impacts, coup reçu ; ressorts critiques à pas fixe, options du menu (CameraCorps.facteurs).
var camera_corps := CameraCorps.new()
var _secousse_prec := 0.0
var _t := 0.0
## Multijoueur (lot 1) : vrai pour le joueur de CETTE machine (seul à lire Input, à avoir la caméra courante et à simuler).
## Faux pour l'avatar d'un joueur distant (scripts/reseau/proto_avatar.gd pilote sa position) ; à poser AVANT add_child.
var est_local := true
## Corps du joueur (JoueurBase : « homme » | « femme ») : choisi au début d'une nouvelle partie, sauvegardé avec le personnage,
## répliqué aux autres joueurs (AvatarDistant, évènement « avatar_equip »).
var apparence := "homme"

func _ready() -> void:
	_actions()
	progression.equipement_corps = equipement_corps
	if est_local:   # coop : un avatar distant ne doit pas devenir la progression « courante » (perks, compétences) du joueur de cette machine
		progression.activer()   # ReglagesCombat.competence() lit les perks de ce joueur
	progression.change.connect(recalculer_stats)
	equipement_corps.change.connect(func(_e: String) -> void: recalculer_stats())
	floor_snap_length = 0.4
	var forme := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	forme.shape = capsule
	forme.position.y = 0.9
	add_child(forme)
	_forme = forme
	_capsule = capsule
	tete = Node3D.new()
	tete.position.y = 1.62
	add_child(tete)
	camera = Camera3D.new()
	camera.fov = 72.0
	camera.near = 0.05
	camera.far = 90.0  # lot 7 : au-delà de la fin du brouillard (75 m max) rien n'est visible
	tete.add_child(camera)
	camera.current = est_local
	mains = Node3D.new()
	mains.set_script(MAINS)
	mains.joueur = self
	camera.add_child(mains)
	corps = Node3D.new()
	corps.set_script(CORPS)
	corps.joueur = self
	if est_local:
		apparence = JoueurBase.valide(Jeu.apparence_arg() if Jeu.apparence_arg() != "" else Jeu.apparence_choisie)
	corps.apparence = apparence
	corps.mains = mains
	add_child(corps)
	camera_tp = Node3D.new()
	camera_tp.set_script(CAMERA_TP)
	camera_tp.joueur = self
	add_child(camera_tp)
	arc = ArcJoueur.new()   # arc du joueur (data/arc/arc_joueur.json) : inactif tant que l'arc n'est pas équipé
	arc.joueur = self
	add_child(arc)
	for a in OS.get_cmdline_user_args():
		if a == "--vue=3":
			basculer_vue(true)
	_bruit_secousse.frequency = 2.0
	if est_local:
		add_to_group("joueur_local")   # PauseCoop / ATerre retrouvent le joueur de CETTE machine
		ATerre.installer(self)         # coop : état « à terre » (inerte en solo)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		basculer_vue(true)   # avatar distant : corps visible, jamais la caméra

## V : passe de la première à la troisième personne. La caméra de la tête reste en place
## (hors champ) : les coups d'épée et les invites partent donc toujours des yeux du joueur.
func basculer_vue(troisieme_personne: bool) -> void:
	troisieme = troisieme_personne
	mains.visible = not troisieme and not (arc != null and arc.actif)
	corps.definir_vue(troisieme)
	if arc != null:
		arc.vue_changee()
	if troisieme:
		camera_tp.recaler()
		camera_tp.camera.current = est_local
	else:
		camera.current = est_local

func _actions() -> void:
	Touches.installer()   # avant/arriere/gauche/droite/saut/course/esquive… : actions de l'InputMap, touches réglables (Options > Touches)
	Manette.installer(get_tree())   # manette : dernière entrée et filtre des axes (déjà posé par l'autoload en jeu ; tests --script)

## Manette (scripts/manette.gd) : stick droit = regard, à chaque image (zone morte, courbe, sensibilité, inversion Y des Options).
## Les mains reçoivent le même balancement d'inertie qu'avec la souris (en pixels équivalents).
func _process(dt: float) -> void:
	if not est_local or mort or en_dialogue:
		return
	var r := Manette.rotation_regard(dt)
	if r == Vector2.ZERO:
		return
	rotate_y(r.x)
	tete.rotation.x = clampf(tete.rotation.x + r.y, -1.45, 1.45)
	if mains != null and mains.get("passifs") != null:
		mains.passifs.souris(Vector2(-r.x, -r.y) / SENSIBILITE)

func _unhandled_input(e: InputEvent) -> void:
	if not est_local:
		return
	if e is InputEventJoypadButton and e.pressed and e.button_index != JOY_BUTTON_START and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED   # manette en jeu (curseur rendu par Échap) : les mains reprennent les entrées
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not mort and not en_dialogue:
		# screen_relative : non réduit par l'agrandissement du rendu 480x270
		var k := SENSIBILITE * Jeu.sensibilite   # options du joueur (menu Options)
		rotate_y(-e.screen_relative.x * k)
		tete.rotation.x = clampf(tete.rotation.x - e.screen_relative.y * k * (-1.0 if Jeu.inverser_y else 1.0), -1.45, 1.45)
	elif e is InputEventMouseButton and e.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif e.is_action_pressed("vue", false):
		basculer_vue(not troisieme)
	elif e.is_action_pressed("accroupi", false):
		s_accroupir(not accroupi)
	elif e is InputEventKey and e.pressed and e.physical_keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

## S'accroupir (Ctrl, bascule) ou se relever. Se relever est refusé sous un plafond trop bas ; la course, un saut ou la mort relèvent.
func s_accroupir(oui: bool) -> bool:
	if oui == accroupi:
		return accroupi
	if oui and (mort or en_dialogue):
		return false
	if not oui and not place_debout():
		return false
	accroupi = oui
	return true

## Vrai si rien ne gêne la capsule debout (rayon vers le haut du dessus de la capsule accroupie à la hauteur debout).
func place_debout() -> bool:
	if not is_inside_tree():
		return true
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * (ACCROUPI_CAPSULE - 0.1), global_position + Vector3.UP * 1.85, 1, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

## Appelé par un ennemi ou un PNJ qui surveille le joueur : sa jauge de vigilance (0..1) ; l'œil du HUD montre la plus haute.
func signaler_vigilance(v: float) -> void:
	_det_acc = maxf(_det_acc, v)

## Furtivité de l'image : transition de la capsule et des yeux, sorties forcées, jauge `detection`, pratique de la compétence.
func _furtivite(dt: float, marche: bool) -> void:
	if accroupi and (mort or en_dialogue or esquive_t >= 0.0):
		accroupi = false if place_debout() else accroupi
	var but := 1.0 if accroupi else 0.0
	if not is_equal_approx(accroupi_k, but):
		accroupi_k = move_toward(accroupi_k, but, ACCROUPI_TRANSITION * dt)
		var h := lerpf(1.8, ACCROUPI_CAPSULE, accroupi_k)
		_capsule.height = h
		_forme.position.y = h * 0.5
		tete.position.y = lerpf(1.62, ACCROUPI_TETE, accroupi_k)
		corps.scale.y = lerpf(1.0, ACCROUPI_CORPS, accroupi_k)
	var cible := _det_acc
	detection = cible if cible > detection else move_toward(detection, cible, 1.5 * dt)
	_det_acc = 0.0
	if accroupi and marche and detection > 0.02 and detection < 0.98 and not mort:
		progression.pratiquer("furtivite", Furtivite.PRATIQUE * dt)

## Paie `quantite` de mana si possible (sinon rien n'est retiré) ; la régénération reprend DELAI_MANA s après.
func depenser_mana(quantite: float) -> bool:
	if quantite <= 0.0:
		return true
	if mana + 0.001 < quantite:
		return false
	mana = maxf(0.0, mana - quantite)
	_repos_mana = DELAI_MANA
	_calme_mana = 0.0
	return true

## Retient la régénération de mana (incantation en cours).
func retenir_mana() -> void:
	_repos_mana = maxf(_repos_mana, DELAI_MANA)
	_calme_mana = 0.0

## Soin (sort de soin, drain, combo « moisson »).
## Maxima recalculés (jamais stockés) : base + attributs du niveau + bonus (équipement, perks) + bénédiction ; charge du
## sac. Appelé sur Progression.change et EquipementCorps.change. Les jauges courantes sont seulement bornées.
func recalculer_stats() -> void:
	vie_max = VIE_BASE + progression.bonus_vie() + (BONUS_BENEDICTION if benediction else 0.0)
	mana_max = 100.0 + progression.bonus_magie()
	vigueur_max = 100.0 + progression.bonus_vigueur()
	inventaire.capacite_bonus = progression.bonus_charge() + (10000.0 if Jeu.test_butin() else 0.0)   # --test-butin : jamais surchargé
	vie = minf(vie, vie_max)
	mana = minf(mana, mana_max)
	vigueur = minf(vigueur, vigueur_max)

func soigner(quantite: float) -> void:
	if mort or quantite <= 0.0:
		return
	vie = minf(vie_max, vie + quantite)

## Retire de la vigueur ; la récupération reprend une seconde après.
func depenser(quantite: float) -> void:
	vigueur = maxf(0.0, vigueur - quantite)
	_repos_vigueur = 1.0

## ESQUIVE (touche Alt gauche ou C) : pas de côté dans la direction tenue (gauche / droite), en arrière sinon. ESQUIVE_DISTANCE m en
## ESQUIVE_DUREE s (vitesse décroissante), invulnérable les ESQUIVE_INVULNERABLE premières secondes (recevoir_coup renvoie
## "esquive"), coûte ESQUIVE_COUT de vigueur. Refusée sans assez de vigueur, pendant l'attente, ou si les mains ne le permettent pas
## (Mains.peut_esquiver : elle annule une récupération de coup / la garde, jamais un coup en cours). `entree` : direction imposée
## (tests), sinon les touches de déplacement. Renvoie vrai si elle part.
func esquiver(entree := Vector2(INF, INF)) -> bool:
	if mort or en_dialogue or esquive_t >= 0.0 or _esquive_attente > 0.0 or vigueur < ReglagesCombat.ESQUIVE_COUT:
		return false
	if mains != null and not mains.peut_esquiver():
		return false
	var e := entree if entree.x != INF else Input.get_vector("gauche", "droite", "avant", "arriere")
	_esquive_cote = signf(e.x) if absf(e.x) > 0.3 else 0.0
	var local := Vector3(_esquive_cote, 0.0, 0.0) if _esquive_cote != 0.0 else Vector3(0.0, 0.0, 1.0)
	_esquive_dir = (transform.basis * local).normalized()
	esquive_t = 0.0
	esquives += 1
	depenser(ReglagesCombat.ESQUIVE_COUT)
	_repos_vigueur = 0.8
	if mains != null:
		mains.esquive_commencee()
	Sons.jouer(self, ["cloth1", "cloth2"], -6.0, 0.1)
	return true

## Vrai pendant la fenêtre d'invulnérabilité de l'esquive.
func esquive_invulnerable() -> bool:
	return esquive_t >= 0.0 and esquive_t < ReglagesCombat.ESQUIVE_INVULNERABLE

## Appelé par un ennemi qui frappe. Renvoie "parade", "bloque", "esquive" (coup évité) ou "touche".
## `options` (facultatif ; troll de givre, mage nordique) : "imparable" (part 0..1 des dégâts qui traverse la garde ; > 0 = pas de
## parade possible, le coup « se pare mal »), "recul" (m/s, 4 par défaut), "ralenti" (Vector2(durée s, facteur de vitesse)),
## "secousse" (minimum de secousse de caméra).
## Multijoueur : un coup porté à l'AVATAR d'un joueur distant (est_local faux) n'est pas résolu ici : la victime décide (parade,
## esquive, armure) sur sa machine ; scripts/reseau/proto_coop.gd relaie ce signal.
signal coup_distant(degats: float, origine: Vector3, options: Dictionary)

func recevoir_coup(degats: float, origine: Vector3, options := {}) -> String:
	if not est_local:
		coup_distant.emit(degats, origine, options)
		return "touche"
	if mort or a_terre:
		return ""
	if esquive_invulnerable():
		esquives_evitees += 1
		return "esquive"
	# armure (lot A, EquipementCorps) : coup physique × 120 / (120 + armure × compétence Armure) ; coup élémentaire
	# (options.type glace / feu / electricite / tenebres) : résistance resist_* + resist_magie de l'équipement et des perks, plafonnée à 80 %
	var type_coup := String(options.get("type", ""))
	if EquipementCorps.est_magique(type_coup):
		degats *= 1.0 - EquipementCorps.resistance_totale(progression, type_coup)
	else:
		degats *= EquipementCorps.facteur_armure(equipement_corps.armure_totale() * ReglagesCombat.competence("armure"))
	var vers := origine - global_position
	vers.y = 0.0
	# magie : protection (sort canalisé de face) — absorbe une part du coup contre du mana ; un coup encaissé peut couper
	# une incantation (MainSort._sur_touche, signal touche)
	if mains.get("magie") != null:
		degats = mains.magie.absorber(degats, origine, options)
		if degats <= 0.0:
			return "bloque"
	# garde (phase 3, mains.defendre / DefenseJoueur) : cône de 120° devant, réduction et coût selon l'arme tenue, parade
	# parfaite dans la fenêtre (anti-spam), garde brisée quand l'endurance ne suffit plus (une partie du coup passe).
	# Coup « imparable » (troll de givre, mage nordique) : pas de parade parfaite possible, et une part du coup traverse la garde.
	var imparable := float(options.get("imparable", 0.0))
	var g: Dictionary = mains.defendre(degats, origine, imparable > 0.0)
	if not g.is_empty():
		Progression.garde_tenue(self, g, degats, origine)   # pratique de la Parade + perks de parade parfaite (lot B)
		if g["issue"] != "brisee":
			vie = maxf(minf(vie, 1.0), vie - float(g["degats"]))   # un coup bloqué ne tue pas
			if imparable > 0.0:
				# la part imparable passe la garde (elle peut tuer), recul atténué
				vie -= degats * imparable
				_recul = -vers.normalized() * float(options.get("recul", 4.0)) * 0.6
				secousse = maxf(secousse, float(options.get("secousse", 0.5)))
				touche.emit(degats * imparable)
				if vie <= 0.0:
					vie = 0.0
					_vaincu()
					return "touche"
			if options.has("ralenti"):
				var rl: Vector2 = options["ralenti"]
				ralentir(rl.x * 0.5, rl.y)   # ralentissement atténué par la garde
			return String(g["issue"])
		degats = float(g["degats"])
	vie -= degats
	progression.pratiquer("armure", 0.3 + degats * 0.04)   # coup encaissé sans garde (lot B)
	origine_dernier_coup = origine
	degats_dernier_coup = degats
	secousse = maxf(secousse, maxf(0.7, float(options.get("secousse", 0.0))))
	_recul = -vers.normalized() * float(options.get("recul", 4.0))
	camera_corps.coup_recu(global_transform.basis.inverse() * vers, degats / 30.0)
	_secousse_prec = secousse   # pas un impact du joueur (CameraCorps.impact)
	if options.has("ralenti"):
		var rl: Vector2 = options["ralenti"]
		ralentir(rl.x, rl.y)
	touche.emit(degats)
	Sons.jouer(self, ["impactPunch_heavy_000", "impactPunch_heavy_001", "impactPunch_heavy_002"], 0.0)
	if vie <= 0.0:
		vie = 0.0
		_vaincu()
	return "touche"

## 0 PV : coop avec un allié debout = « à terre » (ATerre : 30 s, relevable) ; sinon (solo, ou personne pour relever) mort habituelle.
func _vaincu() -> void:
	if ATerre.peut_tomber(self):
		ATerre.tomber(self)
		return
	mort = true
	deces.emit()

## Ralentit le joueur `duree` s (vitesse × `facteur`) ; un ralentissement plus fort ou plus long remplace le précédent.
func ralentir(duree: float, facteur: float) -> void:
	if lenteur <= 0.0 or facteur <= lenteur_facteur:
		lenteur_facteur = facteur
	lenteur = maxf(lenteur, duree)

var _point_sur := Vector3.ZERO
var _point_sur_valide := false
var _t_point_sur := 0.0

## Filet anti-chute : mémorise ~1 fois par seconde un point sûr (au sol) ; sous le seuil, retour à ce point sans pénalité.
func _filet(dt: float) -> void:
	var monde := get_parent()
	if monde == null or not monde.has_method("hauteur"):
		return
	var p := global_position
	# sous terre : drapeau du monde, ou profondeur (crypte -140, grotte -214 : toujours sous -100 ; un test peut y téléporter sans drapeau)
	var sous_terre: bool = monde.get("_sous_terre_actif") == true or p.y < -100.0
	var seuil: float = CHUTE_SOUS_TERRE if sous_terre else float(monde.hauteur(p.x, p.z)) - CHUTE_DEHORS
	if p.y < seuil:
		var cible: Vector3 = _point_sur if _point_sur_valide else Vector3(monde.get("depart_joueur"))
		if cible == Vector3.ZERO:
			return
		global_position = cible + Vector3(0, 0.2, 0)
		velocity = Vector3.ZERO
		push_warning("Filet anti-chute : joueur ramené à %s" % cible)
		return
	_t_point_sur -= dt
	if _t_point_sur <= 0.0 and is_on_floor() and not mort:
		_t_point_sur = 1.0
		_point_sur = p
		_point_sur_valide = true

func ressusciter(lieu: Vector3, lacet: float) -> void:
	position = lieu
	rotation.y = lacet
	tete.rotation = Vector3.ZERO
	velocity = Vector3.ZERO
	vie = vie_max
	vigueur = vigueur_max
	mana = mana_max
	mort = false
	a_terre = false
	# « À terre » (ATerre._tomber) gèle les contrôles via en_dialogue ; la mort (30 s sans secours) ne le rend jamais -> joueur FIGÉ
	# après la réapparition (seul « tomber puis être relevé » le débloquait). Même chose pour un maintien PvP / un menu fermé pendant la mort.
	# Seule une fenêtre coop encore ouverte garde le joueur « occupé ».
	var victime := get_node_or_null("PvpVictime") as PvpVictime
	if victime != null:
		victime.reinitialiser()   # PvP : mort pendant une saisie / un vol / un ragdoll -> `tenu`, `en_vol` et ragdoll remis à zéro
	en_dialogue = PauseCoop.occupe()
	potions.vider()
	PixelFxCreatures.respawn(position, rotation.y)   # PixelFX v3 : colonne de lueur

## Surcharge (poids du sac > capacité) : avis au passage, et un rappel si on tente de courir.
func _surcharge(dt: float) -> void:
	_t_avis_surcharge -= dt
	var lourd := inventaire.surcharge()
	if lourd != surcharge:
		surcharge = lourd
		avis.emit(("Surchargé (%.0f / %.0f) : marche lente, course impossible." % [inventaire.poids(), inventaire.capacite()]) if lourd else "Vous n'êtes plus surchargé.")
		_t_avis_surcharge = 6.0
	elif lourd and _t_avis_surcharge <= 0.0 and Input.is_action_just_pressed("course") and not mort:
		_t_avis_surcharge = 4.0
		avis.emit("Surchargé : impossible de courir (%.0f / %.0f)." % [inventaire.poids(), inventaire.capacite()])

## Image de physique précédente et dialogue à l'image précédente : le bouton qui FERME un menu (jeu en pause) ou un dialogue
## (B de la manette = aussi l'esquive, Y = le saut…) ne déclenche pas l'action du jeu à la reprise.
var _image_physique := -1
var _dialogue_avant := false

func _physics_process(dt: float) -> void:
	if not est_local:
		return   # avatar distant : position/vitesse imposées par le réseau, aucune entrée lue
	_t += dt
	var image := Engine.get_physics_frames()
	var reprise := (_image_physique >= 0 and image - _image_physique > 1) or _dialogue_avant
	_image_physique = image
	_dialogue_avant = en_dialogue
	if not is_on_floor():
		velocity.y -= GRAVITE * dt
	elif Input.is_action_just_pressed("saut") and not mort and not en_dialogue and not reprise and vigueur > 5.0:
		velocity.y = SAUT
		depenser(6.0)
		EffetsSol.saut(self)
		MateriauSol.saut(self)
	var entree := Vector2.ZERO if (mort or en_dialogue) else Input.get_vector("gauche", "droite", "avant", "arriere")
	var dir := (transform.basis * Vector3(entree.x, 0.0, entree.y)).normalized()
	potions.avancer(self, dt)
	_surcharge(dt)
	if accroupi and (Input.is_action_pressed("course") or Input.is_action_just_pressed("saut")) and not mort and not en_dialogue:
		s_accroupir(false)   # courir ou sauter relève (refusé sous un plafond bas : on reste accroupi, sans course)
	var court: bool = Input.is_action_pressed("course") and vigueur > 0.0 and entree.y < 0.0 and not mains.bloque and not surcharge and not accroupi
	est_court = court
	var vitesse := COURSE if court else VITESSE
	if surcharge:
		vitesse *= LENTEUR_SURCHARGE
	if mains.bloque:
		vitesse *= 0.5
	if accroupi:
		vitesse *= ACCROUPI_VITESSE
	var magie_m: Variant = mains.get("magie")
	if magie_m != null:
		vitesse *= magie_m.facteur_vitesse()   # sort qui se charge : on avance plus lentement (ChargeSort)
	if arc != null:
		vitesse *= arc.facteur_vitesse()   # arc bandé : marche ralentie (ArcJoueur)
	if lenteur > 0.0:
		lenteur -= dt
		vitesse *= lenteur_facteur
		if lenteur <= 0.0:
			lenteur_facteur = 1.0
	if court and dir != Vector3.ZERO:
		vigueur = maxf(0.0, vigueur - COUT_COURSE * competences.cout_course() * dt)
		progression.pratiquer("athletisme", dt * 0.12)
		_repos_vigueur = 0.6
	var cible := dir * vitesse + _recul
	_recul = _recul.lerp(Vector3.ZERO, 1.0 - exp(-8.0 * dt))
	var reactivite := 1.0 - exp(-(10.0 if is_on_floor() else 2.0) * dt)
	velocity.x = lerpf(velocity.x, cible.x, reactivite)
	velocity.z = lerpf(velocity.z, cible.z, reactivite)
	_esquive_attente = maxf(0.0, _esquive_attente - dt)
	if not mort and not en_dialogue and not reprise and Input.is_action_just_pressed("esquive"):
		esquiver()
	if esquive_t >= 0.0:
		# vitesse décroissante (somme = ESQUIVE_DISTANCE sur ESQUIVE_DUREE) : le départ est vif, l'arrivée douce
		esquive_t += dt
		var u := esquive_t / ReglagesCombat.ESQUIVE_DUREE
		if u >= 1.0 or mort:
			esquive_t = -1.0
			_esquive_attente = ReglagesCombat.ESQUIVE_ATTENTE
		else:
			var v := ReglagesCombat.ESQUIVE_DISTANCE / ReglagesCombat.ESQUIVE_DUREE * 2.0 * (1.0 - u)
			velocity.x = _esquive_dir.x * v
			velocity.z = _esquive_dir.z * v
	var vy_avant := velocity.y
	move_and_slide()
	if is_on_floor() and not _etait_au_sol and vy_avant < -3.0 and not mort:
		EffetsSol.atterrissage(self, -vy_avant)   # gerbe et cuvette dans la neige
		materiau_sol = MateriauSol.en(get_parent(), global_position)
		MateriauSol.atterrissage(self, materiau_sol, -vy_avant)
	_etait_au_sol = is_on_floor()
	position.x = clampf(position.x, -LIMITE, LIMITE)
	position.z = clampf(position.z, -LIMITE, LIMITE)
	_filet(dt)
	_furtivite(dt, entree != Vector2.ZERO)

	# récupération
	_repos_vigueur -= dt
	if _repos_vigueur <= 0.0:
		vigueur = minf(vigueur_max, vigueur + 22.0 * progression.facteur("regen_vigueur") * dt)
	if not mort and not a_terre:
		vie = minf(vie_max, vie + 0.8 * progression.facteur("regen_vie") * dt)
	_repos_mana -= dt
	_calme_mana += dt
	if _repos_mana <= 0.0 and not mort:
		var regen := REGEN_MANA_CALME if _calme_mana >= DELAI_CALME_MANA else REGEN_MANA
		mana = minf(mana_max, mana + regen * progression.facteur("regen_magie") * dt)
	var recup := progression.prendre_recup_furtive()   # perk Mémoire de Muninn (attaque furtive)
	if recup > 0.0 and not mort:
		vigueur = minf(vigueur_max, vigueur + recup)
		mana = minf(mana_max, mana + recup)

	# pas dans la neige
	var vitesse_sol := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and vitesse_sol > 0.3:
		_pas += dt * vitesse_sol * 2.4
		var n := floori(_pas / PI)
		if n != _dernier_pas:
			_dernier_pas = n
			materiau_sol = MateriauSol.en(get_parent(), global_position)
			MateriauSol.pas(self, materiau_sol, court)   # neige, terre, pierre, bois ou eau (docs/SON.md)
			EffetsSol.pas(self, Vector2(velocity.x, velocity.z), n % 2 == 0, court)   # gerbe (sol enneigé seulement)
	if is_on_floor() and vitesse_sol > 0.3:   # empreintes : un pas réel tous les ~0,7 m (0,95 m en courant), pied gauche puis droit
		_dist_trace += vitesse_sol * dt
		if _dist_trace >= (0.95 if court else 0.7):
			_dist_trace = 0.0
			_pied_trace = not _pied_trace
			EffetsSol.empreinte_pas(self, Vector2(velocity.x, velocity.z), _pied_trace, court)
	# caméra « corps » (CameraCorps) : options Mouvement de tête / Secousses, « Réduire les mouvements » compris
	var f := CameraCorps.facteurs()
	camera_corps.tete = f["tete"]
	camera_corps.secousses = f["secousses"]
	secousse = maxf(0.0, secousse - dt * 1.8)
	# un coup du joueur qui porte fait monter la secousse (profils d'impact) : petit recul de la vue, amorti si puissant
	if secousse > _secousse_prec + 0.05 and mains != null and mains.get("combat") != null \
			and (mains.combat.attaque() or mains.combat.etat == EtatCombat.RECUPERATION):
		camera_corps.impact(secousse)
	_secousse_prec = secousse
	camera_corps.avancer(dt, vitesse_sol if not mort else 0.0, _pas, is_on_floor(), velocity.y, secousse, global_position.y)
	if mort or a_terre:
		# on s'effondre
		tete.rotation.z = lerpf(tete.rotation.z, 1.2, 1.0 - exp(-3.0 * dt))
		camera.position = camera.position.lerp(Vector3(0, -1.2, 0), 1.0 - exp(-12.0 * dt))
	else:
		camera.position = camera_corps.position
	camera.rotation = camera_corps.rotation
	if esquive_t >= 0.0 and not mort:
		# petit décalage + inclinaison vers le côté de l'esquive (en arrière : la tête se relève et la vue s'abaisse), réglés par
		# l'option « Mouvement de tête » / « Réduire les mouvements »
		var k := sin(PI * clampf(esquive_t / ReglagesCombat.ESQUIVE_DUREE, 0.0, 1.0)) * float(f["tete"])
		camera.rotation.z += -_esquive_cote * 0.12 * k
		camera.rotation.x += (0.06 if _esquive_cote == 0.0 else 0.0) * k
		camera.position += Vector3(_esquive_cote * 0.07, -0.1, 0.0) * k
	camera.h_offset = camera_corps.decalage.x
	camera.v_offset = camera_corps.decalage.y
	if tassement > 0.0:
		tassement = maxf(0.0, tassement - dt * 5.5)
		camera.v_offset -= sin(minf(tassement, 1.0) * PI) * 0.035 * float(f["secousses"])
	var cam_tp: Camera3D = camera_tp.camera
	cam_tp.h_offset = camera.h_offset
	cam_tp.v_offset = camera.v_offset
	cam_tp.rotation.z = camera.rotation.z

## Change le corps visible (JoueurBase : « homme » | « femme ») ; reconstruit le modèle s'il diffère (chargement, réseau).
func definir_apparence(a: String) -> void:
	apparence = JoueurBase.valide(a)
	if corps != null and corps.has_method("definir_apparence"):
		corps.definir_apparence(apparence)
