extends Node3D
## Butin v2 (lot L2, docs/INSPIRATION_IGNITE.md §2.7 et §2.18) : plus de bourse en BoxMesh ni de cube doré qui flotte.
## Les PIÈCES JAILLISSENT du coffre ou du corps (arcs balistiques jusqu'au sol, pièces couchées), puis sont ASPIRÉES vers le
## joueur ; les OBJETS d'un corps restent dans le corps : « Fouiller » ouvre la fenêtre de butin (scripts/fenetre_butin.gd, L3).
##   - corps d'ennemi (draugr.gd, ennemi_base.gd, dragon.gd) : les pièces attendent au sol ; elles sont versées au sac, UNE fois,
##     quand le joueur passe à moins de `aspiration` m (1,5) — comme l'ancienne bourse, perdues si on ne s'approche jamais ;
##   - coffre (tertre.gd / grotte_jeu.gd : _ouvrir_coffre) : `deja_verse` = les pièces sont déjà dans le sac (versées à l'ouverture : ni double ni
##     perte possible) ; la gerbe n'est que le spectacle, aspirée d'office vers le joueur dès que les pièces sont retombées.
## Propriétés à poser avant add_child : joueur, hud, contenu ; facultatif : depart_global, deja_verse, nom_corps, dialogue.
## Pièce : disque octogonal de 5,8 cm, face Or terni #7b5a26 cerclée d'un bord #d3b25c, tranche #d3b25c, éclat #fff0a8 quand
## elle fait face à la caméra (shader ps1 par Palette.materiau ; 1 appel de dessin par pièce, 24 pièces au plus, le temps du vol).
## Aucun tirage pris au hasard global ni aux rng du décor : la gerbe a sa propre graine (position arrondie + nombre de pièces).

const RAYON_PIECE := 0.029
const EPAISSEUR := 0.005
const GRAVITE := 9.8
const MAX_PIECES := 24
const FACE := Color("#7b5a26")
const TRANCHE := Color("#d3b25c")
const REFLET := Color("#fff0a8")

var joueur: CharacterBody3D
var hud: Control
var contenu := {}  # identifiant → nombre (pièces : « pieces »)
## Point d'où jaillissent les pièces (repère monde) ; par défaut 0,5 m au-dessus du nœud (corps couché).
var depart_global := Vector3.INF
## Coffre : le contenu est déjà dans le sac (_ouvrir_coffre) ; les pièces volent vers le joueur sans attendre.
var deja_verse := false
## Distance d'aspiration (m) d'une gerbe de corps.
var aspiration := 1.5
## Nom affiché sur l'invite « Fouiller » (nom de l'ennemi).
var nom_corps := "Dépouille"
## Boîte de dialogue (invite E) ; trouvée seule si absente. Sans elle, les objets sont versés avec les pièces (repli).
var dialogue: Control
## Objets du corps encore à prendre (fenêtre de butin) : {id: n}.
var objets := {}
## Corps d'ennemi sauvegardé : clé de ButinTables.restes / corps (« ennemi:<ident> ») ; vide = non sauvegardé (coffres, bourses…).
var cle_sauvegarde := ""
## Coop (lot 4d) : « corps:<ident> » ; la fouille et les pièces sont « premier arrivé » arbitrées par l'hôte (ReseauCorps, ReseauLieux.reclamer). Vide = solo / pas un corps.
var cle_reseau := ""
## Coop : ce joueur a obtenu la fouille (il peut rouvrir la fenêtre) ; demande de pièces envoyée.
var gagnant := false
var or_demande := false
## Audit lot D (HR-032) : corps d'ennemi (draugr, EnnemiBase, corps restauré ou reçu de l'hôte), soumis au retrait des dépouilles
## non fouillées (entretenir_depouilles). Faux : coffres, sacs lâchés, bourses des objets cassés — jamais retirés par ce mécanisme.
var depouille := false
## Dépouille GARANTIE posée par l'appelant (en plus du boss du modèle et des objets de quête, voir garantie()).
var garanti := false
## Corps (ragdoll) encore en scène qui porte cette bourse : libéré avec elle au retrait.
var corps_lie: Node3D
var _age_depouille := 0.0       # s de jeu depuis la mort (session : une dépouille relue d'une sauvegarde repart de 0)
var _hors_vue := 0.0            # s de jeu d'affilée hors du cadre du joueur local (et sans autre joueur à portée)

static var _mesh: ArrayMesh
static var _mats := {}

## PixelFX pickups : rareté du contenu d'un coffre (posée par l'appelant avant add_child ; sert à l'éclat d'ouverture quand le coffre n'a pas de couvercle).
var rarete_coffre := "commun"
var _lueur: PixelFx        # PixelFX pickups : lueur au sol tant qu'il reste des objets à prendre

var _pieces: Array[Dictionary] = []   # {noeud, etat, t, p0, v0, p1, duree, axe, vitesse, lacet, attente}
var _verse := false
var _inter: Node3D
var _son_fait := false
var _pret := false

