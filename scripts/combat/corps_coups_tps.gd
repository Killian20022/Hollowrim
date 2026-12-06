class_name CorpsCoupsTps
extends SkeletonModifier3D
## COUPS D'ARME DU CORPS À LA 3e PERSONNE (branche tps/coups, 2026-11-02 ; retour utilisateur : « pour la vue 3e personne
## c'est toujours le même coup d'épée »).
##
## Le corps (corps_joueur.gd) rejouait un seul clip Quaternius (Sword_Attack) à chaque coup. Ici, le corps joue le MÊME geste
## que les bras de la 1re personne, image par image : on lit le clip du bras FPS en cours (mains.anim.clip, son temps
## mains.anim.t et ses marqueurs arme / frappe / fin_frappe / suivi / fin) et on montre au même instant la capture de mouvement
## correspondante, sur tout le corps. Combo 1-2-3-4, coup puissant selon sa direction, charge tenue, claymore et grand
## marteau (deux mains), haches / masses / marteaux, garde, parade, coup encaissé, garde brisée, contre-attaque : tout passe
## par le clip FPS, donc tout reste synchronisé avec la machine à états de mains.gd (dégâts, fenêtre de combo, endurance)
## sans rien y changer.
##
## Captures (leçon du projet : les poses écrites à la main sont rejetées, les captures retargetées plaisent) : Mixamo
## « Sword And Shield », « Great Sword », coups isolés, et Quaternius UAL2 (CC0), reportées sur le squelette du corps par la
## méthode des draugrs zombies (outils/coups_tps_retarget.gd -> assets/animations/corps_coups_tps.res), poignet borné (pas de
## casse). CLIPS ci-dessous : clip FPS -> plage de la capture (images à 30 i/s) et images de ses propres marqueurs.
##
## Branchement (corps_joueur.gd, minimal) : CorpsCoupsTps.equiper(corps, squelette) à la création du modèle ; tant que
## pilote() est vrai, corps_joueur ne lance plus son ancien coup (Sword_Attack) ni la pose armée / garde tenue. Ce
## modificateur passe AVANT PiedsAuSol : les pieds restent posés au sol par-dessus le geste.
## Jambes : à l'arrêt, le corps entier suit la capture (appuis, poids) ; en marche, seul le haut du corps (bassin et jambes
## laissés à la marche) : on frappe en avançant sans patiner.
## Arme (fusion integration/tps) : le modèle tenu par le corps appartient à CorpsMainsTps (corps_joueur.mains_tps.arme_tenue(),
## seul à connaître les deux mains : arme cachée quand la main droite tient un sort, enchantement, bouclier) ; ici on ne fait
## que le LIRE : à deux mains, la main gauche est ramenée sur SA poignée (IK analytique, pendant le geste ; hors geste, c'est
## l'IK de CorpsMainsTps), et les mesures (poignet, écart main gauche) partent de sa prise.

const BIBLIOTHEQUE := preload("res://assets/animations/corps_coups_tps.res")
## FONDUS ET TEMPS DU CORPS (branche tps/coups_propres, 2026-11-12 ; retour : « les mouvements ne se terminent pas, on dirait un
## enchaînement de convulsions ») : voir docs/COMBAT.md, « 3e personne ». En bref :
## - le temps de la capture ne suit plus le temps du clip FPS à la lettre (ses courbes d'armé / de frappe, découpées par morceaux,
##   faisaient avancer la capture par à-coups : 1,2 -> 0,2 -> 0,8 image par image) : il le POURSUIT avec une vitesse lissée
##   (SUIVI_LISSAGE) et un rattrapage (SUIVI_GAIN), d'où un mouvement continu, recalé sur la frappe ;
## - un geste quitté (coup suivant en tampon, retour au repos) n'est plus figé puis fondu en 0,1 s : il continue à sa vitesse
##   naturelle jusqu'à sa fin (« retour » dans CLIPS : la garde retrouvée) pendant que le suivant s'arme, fondu en courbe douce
##   (FONDU_COUP, fini au plus tard à la frappe du nouveau coup) ; au repos, le corps finit son retour avant de rendre la main à la
##   locomotion (FONDU_SORTIE).
const FONDU := 0.2          # s : entrée depuis la locomotion (courbe douce ; finie au plus tard à la frappe du geste)
const FONDU_DEUX_MAINS := 0.07   # s : entrée à deux mains
## gardes (combat/gardes_toutes_armes) : montée en garde depuis la locomotion, toutes armes (l'arme parcourt ~120° : à 0,2 s, et
## à 0,07 s pour les deux mains, elle tournait de 25° par image)
const FONDU_GARDE := 0.34
const FONDU_COUP := 0.24    # s : passage d'un geste à l'autre (le geste quitté continue pendant ce fondu)
const FONDU_SORTIE := 0.26  # s : retour à la locomotion, une fois le geste fini
const SUIVI_LISSAGE := 0.07 # s : lissage de la vitesse de la capture (le clip FPS accélère / freine par morceaux)
const SUIVI_GAIN := 16.0    # 1/s : rattrapage de l'écart au temps FPS (synchronisation de la frappe)
const SUIVI_NATUREL := 1.15 # vitesse (× temps réel) d'un geste quitté qui finit son suivi / son retour
const POIGNET_MAX_TEST := 40.0   # degrés : borne vérifiée par outils/test_coups_tps.gd (retarget : 38°)
const PRISE_EPEE_CORPS := 0.04   # milieu de la poignée de epee_nordique.glb (repère du modèle) : la prise PRISE de corps_joueur y tombe

