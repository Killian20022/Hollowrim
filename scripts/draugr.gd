extends CharacterBody3D
## Draugr : mort-vivant nordique (modèles squelettes KayKit, animés).
## Il dort au sol ou monte la garde ; il se réveille, traque, frappe, titube, meurt.
## Le guerrier porte un bouclier et bloque parfois les coups légers de face.
## Types « squelette » (épée) et « squelette_archer » (arc : variante visuelle, aucun système de tir) : ossements nordiques
## (SqueletteGuerrier), plus rapides et plus fragiles aux coups puissants que les draugrs ; même squelette, mêmes animations.
##
## Options de monde.creer_draugr (donjons) — toutes facultatives, posées avant add_child :
##   "patrouille": Array[Vector3]  points MONDE ; état PATROUILLE (marche lente, pause à chaque point, retour après abandon).
##   "archer": true                tir à l'arc réel (Projectile) : distance 6-15 m, ligne de vue, armement annoncé ~1,1 s ; le type
##                                 « squelette_archer » est archer d'office. Corps à corps faible si le joueur est collé.
##   "poste": true                 archer qui ne bouge pas (corniche, hauteur) : tire jusqu'à 18 m, voit le joueur 7 m plus haut/bas.
##   "degats_tir": float           dégâts de la flèche (10 par défaut).
##   "reveil_evt": "<événement>"   dort (même debout) jusqu'à ce que quetes.signaler(<événement>) survienne (réveil immédiat si déjà vu).
##   "boss": "svanhild" | "hrafn" | "jarl"   voir _regler_boss ; l'ident vaut le nom du boss si aucun ident n'est donné.
##   "zombie": true                draugr désarmé animé par capture Mixamo (« Not So Scary Zombie Pack », clips Zombie_* de
##                                 Humain.bibliotheque) : allongé face contre terre, il se RELÈVE (Zombie_Reveil) quand le joueur
##                                 approche, titube vers lui (Zombie_Marche, jamais de course), frappe à mains nues (poing, coup de
##                                 tête, griffes) et encaisse avec ses propres réactions. Le reste (dégâts, chute, mort, ragdoll,
##                                 démembrement) est celui des autres draugrs.
## Méthodes publiques : vivant(), en_combat(), recevoir_coup(), alerter() ; signal mort(ident).
## Combat (branche combat/degats_gore) : dégâts, posture, réactions, sang, plaies et morts par le composant CombatEnnemi
## (scripts/combat/) ; finishers : finisher_possible(joueur) -> catégorie, subir_finisher(categorie, info) ; voir docs/DEGATS.md.

const ExclusionsGroupes := preload("res://scripts/combat/exclusions_groupes.gd")   # lot R (HR-031) : listes d'exclusion en cache

enum { DORT, REVEIL, GARDE, TRAQUE, ATTAQUE, TITUBE, MORT, PATROUILLE, VISE, APPEL, ANNONCE, SOUFFLE, ETOURDI, CHUTE }

signal mort(ident: String)

const EPEE := preload("res://assets/modeles/joueur/epee_nordique.glb")
## Prise de l'épée dans la main droite (repère de l'os hand_r) : lame de l'auriculaire vers
## l'index, poignée au creux des doigts — calculée par outils/calcul_prise.gd.
var prise := Transform3D(Basis(Vector3(-0.999251, -0.038334, -0.005288), Vector3(-0.014458, 0.24307, 0.969901), Vector3(-0.035895, 0.969252, -0.243442)), Vector3(-0.007936, 0.142938, 0.002241))
const ATTAQUES := ["Sword_Attack", "Sword_Attack", "Punch_Cross"]
const POINGS_OS := ["Punch_Cross", "Zombie_Griffes", "Punch_Cross", "Zombie_Poing"]   # squelette sans arme : coups de poing osseux et griffes
## Draugr « zombie » : clips Zombie_* joués à la place des clips Quaternius (même logique d'états) ; la course devient la démarche.
const ANIMS_ZOMBIE := {"Sword_Idle": "Zombie_Attente", "Idle": "Zombie_Attente", "Walk": "Zombie_Marche", "Jog_Fwd": "Zombie_Marche",
	"Hit_Chest": "Zombie_Coup2", "Hit_Head": "Zombie_Coup"}
const ATTAQUES_ZOMBIE := ["Zombie_Poing", "Zombie_Griffes", "Zombie_Tete", "Zombie_Poing"]
## Vitesse du corps supposée par Zombie_Marche (capture : 0,85 m en 1,53 s, bassin reporté à l'échelle du squelette).
const REF_MARCHE_ZOMBIE := 0.55

const GRAVITE := 13.0
const DETECTION := 17.0
const REVEIL_DISTANCE := 10.0
const ABANDON := 45.0
const PORTEE := 1.9
const MARCHE := 0.85  # démarche lente et raide (Walk à ~0,82 de sa vitesse d'origine)
const MARCHE_PROCHE := 1.2  # derniers mètres avant le corps à corps
const COURSE := 3.4
## Vitesses du corps supposées par les animations de la bibliothèque (mesurées avec
## outils/mesure_pas.gd : pied d'appui) : Walk 1,03 m/s, Jog_Fwd ≈ 6 m/s. speed_scale = vitesse réelle / référence
## évite que les pieds glissent (Walk à 0,85 m/s => ~0,82 ; Jog_Fwd à 3,4 m/s => ~0,57 : course lourde de mort-vivant).
const REF_MARCHE := 1.03
const REF_COURSE := 6.0
const ACCEL := 8.0  # m/s²
const ROT_MAX := 6.0  # rad/s ; 10 pendant le geste d'attaque

var type := "guerrier"
var _portee := PORTEE   # portée du corps à corps : PORTEE modulée par l'arme tenue (ArmesEnnemis.stats_combat)
var _arme := ""         # arme du catalogue tenue (méta « arme_id » du modèle) ; vide = mains nues, arc ou ancien corps
var _poings := false  # squelette Tripo sans arme (par défaut, ModelesTripo) : griffes et poings
var _os := false  # type « squelette* » (renseigné dans _ready)
var _humain := false  # bandit vivant (personnage de base) : bourse « cadavre_bandit » au lieu de « cadavre_draugr »
## Allures propres au type (le squelette est plus vif que le draugr, dont la marche est lente et raide).
var _marche := MARCHE
var _marche_proche := MARCHE_PROCHE
var _course := COURSE
var dort := false
var joueur: CharacterBody3D
## Coop (lot 4a) : vrai chez un invité — marionnette (IA coupée ; position, animation, PV de l'hôte).
var marionnette := false
var vie := 80.0
var vie_max := 80.0
var degats := 11.0   # PV et dégâts : ReglagesCombat (table unique d'équilibrage), posés dans _ready
var nom_affiche := "Draugr"
# réglages facultatifs, posés avant add_child (boss…)
var echelle := 1.0
var apparence := {}  # remplace des éléments de l'allure (corps, cheveux, tenue)
var teinte := Color(0.78, 0.82, 0.92)
var saturation := 0.3
var vie_imposee := 0.0
var degats_imposes := 0.0
var debout := false  # endormi debout (niches) plutôt qu'allongé
var variante := ""  # squelettes : arme imposée (« epee », « arc », « hache ») ; vide = tirée de l'identifiant
var teinte_os := ""    # squelettes : teinte imposée (« givre », « sang », « braise », « ivoire ») ; vide = tirée de l'identifiant (C10)
var modele_ancien := false   # option : ancien corps (DraugrNordique / SqueletteGuerrier) malgré les modèles Tripo par défaut (ModelesTripo, factions)
var ident := ""  # pour la sauvegarde (les draugrs tués restent morts)
var hud: Control
var quetes: Node  # posé par monde.creer_draugr (événements de réveil)
# --- options donjons (voir l'en-tête) ---
var patrouille: Array = []
var archer := false
var poste := false
var degats_tir := 10.0
var reveil_evt := ""
var boss := ""
var zombie := false
## Faction (data/factions.json) : posée par le lieu (grotte_jeu : « pillard » pour les bandits) ; vide = déduite (Factions.de).
var faction := ""
## Ennemi d'une faction hostile qu'il combat (Rivalites) ; null = il ne s'occupe que du joueur.
var rival: Node3D
var _t_rival := 0.0
var _menace_base := false      # _menace hors combat contre un rival (séries, geste annoncé, contournement : réservés au joueur)
var _attend := false           # endormi jusqu'à l'événement reveil_evt
var _p_i := 0
var _p_pause := 0.0
var _rythme := 1.0             # vitesse des gestes d'attaque (boss lents)
var _bouclier := 0.3           # chance de bloquer un coup léger de face
var _phase := 1
var _combo := 0
# --- menace des ennemis courants (ReglagesCombat.MENACE_*, docs/COMBAT.md « Menace des ennemis courants »)
var _menace := false           # ennemi courant : ni chef ni archer (séries de coups, geste annoncé, contournement)
var _serie := 0                # rang du coup dans la série en cours (1, 2, 3)
var _serie_max := 1            # longueur tirée de la série
var _lourd := false            # le geste en cours est le coup de taille ANNONCÉ (non parable)
var _lourd_pre := 0.0          # durée du clip avant l'impact (s, à vitesse 1)
var _centre_lourd := Vector3.ZERO   # centre du repère au sol, figé au début de la préparation
var vigilance := 0.0           # furtivité (scripts/furtivite.gd) : jauge de repérage 0..1 d'un garde / patrouilleur
var _alerte: Node3D            # repère rouge au sol (telegraphe_sol.gd)
var _marque: Label3D           # « ! » rouge au-dessus de la tête pendant la préparation (lisible aussi quand le sol est hors champ)
var _pulsation: Tween          # lueur pulsée du corps pendant la préparation
var _cd_lourd := 0.0           # attente avant le prochain geste annoncé (s)
var _armure := 0.0             # hyper-armure restante après un titubement (s)
var _cote_pause := 1.0         # sens dans lequel il tourne autour du joueur entre deux séries
var _esq_t := 0.0               # durée restante du pas de côté pour éviter un sort (s)
var _esq_dir := Vector3.ZERO
var _esq_attente := 0.0
var _lecon := 0.0              # > 0 : draugr du premier combat guidé (aides.gd, differer_geste_annonce) — pas de charge du lanceur
var _lateral := Vector3.ZERO   # vitesse latérale de contournement (m/s, recalculée à chaque image)
var _t_groupe := 0.0
var _allie_contact: Node3D     # allié déjà au contact du joueur (il passe alors sur le flanc)
var _flanc_t := 0.0
const AMORCE := 0.8            # ennemi courant : il lance son coup à PORTEE + AMORCE, fait un pas d'élan (ELAN m/s) et le coup porte jusqu'à PORTEE + 0,6
const ELAN := 2.4
const ENGAGEMENT := 0.35       # part de la préparation d'un coup de série pendant laquelle un coup moyen peut encore l'interrompre
var _repli := 0.0              # durée restante d'un pas en arrière entre deux séries (s)
var _appel := ""
var _appel_fait := false
var _cri_fait := false
var _cd_souffle := 4.0
var _souffle_dir := Vector3.ZERO
var _cone: Node3D
var _tir_fait := false
var _tir_cible := Vector3.ZERO
var _los := true
var _t_los := 0.0
var _coince := 0.0
var _retr := false
var _pos_prec := Vector3.ZERO
const VISE_DUREE := 1.1
const PORTEE_TIR := 15.0
const DIST_MIN_TIR := 6.0
## Contournement des obstacles par rayons (bandits de la grotte : caisses, tables, colonnes, parois) ; les draugrs des
## cryptes gardent leur marche en ligne droite.
var contourne := false
var _cote := 1.0               # côté préféré pour longer un obstacle (+1 gauche, -1 droite)
var _tenue := 0.0              # durée pendant laquelle la direction de contournement est conservée (pas d'hésitation)
var _dir_evit := Vector3.ZERO
var _detour := 0.0             # durée restante d'un détour forcé (bloqué)
var _dernier := Vector3.ZERO
var _t_bloque := 0.0
const BUTIN := preload("res://scripts/butin.gd")
const TELEGRAPHE := preload("res://scripts/combat/telegraphe_sol.gd")   # repère rouge au sol du geste annoncé
## Un ennemi immobile au sol ne relance move_and_slide() qu'à cette période (re-vérifie le sol sous ses pieds).
const IMMO_PERIODE := 0.4

