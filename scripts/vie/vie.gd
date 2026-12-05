class_name Vie
extends Node
## Village vivant (lot vie_pnj, P1-P3). Frère de GardesVillage : branché par UNE ligne dans monde._villageois() (Vie.peupler(self)).
##   - UNE horloge à 2 Hz (pas de _process par PNJ) : lit cycle.heure, évalue l'emploi du temps de chaque civil (EmploiDuTemps), décide ;
##   - P1 planning : poste de travail le jour, soirée au feu / à la longue maison, il RENTRE chez lui (porte du bâtiment) et DORT
##     (caché, sans collision, process coupé : modèle des gardes) jusqu'au réveil ; heure sautée (captures, tests, sommeil) ou civil
##     hors de vue (> 90 m) : il se pose directement à sa place, sans marche ;
##   - P2 réactions : un loup / draugr / bandit hostile à moins de R_DANGER m, ou un combat à moins de R_DANGER m, fait fuir les civils
##     vers l'abri le plus proche (porte d'un bâtiment) ; ils en sortent DELAI_RETOUR s après la fin du danger. Petit bus d'événements
##     (signal `evenement`, types « danger » / « combat » / « alarme ») que GardesVillage écoute pour alerter les gardes ;
##   - P3 dialogue : replique_contextuelle() (data/vie/repliques.json) selon danger récent, soirée, retour d'abri ;
##   - LOD global des civils : complet < 22 m, allégé < 90 m, endormi (caché, gelé) au-delà (seuils de GardesVillage) ;
##   - sauvegarde minimale (`vie`) : l'emploi du temps recalcule tout depuis l'heure ; seul le compteur d'alarmes est gardé.
## Marchands et services (forgeron, Grima) : ouverts jusqu'à leur coucher tardif (22 h 20) ; la nuit ils dorment, mais s'approcher de leur
## porte (moins de R_FRAPPE m) fait répondre leur voix à travers le bois (réplique « porte »).

signal evenement(type: String, pos: Vector3, rayon: float, source: Node)

const DONNEES_REPLIQUES := "res://data/vie/repliques.json"
const PAS := 0.5                     # s : horloge (2 Hz)
const R_DANGER := 15.0               # m : un hostile ou un combat à moins de R_DANGER d'un civil le fait fuir
const R_SORTIE := 22.0               # m : tant qu'un danger rôde à moins de R_SORTIE de son abri, il y reste
const DELAI_RETOUR := 9.0            # s sans danger avant de sortir de l'abri
const ECART_SORTIE := 1.1            # s : au moins cet écart entre deux civils qui ressortent (file de sortie, bugs/pnj_popin)
static var _ancien_retour := OS.get_cmdline_user_args().has("--ancien-retour-abri")   # A/B : tous ressortent au même tick, comme avant
var _file_sortie := -1.0e9           # instant (horloge) de la dernière sortie d'abri prévue
const R_FRAPPE := 2.4                # m : distance de la porte où l'on « frappe » la nuit
const DELAI_FRAPPE := 25.0
const MEMOIRE_DANGER := 180.0        # s : un danger de moins de 3 min colore les dialogues
const MEMOIRE_RETOUR := 90.0
const SAUT_HEURE := 0.5              # h : un saut d'heure plus grand que ça (l'horloge naturelle fait 0,01 h par tick) = placement direct
const FEUX := {"nuit_debut": 18.5, "nuit_fin": 6.5}

var monde: Node3D
var joueur: CharacterBody3D
var village: Node3D
var civils: Array = []               # dictionnaires : n (nœud), id, f (fiche), mode, fuit, danger_t, porte (Vector3), abri (id bâtiment)
var alarmes := 0                     # nombre de fuites déclenchées (sauvegardé)
var dernier_danger := -1.0e9         # horloge (s) du dernier danger vu
var dernier_danger_pos := Vector3.ZERO
var _horloge := 0.0
var _acc := 0.0
var _heure_prec := -1.0
var _frappe_t := 0.0
var _portes := {}                    # id bâtiment -> {"pos": Vector3 devant la porte, "dir": Vector3 sortant}
var _repliques := {}
var _menaces_prec := {}              # instance_id -> true : danger déjà annoncé sur le bus
var _annonce_t := {}                 # instance_id d'un hostile -> horloge de sa dernière annonce « danger »
var _seuil_annonce := Bornes.SEUIL_MIN   # (lot M2) purge amortie des hostiles libérés (une entrée à vie par ennemi vu près d'un civil)
var tick_ms := 0.0                   # dernière durée d'un tick (perf)
var conversations: ConversationsVie  # lot vie/metiers : causeries entre deux PNJ proches (data/vie/conversations.json)
const _Graphe := preload("res://scripts/vie/graphe_village.gd")
var graphe: RefCounted                # lot corr V (NEW-V1) : points de passage du village (data/vie/graphe_village.json), null = ancien passage par la place

