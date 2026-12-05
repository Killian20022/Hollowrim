extends SceneTree
## Lot D (audit, HR-032 + gel sous terre) : retrait des dépouilles non fouillées et registre `monde.draugrs` borné.
##   - dépouille NON garantie, loin (> Butin.DEPOUILLE_LOIN) et hors champ depuis DEPOUILLE_DELAI_LOIN : retirée, plus sauvegardée ;
##   - la même SOUS LES YEUX du joueur (dans le cadre) : jamais retirée, quel que soit le délai ;
##   - dépouille de boss (modele_spec.boss) ou contenant un objet de quête : jamais retirée ; vidée de l'objet de quête : retirée ;
##   - plafond global Butin.MAX_DEPOUILLES : au-delà, les plus anciennes hors champ partent d'abord ;
##   - un ennemi libéré quitte `monde.draugrs` ; registre borné après des combats ; étape 2 de l'agrandissement : un ennemi VIVANT
##     libéré n'est PAS compté mort (ensemble explicite des morts, plus « libéré = mort » ; voir outils/test_morts_explicites.gd) ;
##   - aucune SCRIPT ERROR à l'entrée sous terre après un combat (cadavres libérés par le plafond de ragdolls), et le dehors est gelé ;
##   - ancienne sauvegarde (corps sans boss, sans clé nouvelle) relue sans erreur.
##   godot --headless --path . --script res://outils/test_depouilles.gd -- --nouvelle
const SCENE := preload("res://scenes/foret_test.tscn")
const BUTIN := preload("res://scripts/butin.gd")

var m: Node3D
var _echecs := 0

func _init() -> void:
	_tester.call_deferred()

func _verif(ok: bool, msg: String) -> void:
	print(("OK    " if ok else "ECHEC ") + msg)
	if not ok:
		_echecs += 1

func _images(n: int) -> void:
	for i in n:
		await process_frame

## Point au sol à `d` m du joueur, devant (dans le cadre) ou derrière la caméra.
func _point(d: float, devant: bool, decal := 0.0) -> Vector3:
	var cam: Camera3D = m.joueur.camera
	var avant := -cam.global_transform.basis.z
	avant.y = 0.0
	avant = avant.normalized()
	var cote := avant.cross(Vector3.UP)
	var p: Vector3 = m.joueur.global_position + avant * (d if devant else -d) + cote * decal
	p.y = m.hauteur(p.x, p.z) + 0.05
	return p

func _corps(cle: String, contenu: Dictionary, pos: Vector3, spec := {}) -> Node3D:
	var b := Node3D.new()
	b.set_script(BUTIN)
	b.joueur = m.joueur
	b.hud = m.hud
	b.contenu = contenu
	b.nom_corps = "Draugr d'essai"
	b.cle_sauvegarde = cle
	b.modele_spec = spec
	b.depouille = true
	m.add_child(b)
	b.global_position = pos
	return b

func _parti(b: Variant) -> bool:   # Variant : un nœud libéré passé à un paramètre typé est une SCRIPT ERROR
	return not is_instance_valid(b) or (b as Node).is_queued_for_deletion()