var etat := GARDE
var modele: Node3D
var anim: AnimationPlayer
var origine := Vector3.ZERO
var _t := 0.0
var _anim := ""
var _attaque := ""
var _coup_donne := false
var _recharge := 0.0
var _recul := Vector3.ZERO
var _mailles: Array[MeshInstance3D] = []
var _var := 1.0  # petite variation de rythme propre à chaque draugr
var _vit := 0.0
var _v_reel := 0.0             # vitesse horizontale vraiment parcourue au dernier move_and_slide (EvitementActeur)
var _sur_place := 0.0          # s pendant lesquelles il veut avancer sans avancer : il passe au repos (plus de course sur place)
var _pieds: PiedsAuSol  # pieds posés sur le terrain (coupé tant qu'il dort ou se relève allongé)
var _ragdoll: Ragdoll  # corps physique à la mort
var _gele := false             # gelé par SalleActive (hors salle active) : process coupé et caché
var _mode_avant := Node.PROCESS_MODE_INHERIT
var _immo := 0.0               # durée depuis le dernier move_and_slide d'un ennemi immobile au sol
## Combat : composant (dégâts, posture, effets), durée de la titubation en cours, phase de la chute (CHUTE).
var combat: CombatEnnemi
var _duree_titube := 0.55
var _releve := false

## Nom lisible (barre de l'ennemi du HUD) quand aucun nom n'est imposé (options, boss) : d'après le profil de combat.
func _nommer(profil_nom: String) -> void:
	if nom_affiche == "Draugr":
		match profil_nom:
			"draugr_guerrier":
				nom_affiche = "Draugr ancien"
			"bandit":
				nom_affiche = "Bandit"

func _ready() -> void:
	add_to_group("ennemis")
	_os = type.begins_with("squelette")
	vie_max = ReglagesCombat.vie("draugr")
	degats = ReglagesCombat.degats("draugr")
	if type == "guerrier":
		vie_max = ReglagesCombat.vie("guerrier")
		degats = ReglagesCombat.degats("guerrier")
	if type == "sbire" or type == "gobelin":
		vie_max = ReglagesCombat.vie("sbire")
		degats = ReglagesCombat.degats("sbire")
		if type == "gobelin":      # gobelin Tripo (par défaut, voir EnnemiTripo / ModelesTripo) : petit, fragile, vif
			vie_max *= 0.6
			degats *= 0.8
			_marche = 1.3
			_marche_proche = 1.7
			_course = 4.0
			nom_affiche = "Gobelin"
			if echelle == 1.0:
				echelle = 0.667
	elif _os:
		nom_affiche = "Squelette"
		vie_max = ReglagesCombat.vie("squelette")
		degats = ReglagesCombat.degats("squelette")
		_marche = 1.05
		_marche_proche = 1.5
		_course = 4.3
	if type == "squelette_archer":
		archer = true
	if zombie and not _os:
		archer = false
		degats = ReglagesCombat.degats("zombie")
		_marche = 0.5
		_marche_proche = 0.7
		_course = 0.8
		_rythme = 1.1      # gestes capturés un peu longs : légèrement accélérés
		_bouclier = 0.0
	if archer:
		if not _os:
			nom_affiche = "Bandit archer"
		degats = minf(degats, ReglagesCombat.degats("archer_melee"))  # corps à corps faible : l'arc est son arme
		contourne = true
	if not patrouille.is_empty():
		contourne = true
	_regler_boss()
	if vie_imposee > 0.0:
		vie_max = vie_imposee
	if degats_imposes > 0.0:
		degats = degats_imposes
	_menace = boss == "" and not archer
	_menace_base = _menace
	if _menace:
		_rythme *= ReglagesCombat.MENACE_RYTHME
		_cd_lourd = randf_range(ReglagesCombat.MENACE_LOURD_PREMIER.x, ReglagesCombat.MENACE_LOURD_PREMIER.y)
		_cote_pause = [1.0, -1.0].pick_random()
	vie = vie_max
	CombatCoop.enregistrer.call_deferred(self)   # coop : id stable, réplication, échelle PV / dégâts selon le nombre de joueurs
	floor_snap_length = 0.4
	var forme := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.8
	if type == "gobelin":
		capsule.radius = 0.27
		capsule.height = 1.2
	forme.shape = capsule
	forme.position.y = capsule.height * 0.5
	add_child(forme)

	var app := EnnemisNordiques.apparence_defaut(type, apparence)
	_humain = app.has("perso")
	if app.has("perso"):
		modele = Personnage.creer(app["perso"])      # bandits vivants : personnage de base unifie (PersoDef)
	elif type == "gobelin":
		modele = EnnemiTripo.creer("gobelin", ArmesEnnemis.tirer("gobelin", ident), "gobelin")
	elif _os:
		modele = EnnemisNordiques.squelette({"type": type, "archer": archer, "ident": ident, "variante": variante, "teinte": teinte_os, "modele_ancien": modele_ancien})   # copie d'un gabarit préconstruit
	else:
		# pnj/ennemis : archétypes nordiques + variante (EnnemisNordiques) ; --pnj-anciens = ancien corps Humain
		var spec := {"type": type, "archer": archer, "boss": boss, "ident": ident, "apparence": app}
		if modele_ancien:
			spec["modele_ancien"] = true
		if zombie:
			spec["zombie"] = true
		modele = EnnemisNordiques.creer(spec)
		if modele == null:
			modele = Humain.creer(app)
	modele.scale = Vector3.ONE * echelle
	_poings = _os and bool(modele.get_meta("squelette_poings", false))
	if _poings:
		degats *= 0.85    # griffes et poings osseux : un peu moins qu'à l'épée
	_armer_catalogue()
	add_child(modele)
	for mi: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		_mailles.append(mi)
	var squelette: Skeleton3D = modele.find_child("Skeleton3D", true, false)
	if not _os and not zombie and not modele.has_meta("armes_nordiques"):
		if archer:
			_armer_arc(squelette)
		else:
			_armer(squelette)  # le squelette porte son arme dans son modèle
	_pieds = PiedsAuSol.equiper(modele, self) as PiedsAuSol
	anim = modele.get_node("Animations")
	var profil := ProfilCible.pour(ProfilCible.nom_pour(type, boss, modele))
	if boss != "":
		profil.posture_max *= 2.2
	combat = CombatEnnemi.equiper(self, modele, profil)
	combat.boss = boss != ""
	_nommer(profil.nom)
	_var = randf_range(0.94, 1.06)
	origine = global_position
	_pos_prec = global_position
	_immo = randf() * IMMO_PERIODE   # phases différentes : les ennemis immobiles ne relancent pas move_and_slide la même image
	if reveil_evt != "" and quetes != null and not quetes.vus.has(reveil_evt):
		_attend = true
		dort = true
		quetes.evenement.connect(_sur_evenement)
	if dort:
		etat = DORT
		_regler_pieds()
		if debout:
			_jouer("Idle", 0.0)
			anim.speed_scale = 0.0  # figé dans sa niche
			anim.advance(0.0)       # pose appliquée tout de suite : sous --paisible (process coupé), plus de T-pose
		elif _zombie_ok():
			# allongé face contre terre : première image du relevé capturé (aucun raccord au réveil)
			_anim = "Zombie_Reveil"
			anim.play("Zombie_Reveil", 0.0)
			anim.seek(0.0, true)
			anim.pause()
		else:
			# allongé : dernière image de l'animation de mort
			_jouer("Death01", 0.0)
			anim.seek(_duree("Death01") - 0.05, true)
			anim.pause()
	else:
		if not patrouille.is_empty():
			etat = PATROUILLE
			_p_i = _plus_proche()
		_jouer("Sword_Idle", 0.0)
		anim.seek(randf() * 2.0, true)  # phase au hasard : les gardes ne bougent pas en même temps (update immédiat : pas de T-pose si le process est coupé)

## Le réveil : un dormeur allongé rejoue sa mort à l'envers et se relève.
func _reveiller() -> void:
	anim.speed_scale = 1.0
	if not debout:
		PixelFxCreatures.reveil(self)   # PixelFX v3 : neige soulevée, buée
	if _zombie_ok() and not debout:
		_anim = "Zombie_Reveil"
		anim.play("Zombie_Reveil", 0.0)
		return
	if debout:
		_jouer("Sword_Idle", 0.6)
	else:
		_anim = "reveil"
		anim.play_backwards("Death01")

func _duree_reveil() -> float:
	if _zombie_ok() and not debout:
		return _duree("Zombie_Reveil")
	return 0.8 if debout else _duree("Death01")

## Clips Zombie_* disponibles (bibliothèque reportée présente) pour ce draugr « zombie ».
func _zombie_ok() -> bool:
	return zombie and anim != null and anim.has_animation("Zombie_Reveil")

## Nom du clip réellement joué (draugr « zombie » : clip capturé correspondant).
func _clip(nom: String) -> String:
	if zombie and ANIMS_ZOMBIE.has(nom) and anim.has_animation(ANIMS_ZOMBIE[nom]):
		return ANIMS_ZOMBIE[nom]
	return nom

## Arme du catalogue tenue (ArmesEnnemis) : dégâts, rythme des gestes et portée suivent l'arme, par rapport à l'épée de soldat (bornes dans
## data/armes/armes_ennemis.json). Les chefs à arme unique (hache de Kolbeinn) gardent leurs réglages : leurs dégâts sont ceux de ReglagesCombat.
func _armer_catalogue() -> void:
	_arme = ArmesEnnemis.arme_de(modele)
	if _arme == "" or boss != "":
		return
	var st := ArmesEnnemis.stats_combat(_arme)
	degats *= float(st["degats"])
	_rythme *= float(st["rythme"])
	_portee = PORTEE + float(st["portee"])