## clip FPS (nom RÉEL joué par AnimateurBras) -> capture : « src » (clip de corps_coups_tps.res), « im » = images de la
## capture alignées sur les marqueurs FPS [début, arme, frappe, fin_frappe, fin] (charges : [début, arme, fin] ; tenues :
## [début, fin] en boucle si « boucle »). Les coups de la 1re personne venant des mêmes captures (gestes_bras_epee.py,
## gestes_une_main.py, gestes_2mains.py) gardent leurs images ; ici l'armé derrière la tête, coupé en vue FPS, est rendu.
const CLIPS := {
	# --- épée à une main : combo 1-2-3-4 (coups v6) ---
	# « retour » : image où la capture retrouve la garde ; le corps y va même quand le clip FPS est fini ou qu'un autre coup
	# s'arme (tps/coups_propres). Plages choisies sur planche (outils/planche_captures_tps.gd) : aucune ne finit au milieu d'un
	# tour sur soi-même ; chaque coup part à peu près d'où le précédent s'arrête (droite haute -> gauche basse -> gauche -> droite).
	# 1 diagonale haut-droite -> bas-gauche (« Sword And Shield Slash (1) »)
	"coup_a6": {"src": "slash_1", "im": [6, 15, 17, 23, 34], "retour": 44},
	# 2 revers horizontal gauche -> droite (« Sword And Shield Slash (2) » tournait sur lui-même : coupé au milieu du tour à
	# l'image 23, le corps revenait de 150° en 0,2 s. Remplacé par l'« inward slash » : armé sur l'épaule gauche, taille vers la droite)
	"coup_b6": {"src": "interieur", "im": [22, 31, 33, 39, 50], "retour": 62},
	# 3 coup MONTANT bas-gauche -> haut-droite (« Sword And Shield Slash (3) », lot CORR K3 : le coup 3 d'avant, la taille horizontale,
	# emmenait la main sous le bas de l'écran en 1re personne ; mêmes images que le clip FPS (18 -> 28), armé réparti depuis l'image 12)
	"coup_t6": {"src": "ss_slash_3", "im": [12, 19, 21, 27, 40], "retour": 46},
	# ancien coup 3 (taille horizontale droite -> gauche, UAL2 « Sword_Regular_Combo » faisait un tour complet sur lui-même : remplacé
	# par l'« outward slash » : épée levée à droite, balayage vers la gauche), gardé pour retour arrière
	"coup_t6_ancien": {"src": "revers", "im": [14, 22, 24, 30, 40], "retour": 56},
	# 4 estoc (« Stabbing ») : jusqu'au retrait de la lame (la plage s'arrêtait bras tendu, image 30)
	"coup_c6": {"src": "estoc", "im": [2, 8, 10, 15, 33], "retour": 45},
	# coups v5 (mêmes captures)
	"coup_a": {"src": "slash_1", "im": [6, 15, 17, 23, 34], "retour": 44},
	"coup_b": {"src": "interieur", "im": [22, 31, 33, 39, 50], "retour": 62},
	"coup_t": {"src": "revers", "im": [14, 22, 24, 30, 40], "retour": 56},
	"coup_c": {"src": "estoc", "im": [2, 8, 10, 15, 33], "retour": 45},
	# --- coups puissants (clic maintenu), selon le déplacement au début de la charge ---
	# à l'arrêt / de côté gauche : frappe verticale de haut en bas (« Standing Melee Attack Downward »)
	"charge_lourd": {"src": "vertical", "im": [1, 19, 21]},
	"lourd": {"src": "vertical", "im": [21, 21, 22, 27, 45], "retour": 60},
	# en avançant : grand coup par-dessus en fendant (« Sword And Shield Attack »)
	"charge_vertical": {"src": "ss_attack", "im": [1, 14, 16]},
	"lourd_vertical": {"src": "ss_attack", "im": [16, 16, 17, 24, 45], "retour": 62},
	# pas de côté à droite : balayage gauche -> droite (« Stable Sword Outward Slash »)
	"charge_gd": {"src": "revers", "im": [1, 14, 16]},
	"lourd_gd": {"src": "revers", "im": [16, 22, 24, 30, 45], "retour": 56},
	# en reculant : revers court (« Standing Melee Attack Backhand »)
	"charge_revers": {"src": "revers_b", "im": [1, 18, 20]},
	"lourd_revers": {"src": "revers_b", "im": [20, 20, 21, 30, 50], "retour": 76},
	# --- finishers v2 (branche combat/finishers_v2) : mêmes captures que les clips FPS fin_* (gestes_finishers.py) ; « marq » = noms
	# des marqueurs du clip FPS auxquels « im » (une image de plus : le début) est calé, tenue plantée comprise ---
	# épée plantée / dans le dos : « Stabbing » (images 2 -> 14 estoc, 14 -> 26 tenue, 26 -> 50 retrait et retour)
	"fin_plantee": {"src": "estoc", "marq": ["arme", "frappe", "contact", "plante", "retrait", "sortie", "suivi", "fin"], "im": [2, 8, 10, 14, 14, 15, 23, 33, 50]},
	# décapitation : taille horizontale (UAL2 « Sword_Regular_Combo », 3e coup)
	"fin_decapitation": {"src": "q_Sword_Regular_Combo", "im": [24, 31, 33, 38, 44]},
	# coup plongé : même estoc (la caméra baissée le fait plonger)
	"fin_plonge": {"src": "estoc", "marq": ["arme", "frappe", "contact", "plante", "retrait", "sortie", "suivi", "fin"], "im": [2, 8, 10, 14, 14, 15, 23, 33, 50]},
	# --- défense ---
	"garde": {"src": "q_Sword_Block", "im": [8, 8], "tenue": true},
	"parade": {"src": "q_Sword_Block", "im": [4, 14]},
	"encaisse": {"src": "ss_impact", "im": [0, 14]},
	"garde_brisee": {"src": "q_Idle_Shield_Break", "im": [0, 32]},
	"contre": {"src": "slash_1", "im": [12, 15, 17, 23, 34], "retour": 44},
	# --- deux mains (claymore, hybrides 6-8 ; captures de la claymore v3) ---
	"c2_a": {"src": "gs_slash", "im": [4, 12, 16, 24, 38]},
	"c2_b": {"src": "gs_slash_2", "im": [40, 46, 50, 57, 70]},
	"c2_c": {"src": "gs_slash_2", "im": [8, 18, 23, 31, 40]},
	"charge_2m": {"src": "gs_slash_2", "im": [8, 21, 22]},
	"lourd_2m": {"src": "gs_slash_2", "im": [22, 22, 23, 31, 45]},
	"garde_2m": {"src": "gs_block_2", "im": [10, 10], "tenue": true},
	"parade_2m": {"src": "gs_block", "im": [0, 15]},
	"encaisse_2m": {"src": "gs_impact", "im": [0, 20]},
	"brisee_2m": {"src": "gs_impact", "im": [0, 26]},
	# --- gardes de TOUTES les armes (combat/gardes_toutes_armes, GardesArmes) : clips FPS g1_* / gl_* / g2_* ; en 3e personne, les
	# anciennes captures (--tps-gardes-anciennes) ; par défaut CLIPS_GARDES_V2 et les surcouches de garde (voir plus bas).
	"g1_garde": {"src": "q_Sword_Block", "im": [8, 8], "tenue": true},
	"g1_parade": {"src": "q_Sword_Block", "im": [4, 14]},
	"g1_encaisse": {"src": "ss_impact", "im": [0, 14]},
	"gl_garde": {"src": "q_Sword_Block", "im": [8, 8], "tenue": true},
	"gl_parade": {"src": "q_Sword_Block", "im": [4, 14]},
	"gl_encaisse": {"src": "ss_impact", "im": [0, 14]},
	"g2_garde": {"src": "gs_block_2", "im": [10, 10], "tenue": true},
	"g2_parade": {"src": "gs_block", "im": [0, 15]},
	"g2_encaisse": {"src": "gs_impact", "im": [0, 20]},
	"gg_garde": {"src": "gs_block_2", "im": [10, 10], "tenue": true},
	"gg_parade": {"src": "gs_block", "im": [0, 15]},
	"gg_encaisse": {"src": "gs_impact", "im": [0, 20]},
	# --- haches, masses, marteaux (gestes lourds) ---
	# hache : 1 diagonale, 2 revers, 3 taille verticale ; puissante = grand vertical
	"h_a": {"src": "slash_1", "im": [6, 15, 17, 23, 34], "retour": 44},
	"h_b": {"src": "interieur", "im": [18, 31, 33, 39, 50], "retour": 62},   # frappe calée sur la taille (images 33-39), plus sur l'armé
	"h_c": {"src": "vertical", "im": [1, 19, 21, 27, 45], "retour": 60},
	"charge_h": {"src": "vertical", "im": [1, 19, 21]},
	"lourd_h": {"src": "vertical", "im": [21, 21, 22, 27, 45], "retour": 60},
	# masse / marteau : crochet, revers, écrasement ; puissante = écrasement à deux temps (UAL2 « Sword_Heavy_Combo »)
	"m_a": {"src": "revers_b", "im": [1, 18, 20, 30, 50], "retour": 76},
	"m_b": {"src": "revers", "im": [10, 22, 24, 30, 40], "retour": 56},   # idem (balayage images 24-30)
	"m_c": {"src": "vertical", "im": [1, 19, 21, 27, 45], "retour": 60},
	"charge_m": {"src": "vertical", "im": [1, 19, 21]},
	"lourd_m": {"src": "vertical", "im": [21, 21, 22, 27, 45], "retour": 60},
	# grand marteau (deux mains) : grand vertical tête -> sol
	"gm_a": {"src": "gs_slash_2", "im": [8, 18, 23, 31, 40]},
	"charge_gm": {"src": "gs_slash_2", "im": [8, 21, 22]},
	"lourd_gm": {"src": "gs_slash_2", "im": [22, 22, 23, 31, 45]},
	# masses / marteaux PAR CAPTURES (combat/coups_masses_marteaux, bras_masses.tres, gestes_masses.py) : le corps joue la MÊME
	# capture et la même plage que le clip FPS (images calées sur ses marqueurs) ; le grand marteau puissant (FPS : « great sword
	# jump attack », absente de corps_coups_tps.res) joue au corps le grand vertical de la claymore
	"ms_a": {"src": "slash_1", "im": [10, 16, 17, 21, 34], "retour": 44},
	"ms_b": {"src": "interieur", "im": [24, 31, 33, 39, 50], "retour": 62},
	"ms_c": {"src": "vertical", "im": [10, 19, 21, 27, 45], "retour": 60},
	"charge_ms": {"src": "vertical", "im": [1, 19, 21]},
	"lourd_ms": {"src": "vertical", "im": [21, 21, 22, 27, 45], "retour": 60},
	"gm_a6": {"src": "gs_slash_2", "im": [8, 18, 21, 28, 40]},
	"gm_b6": {"src": "gs_slash", "im": [4, 15, 17, 23, 38]},
	"charge_gm6": {"src": "gs_slash_2", "im": [8, 21, 22]},
	"lourd_gm6": {"src": "gs_slash_2", "im": [22, 22, 23, 31, 45]},
}
## Gardes v2 en 3e personne (défaut ; --tps-gardes-anciennes : les anciennes) : captures de la 1re personne (« great sword
## blocking (2) » tenu, « great sword impact » pour le coup bloqué ; parade = la fin de la montée de « great sword blocking »,
## images 9 -> 15, comme en 1re personne : partir de l'image 0, mains basses, faisait sauter la pose), buste à demi-poids et
## jambes à la locomotion (la capture est campée bas), bras gauche à sa couche pour les armes à une main, poignet borné à 12°,
## arme couchée à 45° par rotation rigide du bras autour de l'épaule (_biais_garde).
static var gardes_v2 := not ("--tps-gardes-anciennes" in OS.get_cmdline_user_args())
const CLIPS_GARDES_V2 := {
	"g1_garde": {"src": "gs_block_2", "im": [10, 10], "tenue": true}, "g1_parade": {"src": "gs_block", "im": [9, 15]},
	"g1_encaisse": {"src": "gs_impact", "im": [0, 20]}, "gl_garde": {"src": "gs_block_2", "im": [10, 10], "tenue": true},
	"gl_parade": {"src": "gs_block", "im": [9, 15]}, "gl_encaisse": {"src": "gs_impact", "im": [0, 20]},
	"g2_parade": {"src": "gs_block", "im": [9, 15]}, "gg_parade": {"src": "gs_block", "im": [9, 15]},
}