static func peupler(monde_: Node3D) -> Vie:
	if monde_.get("village") == null or OS.get_cmdline_user_args().has("--sans-vie"):
		return null
	var v := Vie.new()
	v.name = "Vie"
	v.monde = monde_
	v.joueur = monde_.joueur
	v.village = monde_.village
	monde_.add_child(v)
	v._enregistrer()
	v.evenement.connect(v._sur_evenement)          # lot sommeil : bruit / combat réveillent les dormeurs couchés
	var gv: Node = monde_.get_node_or_null("GardesVillage")
	if gv != null:
		v.evenement.connect(gv.sur_evenement)      # le bus alerte aussi les gardes
	return v

## Civils = tous les villageois.gd du groupe « villageois » (les gardes ont leur propre gestionnaire).
func _enregistrer() -> void:
	for id in (village.ids_interieurs() if village.has_method("ids_interieurs") else ["halle", "sigrun", "chasseurs", "grima", "forge"]):
		var ip: Interieur = village.interieur(id)
		if ip == null:
			continue
		var local := Vector3(ip.porte_locale.x, 0.0, ip.porte_locale.z + 1.3)
		var p := ip.to_global(local)
		p.y = float(monde.hauteur(p.x, p.z))
		# retours exe 5 (bâtiments ouverts) : devant une porte haute, une rampe de collision descend du seuil au relief ; le civil
		# réveillé est posé au niveau du seuil (il retombe sur la rampe), jamais dans la rampe (il passait sous le monde)
		p.y = maxf(p.y, ip.to_global(Vector3(0, ip.sol_y, 0)).y)
		var dir := (ip.global_transform.basis * Vector3(0, 0, 1))
		dir.y = 0.0
		_portes[id] = {"pos": p, "dir": dir.normalized()}
	for n in get_tree().get_nodes_in_group("villageois"):
		ajouter(n)
	if FileAccess.file_exists(DONNEES_REPLIQUES):
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(DONNEES_REPLIQUES))
		if j is Dictionary:
			_repliques = j
	conversations = ConversationsVie.new(self)
	var g: RefCounted = _Graphe.new()
	graphe = g if g.charger(monde) else null
	print("Vie : %d civils, %d portes" % [civils.size(), _portes.size()])

## Inscrit un civil (appelé aussi par monde._naissances_differees pour les villageois nés après le chargement).
func ajouter(n: Node) -> void:
	if n == null or n.is_in_group("gardes_village") or not n.has_method("rentrer"):
		return
	for c in civils:
		if c["n"] == n:
			return
	var d: Dictionary = n.donnees
	var id: String = d.get("id", "")
	n.vie = self
	civils.append({"n": n, "id": id, "f": EmploiDuTemps.fiche(id, String(d.get("type", ""))), "mode": "", "fuit": false,
		"danger_t": -1.0e9, "porte": Vector3.ZERO, "abri": "", "retour_t": -1.0e9})

func de_nuit() -> bool:
	var h := _heure()
	return h >= FEUX["nuit_debut"] or h < FEUX["nuit_fin"]

func _heure() -> float:
	var c: Node = monde.get("cycle") if monde != null else null
	return float(c.heure) if c != null else 12.0

func _process(dt: float) -> void:
	_horloge += dt
	if joueur == null or not is_instance_valid(joueur) or monde.get("_sous_terre_actif"):
		return   # sous terre, le monde gèle tout le groupe « villageois »
	_acc -= dt
	if _acc > 0.0:
		return
	_acc = PAS
	var t0 := Time.get_ticks_usec()
	tick()
	tick_ms = (Time.get_ticks_usec() - t0) / 1000.0