## Lame nordique rouillée (modèle du joueur) tenue dans la main droite.
func _armer(squelette: Skeleton3D) -> void:
	var accroche := BoneAttachment3D.new()
	accroche.bone_name = "hand_r"
	squelette.add_child(accroche)
	var arme: Node3D = EPEE.instantiate()
	arme.transform = prise
	accroche.add_child(arme)
	var rouille := Palette.materiau(Palette.tex("rouille", ["#2a1c14", "#3b2a1e", "#4f3a2a", "#5e5048"], 4, 0.7), Vector2(1, 3))
	rouille.set_shader_parameter("tex_neige", rouille.get_shader_parameter("tex_base"))
	for mi: MeshInstance3D in arme.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = rouille
		_mailles.append(mi)

## Réglages des trois chefs (n'écrase pas vie_imposee / degats_imposes / echelle donnés par l'appelant).
func _regler_boss() -> void:
	match boss:
		"svanhild":
			nom_affiche = "Svanhild, Dame de givre"
			vie_max = ReglagesCombat.vie("svanhild")
			degats = ReglagesCombat.degats("svanhild")
		"hrafn":
			nom_affiche = "Hrafn, chef des bandits"
			vie_max = ReglagesCombat.vie("hrafn")
			degats = ReglagesCombat.degats("hrafn")
			_rythme = 0.85
			if echelle == 1.0:
				echelle = 1.08
		"jarl":
			nom_affiche = "Jarl Kolbeinn le Gelé"
			vie_max = ReglagesCombat.vie("jarl")
			degats = ReglagesCombat.degats("jarl")
			_rythme = 0.7
			_bouclier = 0.6
			if echelle == 1.0:
				echelle = 1.12

## Arc du bandit archer : le maillage « arc » du squelette (même rig) est repris sur le squelette humain.
func _armer_arc(squelette: Skeleton3D) -> void:
	if squelette == null:
		return
	var copie := SqueletteGuerrier.arc()
	squelette.add_child(copie)
	copie.skeleton = NodePath("..")
	var bois := Palette.materiau(Palette.tex("bois_arc", ["#2a1c10", "#3b2a18", "#4f3a22", "#5e4a30"], 4, 0.7), Vector2(1, 3))
	bois.set_shader_parameter("tex_neige", bois.get_shader_parameter("tex_base"))
	for s in copie.mesh.get_surface_count():
		copie.set_surface_override_material(s, bois)
	_mailles.append(copie)

func _plus_proche() -> int:
	var best := 0
	var d_best := INF
	for i in patrouille.size():
		var d: float = (patrouille[i] as Vector3).distance_to(global_position)
		if d < d_best:
			d_best = d
			best = i
	return best

func _sur_evenement(evt: String) -> void:
	if _attend and evt == reveil_evt:
		_attend = false
		degeler()
		if etat == DORT:
			_changer(REVEIL)
			_reveiller()
			Sons.jouer_a(self, ["giant1", "giant2", "giant3"], global_position + Vector3.UP, -2.0, 0.15)

## Un chef (ou un cri) met en alerte : les gardes et patrouilleurs se lancent à la poursuite.
func alerter() -> void:
	degeler()
	if etat in [GARDE, PATROUILLE]:
		_changer(TRAQUE)
	elif etat == DORT and not _attend:
		_changer(REVEIL)
		_reveiller()

func _ligne_de_vue() -> bool:
	var de := global_position + Vector3(0, 1.5 * echelle, 0)
	var vers_p: Vector3 = joueur.global_position + Vector3(0, 1.2, 0)
	var q := PhysicsRayQueryParameters3D.create(de, vers_p)
	var ex: Array[RID] = [get_rid(), joueur.get_rid()]
	ExclusionsGroupes.ajouter(ex, get_tree(), "ennemis")   # contient aussi get_rid() : sans effet (ensemble)
	q.exclude = ex
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

## Centre visé (Elements._centre) : celui du corps en ragdoll d'un sort de l'esprit (RagdollEsprit, méta es_centre), sinon 1,1 m
## au-dessus des pieds (la valeur par défaut d'Elements._centre).
func point_impact() -> Vector3:
	if has_meta("es_centre"):
		return get_meta("es_centre")
	return global_position + Vector3(0, 1.1, 0)

func vivant() -> bool:
	return etat != MORT

## Coop : état propre au draugr répliqué (pour les pieds au sol des marionnettes).
func coop_etat() -> Dictionary:
	return {"et": etat}

## Coop : joue le clip répliqué (`_anim` peut être un nom « logique » : réveil et relevé rejouent Death01 à l'envers).
func coop_jouer(nom: String) -> void:
	if nom == "reveil" or nom == "releve":
		_anim = nom
		anim.play_backwards("Death01")
	elif anim.has_animation(_clip(nom)):
		_jouer(nom, 0.2)
	else:
		_anim = nom

func coop_appliquer(d: Dictionary) -> void:
	if d.has("et") and int(d["et"]) != etat and int(d["et"]) != MORT and etat != MORT:
		etat = int(d["et"])
		_regler_pieds()

## Premier combat guidé (scripts/aides.gd) : retarde le prochain geste rouge annoncé (non parable) d'au moins `s` secondes,
## pour que l'élève apprenne à bloquer, frapper et se soigner sans être puni par un coup qu'on ne lui a pas encore montré.
func differer_geste_annonce(s: float) -> void:
	_cd_lourd = maxf(_cd_lourd, s)
	_lecon = 0.5   # rafraîchi à chaque image par aides.gd tant que la leçon dure : il ne charge pas l'élève qui se soigne au sort

## Cible de l'image : le rival (faction hostile, Rivalites) s'il est plus près que le joueur, sinon le joueur. Les chefs et les archers
## n'ont pas de rival (leurs pouvoirs et leurs tirs visent le joueur) ; un dormeur n'en cherche pas (un coup le réveille et le lui donne).
func _cible_du_moment(dt: float) -> Node3D:
	if archer or boss != "":
		return joueur
	_t_rival -= dt
	if _t_rival <= 0.0:
		_t_rival = Rivalites.PERIODE
		if rival != null and (not Rivalites.vivant(rival) or global_position.distance_to(rival.global_position) > ABANDON):
			rival = null
		if rival == null and etat not in [DORT, REVEIL]:
			rival = Rivalites.chercher(self, DETECTION)
	return Rivalites.cible(self, rival, joueur)

func en_combat() -> bool:
	return etat in [TRAQUE, ATTAQUE, TITUBE, VISE, APPEL, ANNONCE, SOUFFLE, ETOURDI, CHUTE]

## --- gel hors salle active (SalleActive) -------------------------------------------------
## Seuls les dormeurs, gardes et patrouilleurs peuvent être gelés : jamais un ennemi qui poursuit, frappe ou se relève.
func peut_geler() -> bool:
	return etat == DORT or etat == GARDE or etat == PATROUILLE

func est_gele() -> bool:
	return _gele

## Process, physique, animation et modificateurs de squelette coupés (process_mode DISABLED) et corps caché. Les signaux restent actifs
## (réveil par événement) : alerter(), _sur_evenement() et recevoir_coup() dégèlent d'eux-mêmes. La collision reste en place.
func geler() -> void:
	if _gele or etat == MORT or not peut_geler():
		return
	_gele = true
	_effacer_alerte()
	_mode_avant = process_mode
	process_mode = Node.PROCESS_MODE_DISABLED
	visible = false

func degeler() -> void:
	if not _gele:
		return
	_gele = false
	process_mode = _mode_avant
	visible = true

func _jouer(nom: String, fondu := 0.15, forcer := false) -> void:
	if _anim == nom and not forcer:
		return
	_anim = nom
	var clip := _clip(nom)
	if zombie and clip.begins_with("Zombie"):
		# clips capturés : jamais de stop() (il couperait le fondu -> saut de pose) ; fondu plus doux (0,2 s pour lancer un geste, 0,3 s
		# à la sortie d'une réaction ou d'une attaque) ; même clip relancé : repris du début (ses images extrêmes sont la même pose)
		fondu = maxf(fondu, 0.2 if forcer else 0.3)
		if forcer and String(anim.current_animation) == clip:
			anim.seek(0.0, true)
		else:
			anim.play(clip, fondu)
	else:
		if forcer:
			anim.stop()
		anim.play(clip, fondu)
	# Walk et Jog_Fwd : speed_scale réglé à chaque image sur la vitesse réelle
	if nom != "Walk" and nom != "Jog_Fwd":
		anim.speed_scale = _var if nom in ["Sword_Idle", "Idle"] else 1.0

func _duree(nom: String) -> float:
	return anim.get_animation(_clip(nom)).length

func _changer(nouvel: int) -> void:
	if nouvel != ATTAQUE:
		_lourd = false
		_effacer_alerte()
	etat = nouvel
	_t = 0.0
	_regler_pieds()

## Les pieds épousent le sol sauf s'il dort ou se relève de sa pose allongée (Death01 à l'envers).
func _regler_pieds() -> void:
	if _pieds == null:
		return
	var voulu := not (etat == DORT or etat == MORT or etat == CHUTE or (etat == REVEIL and not debout))
	if _pieds.actif != voulu:
		_pieds.actif = voulu