## Spécification de capture d'un clip FPS (CLIPS, ou l'essai v2 des gardes).
static func spec_capture(clip: String) -> Dictionary:
	if gardes_v2 and CLIPS_GARDES_V2.has(clip):
		return CLIPS_GARDES_V2[clip]
	return CLIPS.get(clip, {})

const OS_BAS := ["pelvis", "thigh_l", "calf_l", "foot_l", "ball_l", "ball_leaf_l", "thigh_r", "calf_r", "foot_r", "ball_r", "ball_leaf_r"]

var corps: Node3D            # corps_joueur.gd (joueur, mains)
var sq: Skeleton3D
var _pistes := {}            # src -> {os: piste de rotation} ; « _bassin » : piste de position
var _os: Array[int] = []
var _buste := {}             # spine_01..03 (garde v2 : demi-poids)
var _bas := {}               # os -> true (bassin et jambes)
var _i_bassin := -1
var _clip := ""              # clip FPS suivi (geste « entrant », synchronisé sur les bras)
var _src := ""
var _t_src := 0.0            # s dans la capture (temps AFFICHÉ du geste entrant, lissé)
var _cible_prec := -1.0      # temps de capture visé par le clip FPS à l'image précédente
var _vitesse := 0.0          # vitesse lissée du temps visé (s de capture par s)
var _poids_lin := 0.0        # 0 -> 1 linéaire ; _poids en est la courbe douce
var _poids := 0.0            # 0 : locomotion seule, 1 : geste
var _sor := {}               # geste quitté qui finit : {src, t, taux, fin, j} ou {pose, bassin} (pose figée, cas rare)
var _b := 1.0                # fondu geste quitté -> geste entrant (0 -> 1, courbe douce)
var _t_b := 0.0
var _derniere := {}          # os -> Quaternion (dernière pose affichée du geste)
var _bassin_dernier := Vector3.ZERO
var _poids_jambes := 1.0
var _actif_clip := false     # un geste entrant (clip FPS) est suivi
var _j := -1                 # entrée du journal du geste entrant
var _t_debut := 0.0          # temps de capture où le geste entrant a commencé (il peut partir après son image de début)
## Journal des gestes (mesures, outils/film_coups_tps_propres.gd) : {clip, src, debut, image (la plus loin montrée à plus de 50 %
## du poids)}, en images de capture ; 256 derniers.
var journal: Array[Dictionary] = []
var _force := ""             # captures : --tps-clip=src:image
var ik_gauche := true
## Bras gauche quand la main gauche tient la torche (ou un sort) : part de la capture gardée (les captures balancent le bras
## du bouclier : la torche battait l'air). 1 = capture entière. La pose de la main gauche elle-même (torche, sorts) reste à
## corps_joueur / branche tps/mains_sorts : ce réglage ne fait que ne pas la déranger.
var poids_bras_gauche_occupe := 0.0
var _gauche := {}            # os du bras gauche (clavicule -> doigts)
var prise_corps := Transform3D()   # corps_joueur.PRISE (prise de l'épée dans hand_r)

static func equiper(corps_joueur: Node3D, squelette: Skeleton3D) -> CorpsCoupsTps:
	var m := CorpsCoupsTps.new()
	m.name = "CorpsCoupsTps"
	m.corps = corps_joueur
	squelette.add_child(m)
	# avant les pieds au sol (et leur IK) : les pieds se reposent sur le sol par-dessus le geste
	var premier := squelette.get_child_count() - 1
	for c in squelette.get_children():
		if c is SkeletonModifier3D and c != m:
			premier = mini(premier, c.get_index())
	squelette.move_child(m, premier)
	m._installer(squelette)
	return m

func _installer(squelette: Skeleton3D) -> void:
	sq = squelette
	_i_bassin = sq.find_bone("pelvis")
	prise_corps = (load("res://scripts/corps_joueur.gd") as GDScript).get_script_constant_map()["PRISE"]
	if sq.has_meta("prise_r"):   # joueur_base : prise mesurée sur le poing du modèle
		prise_corps = sq.get_meta("prise_r")
	for i in sq.get_bone_count():
		if sq.get_bone_parent(i) >= 0:
			_os.append(i)
		if sq.get_bone_name(i) in OS_BAS:
			_bas[i] = true
		if sq.get_bone_name(i) in ["spine_01", "spine_02", "spine_03"]:
			_buste[i] = true
	var ic := sq.find_bone("clavicle_l")
	for i in sq.get_bone_count():
		var k := i
		while k >= 0 and k != ic:
			k = sq.get_bone_parent(k)
		if ic >= 0 and k == ic:
			_gauche[i] = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tps-clip="):
			_force = a.substr(11)

## Pistes d'une capture (indices par os), calculées une fois.
func _pistes_de(src: String) -> Dictionary:
	if _pistes.has(src):
		return _pistes[src]
	var p := {}
	var a := BIBLIOTHEQUE.get_animation(src)
	if a != null:
		for k in a.get_track_count():
			var os_nom := String(a.track_get_path(k)).get_slice(":", 1)
			var o := sq.find_bone(os_nom)
			if o < 0:
				continue
			if a.track_get_type(k) == Animation.TYPE_ROTATION_3D:
				p[o] = k
			elif a.track_get_type(k) == Animation.TYPE_POSITION_3D and o == _i_bassin:
				p["_bassin"] = k
	_pistes[src] = p
	return p

static func existe(clip: String) -> bool:
	return CLIPS.has(clip)

## Le corps est piloté par un geste de combat (corps_joueur ne joue alors ni son ancien coup ni sa pose armée / garde).
func pilote() -> bool:
	return _force != "" or _clip_courant() != "" or (not _sor.is_empty() and _poids > 0.3)