## Un tick de l'horloge (appelable à la main dans les tests).
func tick() -> void:
	var heure := _heure()
	var saut := _heure_prec < 0.0 or absf(angle_difference(_heure_prec / 24.0 * TAU, heure / 24.0 * TAU)) / TAU * 24.0 > SAUT_HEURE
	_heure_prec = heure
	var menaces := _menaces()
	var proches := _menaces_proches(menaces) if opti_menaces else menaces
	_annoncer(proches)
	var pj := joueur.global_position
	for c: Dictionary in civils:
		var n: Node3D = c["n"]
		if not is_instance_valid(n):
			continue
		# niveau de détail (les dormeurs cachés le sont déjà ; ceux qui sont au lit, cachés au-delà de quelques mètres)
		if not n.est_endormi():
			var d := ReseauMondeVivant.distance_joueurs(n.global_position, pj)   # le plus proche de TOUS les joueurs
			n.regler_lod(0 if d < GardesVillage.DIST_COMPLET else (1 if d < GardesVillage.DIST_ALLEGE else 2))
		elif n.has_method("au_lit") and n.au_lit():
			n.lod_lit(ReseauMondeVivant.distance_joueurs(n.global_position, pj))
		_evaluer(c, heure, menaces, saut, proches)
	_frapper(heure)
	if conversations != null:
		conversations.tick(_horloge, menaces)

# ======================================================================================================== danger (P2)
## Ennemis hostiles vivants (ni faune ni domestiques) : ceux qui combattent, ou qui sont assez près d'un civil pour l'inquiéter.
func _menaces() -> Array:
	var out: Array = []
	var actuels := {}
	for e: Node in get_tree().get_nodes_in_group("ennemis"):
		var n3 := e as Node3D
		if n3 == null or not n3.is_inside_tree() or e.is_in_group("faune") or e.is_in_group("gardes_village"):
			continue
		if e.has_method("vivant") and not e.vivant():
			continue
		out.append(n3)
		var combat: bool = e.has_method("en_combat") and e.en_combat()
		var id := e.get_instance_id()
		if combat and not _menaces_prec.has(id):
			emettre("combat", n3.global_position, R_DANGER, n3)
		actuels[id] = true
	_menaces_prec = actuels
	return out

## Opti cpu_scripts (2026-11-20) : le groupe « ennemis » compte tous les hostiles du monde (crypte, grotte, forêt : ~100) et chaque
## civil le parcourait jusqu'à 3 fois par tick (distances). Seuls ceux qui sont dans la boîte des civils (plan horizontal) élargie de
## R_ANNONCE (≥ R_DANGER) peuvent être à moins de R_DANGER / 25 m d'un civil : filtre EXACT pour _annoncer et _danger_proche.
## _fin_abri (distance à la porte de l'abri) et les causeries gardent la liste complète. `--sans-opti-vie-menaces` : avant.
const R_ANNONCE := 25.0
static var opti_menaces := not ("--sans-opti-vie-menaces" in OS.get_cmdline_user_args())

func _menaces_proches(menaces: Array) -> Array:
	if menaces.is_empty():
		return menaces
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	for c: Dictionary in civils:
		var n: Node3D = c["n"]
		if is_instance_valid(n):
			var p := n.global_position
			mn = Vector2(minf(mn.x, p.x), minf(mn.y, p.z))
			mx = Vector2(maxf(mx.x, p.x), maxf(mx.y, p.z))
	mn -= Vector2(R_ANNONCE, R_ANNONCE)
	mx += Vector2(R_ANNONCE, R_ANNONCE)
	var out: Array = []
	for e: Node3D in menaces:
		var q := e.global_position
		if q.x >= mn.x and q.x <= mx.x and q.z >= mn.y and q.z <= mx.y:
			out.append(e)
	return out