func _physics_process(dt: float) -> void:
	_t += dt
	if etat == MORT:
		# le cadavre est un ragdoll : plus de déplacement ni d'orientation
		if _t > 30.0 and not BUTIN.corps_a_fouiller(_butin):      # un cadavre encore fouillable ne disparaît pas (sinon : invite sans modèle)
			queue_free()
		return
	if marionnette:
		return   # coop : l'IA tourne chez l'hôte ; l'animation et la position arrivent par CombatCoop (réplicateur)
	CombatCoop.maj_cible(self, dt)   # coop : joueur le plus proche / menaçant (sans effet hors ligne)
	_recharge -= dt
	_cd_souffle -= dt
	_cd_lourd -= dt
	_armure -= dt
	_esq_attente -= dt
	_lecon -= dt
	_lateral = Vector3.ZERO
	if not is_on_floor():
		velocity.y -= GRAVITE * dt
	# cible : le joueur, ou un ennemi d'une faction hostile plus proche que lui (Rivalites) ; contre un rival, coups ordinaires seulement
	var c := _cible_du_moment(dt)
	var c_mort: bool = joueur.mort if c == joueur else not Rivalites.vivant(c)
	_menace = _menace_base and c == joueur
	var vers := c.global_position - global_position
	vers.y = 0.0
	var dist := vers.length()
	var dir := vers / dist if dist > 0.01 else Vector3.ZERO
	# Étages différents (crypte sous le cercle de pierres, joueur au-dessus ou l'inverse) : il ne
	# l'entend ni ne le voit, et ne peut pas le frapper à travers le sol.
	var ecart_y := absf(c.global_position.y - global_position.y)
	if ecart_y > (7.0 if archer else 3.5):
		dist = 1000.0
	elif ecart_y > 3.5 and dist < _portee + 1.0:
		dist = _portee + 1.0  # pas de corps à corps à travers un étage
	var vitesse := 0.0
	var regard := true
	var vitesse_rot := ROT_MAX
	var loco := ""  # animation de déplacement voulue ("" = sur place)

	match etat:
		DORT:
			regard = false
			if dist < REVEIL_DISTANCE * (Furtivite.facteur_reveil(c) if c == joueur else 1.0) and not c_mort and not _attend:
				_changer(REVEIL)
				_reveiller()
				Sons.jouer_a(self, ["giant1", "giant2", "giant3"], global_position + Vector3.UP, -2.0, 0.15)
		REVEIL:
			regard = _t > (_duree_reveil() * 0.75 if _zombie_ok() and not debout else 0.6)
			if _t >= _duree_reveil() * 0.95:
				_changer(TRAQUE)
		GARDE:
			var retour := origine - global_position
			retour.y = 0.0
			if retour.length() > 1.5:
				dir = retour.normalized()
				vitesse = _marche
				loco = "Walk"
			else:
				regard = false
				_jouer("Sword_Idle")
			if _reperer(dt, c, dist, true, c_mort):
				_changer(TRAQUE)
				Sons.jouer_a(self, ["mnstr1", "mnstr2", "mnstr3", "mnstr4"], global_position + Vector3.UP, -4.0, 0.15)
		PATROUILLE:
			if _p_pause > 0.0:
				_p_pause -= dt
				regard = false
				_jouer("Sword_Idle")
			else:
				var a: Vector3 = (patrouille[_p_i] as Vector3) - global_position
				a.y = 0.0
				if a.length() < 0.9:
					_p_pause = randf_range(1.2, 2.8)
					_p_i = (_p_i + 1) % patrouille.size()
				else:
					dir = a.normalized()
					vitesse = _marche * 0.85
					loco = "Walk"
			# détection : à plus de 8 m, il lui faut voir le joueur (pas de repérage à travers les murs)
			if _reperer(dt, c, dist, dist < 8.0 or c != joueur or _voit(dt), c_mort):
				_changer(TRAQUE)
				Sons.jouer_a(self, ["mnstr1", "mnstr2", "mnstr3", "mnstr4"], global_position + Vector3.UP, -4.0, 0.15)
		TRAQUE:
			if c_mort or dist > ABANDON:
				_p_i = _plus_proche() if not patrouille.is_empty() else 0
				_changer(PATROUILLE if not patrouille.is_empty() else GARDE)
			elif boss == "hrafn" and not _cri_fait:
				_cri_fait = true
				_lancer_appel("archers")
			elif boss == "svanhild" and _phase == 1 and vie <= vie_max * 0.5:
				_phase = 2
				_lancer_appel("squelettes")
			elif boss == "svanhild" and _phase == 2 and _cd_souffle <= 0.0 and dist > 2.5 and dist < 11.0:
				_lancer_souffle(dir)
			elif archer and dist > _portee:
				var av := global_position.distance_to(_pos_prec)
				_pos_prec = global_position
				if _retr and _vit > 0.3 and av < _vit * dt * 0.3:
					_coince += dt
				else:
					_coince = maxf(_coince - dt * 0.5, 0.0)
				_retr = false
				var voit := _voit(dt)
				var tir_max := 18.0 if poste else PORTEE_TIR
				if dist < DIST_MIN_TIR and not poste and _coince < 0.6:
					# trop près : il recule (dos tourné, il se retourne à distance) pour retrouver sa portée de tir
					dir = -dir
					vitesse = _course * 0.75
					loco = "Jog_Fwd"
					_retr = true
				elif (dist > tir_max or not voit) and not poste:
					vitesse = _course if dist > 6.0 else _marche_proche
					loco = "Jog_Fwd" if dist > 6.0 else "Walk"
				elif voit and dist <= tir_max and _recharge <= 0.0:
					_changer(VISE)
					_tir_fait = false
					_jouer("Pistol_Aim_Neutral", 0.12, true)
					anim.speed_scale = 1.4
					_eclair()  # éclat bref : l'armement est annoncé
					Sons.jouer_a(self, ["cloth1", "cloth2"], global_position + Vector3.UP, -2.0, 0.1)
				else:
					_jouer("Sword_Idle")
			elif dist > (_portee + AMORCE if _menace else _portee):
				vitesse = _course if dist > 4.0 else _marche_proche
				loco = "Jog_Fwd" if dist > 4.0 else "Walk"
				if dist > ReglagesCombat.CHARGE_DIST_MIN and _joueur_lanceur() and c == joueur and not zombie and boss == "" and _lecon <= 0.0:
					vitesse = _course * ReglagesCombat.CHARGE_LANCEUR   # face à un lanceur : il charge au lieu de marcher vers lui
					loco = "Jog_Fwd"
				if _menace:
					var flanc := _flanc(dist, dt)   # plusieurs ennemis : ceux qui ne sont pas au contact passent sur le flanc
					if flanc != Vector3.ZERO:
						dir = flanc
						vitesse = maxf(vitesse, _marche_proche * 1.4)
						loco = "Jog_Fwd" if vitesse > 2.4 else "Walk"
			elif _menace and _recharge > 0.0:
				# entre deux séries : il tourne autour du joueur, face à lui, au lieu de rester planté
				_flanc_t = 0.0
				regard = true
				var tang := Vector3(-dir.z, 0.0, dir.x) * _cote_pause
				_lateral = tang * 1.1 + dir * clampf(dist - (_portee - 0.2), -1.0, 1.0) * 0.7
				if _repli > 0.0:
					_repli -= dt
					_lateral = tang * 0.8 - dir * 2.8
				_jouer("Walk")
				anim.speed_scale = 0.8
			else:
				_flanc_t = 0.0
				_jouer("Sword_Idle")
				if _recharge <= 0.0:
					_coup_donne = false
					_combo = 0
					if _menace:
						_demarrer_serie(dir)
					else:
						_attaque = (POINGS_OS if _poings else ["Sword_Attack"] if _os else ATTAQUES).pick_random()  # le squelette frappe à l’arme (pas de coup de poing : la lame traverserait la tête)
						if _zombie_ok():
							_attaque = ATTAQUES_ZOMBIE.pick_random()
						if boss == "hrafn":
							_attaque = "Sword_Attack"
						_changer(ATTAQUE)
						_jouer(_attaque, 0.1, true)
						anim.speed_scale = _rythme
		VISE:
			# il suit le joueur des yeux, puis fige sa visée (dernier quart de seconde : le tir est évitable)
			vitesse_rot = 4.0
			regard = _t < VISE_DUREE - 0.3
			if regard:
				_tir_cible = joueur.global_position + Vector3(0, 1.1, 0)
			if not _tir_fait and _t >= VISE_DUREE:
				_tir_fait = true
				_tirer()
				_jouer("Pistol_Shoot", 0.05, true)
			if _t >= VISE_DUREE + 0.45:
				_recharge = randf_range(1.6, 2.4) * (ReglagesCombat.ARCHER_CADENCE_LANCEUR if _joueur_lanceur() else 1.0)
				_changer(TRAQUE)
		APPEL:
			regard = true
			vitesse_rot = 3.0
			if not _appel_fait and _t >= 0.6:
				_appel_fait = true
				_faire_appel()
			if _t >= 1.5:
				_recharge = 0.8
				_changer(TRAQUE)
		ANNONCE:
			# le cône de givre est dessiné au sol, direction FIGÉE : 0,8 s pour sortir du cône
			regard = false
			if _t >= 0.8:
				_changer(SOUFFLE)
				_jouer("Spell_Simple_Shoot", 0.05, true)
				_souffler()
		SOUFFLE:
			regard = false
			if _t >= 0.7:
				_cd_souffle = randf_range(6.5, 8.5)
				_recharge = 1.0
				_changer(TRAQUE)
		ATTAQUE:
			var duree := _duree(_attaque) / _rythme
			# contact : 42 % du geste (clips Quaternius) ou image mesurée sur la capture (clips Zombie_*, méta « impact »)
			var f_coup := 0.42
			var a_coup := anim.get_animation(_clip(_attaque))
			if a_coup.has_meta("impact") and float(a_coup.get_meta("impact")) > 0.0:
				f_coup = float(a_coup.get_meta("impact"))
			if _lourd:
				# coup de taille ANNONCÉ : préparation lente (arme levée, repère rouge au sol), frappe brusque, puis planté
				regard = false
				var pre := ReglagesCombat.MENACE_LOURD_PREPARATION
				var tot := ReglagesCombat.MENACE_LOURD_ANNONCE
				if _t < tot:
					anim.speed_scale = _lourd_pre * 0.5 / pre if _t < pre else _lourd_pre * 0.5 / (tot - pre)
				elif not _coup_donne:
					_coup_donne = true
					anim.speed_scale = 1.0
					_frapper_lourd()
				if _coup_donne and _t >= tot + maxf(0.7, _duree(_attaque) * (1.0 - f_coup)):
					_cd_lourd = randf_range(ReglagesCombat.MENACE_LOURD_ENTRE.x, ReglagesCombat.MENACE_LOURD_ENTRE.y)
					_recharge = randf_range(0.5, 0.9)
					_changer(TRAQUE)
			else:
				regard = _t < duree * minf(0.45, f_coup * 0.9)  # il se vise avant de frapper
				vitesse_rot = 10.0
				if not _coup_donne and _t >= duree * f_coup:
					_coup_donne = true
					Sons.jouer_a(self, ["swing", "swing2", "swing3"], global_position + Vector3.UP, -6.0, 0.2)
					var face := global_transform.basis.z
					if dist < _portee + 0.6 and dir.dot(Vector3(face.x, 0, face.z).normalized()) > 0.4 and c != joueur:
						Rivalites.frapper(self, c, degats * _mult_coup())
					elif dist < _portee + 0.6 and dir.dot(Vector3(face.x, 0, face.z).normalized()) > 0.4:
						var r: String = joueur.recevoir_coup(degats * _mult_coup(), global_position)
						if r == "parade":
							# parade réussie : le draugr est déséquilibré (grosse usure de posture, fenêtre de finisher)
							combat.subir_parade()
							if combat.etourdi > 0.0:
								_etourdir()
							else:
								_tituber(-dir * 1.2, 0.7)
							return
				if _menace:
					if not _coup_donne and dist > _portee - 0.1:
						_lateral = dir * ELAN   # pas d'élan pendant la préparation du coup
					if _coup_donne and _serie < _serie_max and _t >= duree * ReglagesCombat.MENACE_SERIE_DEPART and dist < _portee + 0.9 and not c_mort:
						_serie += 1   # coup suivant de la série, sans reprendre son souffle
						_combo = _serie - 1
						_coup_donne = false
						_lancer_coup_serie()
					elif _coup_donne and _t >= duree * 0.85:
						_recharge = randf_range(ReglagesCombat.MENACE_PAUSE.x, ReglagesCombat.MENACE_PAUSE.y)
						_cote_pause = [1.0, -1.0].pick_random()
						_repli = ReglagesCombat.MENACE_REPLI if randf() < 0.5 else 0.0
						_changer(TRAQUE)
				elif _t >= duree * 0.92:
					if boss == "hrafn" and _combo == 0 and dist < _portee + 1.2:
						# enchaînement lisible : deuxième coup d'un autre geste, un peu plus fort
						_combo = 1
						_attaque = "Punch_Cross"
						_coup_donne = false
						_changer(ATTAQUE)
						_jouer(_attaque, 0.1, true)
						anim.speed_scale = _rythme
						return
					_combo = 0
					_recharge = randf_range(1.8, 2.8) if boss != "" else randf_range(0.5, 1.6)
					_changer(TRAQUE)
		TITUBE:
			regard = false
			if _t > _duree_titube:
				if _menace:
					_armure = ReglagesCombat.MENACE_ARMURE
				_changer(TRAQUE)
		ETOURDI:
			# posture brisée : il titube sur place, sans frapper (fenêtre de finisher) ; le corps se balance (ReactionOs)
			regard = false
			if _t > 0.5 and _anim != "Sword_Idle":
				_jouer("Sword_Idle", 0.3)
				anim.speed_scale = 0.45
			if combat.etourdi <= 0.0:
				anim.speed_scale = 1.0
				_recharge = 0.6
				_changer(TRAQUE)
		CHUTE:
			# renversé : chute (Death01 accélérée), au sol ~1,3 s (finisher « sol »), puis se relève (Death01 à l'envers)
			regard = false
			var d_chute := _duree("Death01") / 1.6
			if not _releve and _t >= d_chute + 1.3:
				_releve = true
				combat.au_sol = false
				anim.speed_scale = 1.4
				anim.play_backwards("Death01")
				_anim = "releve"
			elif not _releve and _t >= d_chute * 0.6:
				combat.au_sol = true
			if _releve and _t >= d_chute + 1.3 + _duree("Death01") / 1.4 * 0.95:
				anim.speed_scale = 1.0
				_releve = false
				_recharge = 0.5
				_changer(TRAQUE)
		MORT:
			regard = false

	if contourne and loco != "":
		dir = _eviter(dir, dt)
	else:
		_detour = 0.0
		_t_bloque = 0.0
	var ecart := 0.0
	if (regard or loco != "") and dist > 0.01:
		var cible := atan2(dir.x, dir.z)
		ecart = angle_difference(rotation.y, cible)
		var pas := ecart * (1.0 - exp(-8.0 * dt))
		rotation.y += clampf(pas, -vitesse_rot * dt, vitesse_rot * dt)
	# déplacement : il ne court pas de dos ni de travers ; très désaligné, il pivote sur place
	var aligne := clampf(1.0 - (absf(ecart) - 0.3) / 1.0, 0.0, 1.0)
	if loco != "" and aligne >= 0.25:
		_vit = move_toward(_vit, vitesse * aligne, ACCEL * dt)
		# il pousse contre un obstacle sans avancer (vitesse RÉELLE) : au repos face à sa cible, l'évitement continue de chercher
		_sur_place = clampf(_sur_place + (dt if _vit > 0.4 and _v_reel < 0.15 * _vit else -2.0 * dt), 0.0, 1.0)
		if _sur_place > 0.35:
			_jouer("Sword_Idle")
		else:
			_jouer(loco)
			var ref := REF_MARCHE_ZOMBIE if _clip(loco) == "Zombie_Marche" else (REF_COURSE if loco == "Jog_Fwd" else REF_MARCHE)
			anim.speed_scale = clampf(maxf(_v_reel, _vit * 0.5) / ref, 0.4, 1.5)
	else:
		_vit = 0.0
		vitesse = 0.0
		if loco != "":
			_jouer("Sword_Idle")
	_recul = _recul.lerp(Vector3.ZERO, 1.0 - exp(-6.0 * dt))
	if etat == TRAQUE:
		if _esq_t <= 0.0 and _esq_attente <= 0.0 and boss == "" and not archer and not zombie:
			_esquiver_projectile()
		if _esq_t > 0.0:
			_esq_t -= dt
			_lateral += _esq_dir * ReglagesCombat.ESQ_ENNEMI_VITESSE
	else:
		_esq_t = 0.0
	var fv := Statuts.facteur_vitesse(self)   # magie : gel (docs/MAGIE.md)
	if fv < 1.0 and loco != "" and _vit > 0.01:   # la marche vient d'être réglée : jamais cumulé d'une image à l'autre
		anim.speed_scale *= fv
	velocity.x = dir.x * _vit * fv + _recul.x + _lateral.x * fv
	velocity.z = dir.z * _vit * fv + _recul.z + _lateral.z * fv
	# Ennemi immobile au sol : pas de move_and_slide à chaque pas (le plus gros coût de physique contre la coque de la grotte) ; relancé
	# toutes les IMMO_PERIODE s pour revérifier le sol, et tout de suite dès qu'il bouge, tombe ou est repoussé.
	if absf(velocity.x) + absf(velocity.z) < 0.01 and velocity.y > -0.01 and is_on_floor() and _immo < IMMO_PERIODE:
		_immo += dt
		_v_reel = 0.0
		return
	_immo = 0.0
	move_and_slide()
	_v_reel = EvitementActeur.vitesse_reelle(self)