func _tester() -> void:
	ButinTables.reinitialiser()
	m = SCENE.instantiate()
	m.set_meta("test", true)
	root.add_child(m)
	await _images(5)
	m.set_process(false)      # l'entretien est piloté ici (Butin.entretenir_depouilles), pas par l'horloge de monde._process
	m.joueur.set_physics_process(false)
	var cam: Camera3D = m.joueur.camera
	_verif(cam != null and cam.is_inside_tree(), "caméra du joueur présente")

	# --- 1. retrait loin + hors champ ; jamais sous les yeux ; boss et quête garantis
	var loin := BUTIN.DEPOUILLE_LOIN + 20.0
	var derriere := _corps("ennemi:essai_derriere", {"os_draugr": 2}, _point(loin, false))
	var devant := _corps("ennemi:essai_devant", {"os_draugr": 1}, _point(loin, true))
	var boss := _corps("ennemi:essai_boss", {"os_draugr": 1}, _point(loin, false, 4.0), {"type": "guerrier", "boss": "jarl"})
	var quete := _corps("ennemi:essai_quete", {"cle_archives": 1, "os_draugr": 1}, _point(loin, false, -4.0))
	var proche := _corps("ennemi:essai_proche", {"os_draugr": 1}, _point(20.0, false))
	await _images(3)
	_verif(get_nodes_in_group("depouille_butin").size() == 5, "5 dépouilles suivies (%d)" % get_nodes_in_group("depouille_butin").size())
	_verif(not cam.is_position_in_frustum(derriere.global_position + Vector3(0, 0.4, 0)) and cam.is_position_in_frustum(devant.global_position + Vector3(0, 0.4, 0)),
		"mise en place : une dépouille hors champ, une dans le cadre")
	BUTIN.entretenir_depouilles(m, m.joueur, BUTIN.DEPOUILLE_DELAI_LOIN * 0.5)
	await _images(2)
	_verif(not _parti(derriere), "avant le délai : la dépouille hors champ reste")
	BUTIN.entretenir_depouilles(m, m.joueur, BUTIN.DEPOUILLE_DELAI_LOIN * 0.6)
	await _images(2)
	_verif(_parti(derriere), "loin + hors champ depuis %.0f s : dépouille non garantie retirée" % BUTIN.DEPOUILLE_DELAI_LOIN)
	_verif(not ButinTables.restes.has("ennemi:essai_derriere") and not ButinTables.exporter()["corps"].has("ennemi:essai_derriere"),
		"dépouille retirée : plus dans la sauvegarde")
	_verif(not _parti(devant), "dans le cadre : jamais retirée")
	_verif(not _parti(boss), "dépouille de boss : garantie")
	_verif(not _parti(quete), "dépouille avec objet de quête : garantie")
	_verif(not _parti(proche), "à moins de %.0f m, avant %.0f s de jeu : reste" % [BUTIN.DEPOUILLE_LOIN, BUTIN.DEPOUILLE_DELAI_MAX])
	_verif(ButinTables.exporter()["corps"].has("ennemi:essai_boss") and ButinTables.exporter()["corps"].has("ennemi:essai_quete"), "dépouilles gardées : toujours sauvegardées")
	# à l'âge maximal : la proche part (hors champ), celle du cadre reste
	BUTIN.entretenir_depouilles(m, m.joueur, BUTIN.DEPOUILLE_DELAI_MAX)
	await _images(2)
	_verif(_parti(proche), "après %.0f s de jeu : retirée même près, hors champ" % BUTIN.DEPOUILLE_DELAI_MAX)
	_verif(not _parti(devant) and not _parti(boss) and not _parti(quete), "cadre, boss, quête : toujours là après l'âge maximal")
	# objet de quête pris : la dépouille n'a plus rien d'important
	quete.objets.erase("cle_archives")
	BUTIN.entretenir_depouilles(m, m.joueur, BUTIN.DEPOUILLE_DELAI_LOIN + 1.0)
	await _images(2)
	_verif(_parti(quete), "objet de quête pris : la dépouille ouverte suit le sort commun")
	# tourné vers elle : jamais ; dos tourné : retrait
	var dans_cadre := devant
	BUTIN.entretenir_depouilles(m, m.joueur, BUTIN.DEPOUILLE_DELAI_MAX * 3.0)
	await _images(2)
	_verif(not _parti(dans_cadre), "toujours dans le cadre après %.0f s : reste" % (BUTIN.DEPOUILLE_DELAI_MAX * 3.0))
	m.joueur.rotation.y += PI
	await _images(2)
	BUTIN.entretenir_depouilles(m, m.joueur, BUTIN.DEPOUILLE_HORS_CHAMP_MIN + 1.0)
	await _images(2)
	_verif(_parti(dans_cadre), "joueur retourné : retirée une fois hors champ")
	m.joueur.rotation.y -= PI
	await _images(2)

	# --- 2. plafond global
	for b in get_nodes_in_group("depouille_butin"):
		if not b.garantie():
			BUTIN.retirer_depouille(b)
	await _images(2)
	var n := BUTIN.MAX_DEPOUILLES + 6
	var premiers: Array = []
	for i in n:
		var b := _corps("ennemi:plafond_%d" % i, {"os_draugr": 1}, _point(8.0 + 0.4 * i, false, float(i % 5) - 2.0))
		if i < 6:
			premiers.append(b)
		BUTIN.entretenir_depouilles(m, m.joueur, 1.0)      # âges distincts : la première créée est la plus ancienne
	await _images(3)
	BUTIN.entretenir_depouilles(m, m.joueur, 1.0)
	await _images(2)
	var restants := get_nodes_in_group("depouille_butin").filter(func(b: Node) -> bool: return not _parti(b) and not b.garantie())
	_verif(restants.size() <= BUTIN.MAX_DEPOUILLES, "plafond : %d dépouilles non garanties ≤ %d" % [restants.size(), BUTIN.MAX_DEPOUILLES])
	_verif(premiers.all(func(b) -> bool: return _parti(b)), "plafond : les 6 plus anciennes sont parties")
	for b in get_nodes_in_group("depouille_butin"):
		if not b.garantie():
			BUTIN.retirer_depouille(b)
	await _images(2)

	# --- 3. registre monde.draugrs : un ennemi libéré en sort ; vivant, il n'est pas mort (étape 2)
	var d0: int = m.draugrs.size()
	var e: Node3D = m.creer_draugr("guerrier", _point(30.0, false), 0.0, false, {"ident": "lotd_essai"})
	await _images(2)
	_verif(m.draugrs.has("lotd_essai"), "ennemi enregistré")
	e.queue_free()
	await _images(2)
	_verif(not m.draugrs.has("lotd_essai") and m.draugrs.size() == d0, "ennemi libéré : retiré du registre (%d → %d)" % [d0, m.draugrs.size()])
	_verif(not (m.exporter_monde()["draugrs_morts"] as Array).has("lotd_essai"), "ennemi VIVANT libéré : pas compté mort dans la sauvegarde (étape 2)")
	var auto1: CharacterBody3D = m.creer_draugr("sbire", _point(30.0, false), 0.0, false)
	var auto2: CharacterBody3D = m.creer_draugr("sbire", _point(31.0, false), 0.0, false)
	_verif(auto1.ident != auto2.ident and m.draugrs.get(auto1.ident) == auto1 and m.draugrs.get(auto2.ident) == auto2, "identifiants automatiques distincts après une purge (%s, %s)" % [auto1.ident, auto2.ident])
	auto1.queue_free()
	auto2.queue_free()
	await _images(2)

	# --- 4. combat dehors puis entrée sous terre : aucune SCRIPT ERROR, dehors gelé, registre borné
	m.joueur.set_physics_process(true)
	var avant: int = m.draugrs.size()
	var ids_avant: Dictionary = {}
	for id in m.draugrs:
		ids_avant[id] = true
	for cycle in 3:
		var l: Array = []
		for i in 15:
			var p := _point(14.0 + float(i % 5) * 1.5, false, float(i / 5) * 2.0 - 2.0)
			var dr: CharacterBody3D = m.creer_draugr(["guerrier", "sbire", "squelette"][i % 3], p, 0.0, false, {"ident": "lotd_c%d_%d" % [cycle, i]})
			dr.set_meta("exterieur", true)
			l.append(dr)
		await _images(4)
		for dr in l:
			if is_instance_valid(dr) and dr.vivant():
				dr.recevoir_coup(99999.0, m.joueur.global_position, true, {})
		await _images(30)
	for i in 32 * 60:      # 32 s de physique : un cadavre sans objet se libère à 30 s (draugr.gd), ceux à fouiller restent (≤ max_cadavres en ragdoll)
		await physics_frame
	# Borne : sur les 45 ennemis du combat, seuls restent au registre les ragdolls encore fouillables (plafond max_cadavres par zone,
	# Butin.enregistrer_cadavre) ; les autres sont libérés (cadavre vide à 30 s, ragdoll remplacé par une dépouille statique) et purgés.
	# On compte les entrées DU COMBAT : le monde peut faire naître d'autres ennemis pendant l'attente (listés ci-dessous, pour info).
	var du_combat := 0
	var autres: Array = []
	for id in m.draugrs:
		if str(id).begins_with("lotd_c"):
			du_combat += 1
		elif not ids_avant.has(id):
			autres.append(id)
	_verif(du_combat <= BUTIN.max_cadavres, "registre borné après 3 × 15 morts : %d entrées du combat (≤ %d ragdolls fouillables)" % [du_combat, BUTIN.max_cadavres])
	print("  info : registre %d → %d ; nés pendant l'attente hors combat : %s" % [avant, m.draugrs.size(), autres])
	_verif(autres.all(func(id) -> bool: return is_instance_valid(m.draugrs[id]) and m.draugrs[id].vivant()), "entrées nées hors combat : vivantes (aucun mort qui s'accumule)")
	var invalides := 0
	for id in m.draugrs:
		if not is_instance_valid(m.draugrs[id]):
			invalides += 1
	_verif(invalides == 0, "aucune instance libérée dans le registre (%d)" % invalides)
	var fantome := Node.new()      # robustesse : une instance libérée glissée dans le registre ne bloque plus le gel
	m.draugrs["lotd_fantome"] = fantome
	fantome.free()
	m._sous_terre(true)
	await _images(3)
	_verif(not m.village.can_process(), "sous terre après le combat : le village est gelé (_geler_exterieur allé au bout)")
	var vill_geles := get_nodes_in_group("villageois").all(func(v: Node) -> bool: return not v.can_process())
	_verif(vill_geles, "sous terre après le combat : les villageois sont gelés")
	_verif(not m.draugrs.has("lotd_fantome"), "instance libérée purgée du registre au gel")
	m._sous_terre(false)
	await _images(3)
	_verif(m.village.can_process(), "dehors : le village reprend")

	# --- 5. ancienne sauvegarde : corps sans modèle ni boss, relu sans erreur et suivi
	ButinTables.importer({"graine": 5, "restes": {"ennemi:vieux": {"os_draugr": 2.0}}, "corps": {"ennemi:vieux": {"pos": [m.joueur.global_position.x + 5.0, m.joueur.global_position.y, m.joueur.global_position.z], "nom": "Draugr"}}})
	BUTIN.restaurer(m, m.joueur, m.hud)
	await _images(3)
	var vieux := get_nodes_in_group("depouille_butin").filter(func(b: Node) -> bool: return not _parti(b) and b.cle_sauvegarde == "ennemi:vieux")
	_verif(vieux.size() == 1 and not vieux[0].garantie(), "ancienne sauvegarde : corps reposé, suivi, non garanti")

	# --- 6. sac LÂCHÉ par le joueur relu d'une sauvegarde : jamais une dépouille, jamais retiré (contradictoire SAUVEGARDES_TESTS P0)
	var p_loin := _point(BUTIN.DEPOUILLE_LOIN + 20.0, false)
	ButinTables.importer({"graine": 5, "restes": {"lache:1_2": {"os_draugr": 3.0}}, "corps": {"lache:1_2": {"pos": [p_loin.x, p_loin.y, p_loin.z], "nom": "Sac"}}})
	BUTIN.restaurer(m, m.joueur, m.hud)
	await _images(3)
	var sacs := get_nodes_in_group("corps_butin").filter(func(b: Node) -> bool: return not _parti(b) and b.cle_sauvegarde == "lache:1_2")
	_verif(sacs.size() == 1 and not sacs[0].depouille and not sacs[0].is_in_group("depouille_butin"), "sac lâché relu : pas une dépouille")
	for i in 3:
		BUTIN.entretenir_depouilles(m, m.joueur, 5000.0)      # bien au-delà de tous les délais, loin et hors champ
	await _images(2)
	_verif(sacs.size() == 1 and not _parti(sacs[0]) and ButinTables.a_reste("lache:1_2"), "sac lâché relu : jamais retiré ni effacé de la sauvegarde")
	print("ECHECS : %d" % _echecs)
	quit(_echecs)