## Part du geste dans la pose (0 : locomotion seule, 1 : capture entière) : CorpsMainsTps y règle ses couches de bras et son IK.
func poids_geste() -> float:
	return _poids

## Clip FPS en cours s'il a sa capture (nom réel), sinon "" (repos, course : la locomotion du corps).
func _clip_courant() -> String:
	var mains: Node3D = corps.mains if corps != null else null
	if mains == null or mains.anim == null or mains.anim.clip == "" or corps.joueur.mort:
		return ""
	var reel: String = mains.anim.reel(mains.anim.clip)
	if not CLIPS.has(reel):
		return ""
	if (reel in ["garde", "parade", "encaisse"] or reel.begins_with("g1_") or reel.begins_with("gl_") or reel.begins_with("g2_") or reel.begins_with("gg_")) \
			and bool(mains.call("garde_bouclier")):
		return ""   # au bouclier, l'épée reste au repos (GestesBouclier pare de la main gauche)
	return reel

## Temps de la capture (s) pour le clip FPS `clip` à son temps `t` : marqueurs FPS -> images de la capture, par morceaux.
static func temps_capture(spec: Dictionary, m: Dictionary, t: float, longueur: float) -> float:
	var im: Array = spec["im"]
	var fps := 30.0
	if spec.get("tenue", false) or im.size() == 2:
		var a := float(im[0])
		var b := float(im[1])
		if spec.get("tenue", false):
			return a / fps
		var fin := float(m.get("fin", longueur))
		return (a + (b - a) * clampf(t / maxf(fin, 1e-3), 0.0, 1.0)) / fps
	var cles: Array[float] = [0.0]
	if spec.has("marq"):
		for n: String in spec["marq"]:
			cles.append(float(m.get(n, longueur)))
	elif im.size() == 3:
		cles.append(float(m.get("arme", longueur * 0.5)))
		cles.append(float(m.get("fin", longueur)))
	else:
		for n in ["arme", "frappe", "fin_frappe", "fin"]:
			cles.append(float(m.get(n, longueur)))
	for i in range(1, cles.size()):
		cles[i] = maxf(cles[i], cles[i - 1])
	if t <= cles[0]:
		return float(im[0]) / fps
	for i in range(1, cles.size()):
		if t <= cles[i]:
			var u := (t - cles[i - 1]) / maxf(cles[i] - cles[i - 1], 1e-4)
			return lerpf(float(im[i - 1]), float(im[i]), u) / fps
	return float(im[im.size() - 1]) / fps