## Furtivité : met à jour la jauge de repérage ; vrai quand elle est pleine. Seul le joueur est soumis à la jauge (un rival, faction
## hostile, est repéré tout de suite dans le rayon DETECTION, comme avant).
func _reperer(dt: float, cible: Node3D, dist: float, voit: bool, c_mort: bool) -> bool:
	if c_mort:
		vigilance = 0.0
		return false
	if cible != joueur:
		return dist < DETECTION
	vigilance = Furtivite.observer(self, joueur, vigilance, dt, dist, DETECTION, voit)
	if vigilance >= 1.0:
		vigilance = 0.0
		return true
	return false

## Le joueur incante, charge ou vient de lancer un sort (MainSort.est_lanceur) : les ennemis le chargent et les archers le pressent.
func _joueur_lanceur() -> bool:
	if joueur == null or not is_instance_valid(joueur):
		return false
	var m = joueur.get("mains")
	if m == null:
		return false
	var mg = m.get("magie")
	return mg != null and mg.est_lanceur()

## Un projectile de sort du joueur qui va le toucher dans [PREAVIS_MIN, PREAVIS_MAX] s : tirage UNE fois par projectile (plus le sort est
## lent, plus il l'esquive : ReglagesCombat.ESQ_ENNEMI_*) ; en cas de succès, pas de côté (pour lui, côté opposé à la ligne de tir).
func _esquiver_projectile() -> void:
	var centre := global_position + Vector3(0, 1.0 * echelle, 0)
	for n in get_tree().get_nodes_in_group("projectiles_joueur"):
		var p := n as Projectile
		if p == null or not is_instance_valid(p):
			continue
		var vit: Vector3 = p.vitesse
		var v := vit.length()
		if v < 1.0:
			continue
		var vn := vit / v
		var rel := centre - p.global_position
		var t := rel.dot(vn) / v
		if t < ReglagesCombat.ESQ_ENNEMI_PREAVIS_MIN or t > ReglagesCombat.ESQ_ENNEMI_PREAVIS_MAX:
			continue
		var perp := rel - vn * rel.dot(vn)
		if perp.length() > 1.2:
			continue
		var vus: Array = p.get_meta("vus_par", [])
		if vus.has(get_instance_id()):
			continue
		vus.append(get_instance_id())
		p.set_meta("vus_par", vus)
		var chance := clampf((ReglagesCombat.ESQ_ENNEMI_V0 - v) / ReglagesCombat.ESQ_ENNEMI_PENTE, 0.0, ReglagesCombat.ESQ_ENNEMI_CHANCE_MAX)
		if randf() >= chance:
			continue
		var lateral := Vector3(-vn.z, 0.0, vn.x)
		_esq_dir = lateral if lateral.dot(perp) >= 0.0 else -lateral
		_esq_t = ReglagesCombat.ESQ_ENNEMI_DUREE
		_esq_attente = ReglagesCombat.ESQ_ENNEMI_ATTENTE
		return

## Ligne de vue vers le joueur, rafraîchie 5 fois par seconde.
func _voit(dt: float) -> bool:
	_t_los -= dt
	if _t_los <= 0.0:
		_t_los = 0.2
		_los = _ligne_de_vue()
	return _los

func _tirer() -> void:
	var depart := global_position + Vector3(0, 1.4 * echelle, 0) + global_transform.basis.z * 0.5
	var main := EnnemisNordiques.main_de_tir(modele)   # la flèche part de la main qui tient l'arc
	if main != Vector3.INF and main.distance_to(global_position + Vector3(0, 1.2 * echelle, 0)) < 1.6:
		depart = main + global_transform.basis.z * 0.15
	var d := Projectile.cap_visee(depart, _tir_cible)
	d = d.rotated(Vector3.UP, randf_range(-0.025, 0.025))
	Projectile.tirer(get_parent(), depart, d, self, degats_tir, joueur)
	Sons.jouer_a(self, ["swing2", "swing3"], depart, -2.0, 0.1)

# --- chefs : appel de renforts, souffle de givre ---------------------------------------

func _lancer_appel(quoi: String) -> void:
	_appel = quoi
	_appel_fait = false
	_changer(APPEL)
	_jouer("Spell_Simple_Shoot" if quoi == "squelettes" else "Interact", 0.1, true)
	_eclair()
	Sons.jouer_a(self, ["mnstr1", "mnstr2"], global_position + Vector3.UP, 2.0, 0.1)

func _faire_appel() -> void:
	if _appel == "archers":
		# le cri de Hrafn : tous les archers et gardes à portée se lancent
		for e in get_tree().get_nodes_in_group("ennemis"):
			if e != self and e.has_method("alerter") and e.global_position.distance_to(global_position) < 45.0:
				e.alerter()
	elif _appel == "squelettes":
		var monde := get_parent()
		if monde == null or not monde.has_method("creer_draugr"):
			return
		var droite := global_transform.basis.x
		for k in 2:
			var id := "svanhild_garde_%d" % (k + 1)
			var ex: Variant = monde.get("draugrs")
			if ex is Dictionary and ex.has(id) and is_instance_valid(ex[id]):
				continue
			var cote := -1.0 if k == 0 else 1.0
			var pos := global_position + droite * cote * 2.6 + global_transform.basis.z * 0.8
			var sq: CharacterBody3D = monde.creer_draugr("squelette", pos, rotation.y, false, {"ident": id, "contourne": true})
			GerbePixels.emettre(self, pos + Vector3(0, 0.6, 0), Vector3.UP, "givre_lueur", 1.5)
			if sq != null:
				sq.alerter()
	Sons.jouer_a(self, ["giant1", "giant2"], global_position + Vector3.UP, 0.0, 0.1)

const SOUFFLE_LONG := 9.0
const SOUFFLE_DEMI_ANGLE := 0.5  # rad (≈ 29°)

func _lancer_souffle(vers_joueur: Vector3) -> void:
	_souffle_dir = vers_joueur.normalized()
	rotation.y = atan2(_souffle_dir.x, _souffle_dir.z)
	_changer(ANNONCE)
	_jouer("Spell_Simple_Enter", 0.1, true)
	_cone = _fabriquer_cone()
	Sons.jouer_a(self, ["mnstr3", "mnstr4"], global_position + Vector3.UP, 0.0, 0.1)