func _ready() -> void:
	if cle_reseau != "":
		ReseauCorps.enregistrer_butin(cle_reseau, self)
	if cle_sauvegarde.begins_with("lache:"):      # objet lâché depuis l'inventaire (scripts/lacher.gd) : l'objet lui-même au sol (ObjetMonde)
		Lacher.habiller(self, contenu)
	var n_or := int(contenu.get("pieces", 0))
	for id in contenu:
		if id != "pieces" and int(contenu[id]) > 0:
			objets[id] = int(contenu[id])
	if deja_verse:
		objets.clear()
		process_mode = Node.PROCESS_MODE_ALWAYS     # la gerbe d'un coffre continue sous la fenêtre de butin (jeu en pause)
	elif not objets.is_empty():
		_creer_fouille()
		if cle_sauvegarde != "" and _inter != null:
			# les objets restés dans le corps sont ceux de l'état sauvegardé (même dictionnaire : la fenêtre de butin le vide en place)
			add_to_group("corps_butin")
			ButinTables.restes[cle_sauvegarde] = objets
			_noter_corps.call_deferred()
		if depouille and _inter != null:
			add_to_group("depouille_butin")
	_maj_lueur.call_deferred()
	var nb := 0 if n_or <= 0 else clampi(4 + n_or / 3, 5, MAX_PIECES)
	if nb > 0:
		_jaillir.call_deferred(nb)      # après add_child : l'appelant pose global_position juste après
	elif _inter == null:
		_verser()                                   # rien à montrer : contenu versé tel quel (repli)
		queue_free()

func _exit_tree() -> void:
	PixelFxPickups.eteindre(_lueur, self)
	if cle_reseau != "":
		ReseauCorps.retirer_butin(cle_reseau, self)

## Vrai tant que `b` (bourse laissée sur un cadavre) a encore une invite de fouille : le cadavre ne doit pas disparaître,
## sinon le joueur peut fouiller un corps qui n'a plus de modèle.
## `b` non typé (audit lot D) : une bourse vide se libère seule (_peut_partir) ; passer l'instance libérée à un paramètre typé était
## une SCRIPT ERROR (draugr.gd, minuterie des 30 s) qui interrompait _physics_process : le ragdoll n'était jamais libéré.
static func corps_a_fouiller(b: Variant) -> bool:
	return b != null and is_instance_valid(b) and not (b as Node).is_queued_for_deletion() and (b as Node).call("a_fouille")

## Cadavres d'ennemis non fouillés encore en scène (plafond par zone, voir enregistrer_cadavre) : [{e: ennemi, b: bourse}], du plus ancien au plus récent.
static var max_cadavres := 10
static var _cadavres: Array = []

## Décrit le modèle d'un corps pour la sauvegarde et pour la dépouille statique (voir Draugr.spec_depouille) : JSON-compatible.
var modele_spec := {}

## Dépouille statique : le vrai modèle de l'ennemi (même type, même arme) en pose Death01 allongée, sans physique, comme le corps d'Eirik.
## Posée au même endroit que le cadavre (la bourse est à 0,6 m devant lui). Sans description (ancienne sauvegarde) : draugr guerrier.
static func modele_depouille(spec: Dictionary, butin_ref: Node3D = null) -> Node3D:
	var sp: Dictionary = spec if not spec.is_empty() else {"type": "guerrier"}
	var m: Node3D = (load("res://scripts/draugr.gd") as GDScript).call("modele_depouille", sp)
	m.name = "ModeleDepouille"
	var l := float(sp.get("lacet", 0.0))
	m.rotation.y = l
	m.position = -Vector3(sin(l), 0.0, cos(l)) * 0.6
	if butin_ref != null:
		ArmesEnnemis.deposer_depouille(m, butin_ref)      # l'arme n'est plus en main : au sol près du corps (si elle est encore dans son butin)
	# une fois en scène (après la pose Death01 rejouée par Draugr.figer_pose_allongee) : épouse la pente du sol
	# weakref, pas de capture (audit lot V §2) : une dépouille libérée avant l'image physique (deux charger() dans la même image,
	# retrait immédiat) donnait « Lambda capture at index 0 was freed ».
	var ref: WeakRef = weakref(m)
	m.tree_entered.connect(func() -> void:
		var n := ref.get_ref() as Node3D
		if n != null and n.is_inside_tree():
			n.get_tree().physics_frame.connect(func() -> void: poser_sur_terrain(ref.get_ref() as Node3D), CONNECT_ONE_SHOT), CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	return m

## Dépouille posée à plat sur une pente : la tête (ou les pieds) flottait au-dessus du sol qui descend. On mesure le sol (calque 1,
## terrain et décors) sous la tête, le bassin et les pieds, on incline le corps dans son axe (pieds -> tête) puis en travers
## (pied gauche -> pied droit) et on le recale en hauteur pour que ces points gardent leur écart au sol de la pose à plat.
const OS_SOL := ["Head", "pelvis", "foot_l", "foot_r"]
static func poser_sur_terrain(m: Node3D) -> void:
	if not is_instance_valid(m) or not m.is_inside_tree():
		return
	var sq := m.find_child("Skeleton3D", true, false) as Skeleton3D
	if sq == null:
		return
	var espace := m.get_world_3d().direct_space_state
	var base_y := m.global_position.y     # plan de la pose à plat (l'origine du modèle est au sol)
	var pts := {}
	for n: String in OS_SOL:
		var i := sq.find_bone(n)
		if i < 0:
			return
		pts[n] = (sq.global_transform * sq.get_bone_global_pose(i)).origin
	var sol := {}
	for n: String in OS_SOL:
		var p: Vector3 = pts[n]
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, base_y + 0.6, p.z), Vector3(p.x, base_y - 1.5, p.z), 1)      # départ bas : pas de table ni de rebord au-dessus du corps
		var r := espace.intersect_ray(q)
		sol[n] = float(r["position"].y) if not r.is_empty() else base_y
	var pieds: Vector3 = (pts["foot_l"] + pts["foot_r"]) * 0.5
	var sol_pieds: float = (float(sol["foot_l"]) + float(sol["foot_r"])) * 0.5
	var pivot := Vector3(pts["pelvis"].x, base_y, pts["pelvis"].z)
	var rot := Basis()
	var axe := Vector3(pts["Head"].x - pieds.x, 0.0, pts["Head"].z - pieds.z)
	if axe.length() > 0.4:
		var pente := atan2(float(sol["Head"]) - sol_pieds, axe.length())
		rot = Basis(axe.normalized().cross(Vector3.UP).normalized(), clampf(pente, -0.6, 0.6)) * rot
	var trav := Vector3(pts["foot_r"].x - pts["foot_l"].x, 0.0, pts["foot_r"].z - pts["foot_l"].z)
	if trav.length() > 0.2:
		var roulis := atan2(float(sol["foot_r"]) - float(sol["foot_l"]), trav.length())
		rot = Basis(trav.normalized().cross(Vector3.UP).normalized(), clampf(roulis, -0.5, 0.5)) * rot
	var xf := Transform3D(rot, pivot) * Transform3D(Basis(), -pivot)
	# recalage vertical : écart moyen au sol après inclinaison ramené à celui de la pose à plat
	var ecart := 0.0
	for n: String in OS_SOL:
		var p2: Vector3 = xf * (pts[n] as Vector3)
		ecart += (p2.y - float(sol[n])) - ((pts[n] as Vector3).y - base_y)
	ecart /= OS_SOL.size()
	m.global_transform = Transform3D(Basis(), Vector3(0.0, -ecart, 0.0)) * xf * m.global_transform