## « danger » sur le bus (au plus toutes les 2 s par ennemi) pour chaque hostile à moins de 25 m d'un civil : les gardes le prennent en compte.
func _annoncer(menaces: Array) -> void:
	for e: Node3D in menaces:
		var id := e.get_instance_id()
		if _horloge < float(_annonce_t.get(id, -1.0e9)) + 2.0:
			continue
		for c: Dictionary in civils:
			var n: Node3D = c["n"]
			if is_instance_valid(n) and n.global_position.distance_to(e.global_position) < 25.0:
				_annonce_t[id] = _horloge
				if _annonce_t.size() >= _seuil_annonce:
					Bornes.purger_ids(_annonce_t)
					_seuil_annonce = Bornes.seuil_suivant(_annonce_t.size())
				emettre("danger", e.global_position, 25.0, e)
				break

## Publie un événement sur le bus (les gardes, les civils et les tests l'écoutent).
func emettre(type: String, pos: Vector3, rayon: float, source: Node = null) -> void:
	if type == "combat" or type == "danger":
		dernier_danger = _horloge
		dernier_danger_pos = pos
	evenement.emit(type, pos, rayon, source)

## Menace la plus proche d'un civil : hostile à moins de R_DANGER (plan horizontal, étage compris), ou en combat à moins de R_DANGER.
func _danger_proche(pos: Vector3, menaces: Array) -> Node3D:
	var best: Node3D = null
	var dmin := R_DANGER
	for e: Node3D in menaces:
		if absf(e.global_position.y - pos.y) > 6.0:
			continue
		var d := Vector2(e.global_position.x - pos.x, e.global_position.z - pos.z).length()
		if d < dmin:
			dmin = d
			best = e
	return best

func _evaluer(c: Dictionary, heure: float, menaces: Array, saut: bool, proches_: Variant = null) -> void:
	var proches: Array = menaces if proches_ == null else proches_
	var n: Node3D = c["n"]
	if n.occupe():
		return
	var veilleur := String(c["f"].get("toujours", "")) != ""
	# --- au lit : un hostile tout près le réveille (il est déjà à l'abri chez lui : il se lève et reste sur ses gardes)
	if n.has_method("au_lit") and n.au_lit():
		var e0 := _danger_proche(n.global_position, proches)
		if e0 != null:
			c["danger_t"] = _horloge
			n.reveiller_en_sursaut()
			return
	if n.get("lit") != null and c["mode"] == "maison" and not n.est_endormi() and not c["fuit"] and _chez_lui(n, c):
		var e1 := _danger_proche(n.global_position, proches)
		if e1 != null:
			c["danger_t"] = _horloge    # réveillé chez lui : il reste à l'abri de ses murs, debout
			return
	# --- danger
	if not veilleur and not (n.est_endormi() and not c["fuit"]):
		var e := _danger_proche(n.global_position, proches)
		if e != null:
			c["danger_t"] = _horloge
			dernier_danger = _horloge
			dernier_danger_pos = e.global_position
			if not c["fuit"]:
				_fuir(c, e, saut)
			elif not n.est_endormi() and n.has_method("en_route") and not n.en_route():
				_relancer_fuite(c, saut)   # lot V2 : « fuit » mais arrêté dehors (réveillé, dérangé) : il repart vers son abri
			return
	if c["fuit"]:
		_fin_abri(c, menaces, saut)
		return
	# --- planning
	var m := EmploiDuTemps.mode(c["f"], heure, String(c["id"]))
	if m != c["mode"] or saut:
		_transition(c, m, saut)

func _fuir(c: Dictionary, e: Node3D, instant: bool) -> void:
	var n: Node3D = c["n"]
	var abri := _abri_proche(n.global_position)
	if abri == "":
		return
	c["fuit"] = true
	c["abri"] = abri
	c["mode"] = "abri"
	alarmes += 1
	var porte := _porte_de(abri, String(c["id"]))
	c["porte"] = porte
	emettre("alarme", n.global_position, R_DANGER, e)
	var loin: bool = instant or n.lod == 2
	if loin:
		n.installer(porte, true)
	else:
		n.rentrer(porte, true, _via(n, porte), true)

## Lot V2 : un fuyard arrêté dehors alors que le danger est encore là (réveillé en sursaut, trajet interrompu) repart vers la porte
## de son abri. Avant, `_fuir` ne servait qu'une fois : il restait planté dehors, « fuit », jusqu'à la fin du danger.
func _relancer_fuite(c: Dictionary, instant: bool) -> void:
	var n: Node3D = c["n"]
	var porte: Vector3 = c["porte"]
	if porte == Vector3.ZERO:
		return
	if instant or n.lod == 2:
		n.installer(porte, true)
	else:
		n.rentrer(porte, true, _via(n, porte), true)