func _fabriquer_cone() -> Node3D:
	var n := MeshInstance3D.new()
	var m := ArrayMesh.new()
	var pts := PackedVector3Array([Vector3.ZERO])
	var segs := 14
	for i in segs + 1:
		var a := lerpf(-SOUFFLE_DEMI_ANGLE, SOUFFLE_DEMI_ANGLE, float(i) / segs)
		pts.append(Vector3(sin(a), 0.0, cos(a)) * SOUFFLE_LONG)
	var idx := PackedInt32Array()
	for i in segs:
		idx.append_array([0, i + 2, i + 1])  # sens horaire vu de dessus : face visible depuis le haut
	var tab := []
	tab.resize(Mesh.ARRAY_MAX)
	tab[Mesh.ARRAY_VERTEX] = pts
	tab[Mesh.ARRAY_INDEX] = idx
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tab)
	n.mesh = m
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.55, 0.85, 1.0, 0.0)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = false
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(n)
	n.global_position = global_position + Vector3(0, 0.08, 0)
	n.rotation.y = atan2(_souffle_dir.x, _souffle_dir.z)
	# le cône se remplit pendant l'annonce (0,8 s)
	var tw := n.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.5, 0.8)
	return n

func _dans_cone(pos: Vector3) -> bool:
	var v := pos - global_position
	v.y = 0.0
	var l := v.length()
	if l > SOUFFLE_LONG or l < 0.01:
		return l < 0.01
	return absf(Vector3(0, 0, 1).rotated(Vector3.UP, atan2(_souffle_dir.x, _souffle_dir.z)).signed_angle_to(v / l, Vector3.UP)) < SOUFFLE_DEMI_ANGLE

func _souffler() -> void:
	if is_instance_valid(_cone):
		var cone := _cone
		var mat: StandardMaterial3D = (cone as MeshInstance3D).material_override
		var tw := cone.create_tween()
		tw.tween_property(mat, "albedo_color:a", 0.0, 0.5)
		tw.tween_callback(cone.queue_free)
		_cone = null
	for k in 4:   # gerbes de pixels de givre le long du souffle (pool GerbePixels)
		var d := _souffle_dir * (1.5 + k * 2.1)
		GerbePixels.emettre(self, global_position + Vector3(0, 1.0, 0) + d, (_souffle_dir + Vector3.UP * 0.4).normalized(), "givre_lueur", 1.4)
	Sons.jouer_a(self, ["mnstr5", "mnstr6"], global_position + Vector3.UP, 2.0, 0.1)
	if not joueur.mort and absf(joueur.global_position.y - global_position.y) < 3.0 and _dans_cone(joueur.global_position):
		joueur.recevoir_coup(degats * 0.9, global_position)

## Rayon horizontal de 1,3 m à hauteur de genou : libre si rien (hors lui, le joueur et les autres ennemis) ne le coupe.
## Sonde d'évitement : la capsule du corps balayée (EvitementActeur.libre), plus un rayon à hauteur de genou qui passait entre deux
## obstacles plus serrés que lui (bugs/collisions_acteurs).
func _libre(d: Vector3, longueur: float) -> bool:
	return EvitementActeur.libre(self, d, longueur)

## Direction voulue corrigée pour longer les obstacles : trois rayons (droit, ±35°, ±70°, ±110°), côté mémorisé pour ne pas
## hésiter ; si le bandit n'avance plus (coincé dans un angle), détour forcé d'une demi-seconde du côté opposé.
func _eviter(dir: Vector3, dt: float) -> Vector3:
	var avance := global_position.distance_to(_dernier)
	_dernier = global_position
	if _vit > 0.3 and avance < _vit * dt * 0.3:
		_t_bloque += dt
	else:
		_t_bloque = maxf(_t_bloque - dt, 0.0)
	if _t_bloque > 0.4:
		_t_bloque = 0.0
		_cote = -_cote
		_detour = 0.7
	if _detour > 0.0:
		_detour -= dt
		var forc := dir.rotated(Vector3.UP, _cote * 1.2)
		if _libre(forc, 1.0):
			return forc
	if _tenue > 0.0:
		_tenue -= dt
		if _libre(_dir_evit, 1.0):
			return _dir_evit
		_tenue = 0.0
	if _libre(dir, 1.4):
		return dir
	for a in [0.6, 1.2, 1.9]:
		for c in [_cote, -_cote]:
			var d := dir.rotated(Vector3.UP, c * a)
			if _libre(d, 1.2):
				_cote = c
				_dir_evit = d
				_tenue = 0.7
				return d
	_dir_evit = dir.rotated(Vector3.UP, _cote * 2.4)
	_tenue = 0.5
	return _dir_evit

## Appelé par l'épée du joueur (et les tests). Renvoie "bloque", "touche" ou "tue".
## `info` (facultatif, contrat avec l'épée FPS) : "type", "point", "direction", "normale", "zone", "attaque", "arme", "stagger",
## "collider" ; sans info, tout est déduit (CalculDegats.completer).
# ------------------------------------------------------------------ menace des ennemis courants

## Début d'une série : soit le coup de taille annoncé (quand son attente est écoulée), soit 1 à 3 coups enchaînés.
func _demarrer_serie(dir: Vector3) -> void:
	if _cd_lourd <= 0.0:
		_lancer_lourd(dir)
		return
	var cle := "squelette" if _os else type
	var maxi_serie := int(ReglagesCombat.MENACE_SERIE_MAX.get(cle, 2))
	var tirage := randf()
	_serie_max = 1 if tirage < (0.4 if maxi_serie < 3 else 0.25) else (maxi_serie if tirage > 0.65 else mini(2, maxi_serie))
	_serie = 1
	_attaque = ""
	_lancer_coup_serie()

## Lance le coup n° `_serie` de la série (gestes alternés : épée, poing, épée ; squelettes : toujours l'épée).
func _lancer_coup_serie() -> void:
	_lourd = false
	if _zombie_ok():
		_attaque = "Zombie_Poing"
	elif _poings:
		_attaque = POINGS_OS.pick_random()
	elif _os:
		_attaque = "Sword_Attack"
	elif _serie == 1:
		_attaque = ATTAQUES.pick_random()
	else:
		_attaque = "Punch_Cross" if _attaque == "Sword_Attack" else "Sword_Attack"
	_changer(ATTAQUE)
	_jouer(_attaque, 0.1, true)
	anim.speed_scale = _rythme

## Part du geste `nom` où part le coup (42 % pour les clips Quaternius, image mesurée pour les clips Zombie_*).
func _f_coup(nom: String) -> float:
	var a := anim.get_animation(_clip(nom))
	if a.has_meta("impact") and float(a.get_meta("impact")) > 0.0:
		return float(a.get_meta("impact"))
	return 0.42

## Multiplicateur de dégâts du coup en cours (série des ennemis courants, 2e coup de Hrafn).
func _mult_coup() -> float:
	if _menace:
		return float(ReglagesCombat.MENACE_SERIE_MULT[clampi(_serie - 1, 0, ReglagesCombat.MENACE_SERIE_MULT.size() - 1)])
	return 1.25 if _combo == 1 else 1.0

## Coup de taille ANNONCÉ : il se fige face au joueur, arme levée au ralenti, repère rouge au sol (zone figée dès le début :
## 0,95 s pour en sortir d'un pas de côté), éclair, grognement. Aucun coup parable ensuite : voir _frapper_lourd.
func _lancer_lourd(dir: Vector3) -> void:
	_coup_donne = false
	_combo = 0
	_serie = 1
	_serie_max = 1
	_attaque = "Zombie_Tete" if _zombie_ok() else "Sword_Attack"
	rotation.y = atan2(dir.x, dir.z)
	_changer(ATTAQUE)
	_lourd = true
	_jouer(_attaque, 0.12, true)
	var f := 0.42
	var a := anim.get_animation(_clip(_attaque))
	if a.has_meta("impact") and float(a.get_meta("impact")) > 0.0:
		f = float(a.get_meta("impact"))
	_lourd_pre = _duree(_attaque) * f
	anim.speed_scale = _lourd_pre * 0.5 / ReglagesCombat.MENACE_LOURD_PREPARATION
	var face := global_transform.basis.z
	face.y = 0.0
	_centre_lourd = global_position + face.normalized() * ReglagesCombat.MENACE_LOURD_AVANCE
	var exclus: Array[RID] = [get_rid()]
	if joueur != null:
		exclus.append(joueur.get_rid())
	_effacer_alerte()
	_alerte = TELEGRAPHE.disque(get_parent(), get_world_3d(), _centre_lourd, ReglagesCombat.MENACE_LOURD_RAYON, ReglagesCombat.MENACE_LOURD_ANNONCE, exclus)
	_eclair()
	_marquer_lourd()
	Sons.jouer_a(self, ["giant1", "giant2", "giant3"], global_position + Vector3.UP * 1.5, -3.0, 0.15)

## Repères du geste annoncé en plus du disque au sol (qui sort du champ en vue FPS quand l'ennemi est au contact) : un « ! » rouge
## au-dessus de la tête et le corps qui pulse (même variable d'éclair que le coup reçu, plus faible, 3 pulsations).
func _marquer_lourd() -> void:
	_marque = Label3D.new()
	_marque.text = "!"
	_marque.font = Palette.police()
	_marque.font_size = 64
	_marque.pixel_size = 0.014
	_marque.modulate = Color(1.0, 0.3, 0.2)
	_marque.outline_modulate = Color(0.1, 0.0, 0.0)
	_marque.outline_size = 12
	_marque.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_marque.no_depth_test = true
	_marque.shaded = false
	_marque.double_sided = true
	_marque.position = Vector3(0, 2.3 * echelle, 0)
	add_child(_marque)
	_pulsation = create_tween()
	_pulsation.tween_method(func(u: float) -> void:
		var v := 0.04 + 0.10 * (0.5 - 0.5 * cos(u * TAU * 3.0))
		for mi in _mailles:
			if is_instance_valid(mi):
				mi.set_instance_shader_parameter("eclair", v), 0.0, 1.0, ReglagesCombat.MENACE_LOURD_ANNONCE)
	_pulsation.tween_callback(func() -> void:
		for mi in _mailles:
			if is_instance_valid(mi):
				mi.set_instance_shader_parameter("eclair", 0.0))

## Impact du coup de taille : touche tout ce qui est dans le repère rouge. Pas de parade parfaite, la moitié des dégâts
## traverse la garde ; le pas de côté (ou l'esquive) l'évite entièrement.
func _frapper_lourd() -> void:
	Sons.jouer_a(self, ["swing", "swing2", "swing3"], global_position + Vector3.UP, 0.0, 0.1)
	_effacer_alerte()
	if joueur.mort:
		return
	var d := joueur.global_position - _centre_lourd
	d.y = 0.0
	if d.length() > ReglagesCombat.MENACE_LOURD_RAYON + 0.2 or absf(joueur.global_position.y - global_position.y) > 1.6:
		return
	var r: String = joueur.recevoir_coup(degats * ReglagesCombat.MENACE_LOURD_DEGATS, global_position,
		{"imparable": ReglagesCombat.MENACE_LOURD_IMPARABLE, "recul": 7.0, "secousse": 0.7, "type": "physique"})
	if r == "touche":
		RetourImpact.son(self, "chair", joueur.global_position + Vector3.UP * 1.2, -2.0, 0.85)