## Un ennemi vient de laisser sa bourse `b` : au-delà de `max_cadavres` cadavres non fouillés dans la même zone (même parent),
## le plus ancien perd son ragdoll au profit de sa dépouille statique (même endroit, plus de physique ni d'os simulés).
static func enregistrer_cadavre(e: Node3D, b: Node3D) -> void:
	_cadavres = _cadavres.filter(func(c: Dictionary) -> bool:
		return is_instance_valid(c["e"]) and is_instance_valid(c["b"]) and corps_a_fouiller(c["b"]))
	_cadavres.append({"e": e, "b": b})
	var zone := e.get_parent()
	var memes: Array = _cadavres.filter(func(c: Dictionary) -> bool: return c["e"].get_parent() == zone)
	while memes.size() > max_cadavres:
		var vieux: Dictionary = memes.pop_front()
		_cadavres.erase(vieux)
		var ve: Node3D = vieux["e"]
		var vb: Node3D = vieux["b"]
		vb.add_child(modele_depouille(ve.call("spec_depouille"), vb))
		ve.queue_free()

## Tests : nombre de cadavres d'ennemis encore en scène (ragdoll) suivis par le plafond.
static func nb_cadavres_suivis() -> int:
	return _cadavres.filter(func(c: Dictionary) -> bool: return is_instance_valid(c["e"]) and not c["e"].is_queued_for_deletion()).size()

# ------------------------------------------------------------------ dépouilles non fouillées (audit lot D, HR-032)
## DÉCISION UTILISATEUR (2026-12-03, technical_audit/BUGS_AND_RISKS.md « décisions » n° 3) : une dépouille NON fouillée disparaît après
## un délai ou quand les joueurs sont loin, JAMAIS sous les yeux d'un joueur ; le butin de boss et les objets de quête sont garantis.
## Valeurs (temps de JEU, pause exclue) :
##   - LOIN : aucun joueur à moins de DEPOUILLE_LOIN m ET hors du cadre depuis DEPOUILLE_DELAI_LOIN s → retirée. 60 m : au-delà de la
##     zone de combat et de fouille habituelle (le plafond de ragdolls vaut 10 par zone), et bien au-delà de l'invite « Fouiller » (2 m) ;
##     3 min : le temps de finir un combat, de soigner et de revenir fouiller sans hâte.
##   - ÂGE : DEPOUILLE_DELAI_MAX s après la mort (20 min), retirée dès qu'elle est hors du cadre depuis DEPOUILLE_HORS_CHAMP_MIN s,
##     même près : un corps laissé dans une salle qu'on traverse sans cesse ne reste pas pour toujours.
##   - PLAFOND : au-delà de MAX_DEPOUILLES (30, la valeur proposée par l'audit) dépouilles non garanties, la plus ancienne HORS DU
##     CADRE part la première ; celles du cadre attendent (le plafond peut donc être dépassé tant que le joueur les regarde).
##   - jamais à moins de DEPOUILLE_PROCHE m d'un joueur (fouille en cours, fenêtre de butin ouverte, corps juste à côté).
## « Dans le cadre » = dans la pyramide de vue de la caméra du joueur local (sans test d'occlusion : un mur ne compte pas, la règle
## est donc prudente). Coop : l'hôte ne connaît pas la caméra des invités ; un invité à moins de DEPOUILLE_LOIN m compte comme
## « peut la voir ». L'HÔTE (ou le solo) décide seul et diffuse le retrait (ReseauCorps.diffuser_retrait) ; l'invité n'entretient rien.
## Dépouille déjà OUVERTE (fouille partielle) : même traitement — ce qui reste a été laissé par le joueur ; si un objet de quête
## y reste, elle est garantie (garantie() relit le contenu à chaque passage).
const DEPOUILLE_LOIN := 60.0
const DEPOUILLE_DELAI_LOIN := 180.0
const DEPOUILLE_DELAI_MAX := 1200.0
const DEPOUILLE_HORS_CHAMP_MIN := 10.0
const DEPOUILLE_PROCHE := 6.0
const MAX_DEPOUILLES := 30
const PAS_ENTRETIEN := 1.0      # s : un passage par seconde (quelques dizaines de corps au plus)
static var _t_entretien := 0.0