## Le joueur est à moins de R_SORTIE de `porte` alors qu'un garde le combat encore (crime) : un civil réfugié ne sort pas sous son nez.
func _meurtrier_devant(porte: Vector3) -> bool:
	if joueur == null or Vector2(joueur.global_position.x - porte.x, joueur.global_position.z - porte.z).length() >= R_SORTIE:
		return false
	var cr := Crime.trouver(self)
	if cr == null or not cr.est_hostile():
		return false
	for c in cr.combattants:
		if is_instance_valid(c) and not c.est_mort and c.mode == "hostile":
			return true
	return false

func _abri_proche(pos: Vector3) -> String:
	var best := ""
	var dmin := INF
	for id: String in _portes:
		var p: Vector3 = _portes[id]["pos"]
		var d := Vector2(p.x - pos.x, p.z - pos.z).length()
		if d < dmin:
			dmin = d
			best = id
	return best

func _fin_abri(c: Dictionary, menaces: Array, instant: bool) -> void:
	var n: Node3D = c["n"]
	# encore en route vers l'abri, ou caché : on attend la fin du danger
	if _horloge - float(c["danger_t"]) < DELAI_RETOUR:
		c["sortie_t"] = -1.0
		return
	var porte: Vector3 = c["porte"]
	for e: Node3D in menaces:
		if Vector2(e.global_position.x - porte.x, e.global_position.z - porte.z).length() < R_SORTIE:
			c["danger_t"] = _horloge   # il rôde encore près de l'abri
			c["sortie_t"] = -1.0
			return
	if not _ancien_retour and _meurtrier_devant(porte):
		c["danger_t"] = _horloge       # bugs/pnj_popin : la garde se bat encore contre le joueur devant sa porte : il reste dedans
		c["sortie_t"] = -1.0
		return
	# bugs/pnj_popin (2026-11-26) : ils ressortaient TOUS au même tick (9 s après la fin du danger) : rue vide, puis tout le village
	# d'un coup au demi-tour. Désormais une file de sortie : un par un ou à deux, ECART_SORTIE s au moins entre deux sorties.
	var st := float(c.get("sortie_t", -1.0))
	if _ancien_retour or instant:     # heure sautée (sommeil, attente) : tout le monde est déjà sorti
		st = 0.0
	elif st < 0.0:
		var h := absi(hash(String(c["id"]) + str(alarmes)))
		st = maxf(_horloge + 0.5 + float(h % 100) / 100.0 * 2.0, _file_sortie + ECART_SORTIE + float((h / 100) % 100) / 100.0 * 1.5)
		_file_sortie = st
		c["sortie_t"] = st
	if _horloge < st:
		return
	c["sortie_t"] = -1.0
	c["fuit"] = false
	c["retour_t"] = _horloge
	c["mode"] = ""         # replanifié tout de suite
	var m := EmploiDuTemps.mode(c["f"], _heure(), String(c["id"]))
	if n.est_endormi() and m == "maison":
		c["mode"] = "maison"    # il est rentré pour la nuit de toute façon : il reste dans l'abri
		return
	_transition(c, m, instant)