static func _douce(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * x * (x * (x * 6.0 - 15.0) + 10.0)

## Fin (s de capture) d'un geste quitté : sa « retour » (garde retrouvée) si CLIPS en donne une, sinon sa dernière image.
static func _fin_geste(spec: Dictionary) -> float:
	var im: Array = spec["im"]
	return float(spec.get("retour", im[im.size() - 1])) / 30.0

## Avancée du geste entrant de son départ vers sa FRAPPE (0 -> 1) : les fondus sont finis au plus tard quand la lame part, la
## frappe se lit entière (finir à l'armé, souvent 3-4 images après un départ en cours de clip, donnait des embardées de 50°/image).
## 0 pour les gestes sans frappe (tenues, défense à deux images).
func _phase_armee(im: Array) -> float:
	if im.size() <= 2:
		return 0.0
	var a := maxf(float(im[2] if im.size() > 3 else im[1]), _t_debut * 30.0 + 2.0)
	return clampf(inverse_lerp(_t_debut * 30.0, a, _t_src * 30.0), 0.0, 1.0)

func _noter(j: int, t: float, w: float) -> void:
	if j >= 0 and j < journal.size() and w >= 0.5:
		journal[j]["image"] = maxf(float(journal[j]["image"]), t * 30.0)

## Le geste entrant (s'il y en a un) devient le geste quitté : il continue jusqu'à sa fin. Si un fondu était encore en cours entre
## deux gestes, la pose affichée est figée et sert de départ (cas rare : trois gestes en moins de FONDU_COUP).
func _quitter() -> void:
	if not _actif_clip or _clip == "":
		return
	if not _sor.is_empty() and _b < 0.999:
		_sor = {"pose": _derniere.duplicate(), "bassin": _bassin_dernier}
	else:
		_sor = {"src": _src, "t": _t_src, "taux": maxf(_vitesse, 0.3), "fin": maxf(_fin_geste(spec_capture(_clip)), _t_src), "j": _j}
	_actif_clip = false
	_clip = ""

func _process(dt: float) -> void:
	if corps == null or corps.mains == null:
		return
	var mains: Node3D = corps.mains
	var joueur: CharacterBody3D = corps.joueur
	if joueur.mort:
		_poids = 0.0
		_poids_lin = 0.0
		_actif_clip = false
		_clip = ""
		_sor = {}
		influence = 0.0
		return
	influence = 1.0
	if _force != "":
		var d := _force.split(":")
		_src = d[0]
		_t_src = float(d[1]) / 30.0 if d.size() > 1 else 0.0
		_poids = 1.0
		_poids_lin = 1.0
		_b = 1.0
		_sor = {}
		_poids_jambes = 1.0
		_actif_clip = true
		return
	var anim: AnimateurBras = mains.anim
	var clip := _clip_courant()
	if clip != "":
		var sp: Dictionary = CorpsCoupsTps.spec_capture(clip)
		var cible := temps_capture(sp, anim.marqueurs(anim.clip), anim.t, anim.longueur(anim.clip))
		# nouveau geste (autre clip, ou le même relancé : son temps repart en arrière)
		if clip != _clip or cible < _cible_prec - 0.1:
			var depuis_geste := _poids_lin > 0.01 and (_actif_clip or not _sor.is_empty())
			_quitter()
			if not depuis_geste:
				_sor = {}
			_b = 0.0 if not _sor.is_empty() else 1.0
			_t_b = 0.0
			_clip = clip
			_src = String(sp["src"])
			_t_src = cible
			_t_debut = cible
			_vitesse = 0.0
			_cible_prec = cible
			_actif_clip = true
			journal.append({"clip": clip, "src": _src, "debut": cible * 30.0, "image": cible * 30.0})
			if journal.size() > 256:
				journal.pop_front()
			_j = journal.size() - 1
		else:
			# poursuite lissée du temps visé : la vitesse de la capture varie en douceur, l'écart est rattrapé (frappe à l'heure)
			var mesure := clampf((cible - _cible_prec) / maxf(dt, 1e-4), 0.0, 6.0)
			_vitesse = lerpf(_vitesse, mesure, 1.0 - exp(-dt / SUIVI_LISSAGE))
			var taux := maxf(0.0, _vitesse + SUIVI_GAIN * (cible - _t_src))
			_t_src = minf(_t_src + taux * dt, maxf(cible, _t_src) + 1.0 / 30.0)
			_cible_prec = cible
		var im_e: Array = sp["im"]
		var ph := _phase_armee(im_e)
		# deux mains : entrée brève (pendant un fondu, la main gauche est entre la tenue de CorpsMainsTps et la poignée de la capture)
		var f_ent := FONDU_GARDE if (gardes_v2 and est_garde(_clip)) else (FONDU_DEUX_MAINS if _deux_mains() else FONDU)
		_poids_lin = minf(1.0, maxf(_poids_lin + dt / f_ent, ph))
	else:
		_quitter()
	# geste quitté : il finit son suivi et son retour à sa vitesse naturelle
	if not _sor.is_empty() and _sor.has("src"):
		_sor["taux"] = move_toward(float(_sor["taux"]), SUIVI_NATUREL, dt * 4.0)
		_sor["t"] = minf(float(_sor["t"]) + float(_sor["taux"]) * dt, float(_sor["fin"]))
	if _actif_clip:
		if not _sor.is_empty():
			# fondu en courbe douce ; il est fini au plus tard à la frappe du nouveau geste (la frappe se lit entière)
			_t_b += dt
			_b = _douce(maxf(_t_b / FONDU_COUP, _phase_armee(spec_capture(_clip)["im"])))
			if _b >= 0.999:
				_b = 1.0
				_sor = {}
	else:
		# plus de geste suivi : on rend la main à la locomotion quand le geste quitté a (presque) fini son retour
		var reste := 0.0
		if not _sor.is_empty() and _sor.has("src"):
			reste = (float(_sor["fin"]) - float(_sor["t"])) / SUIVI_NATUREL
		if reste <= FONDU_SORTIE * 0.5:
			_poids_lin = maxf(0.0, _poids_lin - dt / FONDU_SORTIE)
		if _poids_lin <= 0.0:
			_sor = {}
	_poids = _douce(_poids_lin)
	_noter(_j, _t_src, _poids * _b if _actif_clip else 0.0)
	if not _sor.is_empty() and _sor.has("src"):
		_noter(int(_sor["j"]), float(_sor["t"]), _poids * ((1.0 - _b) if _actif_clip else 1.0))
	# jambes : à l'arrêt elles suivent la capture, en marche elles gardent la locomotion
	var v := Vector2(joueur.velocity.x, joueur.velocity.z).length()
	var but_jambes := 1.0 - smoothstep(0.4, 1.4, v) if joueur.is_on_floor() else 0.0
	if gardes_v2 and _actif_clip and est_garde(_clip):
		but_jambes = 0.0   # garde v2 : la capture « great sword » est campée bas ; les jambes gardent la locomotion (buste droit)
	_poids_jambes = move_toward(_poids_jambes, but_jambes, dt * 4.0)

## Rotation de l'os `i` dans le geste entrant / quitté (null si la capture n'a pas cet os).
func _rot(src: String, t: float, i: int) -> Variant:
	var a := BIBLIOTHEQUE.get_animation(src)
	var p := _pistes_de(src)
	if a == null or not p.has(i):
		return null
	return a.rotation_track_interpolate(p[i], clampf(t, 0.0, a.length))

func _bassin_de(src: String, t: float) -> Variant:
	var a := BIBLIOTHEQUE.get_animation(src)
	var p := _pistes_de(src)
	if a == null or not p.has("_bassin"):
		return null
	return a.position_track_interpolate(p["_bassin"], clampf(t, 0.0, a.length))

func _process_modification() -> void:
	if sq == null or (_poids <= 0.0 and not _actif_clip):
		return
	var _gauche_occupee: bool = not _deux_mains() and (_main_gauche_occupee() or (gardes_v2 and _actif_clip and est_garde(_clip)))
	# garde v2, arme à une main : la capture tient l'arme à DEUX mains ; le bras gauche garde sa couche (CorpsMainsTps), et le buste
	# ne prend que la moitié de la flexion de la capture (pas de dos voûté)
	var buste_garde := 0.5 if (gardes_v2 and _actif_clip and est_garde(_clip)) else 1.0
	var ent := _actif_clip and _src != ""
	var sor := not _sor.is_empty()
	var sor_src: String = _sor.get("src", "")
	var sor_t := float(_sor.get("t", 0.0))
	var sor_pose: Dictionary = _sor.get("pose", {})
	var b := _b if ent else 0.0
	for i in _os:
		var sous := sq.get_bone_pose_rotation(i)   # locomotion (AnimationPlayer du corps)
		var ge = _rot(_src, _t_src, i) if ent else null
		var gs = null
		if sor:
			gs = _rot(sor_src, sor_t, i) if sor_src != "" else sor_pose.get(i)
		var geste: Quaternion
		if ge != null and gs != null and b < 1.0:
			geste = (gs as Quaternion).slerp(ge, b)
		elif ge != null:
			geste = ge
		elif gs != null:
			geste = gs
		elif _derniere.has(i):
			geste = _derniere[i]
		else:
			continue
		_derniere[i] = geste
		var w := _poids * (_poids_jambes if _bas.has(i) else 1.0)
		if buste_garde < 1.0 and _buste.has(i):
			w *= buste_garde
		if _gauche_occupee and _gauche.has(i):
			w *= poids_bras_gauche_occupe
		sq.set_bone_pose_rotation(i, sous.slerp(geste, w))
	_poignet_garde()
	# bassin : hauteur et décalage de la capture (à l'arrêt seulement)
	var sous_b := sq.get_bone_pose_position(_i_bassin)
	var be = _bassin_de(_src, _t_src) if ent else null
	var bs = null
	if sor:
		bs = _bassin_de(sor_src, sor_t) if sor_src != "" else _sor.get("bassin")
	var geste_b := _bassin_dernier
	if be != null and bs != null and b < 1.0:
		geste_b = (bs as Vector3).lerp(be, b)
	elif be != null:
		geste_b = be
	elif bs != null:
		geste_b = bs
	_bassin_dernier = geste_b
	sq.set_bone_pose_position(_i_bassin, sous_b.lerp(geste_b, _poids * _poids_jambes))
	if ik_gauche and _deux_mains():
		# poids plein dès que le geste se voit : avec deux IK à demi-poids (la nôtre, celle de CorpsMainsTps à 1 - poids), la main
		# gauche restait à mi-chemin de la poignée pendant les fondus
		_main_gauche_sur_poignee(_poids)
	_mesurer()

## GARDES (combat/gardes_toutes_armes) : pendant les clips de défense g1_* / gl_* / g2_*, le poignet droit est verrouillé près du
## neutre (POIGNET_GARDE_MAX autour de l'axe de l'avant-bras, torsion conservée) : même butée que le poignet verrouillé des gardes
## de la 1re personne (gestes_gardes.py) ; la capture « great sword blocking (2) » cassait le poignet de 49° (35° après la butée
## générale de 38° de coups_tps_retarget.gd). L'arme suit alors l'avant-bras de la capture (de biais, 40-55° de la verticale).
## Aucune pose écrite : une butée sur la rotation capturée, en fondu (entrée / sortie de garde).
const POIGNET_GARDE_MAX := 12.0
var _garde_w := 0.0
var _derniere_garde := false

static func est_garde(clip: String) -> bool:
	return clip.begins_with("g1_") or clip.begins_with("gl_") or clip.begins_with("g2_") or clip.begins_with("gg_")

func _poignet_garde() -> void:
	# garde quittée (fondu de sortie vers la locomotion, aucun geste entrant) : la butée reste, et s'efface avec le poids du geste
	if _actif_clip and _clip != "":
		_derniere_garde = est_garde(_clip)
	var voulu := 1.0 if (_derniere_garde and gardes_v2) else 0.0
	# entrée rapide, 0,12 s (le fondu vient aussi du poids du geste, _poids : plus lente, la parade levée depuis le repos passait vers une lame
	# verticale avant que la surcouche n'arrive) ; sortie en douceur
	var dt := maxf(get_process_delta_time(), 1.0 / 120.0)
	_garde_w = move_toward(_garde_w, voulu, dt * 8.0) if voulu > _garde_w else lerpf(_garde_w, voulu, 1.0 - exp(-14.0 * dt))
	var w := _garde_w * _poids
	if w < 0.01:
		_main_prec_ok = false
		_delta_ok = false
		return
	var im := sq.find_bone("hand_r")
	if im < 0:
		return
	_borne_poignet(im, w)
	_lisser_poignet(im)
	# biais plein dès 15 % du fondu de la capture (passe 3 : l'arme part par le côté, plus devant le visage) : sinon, pendant la montée en garde, le bras capturé lève déjà l'arme quand la
	# surcouche n'est encore qu'à moitié : la lame passait par la verticale au-dessus de la tête (relecture du 2026-11-26)
	_biais_garde(clampf(_garde_w / 0.5, 0.0, 1.0) * clampf(_poids / 0.15, 0.0, 1.0))

## Poignet (rotation de hand_r dans le repère de l'avant-bras) limité à POIGNET_VITESSE_MAX° par image pendant les gardes : à
## l'entrée d'une garde à deux mains, le fondu de la capture faisait claquer le poignet de 14-16° en une image.
const POIGNET_VITESSE_MAX := 7.0
var _main_prec := Quaternion()
var _main_prec_ok := false

func _lisser_poignet(im: int) -> void:
	var q := sq.get_bone_pose_rotation(im)
	if _main_prec_ok:
		var a := rad_to_deg(_main_prec.angle_to(q))
		if a > POIGNET_VITESSE_MAX:
			q = _main_prec.slerp(q, POIGNET_VITESSE_MAX / a).normalized()
			sq.set_bone_pose_rotation(im, q)
	_main_prec = q
	_main_prec_ok = true

func _borne_poignet(im: int, w: float) -> void:
	var repos := sq.get_bone_rest(im).basis.get_rotation_quaternion()
	var q := sq.get_bone_pose_rotation(im)
	var rel := repos.inverse() * q
	var v := rel * Vector3.UP
	var ang := rad_to_deg(Vector3.UP.angle_to(v))
	if ang <= POIGNET_GARDE_MAX:
		return
	var balance := Quaternion(Vector3.UP, v)
	var torsion := balance.inverse() * rel
	var borne := (repos * Quaternion.IDENTITY.slerp(balance, POIGNET_GARDE_MAX / ang) * torsion).normalized()
	sq.set_bone_pose_rotation(im, q.slerp(borne, w))

## Garde v2 : arme de BIAIS. Buste redressé, la capture tient l'arme presque verticale à côté de la tête ; comme le « cadrage » des
## gardes de la 1re personne, le bras droit ENTIER tourne rigidement autour de l'épaule (axe avant du joueur) pour coucher l'arme à
## BIAIS_GARDE° de la verticale, tête / pointe vers la droite du joueur (même côté qu'en 1re personne). Poignet et coude intacts.
const BIAIS_GARDE := 45.0
const BIAIS_VITESSE_MAX := 7.0
var _delta_prec := 0.0
var _delta_ok := false

func _biais_garde(w: float) -> void:
	var m := modele_arme()
	var iu := sq.find_bone("upperarm_r")
	var im := sq.find_bone("hand_r")
	if m == null or iu < 0 or im < 0:
		return
	var inv := sq.global_transform.basis.orthonormalized().inverse()
	var j: Node3D = corps.joueur
	var avant := (inv * -j.global_basis.z).normalized()
	var droite := (inv * j.global_basis.x).normalized()
	var haut := (inv * Vector3.UP).normalized()
	var pm := PiedsAuSol.pose_globale(sq, im)
	var lame := (pm.basis.orthonormalized() * _prise_arme().basis.y).normalized()
	var a := atan2(lame.dot(droite), lame.dot(haut))   # angle signé dans le plan frontal (+ : pointe à droite)
	var delta := clampf(deg_to_rad(BIAIS_GARDE) - a, deg_to_rad(-70.0), deg_to_rad(70.0)) * w
	# correction lissée : au plus BIAIS_VITESSE_MAX° de plus ou de moins par image (parade levée depuis le repos : pas de saut)
	if _delta_ok:
		delta = _delta_prec + clampf(delta - _delta_prec, -deg_to_rad(BIAIS_VITESSE_MAX), deg_to_rad(BIAIS_VITESSE_MAX))
	_delta_prec = delta
	_delta_ok = true
	# rotation d'axe -avant (+ = vers la droite vu de derrière) autour de l'épaule, appliquée à la pose globale du bras
	var R := Basis(avant, delta)
	var pu := PiedsAuSol.pose_globale(sq, iu)
	var parent := PiedsAuSol.pose_globale(sq, sq.get_bone_parent(iu))
	var nb := R * pu.basis
	sq.set_bone_pose_rotation(iu, (parent.basis.orthonormalized().inverse() * nb.orthonormalized()).get_rotation_quaternion())
	var lame2 := (PiedsAuSol.pose_globale(sq, im).basis.orthonormalized() * _prise_arme().basis.y).normalized()
	biais_deg = rad_to_deg(atan2(lame2.dot(droite), lame2.dot(haut)))

var biais_deg := 0.0   # angle signé de l'arme dans le plan frontal après _biais_garde (+ : pointe à droite du joueur)

## Mesures de la pose FINALE (tests, outils) : hors du modificateur, Skeleton3D rend la pose d'avant les modificateurs.
var poignet_deg := 0.0       # écart de la main droite à l'axe de l'avant-bras (degrés)
var ecart_gauche := -1.0     # deux mains : centre du poing gauche -> poignée sous la droite (m) ; -1 sinon

func _mesurer() -> void:
	var im := sq.find_bone("hand_r")
	var rel := sq.get_bone_rest(im).basis.get_rotation_quaternion().inverse() * sq.get_bone_pose_rotation(im)
	poignet_deg = rad_to_deg(Vector3.UP.angle_to(rel * Vector3.UP))
	ecart_gauche = -1.0
	if _deux_mains():
		var md := PiedsAuSol.pose_globale(sq, im)
		var mg := PiedsAuSol.pose_globale(sq, sq.find_bone("hand_l"))
		var pr := _prise_arme()
		var axe := (md.basis * pr.basis.y).normalized()
		var but := md * pr.origin - axe * ecart_mains_effectif()
		var pl := _poing_gauche_local()
		ecart_gauche = (mg * pl).distance_to(but)

# --- arme tenue ---------------------------------------------------------------------------------------------------

func _deux_mains() -> bool:
	var m: Node3D = corps.mains
	return m != null and m.arme != null and m.arme.deux_mains

## Point de la main gauche (repère de hand_l) posé sur la poignée à deux mains : prise de la torche (corps_joueur.pivot_torche),
## comme l'IK de repos de CorpsMainsTps ; à défaut, le centre du poing droit en miroir.
func _poing_gauche_local() -> Vector3:
	var pv = corps.get("pivot_torche")
	if pv is Node3D and is_instance_valid(pv):
		return (pv as Node3D).transform.origin
	var p := prise_corps * Vector3(0.0, PRISE_EPEE_CORPS, 0.0)
	p.x = -p.x
	return p

## Modèle de l'arme tenue par le corps : celui de CorpsMainsTps (seul propriétaire), ou null (main droite nue ou sort).
func modele_arme() -> Node3D:
	var mt = corps.get("mains_tps") if corps != null else null
	var m: Node3D = mt.arme_tenue() if mt != null else null
	return m if is_instance_valid(m) else null

## La main gauche tient autre chose que l'arme (torche, sort, bouclier) : le bras gauche reste à CorpsMainsTps.
func _main_gauche_occupee() -> bool:
	var mt = corps.get("mains_tps")
	if mt != null:
		return mt.categorie("gauche") in ["torche", "sort", "bouclier"]
	return bool(corps.mains.torche_sortie)

## Prise de l'arme dans le repère de hand_r : origine = centre du poing droit sur la poignée, Y = axe de la lame (vers la
## pointe). Lue sur le modèle de CorpsMainsTps (enfant d'une accroche hand_r : son transform est déjà dans ce repère).
func _prise_arme() -> Transform3D:
	var m := modele_arme()
	if m == null:
		return Transform3D(prise_corps.basis, prise_corps * Vector3(0.0, PRISE_EPEE_CORPS, 0.0))
	var milieu := float(corps.mains.get("_milieu_d"))
	return Transform3D(m.transform.basis.orthonormalized(), m.transform * Vector3(0.0, milieu, 0.0))

## Main gauche remontée le long de la poignée (m) quand le point visé est hors de portée ; écart minimal des centres des poings.
const ECART_MAINS_MIN := 0.095
var _glisse_g := 0.0

## Écart effectif main droite -> main gauche le long de la poignée (catalogue moins la remontée de la main gauche) : CorpsMainsTps
## (cible de son IK) et les mesures visent le même point.
func ecart_mains_effectif() -> float:
	var a = corps.mains.arme if corps != null and corps.mains != null else null
	return (float(a.ecart_mains) if a != null else 0.1) - _glisse_g * clampf(_poids, 0.0, 1.0)

## Deux mains : la main gauche est ramenée sur la poignée, sous la droite (IK analytique à deux os, coude vers le bas et
## l'extérieur). `w` : poids (0 : la capture seule).
func _main_gauche_sur_poignee(w: float) -> void:
	if w <= 0.0 or modele_arme() == null:
		_glisse_g = 0.0
		return
	var m: Node3D = corps.mains
	var ecart: float = m.arme.ecart_mains
	var i_bras := sq.find_bone("upperarm_l")
	var i_avant := sq.find_bone("lowerarm_l")
	var i_main := sq.find_bone("hand_l")
	var i_main_d := sq.find_bone("hand_r")
	if i_bras < 0 or i_avant < 0 or i_main < 0:
		return
	var g_main_d := PiedsAuSol.pose_globale(sq, i_main_d)
	var prise := prise_corps
	# poignée : axe de la lame (Y du modèle tenu par CorpsMainsTps) ; la main gauche se place `ecart` m plus bas que la droite
	var pa := _prise_arme()
	var axe := (g_main_d.basis * pa.basis.y).normalized()
	var but_pos := g_main_d * pa.origin - axe * ecart
	var g_bras := PiedsAuSol.pose_globale(sq, i_bras)
	var g_avant := PiedsAuSol.pose_globale(sq, i_avant)
	var g_main := PiedsAuSol.pose_globale(sq, i_main)
	var la := g_bras.origin.distance_to(g_avant.origin)
	var lb := g_avant.origin.distance_to(g_main.origin)
	# point de la main qui doit tomber sur la poignée : celui de l'IK de CorpsMainsTps (prise de la torche, pivot_torche), pour que
	# les deux IK (coup / repos) posent la main au même endroit
	var poing_local := _poing_gauche_local()
	# garde du grand marteau (défaut C de l'exe 8 : poignet gauche plié à 32°) : IK de la main gauche SUR LE MANCHE — le poing
	# serre le manche (axe de prise de la main = axe du manche, même prise que la tenue de repos de CorpsMainsTps), il peut seulement
	# rouler autour du manche ; ce roulis et la rotation du coude autour de l'axe épaule -> main sont choisis ensemble pour que
	# l'avant-bras prolonge la main (poignet dans les butées) ; aucune rotation de poignet écrite
	var wg := _poids_garde_gauche()
	var b_main := g_main.basis
	if wg > 0.0:
		b_main = _main_sur_manche(g_main, g_bras.origin, la, lb, g_avant.origin, poing_local, but_pos, axe, wg)
	var poing_monde := Transform3D(b_main, g_main.origin) * poing_local
	# hors de portée du bras gauche (claymore : écart des poings 0,11 -> 0,20 m depuis les gardes passe 3, réglé pour la 1re
	# personne) : la main gauche REMONTE la poignée vers la droite au lieu de la lâcher (14 cm de vide dans les coups capturés,
	# régression de l'exe 10) ; elle redescend en douceur quand la capture le permet
	var off := poing_monde - g_main.origin
	var p0 := but_pos - off - g_bras.origin
	var portee := (la + lb) * 0.985
	var glisse := 0.0
	if p0.length() > portee:
		var bq := p0.dot(axe)
		var disc := bq * bq - (p0.length_squared() - portee * portee)
		glisse = (-bq - sqrt(disc)) if disc >= 0.0 else -bq
	var glisse_max := maxf(0.0, ecart - ECART_MAINS_MIN)
	glisse = clampf(glisse, 0.0, glisse_max)
	_glisse_g = glisse if glisse > _glisse_g else lerpf(_glisse_g, glisse, 1.0 - exp(-8.0 * maxf(get_process_delta_time(), 1.0 / 120.0)))
	_glisse_g = minf(_glisse_g, glisse_max)
	but_pos += axe * _glisse_g
	var cible := g_main.origin + (but_pos - poing_monde)
	cible = g_main.origin.lerp(cible, w)
	var epaule := g_bras.origin
	var d := clampf(epaule.distance_to(cible), 0.05, (la + lb) * 0.999)
	var dir := (cible - epaule).normalized()
	# pôle : coude actuel (celui de la capture), poussé vers le bas
	var pole := g_avant.origin + Vector3(0, -0.1, 0)
	var cos_a := clampf((la * la + d * d - lb * lb) / (2.0 * la * d), -1.0, 1.0)
	var perp := (pole - epaule) - dir * (pole - epaule).dot(dir)
	if perp.length() < 1e-4:
		perp = Vector3(0, -1, 0)
	perp = perp.normalized()
	var sin_a := sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	if wg > 0.0:
		perp = perp.rotated(dir, deg_to_rad(_pivot_g) * wg)
	var coude := epaule + dir * (la * cos_a) + perp * (la * sin_a)
	# rotation du bras : direction épaule -> coude ; avant-bras : coude -> cible
	var parent_bras := PiedsAuSol.pose_globale(sq, sq.get_bone_parent(i_bras))
	var r_bras := Quaternion((g_avant.origin - epaule).normalized(), (coude - epaule).normalized()) if (g_avant.origin - epaule).length() > 1e-4 else Quaternion.IDENTITY
	var nb := Basis(r_bras) * g_bras.basis
	sq.set_bone_pose_rotation(i_bras, (parent_bras.basis.inverse() * nb).get_rotation_quaternion())
	var g_bras2 := Transform3D(nb, epaule)
	var g_avant2 := g_bras2 * sq.get_bone_pose(i_avant)
	var r_av := Quaternion(((g_avant2 * sq.get_bone_pose(i_main)).origin - g_avant2.origin).normalized(), (cible - g_avant2.origin).normalized())
	var na := Basis(r_av) * g_avant2.basis
	sq.set_bone_pose_rotation(i_avant, (g_bras2.basis.inverse() * na).get_rotation_quaternion())
	# main : orientation monde de la capture conservée (les deux mains de la capture Great Sword serrent déjà la poignée) ; en garde
	# du grand marteau, le poing serré sur le manche (_main_sur_manche), poignet ramené dans les butées LIM_MX s'il en sortait encore
	if wg > 0.0:
		b_main = _borne_poignet_gauche(b_main, (cible - g_avant2.origin).normalized(), wg)
		if debug_gauche:
			var pv = corps.get("pivot_torche")
			var gy: Vector3 = (b_main * (pv as Node3D).transform.basis.y).normalized() if pv is Node3D else Vector3.UP
			print("DBG_G prise/manche %.0f deg (poing -> manche %.1f cm)" % [rad_to_deg(gy.angle_to(axe)), (Transform3D(b_main, cible) * poing_local).distance_to(but_pos) * 100.0])
	sq.set_bone_pose_rotation(i_main, (na.inverse() * b_main).get_rotation_quaternion())

# --- garde du grand marteau : main gauche sur le manche (défaut C, exe 8) --------------------------------------------------
## Cibles du poignet gauche (critère du brief : déviation <= 25°, flexion <= 60°) : l'IK vise sous ces valeurs, la butée finale les tient.
const GM_DEV_VISE := 14.0
const GM_FLEX_VISE := 40.0
const GM_DEV_MAX := 20.0
const GM_FLEX_MAX := 55.0
const GM_PIVOT_MAX := 70.0          # rotation max du coude autour de l'axe épaule -> main (°)
const GM_PIVOT_VITESSE := 4.0       # °/image
const GM_ROULIS_MAX := 96.0         # roulis max du poing autour du manche (°)
static var ik_gauche_garde_ancien := "--ik-gauche-garde-ancien" in OS.get_cmdline_user_args()
var _pivot_g := 0.0
var _roulis_g := 0.0
var _pivot_g_ok := false
static var debug_gauche := "--debug-gauche" in OS.get_cmdline_user_args()
var _main_loc := {}                 # axes de la main gauche dans le repère de hand_l : « h » (poignet -> jointures), « x » (auriculaire -> index)

func _poids_garde_gauche() -> float:
	if ik_gauche_garde_ancien or not _derniere_garde or corps.mains.arme == null or corps.mains.arme.profil != "grand_marteau":
		_pivot_g_ok = false
		return 0.0
	return clampf(_garde_w, 0.0, 1.0)

func _axes_main_gauche() -> Dictionary:
	if _main_loc.is_empty():
		var ih := sq.find_bone("hand_l")
		var ii := sq.find_bone("index_01_l")
		var ip := sq.find_bone("pinky_01_l")
		var r := sq.get_bone_global_rest(ih)
		if ii < 0 or ip < 0:
			_main_loc = {"h": Vector3.UP, "x": Vector3.RIGHT}
		else:
			var a := r.affine_inverse() * sq.get_bone_global_rest(ii).origin
			var b := r.affine_inverse() * sq.get_bone_global_rest(ip).origin
			_main_loc = {"h": ((a + b) * 0.5).normalized(), "x": a - b}
	return _main_loc

## [flexion, déviation] (°) du poignet gauche pour la main `b` et l'avant-bras `f` (même calcul que les tests de gardes).
func _poignet_gauche_de(b: Basis, f: Vector3) -> Vector2:
	var ax := _axes_main_gauche()
	var h := (b * (ax["h"] as Vector3)).normalized()
	var x := b * (ax["x"] as Vector3)
	var e2 := (x - f * x.dot(f)).normalized()
	var e3 := e2.cross(f)
	return Vector2(rad_to_deg(atan2(h.dot(e3), h.dot(f))), rad_to_deg(atan2(h.dot(e2), h.dot(f))))

## Main gauche serrée sur le manche : orientation de la capture dont l'axe de prise (pivot_torche, comme la tenue de CorpsMainsTps)
## est amené sur l'axe du manche, puis roulée autour du manche (angle _roulis_g) ; _pivot_g = rotation du coude autour de l'axe
## épaule -> main. Les deux sont cherchés ensemble (coût : dépassement des cibles du poignet + écart à la capture ; coude jamais
## au-dessus de l'épaule), puis lissés (GM_PIVOT_VITESSE °/image). Renvoie l'orientation de la main (repère du squelette).
func _main_sur_manche(g_main: Transform3D, epaule: Vector3, la: float, lb: float, coude0: Vector3, poing_local: Vector3, but_pos: Vector3, axe: Vector3, wg: float) -> Basis:
	var t0 := Time.get_ticks_usec()
	var pv = corps.get("pivot_torche")
	var gy_loc: Vector3 = (pv as Node3D).transform.basis.y.normalized() if pv is Node3D else Vector3.UP
	var b_cap := g_main.basis.orthonormalized()
	var gy := b_cap * gy_loc
	var cible_axe := axe if gy.dot(axe) >= 0.0 else -axe   # le poing garde son sens sur le manche
	var b0 := Basis(Quaternion(gy, cible_axe)) * b_cap
	var haut := (sq.global_transform.basis.orthonormalized().inverse() * Vector3.UP).normalized()
	var meilleur := Vector2.ZERO
	var cout_min := INF
	# première image : recherche sur toute la plage ; ensuite autour de la solution précédente seulement (elle ne bouge que de
	# GM_PIVOT_VITESSE °/image) : ~100 essais au lieu de ~950 (coût mesuré 2 ms -> ~0,2 ms par image)
	var r_min := -GM_ROULIS_MAX
	var r_max := GM_ROULIS_MAX
	var p_min := -GM_PIVOT_MAX
	var p_max := GM_PIVOT_MAX
	var pas_r := 6.0
	var pas_p := 5.0
	if _pivot_g_ok:
		r_min = maxf(-GM_ROULIS_MAX, _roulis_g - 12.0)
		r_max = minf(GM_ROULIS_MAX, _roulis_g + 12.0)
		p_min = maxf(-GM_PIVOT_MAX, _pivot_g - 15.0)
		p_max = minf(GM_PIVOT_MAX, _pivot_g + 15.0)
		pas_r = 3.0
		pas_p = 3.0
	var r := r_min
	while r <= r_max + 1e-3:
		var b := Basis(cible_axe, deg_to_rad(r)) * b0
		var cible := but_pos - b * poing_local
		var dd := clampf(epaule.distance_to(cible), 0.05, (la + lb) * 0.999)
		var dir := (cible - epaule).normalized()
		var cos_a := clampf((la * la + dd * dd - lb * lb) / (2.0 * la * dd), -1.0, 1.0)
		var sin_a := sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
		var pole := coude0 + Vector3(0, -0.1, 0)
		var perp := (pole - epaule) - dir * (pole - epaule).dot(dir)
		perp = perp.normalized() if perp.length() > 1e-4 else Vector3(0, -1, 0)
		var a := p_min
		while a <= p_max + 1e-3:
			var c := epaule + dir * (la * cos_a) + perp.rotated(dir, deg_to_rad(a)) * (la * sin_a)
			var w := _poignet_gauche_de(b, (cible - c).normalized())
			var cout := pow(maxf(absf(w.y) - GM_DEV_VISE, 0.0), 2.0) + pow(maxf(absf(w.x) - GM_FLEX_VISE, 0.0), 2.0) + 0.01 * a * a + 0.01 * r * r
			cout += 40000.0 * maxf((c - epaule).dot(haut) + 0.05, 0.0)
			if cout < cout_min:
				cout_min = cout
				meilleur = Vector2(r, a)
			a += pas_p
		r += pas_r
	if _pivot_g_ok:
		meilleur.x = _roulis_g + clampf(meilleur.x - _roulis_g, -GM_PIVOT_VITESSE, GM_PIVOT_VITESSE)
		meilleur.y = _pivot_g + clampf(meilleur.y - _pivot_g, -GM_PIVOT_VITESSE, GM_PIVOT_VITESSE)
	_roulis_g = meilleur.x
	_pivot_g = meilleur.y
	_pivot_g_ok = true
	var bf := Basis(cible_axe, deg_to_rad(_roulis_g)) * b0
	if debug_gauche:
		print("DBG_G cout _main_sur_manche %d us" % (Time.get_ticks_usec() - t0))
	return Basis(b_cap.get_rotation_quaternion().slerp(bf.get_rotation_quaternion(), wg)).scaled(g_main.basis.get_scale())

## Butée LIM_MX du poignet gauche : si la main sort encore des butées après l'IK, elle est ramenée au bord (rotation minimale).
func _borne_poignet_gauche(b: Basis, f: Vector3, w: float) -> Basis:
	var ax := _axes_main_gauche()
	var b0 := b
	if debug_gauche:
		print("DBG_G pivot %.0f roulis %.0f poignet avant butee %s" % [_pivot_g, _roulis_g, _poignet_gauche_de(b, f)])
	# la rotation de la main change aussi son axe auriculaire -> index (donc le plan de la mesure) : quelques passes
	for _k in 4:
		var h := (b * (ax["h"] as Vector3)).normalized()
		if h.dot(f) < 0.1:
			break
		var p := _poignet_gauche_de(b, f)
		var fc := clampf(p.x, -GM_FLEX_MAX, GM_FLEX_MAX)
		var dc := clampf(p.y, -GM_DEV_MAX, GM_DEV_MAX)
		if absf(fc - p.x) < 0.2 and absf(dc - p.y) < 0.2:
			break
		var x := b * (ax["x"] as Vector3)
		var e2 := (x - f * x.dot(f)).normalized()
		var e3 := e2.cross(f)
		var h2 := (f + e2 * tan(deg_to_rad(dc)) + e3 * tan(deg_to_rad(fc))).normalized()
		b = Basis(Quaternion(h, h2)) * b
	return Basis(b0.get_rotation_quaternion().slerp(b.get_rotation_quaternion(), w)).scaled(b0.get_scale())