## Dépouille gardée quoi qu'il arrive : boss (posé par l'appelant, ou décrit dans le modèle sauvegardé) ou objet de quête restant.
func garantie() -> bool:
	if garanti or String(modele_spec.get("boss", "")) != "":
		return true
	for id: String in objets:
		if int(objets[id]) > 0 and Inventaire.est_quete(id):
			return true
	return false

## Appelé à chaque image par monde._process (immediat = faux : un passage par PAS_ENTRETIEN) ; les tests l'appellent avec un `dt` arbitraire.
## Solo et hôte seulement : chez un invité, le retrait arrive de l'hôte.
static func entretenir_depouilles(noeud: Node, joueur_: Node3D, dt: float, immediat := true) -> void:
	if not immediat:
		_t_entretien += dt
		if _t_entretien < PAS_ENTRETIEN:
			return
		dt = _t_entretien
		_t_entretien = 0.0
	# audit lot C2 (STABILITE_COOP §7) : autorite_locale() est faux aussi chez l'invité orphelin (est_hote() redevient vrai à la coupure)
	if ReseauCorps.est_invite() or not ReseauCorps.autorite_locale() or joueur_ == null or not is_instance_valid(joueur_) or not joueur_.is_inside_tree():
		return
	var cam := joueur_.get("camera") as Camera3D
	if cam == null or not cam.is_inside_tree():
		cam = noeud.get_viewport().get_camera_3d()
	var pj := joueur_.global_position
	var candidats: Array = []
	for b in noeud.get_tree().get_nodes_in_group("depouille_butin"):
		if not is_instance_valid(b) or b.is_queued_for_deletion() or not b.is_inside_tree():
			continue
		b._age_depouille += dt
		var p: Vector3 = (b as Node3D).global_position
		var d_autres := _distance_autres_joueurs(p, joueur_)
		var d := minf(p.distance_to(pj), d_autres)
		var vue := _dans_cadre(cam, p)
		if d_autres < DEPOUILLE_LOIN:
			vue = true      # un autre joueur est à portée : sa caméra est inconnue de l'hôte → il peut la voir
		b._hors_vue = 0.0 if vue else b._hors_vue + dt
		if vue or d < DEPOUILLE_PROCHE or b.garantie():
			continue
		if (d >= DEPOUILLE_LOIN and b._hors_vue >= DEPOUILLE_DELAI_LOIN) \
				or (b._age_depouille >= DEPOUILLE_DELAI_MAX and b._hors_vue >= DEPOUILLE_HORS_CHAMP_MIN):
			retirer_depouille(b)
		else:
			candidats.append(b)
	# plafond de sécurité : les plus anciennes hors du cadre d'abord
	var non_garanties := 0
	for b in noeud.get_tree().get_nodes_in_group("depouille_butin"):
		if is_instance_valid(b) and not b.is_queued_for_deletion() and not b.garantie():
			non_garanties += 1
	if non_garanties > MAX_DEPOUILLES:
		candidats.sort_custom(func(a: Node, c: Node) -> bool: return a._age_depouille > c._age_depouille)
		for b in candidats:
			if non_garanties <= MAX_DEPOUILLES:
				break
			retirer_depouille(b)
			non_garanties -= 1

## Dans le cadre de `cam` : centre et quatre points à 1,2 m autour (le ragdoll et la dépouille statique débordent de la bourse).
static func _dans_cadre(cam: Camera3D, p: Vector3) -> bool:
	if cam == null:
		return false
	for o: Vector3 in [Vector3(0, 0.4, 0), Vector3(1.2, 0.3, 0), Vector3(-1.2, 0.3, 0), Vector3(0, 0.3, 1.2), Vector3(0, 0.3, -1.2)]:
		if cam.is_position_in_frustum(p + o):
			return true
	return false