func _effacer_alerte() -> void:
	if is_instance_valid(_alerte):
		TELEGRAPHE.effacer(_alerte, 0.2)
	_alerte = null
	if is_instance_valid(_marque):
		_marque.queue_free()
		for mi in _mailles:
			if is_instance_valid(mi):
				mi.set_instance_shader_parameter("eclair", 0.0)
	_marque = null
	if _pulsation != null and _pulsation.is_valid():
		_pulsation.kill()
	_pulsation = null

func _exit_tree() -> void:
	if is_instance_valid(_alerte):
		_alerte.queue_free()

## Contournement : un autre ennemi courant est déjà au contact du joueur ; celui-ci décrit un arc sur le flanc (MENACE_FLANC_ANGLE
## autour du joueur) avant de se jeter dessus. Renvoie la direction à suivre, ZERO = aller droit (pas d'allié, déjà sur le flanc,
## ou arc trop long : MENACE_FLANC_MAX s).
func _flanc(dist: float, dt: float) -> Vector3:
	_t_groupe -= dt
	if _t_groupe <= 0.0:
		_t_groupe = 0.25
		_allie_contact = _chercher_allie_contact(dist)
	if _allie_contact == null or not is_instance_valid(_allie_contact) or dist > 10.0:
		_flanc_t = 0.0
		return Vector3.ZERO
	_flanc_t += dt
	if _flanc_t > ReglagesCombat.MENACE_FLANC_MAX:
		return Vector3.ZERO
	var pj := joueur.global_position
	var a_allie := atan2(_allie_contact.global_position.x - pj.x, _allie_contact.global_position.z - pj.z)
	var a_moi := atan2(global_position.x - pj.x, global_position.z - pj.z)
	var ecart := angle_difference(a_allie, a_moi)
	if absf(ecart) >= ReglagesCombat.MENACE_FLANC_ANGLE * 0.8:
		return Vector3.ZERO
	var cote := signf(ecart) if absf(ecart) > 0.05 else _cote_pause
	var voulu := a_allie + cote * ReglagesCombat.MENACE_FLANC_ANGLE
	var cible := pj + Vector3(sin(voulu), 0.0, cos(voulu)) * ReglagesCombat.MENACE_FLANC_RAYON
	var v := cible - global_position
	v.y = 0.0
	return v.normalized() if v.length() > 0.3 else Vector3.ZERO

func _chercher_allie_contact(ma_dist: float) -> Node3D:
	var meilleur: Node3D = null
	for a in get_tree().get_nodes_in_group("ennemis"):
		if a == self or not (a is CharacterBody3D) or a.get("_menace") != true or a.get("etat") == MORT:
			continue
		var d := Vector2(a.global_position.x - joueur.global_position.x, a.global_position.z - joueur.global_position.z).length()
		if d > _portee + 1.2:
			continue
		if d < ma_dist - 0.4 or (absf(d - ma_dist) <= 0.4 and a.get_instance_id() < get_instance_id()):
			meilleur = a
			break
	return meilleur

func recevoir_coup(quantite: float, origine_coup: Vector3, puissant := false, info: Dictionary = {}) -> String:
	if etat == MORT:
		return ""
	if marionnette:
		return CombatCoop.envoyer_coup(self, quantite, origine_coup, puissant, info)   # coop : l'hôte valide et applique
	degeler()
	if etat == DORT and _attend:
		_attend = false
	var vers := origine_coup - global_position
	vers.y = 0.0
	var de_face := vers.normalized().dot(global_transform.basis.z) > 0.3
	var peut_bloquer := (type == "guerrier" or _os or boss == "jarl") and etat in [TRAQUE]
	# attaque furtive (ReglagesCombat.FURTIF) : pas encore en combat, frappé dans le dos — ou endormi, de n'importe où
	var inapercu: bool = joueur != null and joueur.get("accroupi") == true and vigilance < Furtivite.SEUIL_SURPRIS   # accroupi, pas encore remarqué : même de face
	var surpris := etat == DORT or (etat in [GARDE, PATROUILLE] and (not de_face or inapercu))
	var r := combat.analyser(quantite, origine_coup, puissant, info, {"de_face": de_face, "peut_bloquer": peut_bloquer, "surpris": surpris,
		"en_attaque": etat == ATTAQUE, "coup_donne": _coup_donne, "hauteur_visee": CombatEnnemi.hauteur_visee(joueur, self)})
	if r["bloque"]:
		_jouer("Hit_Chest", 0.05, true)
		_duree_titube = 0.4
		_changer(TITUBE)
		combat.effets_blocage(r, false)
		return "bloque"
	# (le finisher n'est plus déclenché ici : c'est l'épée du joueur qui le lance, mains._tenter_finisher → subir_finisher)
	vie -= float(r["degats"])
	_eclair()
	if r["brise_garde"]:
		combat.effets_blocage(r, true)
	combat.effets_impact(r, joueur)
	if vie <= 0.0:
		_mourir_coup(r)
		return "tue"
	if etat in [DORT, GARDE, REVEIL, PATROUILLE]:
		_attend = false
		_changer(TRAQUE)
	var reaction := String(r["reaction"])
	# objet lourd lancé (ImpactsLances : tonneau…) : renversé, quelle que soit la zone touchée (pas les chefs)
	if bool(info.get("renverser", false)) and boss == "" and reaction in ["leger", "moyen", "lourd", "recul"]:
		reaction = "chute"
	if reaction == "etourdi" and combat.etourdi <= 0.0:
		combat.briser_posture()
		if etat in [APPEL, ANNONCE, SOUFFLE]:
			return "touche"   # un chef qui lance son pouvoir reste debout (mais sa garde est ouverte)
		_etourdir()
		return "touche"
	if etat in [APPEL, ANNONCE, SOUFFLE, ETOURDI, CHUTE]:
		return "touche"  # pouvoir en cours, étourdi ou au sol : seule la réaction procédurale (ReactionOs)
	if boss != "" and reaction == "leger" and randf() < 0.6:
		return "touche"  # les chefs encaissent mieux
	if _menace and reaction in ["leger", "moyen"]:
		# hyper-armure : le geste annoncé n'est interrompu que par un coup lourd ou la posture brisée ; un coup de série, seulement
		# avant d'être « engagé » (ENGAGEMENT = part de la préparation) ; un coup léger ne relance pas un titubement en cours et, juste après, ne le fait plus tituber (pas de verrou)
		if _armure > 0.0 or etat == TITUBE or (etat == ATTAQUE and (_lourd or _t >= _duree(_attaque) / _rythme * _f_coup(_attaque) * ENGAGEMENT)):
			return "touche"
	var recul := -vers.normalized() / maxf(combat.profil.poids, 0.3) * float(info.get("recul_mult", 1.0))
	match reaction:
		"chute":
			_chuter(recul * 2.5)
		"recul":
			_tituber(recul * 6.0, 0.85)
		"lourd":
			_tituber(recul * 3.5, 0.7)
		"moyen":
			_tituber(recul * 1.8, 0.55)
		_:
			if etat != ATTAQUE or r["interrompt"]:
				_tituber(recul * 0.8, 0.32)
	return "touche"

func _tituber(recul: Vector3, duree := 0.55) -> void:
	_recul = recul
	_duree_titube = duree
	_changer(TITUBE)
	_jouer(combat.anim_coup(), 0.05, true)   # selon la zone touchée
	anim.speed_scale = clampf(0.55 / duree, 0.6, 1.6)

## Posture brisée : étourdi (CombatEnnemi.etourdi s), fenêtre de finisher.
func _etourdir() -> void:
	_recul = Vector3.ZERO
	_changer(ETOURDI)
	_jouer("Hit_Head", 0.05, true)
	anim.speed_scale = 0.6

## Renversé : il tombe, reste au sol un instant (finisher « sol »), se relève.
func _chuter(recul: Vector3) -> void:
	_recul = recul
	_releve = false
	_changer(CHUTE)
	_jouer("Death01", 0.08, true)
	anim.speed_scale = 1.6

# --- finishers (API pour l'épée FPS : finisher_possible / subir_finisher) -------------------------------

## Catégorie de finisher possible pour ce joueur ("" = aucun) : "etourdi" (posture brisée), "sol" (renversé), "apres_parade",
## "rapide" (presque mort, posture entamée), "lateral" (étourdi ou presque mort, pris de côté).
func finisher_possible(j: Node3D) -> String:
	if etat == MORT or combat == null or etat in [DORT, APPEL, ANNONCE, SOUFFLE]:
		return ""
	return combat.finisher_possible(j, vie, vie_max)

## Achève l'ennemi par un finisher : mort spéciale (décapitation pour les catégories de taille, coup de grâce au sol…).
## `categorie` : celle de finisher_possible() (ou "puissant" : arme lourde) ; `info` : comme recevoir_coup. Renvoie "tue".
func subir_finisher(categorie: String, info: Dictionary = {}) -> String:
	if etat == MORT:
		return ""
	var o: Vector3 = info.get("origine", joueur.global_position if joueur else global_position - global_transform.basis.z)
	var i := CalculDegats.completer(info, self, vie, o, true, combat.hauteur)
	i["attaque"] = "finisher"
	i["categorie"] = categorie
	var r := {"info": i, "degats": vie, "stagger": 999.0, "critique": true, "impact": "finisher", "bloque": false, "brise_garde": false, "reaction": "finisher", "finisher": categorie}
	vie = 0.0
	if not info.has("finisher_nom"):
		_eclair()   # finisher aligné : l'éclair a déjà eu lieu au contact de la lame
	_mourir_coup(r, "finisher")
	return "tue"

func _mourir_coup(r: Dictionary, sorte := "") -> void:
	var i: Dictionary = r["info"]
	_mourir(i["origine"], float(r["degats"]), bool(i.get("puissant", false)), r, sorte if sorte != "" else combat.type_mort(r))

## Éclair blanc du coup reçu (en temps réel : il ne reste pas figé pendant l'arrêt sur image, et il ne masque plus les plaies).
func _eclair() -> void:
	var t := create_tween()
	t.set_ignore_time_scale(true)
	t.tween_method(func(v: float) -> void:
		for mi in _mailles:
			if is_instance_valid(mi):
				mi.set_instance_shader_parameter("eclair", v), 0.14, 0.0, 0.06)   # éclair bref et léger : la réaction du corps reste lisible (§8)