# ======================================================================================================== planning (P1)
func _transition(c: Dictionary, m: String, instant: bool) -> void:
	var n: Node3D = c["n"]
	c["mode"] = m
	var id := String(c["id"])
	var f: Dictionary = c["f"]
	var maison := String(f.get("maison", ""))
	var loin: bool = instant or n.lod == 2
	if m == "maison":
		if n.est_endormi():
			if loin and n.has_method("achever_coucher"):
				n.achever_coucher()       # saut d'heure pendant qu'il s'assoit / s'allonge / se lève : couché d'un coup
			return
		var porte := _porte_de(maison, id)
		if maison == "" or porte == Vector3.ZERO:
			return                                    # pas de maison : il reste là
		c["porte"] = porte
		if _vers_le_lit(c, maison, porte, loin):
			return
		if loin:
			n.installer(porte, true)
		else:
			n.rentrer(porte, true, _via(n, porte))
		return
	# poste ou soir : on sort d'abord si on dormait (au lit et en vue : il se lève, sort par la porte, puis va où on l'envoie)
	if n.est_endormi():
		var sortie: Vector3 = c["porte"] if c["porte"] != Vector3.ZERO else _porte_de(maison, id)
		n.reveiller(sortie, loin)
	var soir := String(f.get("soir", "poste"))
	if m == "soir" and soir != "poste":
		var spot := _spot_soir(soir, id)
		if spot.has("pos"):
			var act := "@" + Metiers.du_soir(soir) if Metiers.du_soir(soir) != "" else "Idle_Talking"   # lot vie/metiers : gestes au feu
			if loin:
				n.installer(spot["pos"], false, false, act, spot["cap"])
			else:
				n.rentrer(spot["pos"], false, _sortie(c, n, spot["pos"]), false, false, act, spot["cap"])
			return
	# poste de jour (ou « soir » au poste : service, veilleur)
	var poste: Vector3 = n.points[0]
	if n.global_position.distance_to(poste) < 0.6:
		n.installer(poste, false, true)
	elif loin:
		n.installer(poste, false, true)
	else:
		n.rentrer(poste, false, _sortie(c, n, poste), false, true)

## De nouveaux lits viennent d'être posés (intérieur chargé à la demande, joueur en approche) : les civils qui dormaient cachés
## faute de lit s'y couchent tout de suite (placement direct, hors de vue : le joueur est encore dehors).
## Sauf un civil occupé (comme _evaluer) : en conversation, ou dont un PnjCombat a pris le corps (frappé dans son lit, il est encore
## « endormi » pour Vie) — le recoucher le rendait visible et actif à côté de son combattant, couché dans le lit (test_crime_sommeil,
## dès qu'un intérieur à la demande se pose pendant l'agression).
func lits_poses() -> void:
	for c: Dictionary in civils:
		var n: Node3D = c["n"]
		if not is_instance_valid(n) or String(c["mode"]) != "maison" or not n.has_method("au_lit") or not n.est_endormi() or n.au_lit() \
				or n.occupe():
			continue
		var maison := String(c["f"].get("maison", ""))
		var porte := _porte_de(maison, String(c["id"]))
		if maison != "" and porte != Vector3.ZERO:
			_vers_le_lit(c, maison, porte, true)

## Lot sommeil : s'il a un lit dans son foyer (Sommeil), il passe la porte et va se coucher ; sinon (false) il dort caché, comme avant.
func _vers_le_lit(c: Dictionary, maison: String, porte: Vector3, loin: bool) -> bool:
	var sm: Node = monde.get("sommeil")
	var n: Node3D = c["n"]
	if sm == null or not n.has_method("coucher_au_lit"):
		return false
	var a: Array = sm.lit_pour(String(c["id"]), maison)
	if a.is_empty():
		return false
	var dedans: Vector3 = sm.porte_interieure(maison)
	n.attribuer_lit(a[0], a[1], dedans, village.interieur(maison), sm.centre_porte(maison))
	var abord: Vector3 = n.abord_lit()
	if loin:
		n.installer(abord, true)
		return true
	var route := _via(n, porte)
	route.append(porte)
	if dedans != Vector3.ZERO:
		route.append(dedans)
		if not n.chemin_libre(dedans, abord):
			var ip: Interieur = village.interieur(maison)
			if ip != null:
				route.append(ip.to_global(Vector3(0.0, ip.sol_y, 0.0)))     # contourne les meubles par le milieu de la pièce
	n.rentrer(abord, true, route)
	n.traverser(village.interieur(maison), sm.centre_porte(maison))
	return true

## Debout dans son foyer (réveillé la nuit) : vrai s'il est dans l'emprise de l'intérieur de sa maison.
func _chez_lui(n: Node3D, c: Dictionary) -> bool:
	var ip: Interieur = village.interieur(String(c["f"].get("maison", "")))
	return ip != null and ip.dedans(ip.to_local(n.global_position), 0.1)