## Coop : distance du joueur DISTANT le plus proche (avatars du registre de Reseau, joueur local exclu) ; INF en solo.
static func _distance_autres_joueurs(p: Vector3, local: Node) -> float:
	var d := INF
	var r := ReseauCorps.R()
	if r == null or not r.est_en_ligne():
		return d
	for id in r.registre.ids():
		var n := r.registre.noeud(id) as Node3D
		if n != null and n != local and n.is_inside_tree():
			d = minf(d, p.distance_to(n.global_position))
	return d

## Retire une dépouille (bourse + ragdoll encore en scène) et l'efface de la sauvegarde. `diffuser` : hôte en ligne → les invités
## retirent la leur (ReseauCorps) ; faux quand l'ordre vient de l'hôte.
static func retirer_depouille(b: Node, diffuser := true) -> void:
	if b == null or not is_instance_valid(b) or b.is_queued_for_deletion():
		return
	if diffuser and String(b.cle_reseau) != "":
		ReseauCorps.diffuser_retrait(String(b.cle_reseau))
	if String(b.cle_sauvegarde) != "":
		ButinTables.restes.erase(b.cle_sauvegarde)
		ButinTables.corps.erase(b.cle_sauvegarde)
	var e: Variant = b.corps_lie      # non typé : le corps peut être déjà libéré (plafond de ragdolls), l'affecter à un Node3D planterait
	if is_instance_valid(e) and not (e as Node).is_queued_for_deletion():
		(e as Node).queue_free()      # le ragdoll part avec sa bourse (monde.draugrs le purge à sa libération)
	b.remove_from_group("depouille_butin")
	b.remove_from_group("corps_butin")
	# lueur éteinte AVANT la libération : rendue au pool depuis _exit_tree, pool plein, elle faisait remove_child sur un parent
	# occupé à retirer la bourse (« Parent node is busy adding/removing children », vu au stress après le lot D)
	var lu: Variant = b.get("_lueur")
	if is_instance_valid(lu):
		PixelFxPickups.eteindre(lu, b)
	b.set("_lueur", null)      # déjà éteinte (et peut-être libérée) : _exit_tree ne la repasse pas à eteindre (paramètre typé)
	b.queue_free()

## Position du corps (posée par l'appelant après add_child) notée pour la sauvegarde.
func _noter_corps() -> void:
	if is_inside_tree() and cle_sauvegarde != "":
		var p := global_position
		ButinTables.corps[cle_sauvegarde] = {"pos": [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)], "nom": nom_corps, "modele": modele_spec.duplicate()}

## Partie chargée (monde.gd) : repose les corps encore fouillables de la sauvegarde (ButinTables.corps) ; ceux déjà présents sont retirés
## d'abord (chargement en cours de partie). Pas de pièces : elles étaient versées ou perdues avant la sauvegarde.
static func restaurer(parent: Node, joueur_: CharacterBody3D, hud_: Control) -> void:
	for n in parent.get_tree().get_nodes_in_group("corps_butin"):
		n.remove_from_group("corps_butin")
		n.queue_free()
	for cle: String in ButinTables.corps.keys():
		if not ButinTables.a_reste(cle):
			continue
		var e: Dictionary = ButinTables.corps[cle]
		var pos: Array = e["pos"]
		var b := Node3D.new()
		b.set_script(preload("res://scripts/butin.gd"))
		b.joueur = joueur_
		b.hud = hud_
		b.nom_corps = String(e.get("nom", "Dépouille"))
		b.contenu = (ButinTables.restes[cle] as Dictionary).duplicate()
		b.cle_sauvegarde = cle
		b.depouille = cle.begins_with("ennemi:")      # audit lot D : un corps d ennemi relu suit la même règle de retrait ; un sac lâché par le joueur (« lache: ») n est JAMAIS une dépouille
		b.modele_spec = (e.get("modele", {}) as Dictionary).duplicate()
		b.add_child(modele_depouille(b.modele_spec, b))      # le cadavre d'origine (ragdoll) n'est pas sauvegardé : même modèle, posé
		parent.add_child(b)
		b.global_position = Vector3(float(pos[0]), float(pos[1]), float(pos[2]))

## L3 : corps à fouiller (touche E, « Fouiller ») : ouvre la fenêtre de butin sur `objets` ; sans boîte de dialogue ni fenêtre
## (scène sans interface), pas d'invite : les objets sont versés avec les pièces (repli de _verser).
func _creer_fouille() -> void:
	if dialogue == null:
		dialogue = _trouver_dialogue()
	if dialogue == null or joueur == null:
		return
	var it := Node3D.new()
	it.set_script(preload("res://scripts/interactif.gd"))
	it.joueur = joueur
	it.dialogue = dialogue
	it.nom = nom_corps
	it.verbe = "Fouiller"
	it.rayon = 2.0
	it.action = func() -> Array:
		fouiller()
		return []
	it.condition = func() -> bool: return not objets.is_empty()
	it.position = Vector3(0, 0.3, 0)
	add_child(it)
	_inter = it