## Mort : le corps passe de l'animation au ragdoll, projeté dans le sens du coup ; morts variées selon le coup
## (CombatEnnemi.type_mort) : "legere" (s'effondre), "titubante" (encaisse, chancelle, puis tombe), "lourde", "recul" (projeté),
## "chute" (fauché aux jambes), "puissant" (projeté loin, sang à flots, voile rouge), "finisher" (décapitation, coup de grâce…).
## Le butin tombe et le signal mort (sauvegarde des morts) part dans TOUS les cas.
func _mourir(origine_coup := Vector3.ZERO, quantite := 20.0, puissant := false, r: Dictionary = {}, sorte := "") -> void:
	CombatCoop.noter_mort(self, origine_coup, quantite, puissant, sorte)   # coop : les marionnettes meurent aussi
	degeler()
	_changer(MORT)
	if is_instance_valid(_cone):
		_cone.queue_free()
	mort.emit(ident)
	collision_layer = 0
	collision_mask = 0
	var vitesse_avant := Vector3(velocity.x, 0.0, velocity.z).limit_length(6.0)
	velocity = Vector3.ZERO
	var dir := global_position - origine_coup
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else -global_transform.basis.z
	if sorte == "":
		sorte = "lourde" if puissant else "legere"
	var info: Dictionary = r.get("info", {})
	var categorie := String(r.get("finisher", ""))
	var force := (350.0 if puissant else 120.0) * clampf(quantite / (34.0 if puissant else 14.0), 0.7, 1.6)
	var haut := String(info.get("zone", "")) == "tete"
	var point: Vector3 = info.get("point", global_position + Vector3(0.0, 1.5 if haut else 1.15, 0.0) - dir * 0.2)
	var os_touche := "Head" if haut else "spine_03"
	var montee := 0.15
	var decapiter := false
	match sorte:
		"legere":
			force = 100.0
		"titubante":
			force = 70.0
		"lourde":
			force = maxf(force, 330.0)
		"recul":
			force = 520.0
			montee = 0.25
		"chute":
			force = 300.0
			os_touche = "calf_l" if randf() < 0.5 else "calf_r"
			montee = 0.05
		"puissant":
			force = 680.0
			montee = 0.35
		"finisher":
			# réglages selon le finisher joué (épée plantée : s'effondre ; décapitation ; coup de grâce au sol…)
			var rf := combat.reglage_mort_finisher(categorie, info)
			force = float(rf["force"])
			montee = float(rf["montee"])
			os_touche = String(rf["os"])
			decapiter = bool(rf["decapiter"])
	# démembrement (coups d'épée : tête, bras, jambe, coupe en deux ; Demembrement.choisir) ; tirage fait à la mort
	var membre := "" if decapiter else Demembrement.choisir(combat, r, sorte)
	if membre == "tete":
		membre = ""
		decapiter = true
	elif membre == "moitie":
		force *= 0.45   # coupé en deux : le haut du corps s'affaisse, il ne s'envole pas
	# sorts : le feu carbonise le corps (parfois un bras en cendres), la glace fait éclater un membre gelé
	var effet_sort := Demembrement.effet_sort(combat, r) if sorte != "finisher" and not decapiter and membre == "" else ""
	if combat.profil.nom.begins_with("troll"):
		modele.set_meta("gore_echelle", 2.0)
	# coop (lot 4d, docs/reseau_lot4d.md) : l'hôte décide et diffuse, l'invité applique le plan reçu ; solo : `plan` == ses propres décisions
	var plan := ReseauCorps.arbitrer_mort(self, {"membre": membre, "decapiter": decapiter, "effet_sort": effet_sort, "force": force, "montee": montee,
		"os": os_touche, "point": point, "dir": dir, "vitesse": vitesse_avant, "sorte": sorte, "origine": origine_coup, "quantite": quantite,
		"puissant": puissant, "info": {"point": point, "direction": Vector3(info.get("direction", dir)), "normale": Vector3(info.get("normale", -dir)),
		"zone": String(info.get("zone", ""))}}, Callable(self, "_contenu_butin"))
	membre = String(plan["membre"])
	decapiter = bool(plan["decapiter"])
	effet_sort = String(plan["effet_sort"])
	force = float(plan["force"])
	montee = float(plan["montee"])
	os_touche = String(plan["os"])
	point = plan["point"]
	dir = plan["dir"]
	vitesse_avant = plan["vitesse"]
	# l'animation de l'encaissement d'abord (mort titubante), puis le ragdoll
	var lancer := func() -> void:
		if not is_instance_valid(self) or not is_inside_tree():
			return
		_ragdoll = Ragdoll.equiper(modele) as Ragdoll
		if _ragdoll:
			if joueur:
				_ragdoll.ignorer(joueur)
			_ragdoll.endormir_apres(4.0)
			ReseauCorps.suivre_ragdoll(ident, _ragdoll)
			_ragdoll.declencher(dir * force + Vector3.UP * force * montee, point, os_touche, vitesse_avant)
		else:
			_jouer("Death01", 0.1, true)
		if decapiter:
			var imp := (Vector3(info.get("direction", dir)) * 0.6 + dir * 0.4 + Vector3.UP * 0.7).normalized() * 16.0
			Decapitation.decapiter(modele, imp, combat.profil.couleur_sang, combat.profil.sang, combat.profil.matiere)
		elif membre != "":
			var imp_m := (Vector3(info.get("direction", dir)) * 0.7 + dir * 0.3 + Vector3.UP * 0.5).normalized() * 16.0
			Demembrement.trancher(modele, membre, imp_m, combat.profil.couleur_sang, Demembrement.matiere_de(combat.profil))
		if effet_sort != "":
			Demembrement.appliquer_sort(modele, effet_sort, combat, (Vector3(info.get("direction", dir)) + Vector3.UP * 0.3).normalized())
	if sorte == "titubante":
		_jouer(combat.anim_coup(), 0.05, true)   # selon la zone touchée
		anim.speed_scale = 0.7
		get_tree().create_timer(0.38).timeout.connect(lancer)
	else:
		lancer.call()
	if combat.reaction_os:
		combat.reaction_os.active = sorte == "titubante"
	if sorte == "finisher":
		RetourImpact.son_finisher(self, point, combat.profil.matiere, decapiter)
	combat.effets_mort(r if not r.is_empty() else {"info": {"point": point, "direction": dir, "normale": -dir}}, sorte, joueur)
	_laisser_butin()

## Table de la bourse (data/butin/cadavres.json) : graine = ident (un même ennemi laisse toujours la même bourse).
func table_butin() -> String:
	return ButinTables.table_pour("bandit" if _humain else "draugr")

var _butin: Node3D      # bourse laissée sur le corps (le cadavre reste tant qu'il y a des objets à fouiller)

## Ce qu'il faut pour refaire le modèle du corps (sauvegarde du butin, dépouille statique) : type, arme, teinte, boss, échelle, lacet.
func spec_depouille() -> Dictionary:
	return {"type": type, "archer": archer, "boss": boss, "zombie": zombie, "variante": variante, "teinte_os": teinte_os, "ident": ident, "modele_ancien": modele_ancien,
		"echelle": echelle, "lacet": snappedf(global_rotation.y, 0.01), "bandit": apparence.has("tenue") and not bool(apparence.get("draugr", true))}

## Modèle seul d'un corps (voir spec_depouille) en pose Death01 allongée : mêmes fabriques que _ready, aucune physique ni IA.
static func modele_depouille(spec: Dictionary) -> Node3D:
	var t := String(spec.get("type", "guerrier"))
	var arch := bool(spec.get("archer", false)) or t == "squelette_archer"
	var app := EnnemisNordiques.apparence_defaut(t, {"draugr": false} if bool(spec.get("bandit", false)) else {})   # bandit : son corps de bandit, pas un draugr
	var m: Node3D
	if t.begins_with("squelette"):
		m = EnnemisNordiques.squelette({"type": t, "archer": arch, "ident": String(spec.get("ident", "")), "variante": String(spec.get("variante", "")), "teinte": String(spec.get("teinte_os", "")), "modele_ancien": bool(spec.get("modele_ancien", false))})
	else:
		var sp := {"type": t, "archer": arch, "boss": String(spec.get("boss", "")), "ident": String(spec.get("ident", "")), "apparence": app}
		if bool(spec.get("modele_ancien", false)):
			sp["modele_ancien"] = true
		if bool(spec.get("zombie", false)):
			sp["zombie"] = true
		m = EnnemisNordiques.creer(sp)
		if m == null:
			m = Humain.creer(app)
	m.scale = Vector3.ONE * float(spec.get("echelle", 1.0))
	figer_pose_allongee(m)
	return m

## Fige un modèle (contrat Humain.creer : AnimationPlayer « Animations ») sur la dernière image de `clip` (Death01 : allongé au sol).
## Bâti HORS de l'arbre (dépouilles statiques, corps de décor), la pose posée par seek() reste dans les os locaux mais le Skeleton3D
## ne recalcule pas ses poses globales tant que rien ne le marque « sale » : sur les corps Tripo à l'épée (aucun modificateur qui
## réécrit des os à chaque image, contrairement au PoseArcher de l'archer) le maillage restait DEBOUT en pose de repos (bug
## « cadavres de draugr debout » : plafond de cadavres par zone, partie rechargée). On rejoue donc la pose une fois dans l'arbre.
static func figer_pose_allongee(m: Node, clip := "Death01") -> void:
	var ap := m.get_node_or_null("Animations") as AnimationPlayer
	if ap == null or not ap.has_animation(clip):
		return
	var poser := func() -> void:
		if not is_instance_valid(ap):
			return
		ap.play(clip)
		ap.seek(ap.get_animation(clip).length - 0.05, true)
		ap.pause()
		var sq := m.find_child("Skeleton3D", true, false) as Skeleton3D
		if sq != null and sq.is_inside_tree():
			sq.force_update_all_bone_transforms()
	poser.call()
	if not m.is_inside_tree():
		m.tree_entered.connect(poser, CONNECT_ONE_SHOT | CONNECT_DEFERRED)

func _laisser_butin() -> void:
	var b := Node3D.new()
	_butin = b
	b.set_script(BUTIN)
	b.joueur = joueur
	b.hud = hud
	b.nom_corps = nom_affiche       # L3 : titre de la fenêtre de butin (« Fouiller » le corps)
	b.depouille = true              # audit lot D (HR-032) : retirée hors de la vue si personne ne la fouille (Butin.entretenir_depouilles)
	b.garanti = boss != ""          # butin de boss : jamais retiré
	b.corps_lie = self
	if ident != "":
		b.cle_reseau = "corps:" + ident
		b.cle_sauvegarde = "ennemi:" + ident      # objets laissés dans le corps : sauvegardés (ButinTables.restes / corps)
	b.contenu = ButinTables.contenu(ButinTables.tirer_pour("ennemi:" + (ident if ident != "" else str(get_instance_id())), table_butin()))
	var rng := RandomNumberGenerator.new()   # or des chefs : même graine que la bourse (même chef = même somme)
	rng.seed = ButinTables.graine("ennemi_or:" + ident)
	if boss == "hrafn":
		b.contenu["pieces"] = rng.randi_range(90, 140)
	elif boss == "jarl":
		b.contenu["pieces"] = rng.randi_range(70, 110)
	b.modele_spec = spec_depouille()
	var arme_lachee := _arme != "" and ArmesEnnemis.butin_possible(_arme)      # l'arme tombe et se ramasse sur le corps (même objet du catalogue)
	if arme_lachee:
		b.contenu[_arme] = 1
	get_parent().add_child(b)
	b.global_position = global_position + global_transform.basis.z * 0.6
	if arme_lachee:
		ArmesEnnemis.lacher(modele, b, _arme)
	BUTIN.enregistrer_cadavre(self, b)