## Trajet vers `but` : s'il est debout chez lui, il sort d'abord par la porte (point intérieur, porte), qu'il ouvre et referme.
func _sortie(c: Dictionary, n: Node3D, but: Vector3) -> Array:
	var maison := String(c["f"].get("maison", ""))
	var sm: Node = monde.get("sommeil")
	if sm == null or not n.has_method("traverser") or not _chez_lui(n, c) or n.au_lit():
		return _via(n, but)
	var porte := _porte_de(maison, String(c["id"]))
	var r: Array = [sm.porte_interieure(maison), porte]
	n.traverser(village.interieur(maison), sm.centre_porte(maison))
	if not n.chemin_libre(porte, but):
		r.append_array(_detour(n, porte, but))
	return r

## Points de passage de a vers but quand la ligne droite est barrée. Lot corr V (NEW-V1) : par le graphe du village (pont, couloir
## d'escalier, tour des étals de la place, terrasse de la haute rue ; data/vie/graphe_village.json) ; sans graphe (ou hors du village),
## par la place si elle est joignable, comme avant. Remplace la chaîne fixe pont → escalier d'E7 (f12de1b3), dont le dernier point
## tombait dans la maison h5, et ses bornes en dur (x 30..58).
func _detour(n: Node3D, a: Vector3, but: Vector3) -> Array:
	if graphe != null:
		var r: Array = graphe.route(n, a, but)
		if not r.is_empty():
			return r
	var hub: Vector3 = village.lieux.get("place", Vector3.ZERO)
	if hub != Vector3.ZERO and n.chemin_libre(a, hub):
		return [hub]
	return []

## Replanification demandée par un civil coincé sous les yeux du joueur (villageois._vers_but) : détour depuis sa position vers le
## point où il butait, par le graphe ([] = rien de mieux, il réessaie comme avant).
func chemin(n: Node3D, a: Vector3, but: Vector3) -> Array:
	return graphe.detour(n, a, but) if graphe != null else []

## Lot V2 : replanification d'un civil coincé (villageois._vers_but) d'après sa route restante. Le détour vise le premier point
## de la route qui n'est pas un nœud du graphe (porte, poste, lit), en évitant le nœud qui l'a coincé : avant, il visait ce nœud
## lui-même, puis reprenait la route d'origine (hab_paysan_3 en fuite : place_ne, retour à place_n, puis de nouveau place_ne).
## [] = rien de mieux (il réessaie comme avant).
func replanifier(n: Node3D, a: Vector3, route: Array) -> Array:
	if graphe == null or route.is_empty():
		return []
	var j := 0
	while j < route.size() - 1 and graphe.est_noeud(route[j]):
		j += 1
	var r: Array = graphe.detour(n, a, route[j], route[0])
	if r.is_empty():
		return []
	return r + route.slice(j)

## Mode courant (poste, soir, maison, abri) d'un civil : les dormeurs réveillés se recouchent tant que c'est « maison ».
func mode_de(n: Node) -> String:
	for c: Dictionary in civils:
		if c["n"] == n:
			return String(c["mode"])
	return ""

## Bruit, combat, alarme sur le bus : les dormeurs couchés à portée se réveillent en sursaut.
func _sur_evenement(type: String, pos: Vector3, rayon: float, _source: Node) -> void:
	if not type in ["bruit", "combat", "alarme"]:
		return
	for c: Dictionary in civils:
		var n: Node3D = c["n"]
		if is_instance_valid(n) and n.has_method("au_lit") and n.au_lit() and n.global_position.distance_to(pos) < maxf(rayon, 8.0):
			n.reveiller_en_sursaut()

## Point devant la porte du bâtiment `bat`, décalé sur le côté selon l'id (ils ne s'empilent pas à la porte).
func _porte_de(bat: String, id: String) -> Vector3:
	if not _portes.has(bat):
		return Vector3.ZERO
	var p: Vector3 = _portes[bat]["pos"]
	var dir: Vector3 = _portes[bat]["dir"]
	var cote := dir.cross(Vector3.UP)
	var k := (id.hash() % 5) - 2
	return p + cote * (0.35 * k) + dir * (0.15 * (id.hash() % 3))

