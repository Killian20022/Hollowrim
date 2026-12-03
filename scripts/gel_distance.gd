extends Node
## Gel par distance des draugrs de SURFACE (audit 2026-12-03, HR-030, lot G). Créé par monde._draugrs().
## Les draugrs de dehors (méta « exterieur » : monde._draugr, sondes d'audit) tournaient à 60 Hz à n'importe quelle distance : le coût
## CPU suivait la population de TOUT le monde. Toutes les PAS s, un draugr calme (draugr.peut_geler() : dort, garde ou patrouille ;
## pas en combat, sans rival, pas une marionnette, process en mode hérité) à plus de DIST_GEL m de TOUS les joueurs
## (ReseauMondeVivant.distance_joueurs, comme les gardes et la Vie) est gelé par draugr.geler() — le gel de SalleActive : process,
## physique, animation et modificateurs de squelette coupés, corps caché, collision conservée, signaux actifs (alerter, coup, événement
## de réveil dégèlent d'eux-mêmes). Dès qu'un joueur repasse sous DIST_REVEIL m, draugr.degeler() : il reprend là où il était (même
## position, même vitesse, même pose ; aucun pas de temps rattrapé, donc ni saut ni chute).
## Rayons : camera.far = 90 m (joueur.gd, camera_tp.gd) et brouillard fini à 75 m au plus : rien n'est dessiné au-delà de 90 m de la
## caméra, qui est à 2,6 m au plus derrière la tête. DIST_REVEIL = 110 m garde ~17 m de marge, plus de 2 s de course entre deux passes ;
## DIST_GEL = 120 m : 10 m d'hystérésis (pas d'aller-retour gel / dégel au bord). Aucune règle du draugr ne porte si loin (détection
## 17 m, abandon 45 m, tir 15 m). Les gardes, les villageois (LOD 2) et la faune sont déjà gelés à 90 m.
## Sous terre, monde._geler_exterieur gère tout le dehors : aucune passe (il saute les draugrs déjà gelés ici, qui le restent et
## seront dégelés ici au retour). Un draugr dégelé par ailleurs est simplement oublié. Coop : seul l'hôte (ou le solo) gèle, les
## marionnettes de l'invité ne sont jamais touchées (elles reçoivent « vis » de l'hôte). `--sans-gel-distance` : comportement d'avant.
const DIST_GEL := 120.0
const DIST_REVEIL := 110.0
const PAS := 0.25
const META := "gel_distance"
static var actif := not ("--sans-gel-distance" in OS.get_cmdline_user_args())

var monde: Node
var _t := 0.0

func _init(m: Node = null) -> void:
	monde = m
	name = "GelDistance"

func _process(dt: float) -> void:
	_t -= dt
	if _t > 0.0:
		return
	_t = PAS
	passe()

## Une passe sur les draugrs de dehors (appelable à la main dans les tests).
func passe() -> void:
	if not actif or monde == null or not is_instance_valid(monde) or monde.get("_sous_terre_actif"):
		return
	var j: Variant = monde.get("joueur")
	if not (j is Node3D) or not is_instance_valid(j):
		return
	var pj: Vector3 = (j as Node3D).global_position
	for d: Variant in monde.get("draugrs").values():
		if not is_instance_valid(d) or not (d as Node).has_meta("exterieur") or not (d as Node).has_method("peut_geler"):
			continue
		if bool(d.get("marionnette")):
			# contradictoire STABILITE_COOP P1 : gelé ici pendant une fenêtre de reconnexion (invité repassé hôte hors ligne), puis redevenu
			# marionnette à la reconnexion → il doit être dégelé, sinon statue qui glisse sous les « vis » de l'hôte
			if d.has_meta(META):
				d.remove_meta(META)
				if d.est_gele():
					d.degeler()
			continue
		var dist := ReseauMondeVivant.distance_joueurs(d.global_position, pj)
		if d.has_meta(META):
			if not d.est_gele():
				d.remove_meta(META)        # dégelé par ailleurs (alerté, frappé, réveillé par un événement)
			elif dist < DIST_REVEIL:
				d.remove_meta(META)
				d.degeler()
		elif dist > DIST_GEL and _gelable(d):
			d.geler()
			if d.est_gele():
				d.set_meta(META, true)

static func _gelable(d: Node) -> bool:
	return not d.est_gele() and d.process_mode == Node.PROCESS_MODE_INHERIT and d.peut_geler() and not d.en_combat() \
		and d.get("rival") == null