## Ouvre la fenêtre de butin du corps (aussi appelé par les tests). Repli sans fenêtre : tout au sac.
func fouiller() -> bool:
	if objets.is_empty():
		return false
	if cle_reseau != "" and not gagnant and ReseauLieux.coop_actif():
		# coop : premier arrivé (l'hôte arbitre) ; l'invité attend la réponse, le perdant voit un corps déjà vidé
		ReseauLieux.reclamer(cle_reseau, Callable(self, "_fouille_gagnee"), Callable(self, "perdre_fouille"), "corps")
		return true
	return _fouiller_local()

func _fouille_gagnee() -> void:
	gagnant = true
	_fouiller_local()

## Coop : un autre joueur a fouillé ce corps avant nous.
func perdre_fouille(_qui := 0) -> void:
	if gagnant or objets.is_empty():
		return
	objets.clear()
	if hud != null and is_instance_valid(hud) and hud.has_method("avis"):
		hud.avis("Ce corps a déjà été fouillé.")
	_apres_fouille()

## Audit lot C2 (STABILITE_COOP §4) : la demande des pièces n'aura pas de réponse (hôte perdu) : elle sera refaite à la prochaine approche.
func _or_annule() -> void:
	if not _verse:
		or_demande = false

## Coop : un autre joueur a ramassé les pièces de ce corps.
func perdre_or() -> void:
	if _verse:
		return
	_verse = true
	or_demande = true
	contenu["pieces"] = 0
	for p in _pieces:
		if is_instance_valid(p["noeud"]):
			(p["noeud"] as Node).queue_free()
	_pieces.clear()
	_peut_partir()

func _fouiller_local() -> bool:
	var f := FenetreButin.trouver(self)
	if f != null and f.ouvrir(nom_corps, objets, 0, _apres_fouille):
		return true
	var liste: Array = []
	for id: String in objets:
		liste.append({"id": id, "n": int(objets[id]), "rarete": ButinTables.rarete_de(id)})
	for o: Dictionary in ButinTables.prendre(joueur.inventaire, liste):
		if hud != null:
			hud.avis("+ %d %s" % [int(o["n"]), joueur.inventaire.nom(String(o["id"]))])
	objets.clear()
	_apres_fouille()
	return false

func _apres_fouille() -> void:
	var sol := get_node_or_null(ArmesEnnemis.SOL)      # arme d'ennemi posée au sol : elle part avec l'objet pris dans le corps
	if sol != null and not objets.has(String(get_meta("arme_sol", ""))):
		sol.queue_free()
	if cle_sauvegarde.begins_with("lache:") and not objets.is_empty():
		Lacher.habiller(self, objets)               # fouille partielle : ne montrer que ce qui reste au sol
	if objets.is_empty() and _inter != null and is_instance_valid(_inter):
		_inter.actif = false
		dialogue.retirer_invite(_inter)
	_maj_lueur()
	_peut_partir()

## PixelFX pickups : lueur au sol selon la rareté de ce qui reste dans le corps ; éteinte quand il est vidé.
func _maj_lueur() -> void:
	if not is_inside_tree() or is_queued_for_deletion():
		return
	PixelFxPickups.eteindre(_lueur, self)
	_lueur = null
	if not deja_verse and not objets.is_empty():
		_lueur = PixelFxPickups.lueur(self, PixelFxPickups.rarete_max(objets))

## Tests : invite de fouille posée (corps avec objets).
func a_fouille() -> bool:
	return _inter != null and is_instance_valid(_inter) and _inter.actif

func _peut_partir() -> void:
	if objets.is_empty() and _pieces.is_empty() and is_inside_tree() and not is_queued_for_deletion():
		queue_free()

func _trouver_dialogue() -> Control:
	if hud != null and hud.get_parent() != null:
		for n in hud.get_parent().get_children():
			if n is Control and n.has_method("inviter") and n.get("joueur") == joueur:
				return n
	return null

# ------------------------------------------------------------------ gerbe

static func _materiau(nom: String) -> ShaderMaterial:
	if _mats.has(nom) and is_instance_valid(_mats[nom]):
		return _mats[nom]
	var img := Image.create(4, 1, false, Image.FORMAT_RGBA8)
	var cols: Array = [FACE, TRANCHE, REFLET, REFLET] if nom != "reflet" else [REFLET, REFLET, REFLET, REFLET]
	for i in 4:
		img.set_pixel(i, 0, cols[i])
	var tex := ImageTexture.create_from_image(img)
	var m := Palette.materiau(tex)
	m.set_shader_parameter("tex_neige", tex)      # jamais de neige sur une pièce
	m.set_shader_parameter("emission", Vector3(0.05, 0.034, 0.008) if nom != "reflet" else Vector3(0.9, 0.82, 0.5))
	_mats[nom] = m
	return m