## Place autour du feu / de la longue maison : sur un cercle de 1,8 à 2,8 m, face au centre. {"pos", "cap"} ou {}.
func _spot_soir(lieu: String, id: String) -> Dictionary:
	var centre := Vector3.ZERO
	var extra: Dictionary = EmploiDuTemps.donnees().get("lieux_extra", {})
	if extra.has(lieu):
		var a: Array = extra[lieu]
		centre = Vector3(float(a[0]), 0.0, float(a[1]))
		centre.y = float(monde.hauteur(centre.x, centre.z))
	elif village.lieux.has(lieu):
		centre = village.lieux[lieu]
	else:
		return {}
	var h := id.hash()
	var ang := float(h % 628) / 100.0
	var r := 1.8 + float((h / 7) % 11) * 0.1
	var off := Vector3(cos(ang), 0.0, sin(ang)) * r
	var pos := centre + off
	pos.y = float(monde.hauteur(pos.x, pos.z))
	return {"pos": pos, "cap": atan2(-off.x, -off.z)}

## Points intermédiaires si la ligne droite est barrée (graphe du village, sinon la place).
func _via(n: Node3D, but: Vector3) -> Array:
	var a := n.global_position
	if (graphe.libre(n, a, but) if graphe != null else n.chemin_libre(a, but)):   # lot V2 : sonde à 0,5 m du départ (graphe.libre)
		return []
	return _detour(n, a, but)

# ======================================================================================================== porte (la nuit)
func _frapper(_heure_: float) -> void:
	if _horloge < _frappe_t:
		return
	var pj := joueur.global_position
	for id: String in _portes:
		var p: Vector3 = _portes[id]["pos"]
		if Vector2(p.x - pj.x, p.z - pj.z).length() > R_FRAPPE or absf(p.y - pj.y) > 3.0:
			continue
		var dormeurs: Array = []
		for c: Dictionary in civils:
			if is_instance_valid(c["n"]) and c["n"].est_endormi() and String(c["f"].get("maison", "")) == id and not c["fuit"]:
				dormeurs.append(c)
		if dormeurs.is_empty():
			continue
		# priorité aux services (ils répondent à la porte) ; sinon le premier qui dort
		var qui: Dictionary = dormeurs[0]
		for c: Dictionary in dormeurs:
			if String(c["f"].get("profil", "")) == "service":
				qui = c
		var l := _ligne(qui["n"], "porte")
		if l != "" and monde.get("dialogue") != null:
			monde.dialogue.dire_au_passage(qui["n"].nom_affiche(), l)
			_frappe_t = _horloge + DELAI_FRAPPE
		return

# ======================================================================================================== dialogue (P3)
func _ligne(n: Node, ctx: String) -> String:
	var d: Dictionary = n.donnees
	var sources: Array = [
		(_repliques.get("pnj", {}) as Dictionary).get(String(d.get("id", "")), {}),
		(_repliques.get("types", {}) as Dictionary).get(String(d.get("type", "")), {}),
		_repliques.get("communes", {}),
	]
	for s: Dictionary in sources:
		var l: Array = s.get(ctx, [])
		if not l.is_empty():
			return String(l.pick_random())
	return ""

## Contexte du moment pour `n` : danger récent > retour d'abri > soirée / nuit. "" = pas de réplique particulière.
func contexte_de(n: Node) -> String:
	if _horloge - dernier_danger < MEMOIRE_DANGER:
		return "danger"
	for c: Dictionary in civils:
		if c["n"] == n and _horloge - float(c["retour_t"]) < MEMOIRE_RETOUR:
			return "retour"
	if de_nuit():
		return "nuit"
	return ""

func replique_contextuelle(n: Node) -> String:
	var ctx := contexte_de(n)
	return _ligne(n, ctx) if ctx != "" else ""

# ======================================================================================================== sauvegarde
func exporter() -> Dictionary:
	return {"v": 1, "alarmes": alarmes}

func restaurer(d: Dictionary) -> void:
	alarmes = maxi(0, int(d.get("alarmes", 0)))

## Horloge du village (s) : tests et causeries.
func horloge() -> float:
	return _horloge

## Civil par id (tests, captures).
func civil(id: String) -> Dictionary:
	for c: Dictionary in civils:
		if c["id"] == id:
			return c
	return {}