## Pièce : octogone ; dessus et dessous = face (texel 0) cerclée d'un bord clair (texel 1) ; tranche claire (texel 1). 64 triangles.
static func maillage() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 8
	var uv_face := Vector2(0.125, 0.5)
	var uv_bord := Vector2(0.375, 0.5)
	var r1 := RAYON_PIECE * 0.7
	for cote: float in [1.0, -1.0]:
		var y := EPAISSEUR * 0.5 * cote
		var nrm := Vector3(0, cote, 0)
		for k in n:
			var a0 := TAU * k / n
			var a1 := TAU * (k + 1) / n
			var i0 := Vector3(cos(a0) * r1, y, sin(a0) * r1)
			var i1 := Vector3(cos(a1) * r1, y, sin(a1) * r1)
			var o0 := Vector3(cos(a0) * RAYON_PIECE, y, sin(a0) * RAYON_PIECE)
			var o1 := Vector3(cos(a1) * RAYON_PIECE, y, sin(a1) * RAYON_PIECE)
			for t: Array in [[Vector3(0, y, 0), i0, i1, uv_face], [i0, o0, o1, uv_bord], [i0, o1, i1, uv_bord]]:
				var pts: Array = [t[0], t[2], t[1]] if cote > 0.0 else [t[0], t[1], t[2]]
				for p: Vector3 in pts:
					st.set_normal(nrm)
					st.set_uv(t[3])
					st.add_vertex(p)
	var h := EPAISSEUR * 0.5
	for k in n:
		var a0 := TAU * k / n
		var a1 := TAU * (k + 1) / n
		var b0 := Vector3(cos(a0) * RAYON_PIECE, -h, sin(a0) * RAYON_PIECE)
		var b1 := Vector3(cos(a1) * RAYON_PIECE, -h, sin(a1) * RAYON_PIECE)
		var nrm := Vector3(cos((a0 + a1) * 0.5), 0, sin((a0 + a1) * 0.5))
		var haut := Vector3(0, 2 * h, 0)
		for p: Vector3 in [b0, b0 + haut, b1 + haut, b0, b1 + haut, b1]:
			st.set_normal(nrm)
			st.set_uv(uv_bord)
			st.add_vertex(p)
	_mesh = st.commit()
	return _mesh

## Graine de la gerbe : position arrondie + nombre de pièces (même mort, même gerbe).
func _rng() -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	var p := global_position
	r.seed = ButinTables.hacher("gerbe:%d:%d:%d:%d" % [roundi(p.x * 10.0), roundi(p.y * 10.0), roundi(p.z * 10.0), int(contenu.get("pieces", 0))])
	return r

func _jaillir(nb: int) -> void:
	_pret = true
	if not is_inside_tree():
		return
	if deja_verse:
		PixelFxPickups.coffre(depart_global if depart_global != Vector3.INF else global_position + Vector3(0, 0.45, 0), rarete_coffre)   # coffre : éclat sobre (remplace l'éclat doré)
	else:
		PixelFxCreatures.butin(global_position + Vector3(0, 0.5, 0))   # PixelFX v3 : éclat doré
	var rng := _rng()
	var p0 := depart_global if depart_global != Vector3.INF else global_position + Vector3(0, 0.5, 0)
	var sol0 := global_position.y
	var espace := get_world_3d().direct_space_state
	var exclus: Array[RID] = []
	if joueur != null:
		exclus.append(joueur.get_rid())
	var vers_j := Vector3.FORWARD
	if joueur != null:
		vers_j = joueur.global_position - global_position
		vers_j.y = 0.0
		vers_j = vers_j.normalized() if vers_j.length() > 0.05 else Vector3.FORWARD
	var centre := Vector3(global_position.x, sol0, global_position.z)
	for i in nb:
		# point de chute : 0,35 à 0,95 m autour, plutôt du côté du joueur (les pièces « sortent » vers lui)
		var an := atan2(vers_j.z, vers_j.x) + rng.randf_range(-1.9, 1.9)
		var d := rng.randf_range(0.35, 0.95)
		var dir := Vector3(cos(an), 0, sin(an))
		var p1 := centre + dir * d
		if espace != null:
			# jamais dans un mur : rayon horizontal depuis le centre, puis rayon vertical pour trouver le sol (marche, dalle)
			var h0 := centre + Vector3(0, 0.3, 0)
			var q := PhysicsRayQueryParameters3D.create(h0, h0 + dir * (d + 0.08))
			q.exclude = exclus
			var r := espace.intersect_ray(q)
			if not r.is_empty():
				p1 = centre + dir * maxf(0.12, h0.distance_to(r["position"]) - 0.1)
			var qv := PhysicsRayQueryParameters3D.create(p1 + Vector3(0, 0.6, 0), p1 - Vector3(0, 1.2, 0))
			qv.exclude = exclus
			var rv := espace.intersect_ray(qv)
			if not rv.is_empty() and absf(float(rv["position"].y) - sol0) < 0.5:
				p1.y = float(rv["position"].y)
		p1.y += EPAISSEUR * 0.5 + 0.002
		var duree := rng.randf_range(0.62, 0.92)
		var v0 := (p1 - p0) / duree + Vector3(0, 0.5 * GRAVITE * duree, 0)
		var m := MeshInstance3D.new()
		m.mesh = maillage()
		m.material_override = _materiau("piece")
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visible = false
		add_child(m)
		m.global_position = p0
		_pieces.append({"noeud": m, "etat": "vol", "t": -rng.randf_range(0.0, 0.18), "p0": p0, "v0": v0, "p1": p1, "duree": duree,
			"axe": Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.3, 0.3), rng.randf_range(-1, 1)).normalized(),
			"vitesse": rng.randf_range(10.0, 22.0), "lacet": rng.randf_range(0, TAU), "attente": rng.randf_range(0.12, 0.4)})

func _process(dt: float) -> void:
	if not _pret or joueur == null or not is_instance_valid(joueur):
		return
	var cam: Camera3D = joueur.get("camera")
	var cible := joueur.global_position + Vector3(0, 0.9, 0)
	var proche := Vector2(joueur.global_position.x - global_position.x, joueur.global_position.z - global_position.z).length() < aspiration \
		and absf(joueur.global_position.y - global_position.y) < 2.0
	var tous_poses := true
	for p in _pieces:
		if p["etat"] == "vol":
			tous_poses = false
	# corps : versement UNE fois, quand le joueur s'approche des pièces retombées ; coffre : déjà versé, aspiration d'office
	if not _verse and tous_poses and (deja_verse or proche) and not joueur.get("mort"):
		if cle_reseau != "" and not deja_verse and ReseauLieux.coop_actif():
			if not or_demande:
				or_demande = true      # coop : les pièces d'un corps ne sont versées qu'à UN joueur (premier arrivé)
				ReseauLieux.reclamer(cle_reseau + ":or", Callable(self, "_verser"), Callable(self, "perdre_or"), "corps", Callable(self, "_or_annule"))
		else:
			_verser()
	var i := 0
	while i < _pieces.size():
		var p: Dictionary = _pieces[i]
		var m: MeshInstance3D = p["noeud"]
		p["t"] = float(p["t"]) + dt
		var t: float = p["t"]
		match String(p["etat"]):
			"vol":
				if t < 0.0:
					i += 1
					continue
				m.visible = true
				if t >= float(p["duree"]):
					p["etat"] = "pose"
					p["t"] = 0.0
					m.global_position = p["p1"]
					m.global_basis = Basis(Vector3.UP, float(p["lacet"])) * Basis(Vector3.RIGHT, 0.08)
					if not _son_fait:
						_son_fait = true
						Sons.jouer_a(self, ["handleCoins", "handleCoins2"], p["p1"], -6.0)
				else:
					m.global_position = (p["p0"] as Vector3) + (p["v0"] as Vector3) * t + Vector3(0, -0.5 * GRAVITE * t * t, 0)
					m.global_basis = Basis((p["axe"] as Vector3), t * float(p["vitesse"]))
			"pose":
				if _verse and t > float(p["attente"]):
					p["etat"] = "aspire"
					p["t"] = 0.0
			"aspire":
				# accélération (ease-in) vers la poitrine du joueur : arrivée en ~0,35-0,5 s, petit saut au départ
				var a: Vector3 = cible - m.global_position
				var vit := 1.5 + 22.0 * t * t
				if a.length() < 0.25 or t > 1.2:
					m.queue_free()
					_pieces.remove_at(i)
					if _pieces.is_empty():
						Sons.jouer(self, ["handleCoins", "handleCoins2"], -4.0)
						_peut_partir()
					continue
				m.global_position += a.normalized() * minf(a.length(), vit * dt) + Vector3(0, 1.2 * dt * maxf(0.0, 0.25 - t) * 4.0, 0)
				m.global_basis = Basis(Vector3.UP, t * 18.0) * Basis(Vector3.RIGHT, 1.2)
		# éclat : une pièce en vol qui fait face à la caméra prend le ton Reflet (une image ou deux)
		var mat := _materiau("piece")
		if cam != null and String(p["etat"]) != "pose":
			var vers := (cam.global_position - m.global_position).normalized()
			if absf(m.global_basis.y.normalized().dot(vers)) > 0.86:
				mat = _materiau("reflet")
		if m.material_override != mat:
			m.material_override = mat
		i += 1

## Met les pièces dans le sac (une seule fois) ; repli sans boîte de dialogue : les objets aussi.
func _verser() -> void:
	if _verse:
		return
	_verse = true
	var n_or := int(contenu.get("pieces", 0))
	if deja_verse:
		if hud != null and n_or > 0:
			hud.avis("+ %d pièces" % n_or)
		return
	if joueur == null:
		return
	if n_or > 0:
		joueur.inventaire.ajouter("pieces", n_or)
		if hud != null:
			hud.avis("+ %d pièces" % n_or)
	if _inter == null:
		for id in objets:
			joueur.inventaire.ajouter(id, objets[id])
			if hud != null:
				hud.avis("+ %d %s" % [objets[id], joueur.inventaire.nom(id)])
		objets.clear()
		if _pieces.is_empty():
			Sons.jouer(self, ["handleCoins", "handleCoins2"], -4.0)

## Tests et captures : pièces encore visibles (en vol, posées ou aspirées) ; pièces versées au sac.
func pieces_visibles() -> int:
	return _pieces.size()

func versees() -> bool:
	return _verse

## Captures : fige la gerbe au temps `s` (s) depuis le jaillissement (pièces en vol ou posées).
func figer(s: float) -> void:
	for p in _pieces:
		p["t"] = float(p["t"]) + s
	_process(0.0)
	set_process(false)

## Tests : points de chute des pièces (repère monde), dans l'ordre du tirage.
func points_de_chute() -> Array[Vector3]:
	var r: Array[Vector3] = []
	for p in _pieces:
		r.append(p["p1"])
	return r
