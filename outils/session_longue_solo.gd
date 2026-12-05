extends SceneTree
## LOT T — SESSION LONGUE SOLO avec BOT D'ACTIONS ALÉATOIRES (campagne de la phase 4, consigne §9 et §11 ; T16/T21 de
## brouillons/B_stabilite.md, §4.3 de E, §5.5 de C). N'ajoute rien au jeu : le bot passe par les vraies entrées (InputEvent :
## touches de l'InputMap, clics de souris, chiffres 1-0, Échap) et, quand c'est le seul chemin, par l'API publique du monde
## (creer_draugr/creer_ennemi, portes de la crypte et de la grotte, InventaireMains.equiper, Lacher.lacher, recevoir_coup).
##
##   godot --headless --path . --script res://outils/session_longue_solo.gd -- --nouvelle --test-butin --duree=1800 --graine=1
##         [--csv=C:/…/session.csv] [--pid=C:/…/pid.txt] [--periode=60] [--rayon=100] [--config-joueur] [--meteo=neige]
##         [--sans=crypte,grotte,mort,…] [--avec-f9] [--max-ennemis=14] [--seules=combat,pnj,…] [--inventaire] [--conteneurs]
## --seules : n'ACTIVE que ces actions (le contraire de --sans ; lot E4 : isoler l'action qui fait monter la pente).
## --inventaire : inventaire des nœuds par classe/script (arbre « A » et orphelins « O ») à la référence, à chaque relevé (écarts
##   « LT INV » contre la référence, 15 plus forts) et en fin (40 plus forts) — lot E4, outils/lot_t_commun.gd inventaire().
## --conteneurs : poids des conteneurs GDScript (static var de res://scripts, membres des nœuds de l'arbre) à chaque relevé, écarts
##   « LT CONT » contre la référence (15 plus forts) — lot M, outils/lot_t_commun.gd conteneurs().
## Lanceur : outils/session_longue_solo.sh (journal moteur dédié, RAM du processus Windows, délai, verdict).
##
## Déroulé : le monde est bâti comme par l'écran de chargement (monde.pret APRÈS les travaux de fond), 20 s de stabilisation, relevé
## de référence, puis le bot tire ses actions (graine fixe = suite reproductible) jusqu'à --duree secondes RÉELLES.
## Relevé toutes les --periode s (60) : CSV (colonnes : outils/lot_t_commun.gd COLONNES) + ligne « LT MINUTE ».
## Invariants surveillés à CHAQUE image : time_scale < 1 plus de 10 s, arbre en pause plus de 30 s hors action « menus », en_dialogue
## plus de 60 s, mort plus de 25 s, joueur hors des bornes ou sous le sol (y < -60).
## Verdict final (« LT VERDICT OK|ECHEC », code de sortie 0 / 1 ; 3 = monde non prêt) : voir _verdict().
##
## --config-joueur = --env-maison --critters + météo qui change toutes les 5 min (le lanceur ajoute les options du moteur ;
## en mode outil EnvMaison, météo et critters sont COUPÉS par défaut : constat C-12 / biais 2 du banc).
## F9 (chargement rapide) recharge tout le monde dans le même processus (T20, B-08) : exclu par défaut, --avec-f9 pour l'inclure.

const LT := preload("res://outils/lot_t_commun.gd")

var m: Node3D
var j: CharacterBody3D
var err: LT.CompteurErreurs
var rng := RandomNumberGenerator.new()
var duree := 1800.0
var periode := 60.0
var rayon := 100.0
var max_ennemis := 14
var sans: PackedStringArray = []
var csv: FileAccess
var action := "init"
var lieu := "dehors"
var _t0_ms := 0
var _fini := false
var _menu_autorise := false      # l'action « menus » tolère la pause
var _transition := false         # entrée/sortie de lieu, vague d'ennemis : images longues comptées à part
var _bascule_outil := false      # entrée / sortie de lieu faite par l'outil (_donjon, _sortir_lieu, _rentrer) : voir _sur_bascule
# image par image
var _prec_us := 0
var _min_n := 0
var _min_somme := 0.0
var _min_max := 0.0
var _min_250 := 0
var _tot_250 := 0
var _tot_250_transition := 0
var _pire_ms := 0.0
var _pire_action := ""
# invariants : début de l'état anormal (ms) ou -1
var _ts_debut := -1
var _pause_debut := -1
var _dial_debut := -1
var _mort_debut := -1
var anomalies := {}              # nom -> [nombre, action de la 1re occurrence]
var compte_actions := {}
var _vague := 0
var _nb_ennemis_crees := 0
var _f9 := false
# séries pour le verdict
var s_t: Array = []
var s_noeuds: Array = []
var s_orph: Array = []
var s_mem: Array = []
var s_obj: Array = []
var s_res: Array = []
var s_video: Array = []
var s_fps: Array = []
var _ref := {}
var _t_meteo := 0.0
var _plante := ""
var _inv := false
var _inv_ref := {}
var _cont := false
var _cont_ref := {}
var _cont_liste: Array = []
var _cont_mi := {}               # (lot M2) conteneurs au premier relevé après la mi-durée : écarts de la 2e moitié en fin
var _inv_mi := {}
var _image_sonde := false       # l'image qui a porté la sonde --inventaire / --conteneurs (1 à 3 s) : ni FPS ni image longue

const ACTIONS := [
	["marcher", 22], ["combat", 12], ["sorts", 8], ["armes_rapides", 6], ["equiper_animation", 5], ["menus", 8], ["pnj", 6],
	["interieur", 6], ["crypte", 4], ["grotte", 4], ["ramasser_jeter", 5], ["sauvegarde", 4], ["mort", 2], ["mouvements", 6],
	["telekinesie", 3],
]

func _init() -> void:
	err = LT.CompteurErreurs.new()
	OS.add_logger(err)
	_go.call_deferred()

func _go() -> void:
	duree = float(LT.arg("duree", "1800"))
	periode = float(LT.arg("periode", "60"))
	rayon = float(LT.arg("rayon", "100"))
	max_ennemis = int(LT.arg("max-ennemis", "14"))
	sans = LT.arg("sans", "").split(",", false)
	var seules := LT.arg("seules", "").split(",", false)
	if not seules.is_empty():
		for a in ACTIONS:
			if not a[0] in seules:
				sans.append(a[0])
	_inv = LT.arg("inventaire") != ""
	_cont = LT.arg("conteneurs") != ""
	_f9 = LT.arg("avec-f9") != ""
	var graine := int(LT.arg("graine", "1"))
	rng.seed = graine
	LT.ecrire_pid(LT.arg("pid"))
	var chemin := LT.arg("csv", "user://session_longue_solo.csv")
	csv = FileAccess.open(chemin, FileAccess.WRITE)
	if csv == null:
		print("LT ECHEC CSV impossible : ", chemin)
		quit(2)
		return
	csv.store_line(LT.csv_entete())
	print("LT SESSION durée %.0f s  graine %d  période %.0f s  rayon %.0f m  csv %s  sans=%s  f9=%s  config_joueur=%s" % [duree, graine, periode, rayon, chemin, sans, _f9, LT.arg("config-joueur") != ""])
	m = await LT.construire_monde(self)
	if m == null:
		quit(3)
		return
	j = m.joueur
	_brancher_lieux()
	process_frame.connect(_image)
	action = "stabilisation"
	await LT.secondes(self, 20.0)
	_ref = LT.releve(self, m, err, {"t_s": 0.0, "lieu": lieu, "action": action})
	_ecrire(_ref)
	if _inv:
		_inv_ref = LT.inventaire(self)
	if _cont:
		_cont_ref = LT.conteneurs(self, _cont_liste)
	_image_sonde = _inv or _cont
	print("LT REFERENCE noeuds %d  objets %d  ressources %d  orphelins %d  mem %.1f Mo  video %.1f Mo  erreurs %s" % [_ref["noeuds"], _ref["objets"], _ref["ressources"], _ref["orphelins"], _ref["mem_statique_mo"], _ref["video_mo"], err.resume()])
	_t0_ms = Time.get_ticks_msec()
	_releves.call_deferred()
	while _ecoule() < duree:
		var nom := _tirer()
		action = nom
		err.etiquette = nom
		compte_actions[nom] = int(compte_actions.get(nom, 0)) + 1
		print("LT ACTION t=%.0f %s lieu=%s" % [_ecoule(), nom, lieu])   # ~1 ligne / 20 s : retrouve l'enchaînement autour d'une anomalie
		await call("_a_" + nom)
		await _rendre_la_main()
		if LT.arg("config-joueur") != "" and _ecoule() - _t_meteo > 300.0:
			_t_meteo = _ecoule()
			_changer_meteo()
	_fini = true
	action = "fin"
	await LT.secondes(self, 10.0)
	_releve_periodique()
	if _inv:
		print("LT INVENTAIRE FIN (écarts contre la référence) :")
		var inv_fin := LT.inventaire(self)
		LT.inventaire_ecarts(_inv_ref, inv_fin, 40)
		if not _inv_mi.is_empty():
			LT.inventaire_ecarts(_inv_mi, inv_fin, 40, "LT INV_2E")   # (lot M2) 2e moitié seule : la chauffe n'y est plus
	if _cont:
		var c_fin := LT.conteneurs(self, _cont_liste)
		LT.inventaire_ecarts(_cont_ref, c_fin, 60, "LT CONT_FIN")
		if not _cont_mi.is_empty():
			LT.inventaire_ecarts(_cont_mi, c_fin, 60, "LT CONT_2E")
	_verdict()

func _ecoule() -> float:
	return (Time.get_ticks_msec() - _t0_ms) / 1000.0

func _tirer() -> String:
	var tot := 0
	for a in ACTIONS:
		if not a[0] in sans:
			tot += int(a[1])
	var x := rng.randi_range(1, tot)
	for a in ACTIONS:
		if a[0] in sans:
			continue
		x -= int(a[1])
		if x <= 0:
			return a[0]
	return "marcher"

# ------------------------------------------------------------------------------------------------ mesures

func _image() -> void:
	var n := Time.get_ticks_usec()
	var dt := (n - _prec_us) / 1000.0
	_prec_us = n
	if _t0_ms == 0 or dt > 60000.0:
		return
	if _image_sonde:
		_image_sonde = false
		return
	_min_n += 1
	_min_somme += dt
	_min_max = maxf(_min_max, dt)
	if dt > _pire_ms:
		_pire_ms = dt
		_pire_action = action
	if dt > 250.0:
		if _transition:
			_tot_250_transition += 1
		else:
			_min_250 += 1
			_tot_250 += 1
			print("LT IMAGE_LONGUE %.0f ms action=%s lieu=%s t=%.0f s" % [dt, action, lieu, _ecoule()])
	_invariants()

func _invariants() -> void:
	var now := Time.get_ticks_msec()
	_ts_debut = _suivre(Engine.time_scale < 0.99, _ts_debut, now, 10000, "time_scale_bloque")
	_pause_debut = _suivre(paused and not _menu_autorise, _pause_debut, now, 30000, "pause_bloquee")
	if j != null and is_instance_valid(j):
		_dial_debut = _suivre(bool(j.en_dialogue) and not bool(j.mort), _dial_debut, now, 60000, "en_dialogue_bloque")
		_mort_debut = _suivre(bool(j.mort), _mort_debut, now, 25000, "mort_bloquee")
		var p := j.global_position
		# sous terre par conception : crypte à y = -140 (Tertre.PROFONDEUR), grotte vers -220 (sous GrotteAcces.SEUIL_Y = -182)
		var dessous: bool = (m.tertre != null and m.tertre.dedans) or (m.grotte_acces != null and m.grotte_acces.dedans)
		var y_min := -320.0 if (dessous or _transition) else -60.0
		if not (absf(p.x) < 600.0 and absf(p.z) < 600.0 and p.y > y_min and is_finite(p.x) and is_finite(p.y)):
			_anomalie("joueur_hors_bornes", "pos %s" % p)
			_rentrer()
	else:
		_anomalie("joueur_libere", "")

## Renvoie le nouveau début ; déclenche l'anomalie UNE fois par épisode quand la durée dépasse `seuil`.
func _suivre(cond: bool, debut: int, now: int, seuil: int, nom: String) -> int:
	if not cond:
		return -1
	if debut < 0:
		return now
	if debut > 0 and now - debut > seuil:
		var detail := "depuis %.0f s" % ((now - debut) / 1000.0)
		if nom == "pause_bloquee":
			detail += " fenetres=%s" % _fenetres_ouvertes()   # lot E3 : quelle fenêtre tient la pause (le journal ne le disait pas)
		_anomalie(nom, detail)
		if nom == "pause_bloquee":
			paused = false                     # sinon toute la suite de la session est perdue (noté)
		if nom == "time_scale_bloque":
			Engine.time_scale = 1.0
		return 0                               # 0 = déjà signalé pour cet épisode
	return debut

func _anomalie(nom: String, detail: String) -> void:
	if not anomalies.has(nom):
		anomalies[nom] = [0, action, detail]
	anomalies[nom][0] += 1
	print("LT ANOMALIE %s action=%s lieu=%s t=%.0f s %s" % [nom, action, lieu, _ecoule(), detail])

## Fenêtres du jeu ouvertes (propriété `ouvert` des fenêtres qui passent par PauseCoop : butin, coffre, marchand, crochetage, menu
## pause, menu du personnage, forge ; `_ouvert` du dialogue). Parcours complet du monde : appelé seulement au signalement.
func _fenetres_ouvertes() -> String:
	var l: PackedStringArray = []
	if m == null or not is_instance_valid(m):
		return "?"
	for n in m.find_children("*", "", true, false):
		var o: Variant = n.get("ouvert")      # certains nœuds ont un SIGNAL « ouvert » : seul un booléen compte
		if typeof(o) == TYPE_BOOL and o and (n is CanvasItem or n is CanvasLayer):
			var s: Script = n.get_script()
			l.append(s.resource_path.get_file() if s != null else String(n.name))
	var dlg = m.get("dialogue")
	if dlg != null and is_instance_valid(dlg) and typeof(dlg.get("_ouvert")) == TYPE_BOOL and dlg.get("_ouvert"):
		l.append("dialogue.gd")
	return "[" + ", ".join(l) + "]"

## Bascule dehors / dedans de la crypte ou de la grotte (signal `entree` du jeu). L'outil tient `lieu` à jour lui-même dans _donjon et
## _sortir_lieu ; une bascule faite AILLEURS laissait `lieu` faux. Constaté : session 8 h, la crypte s'est rallumée pendant l'action
## « menus » (t = 2743 s, nuée posée à y = -137) alors que lieu = dehors, et l'action « interieur » suivante a signalé « sortie_lieu_ratee »
## (lot E3) ; reproduit par test_lot_e3_outil.gd (E à portée de la porte hors de l'action crypte). Aussi : mort sous terre (réapparition
## dehors). La bascule est notée (LIEU_HORS_OUTIL) et `lieu` suit.
func _brancher_lieux() -> void:
	if m.tertre != null:
		m.tertre.entree.connect(_sur_bascule.bind("crypte"))
	if m.grotte_acces != null:
		m.grotte_acces.entree.connect(_sur_bascule.bind("grotte"))

func _sur_bascule(dedans: bool, nom: String) -> void:
	if _bascule_outil:
		return
	compte_actions["lieu_hors_outil"] = int(compte_actions.get("lieu_hors_outil", 0)) + 1
	print("LT LIEU_HORS_OUTIL %s %s pendant « %s » (lieu de l'outil : %s) t=%.0f s mort=%s" % [nom, "entrée" if dedans else "sortie", action, lieu, _ecoule(), j.mort if is_instance_valid(j) else "?"])
	if dedans:
		lieu = nom
	elif lieu == nom:
		lieu = "dehors"

## Touche E hors de l'action « menus » : si elle a ouvert une fenêtre (E prend l'objet interactif le PLUS PROCHE, Dialogue._plus_proche :
## butin d'un corps ou d'un sac, coffre…), le bot la referme par Échap comme le ferait un joueur, au lieu de continuer son action sous un
## arbre en pause. Lot E3 : les 5 « pause_bloquee » de la session 8 h sont tombées pendant l'attente de l'entrée qui suit l'E de la porte
## (lieu = dehors) ; le journal ne dit pas quelle fenêtre était ouverte. Mécanisme reproduit (test_lot_e3_outil.gd) : un sac posé devant
## la porte ouvre la fenêtre de butin et fige le fondu de _passer (tween de l'arbre). Rien n'est forcé : si Échap ne ferme pas la
## fenêtre, la pause dure et l'invariant pause_bloquee la signale comme avant (avec la liste des fenêtres ouvertes).
func _taper_e_hors_menu(ou: String) -> void:
	await _taper(KEY_E)
	await LT.images(self, 3)
	if not paused:
		return
	compte_actions["e_fenetre_" + ou] = int(compte_actions.get("e_fenetre_" + ou, 0)) + 1
	print("LT E_FENETRE %s : E a ouvert %s pendant « %s » t=%.0f s, refermée par Échap" % [ou, _fenetres_ouvertes(), action, _ecoule()])
	for k in 4:
		if not paused:
			break
		await _taper(KEY_ESCAPE)
		await LT.images(self, 6)

func _releves() -> void:
	while not _fini:
		var t := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t < int(periode * 1000.0) and not _fini:
			await process_frame
		if not _fini:
			_releve_periodique()

func _releve_periodique() -> void:
	var fps := _min_n / maxf(_min_somme / 1000.0, 0.001)
	var r := LT.releve(self, m, err, {"t_s": _ecoule(), "fps": fps, "dt_max_ms": _min_max, "images_250ms": _min_250, "lieu": lieu, "action": action})
	_ecrire(r)
	if _inv:
		var inv := LT.inventaire(self)
		LT.inventaire_ecarts(_inv_ref, inv, 15, "LT INV t=%.0f" % _ecoule())
		if _inv_mi.is_empty() and _ecoule() >= duree * 0.5:
			_inv_mi = inv
		_image_sonde = true
	if _cont:
		var us := Time.get_ticks_usec()
		var c := LT.conteneurs(self, _cont_liste)
		LT.inventaire_ecarts(_cont_ref, c, 15, "LT CONT t=%.0f" % _ecoule())
		if _cont_mi.is_empty() and _ecoule() >= duree * 0.5:
			_cont_mi = c
		print("LT CONT_SONDE t=%.0f %d clés en %.0f ms" % [_ecoule(), c.size(), (Time.get_ticks_usec() - us) / 1000.0])
		_image_sonde = true
	s_t.append(r["t_s"]); s_noeuds.append(r["noeuds"]); s_orph.append(r["orphelins"]); s_mem.append(r["mem_statique_mo"])
	s_obj.append(r["objets"]); s_res.append(r["ressources"]); s_video.append(r["video_mo"]); s_fps.append(fps)
	print("LT MINUTE t=%.0f fps=%.1f dtmax=%.0f noeuds=%d orph=%d obj=%d res=%d mem=%.1f video=%.1f appels=%d ennemis=%d/%d cadavres=%d proj=%d err=%s lieu=%s" % [r["t_s"], fps, _min_max, r["noeuds"], r["orphelins"], r["objets"], r["ressources"], r["mem_statique_mo"], r["video_mo"], r["appels"], r.get("ennemis_vivants", -1), r.get("ennemis_morts", -1), r.get("cadavres_suivis", -1), r.get("projectiles", -1), err.resume(), lieu])
	_min_n = 0; _min_somme = 0.0; _min_max = 0.0; _min_250 = 0

func _ecrire(r: Dictionary) -> void:
	csv.store_line(LT.csv_ligne(r))
	csv.flush()

# ------------------------------------------------------------------------------------------------ entrées simulées

func _touche(code: Key, appuye: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = appuye
	Input.parse_input_event(e)

## Boutons qui mettent fin au processus (menu pause : Jeu.relancer / Jeu.quitter) : une touche de validation dessus est remplacée par
## « haut ». Sans cette garde, l'action « menus » relançait le jeu dans un NOUVEAU processus (mêmes arguments → CSV réécrit, session
## repartie de zéro, verdict OK sur une session tronquée : incident du 2026-12-03, session 8 h finie en 38 min).
const BOUTONS_FIN := ["Retour au titre", "Quitter le jeu"]
var _gardes_menu := 0

func _taper(code: Key, tenue_images := 2) -> void:
	var f := root.gui_get_focus_owner()
	if code != KEY_ESCAPE and f is Button and (f as Button).text in BOUTONS_FIN and (f as Button).is_visible_in_tree():
		_gardes_menu += 1
		print("LT GARDE_MENU %d : « %s » sous le focus, touche %s remplacée par HAUT" % [_gardes_menu, (f as Button).text, OS.get_keycode_string(code)])
		code = KEY_UP
	_touche(code, true)
	await LT.images(self, tenue_images)
	_touche(code, false)
	await process_frame

func _action_ev(nom: String, appuye: bool) -> void:
	if not InputMap.has_action(nom):
		return
	var e := InputEventAction.new()
	e.action = nom
	e.pressed = appuye
	e.strength = 1.0 if appuye else 0.0
	Input.parse_input_event(e)

func _appuyer_action(nom: String, tenue_images := 2) -> void:
	_action_ev(nom, true)
	await LT.images(self, tenue_images)
	_action_ev(nom, false)
	await process_frame

func _clic(bouton: MouseButton, appuye: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = bouton
	e.pressed = appuye
	e.position = Vector2(240, 135)
	e.global_position = e.position
	Input.parse_input_event(e)

func _cliquer(bouton: MouseButton, tenue_images := 3) -> void:
	_clic(bouton, true)
	await LT.images(self, tenue_images)
	_clic(bouton, false)
	await process_frame

func _relacher_tout() -> void:
	for a in ["avant", "arriere", "gauche", "droite", "course", "accroupi", "main_droite", "main_gauche"]:
		_action_ev(a, false)
	_clic(MOUSE_BUTTON_LEFT, false)
	_clic(MOUSE_BUTTON_RIGHT, false)

## Après chaque action : touches relâchées, fenêtres fermées (Échap tant que l'arbre est en pause ou qu'un dialogue reste ouvert), vie.
func _rendre_la_main() -> void:
	_relacher_tout()
	_menu_autorise = true
	for k in 8:
		if not paused and not (is_instance_valid(j) and j.en_dialogue):
			break
		await _taper(KEY_ESCAPE)
		await LT.images(self, 6)
	_menu_autorise = false
	_transition = false
	if is_instance_valid(j) and not j.mort and rng.randf() < 0.7:
		j.vie = j.vie_max
		j.mana = j.mana_max
		j.vigueur = j.vigueur_max

func _viser(p: Vector3) -> void:
	var v: Vector3 = p - j.camera.global_position
	j.rotation.y = atan2(-v.x, -v.z)
	j.tete.rotation.x = clampf(atan2(v.y, Vector2(v.x, v.z).length()), -1.0, 0.6)

func _sol(x: float, z: float) -> Vector3:
	return Vector3(x, m.hauteur(x, z) + 0.15, z)

func _rentrer() -> void:
	_bascule_outil = true
	if m.tertre != null and m.tertre.dedans:
		m.tertre._basculer(false)
	if m.grotte_acces != null and m.grotte_acces.dedans:
		m.grotte_acces.montrer(false)
		m._sous_terre(false)
	_bascule_outil = false
	j.global_position = m.depart_joueur
	j.velocity = Vector3.ZERO
	lieu = "dehors"

func _plus_proche_vivant(dmax := 40.0) -> Node3D:
	var best: Node3D = null
	var dbest := dmax
	for id in m.draugrs:
		var e = m.draugrs[id]
		if is_instance_valid(e) and e is Node3D and e.has_method("vivant") and e.vivant():
			var d := (e as Node3D).global_position.distance_to(j.global_position)
			if d < dbest:
				dbest = d
				best = e
	return best

# ------------------------------------------------------------------------------------------------ actions

func _a_marcher() -> void:
	if lieu != "dehors":
		await _sortir_lieu()
	var cible := _sol(rng.randf_range(-rayon, rayon), rng.randf_range(-rayon, rayon))
	var course := rng.randf() < 0.5
	_action_ev("course", course)
	_action_ev("avant", true)
	var t := Time.get_ticks_msec()
	var p0 := j.global_position
	var t_bloque := Time.get_ticks_msec()
	var duree_ms := rng.randi_range(6000, 20000)
	while Time.get_ticks_msec() - t < duree_ms:
		var v := cible - j.global_position
		v.y = 0.0
		if v.length() < 2.0:
			break
		j.rotation.y = atan2(-v.x, -v.z)
		await LT.images(self, 10)
		if j.global_position.distance_to(p0) > 1.5:
			p0 = j.global_position
			t_bloque = Time.get_ticks_msec()
		elif Time.get_ticks_msec() - t_bloque > 2500:
			await _appuyer_action("saut")
			if Time.get_ticks_msec() - t_bloque > 6000:   # coincé : on le pose plus loin (compté)
				compte_actions["marcher_coince"] = int(compte_actions.get("marcher_coince", 0)) + 1
				j.global_position = _sol(j.global_position.x + v.normalized().x * 6.0, j.global_position.z + v.normalized().z * 6.0)
				t_bloque = Time.get_ticks_msec()
	_action_ev("avant", false)
	_action_ev("course", false)

func _a_mouvements() -> void:
	var n := rng.randi_range(4, 14)
	for k in n:
		match rng.randi_range(0, 6):
			0: await _appuyer_action("saut")
			1: await _appuyer_action("esquive")
			2: await _appuyer_action("accroupi")
			3: await _appuyer_action("vue")
			4: await _appuyer_action("torche")
			5: await _appuyer_action("aide")
			6:
				_action_ev(["gauche", "droite", "arriere"][rng.randi_range(0, 2)], true)
				await LT.images(self, rng.randi_range(5, 40))
				_relacher_tout()
		await LT.images(self, rng.randi_range(1, 30))
	if j.accroupi:
		await _appuyer_action("accroupi")
	if j.troisieme and rng.randf() < 0.5:
		await _appuyer_action("vue")

## Vague d'ennemis (draugrs de types mêlés, quelquefois un mage ou un troll à IA propre) puis combat au corps à corps et à la magie.
func _a_combat() -> void:
	var viv := LT.ennemis(m, "lt_").x   # le monde en a déjà ~20 (crypte, grotte, camps) : on ne borne que ceux du bot
	var n := clampi(rng.randi_range(3, 8), 0, maxi(0, max_ennemis - viv))
	_vague += 1
	_transition = true
	for i in n:
		var a := rng.randf() * TAU
		var d := rng.randf_range(6.0, 11.0)
		var p: Vector3 = j.global_position + Vector3(cos(a) * d, 0.0, sin(a) * d)
		if lieu == "dehors":
			p = _sol(p.x, p.z)
		else:
			p.y = j.global_position.y + 0.3
		var ident := "lt_v%d_%d" % [_vague, i]
		var r := rng.randf()
		if r < 0.08:
			m.creer_ennemi(m.script_ia("mage_nordique"), p, a + PI, {"ident": ident})
		elif r < 0.12:
			m.creer_ennemi(m.script_ia("troll_givre"), p, a + PI, {"ident": ident})
		else:
			var e: Node = m.creer_draugr(["guerrier", "sbire", "sbire"][rng.randi_range(0, 2)], p, a + PI, false, {"ident": ident})
			if lieu == "dehors":
				e.set_meta("exterieur", true)
		_nb_ennemis_crees += 1
		await process_frame
	_transition = false
	await _combattre(rng.randf_range(15.0, 35.0))
	# les survivants de la vague sont achevés (la population reste bornée ; la mort passe par le vrai chemin du coup)
	await LT.achever_ennemis(self, m, j, "lt_", 2, 1)   # lot E1 : le registre change pendant les attentes

func _combattre(secondes: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < int(secondes * 1000.0):
		var e := _plus_proche_vivant(30.0)
		if e == null:
			break
		_viser(e.global_position + Vector3(0, 1.1, 0))
		var d := e.global_position.distance_to(j.global_position)
		_action_ev("avant", d > 2.2)
		var r := rng.randf()
		if r < 0.55:
			await _cliquer(MOUSE_BUTTON_LEFT, 2 if rng.randf() < 0.75 else rng.randi_range(20, 45))   # léger / puissant (clic maintenu)
		elif r < 0.7:
			await _cliquer(MOUSE_BUTTON_RIGHT, rng.randi_range(10, 40))   # garde / parade
		elif r < 0.8:
			await _taper([KEY_1, KEY_2, KEY_3, KEY_4, KEY_5][rng.randi_range(0, 4)])   # change de main pendant le combat
		elif r < 0.88:
			await _appuyer_action("esquive")
		else:
			await _lancer_sort(rng.randi_range(10, 50))
		await LT.images(self, rng.randi_range(1, 12))
		if rng.randf() < 0.05:
			j.vie = j.vie_max
	_action_ev("avant", false)

func _lancer_sort(images_tenues: int) -> void:
	var magie: Node = j.mains.magie
	if magie == null:
		return
	if rng.randf() < 0.6:
		magie.raccourci(rng.randi_range(0, 9))
	var main: String = ["gauche", "droite"][rng.randi_range(0, 1)]
	var deux := rng.randf() < 0.3
	magie.appuyer(main)
	if deux:
		magie.appuyer("droite" if main == "gauche" else "gauche")
	await LT.images(self, images_tenues)
	magie.relacher(main)
	if deux:
		magie.relacher("droite" if main == "gauche" else "gauche")

func _a_sorts() -> void:
	var e := _plus_proche_vivant(30.0)
	for k in rng.randi_range(3, 10):
		if e != null and is_instance_valid(e):
			_viser(e.global_position + Vector3(0, 1.1, 0))
		else:
			j.rotation.y = rng.randf() * TAU
		if rng.randf() < 0.3:
			await _appuyer_action(["telekinesie", "repulsion", "levitation", "attraction", "rayon_noir", "arret_temps"][rng.randi_range(0, 5)], rng.randi_range(2, 30))
		else:
			await _lancer_sort(rng.randi_range(5, 60))
		await LT.images(self, rng.randi_range(2, 20))

func _a_armes_rapides() -> void:
	var touches := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0]
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < rng.randi_range(2000, 6000):
		_touche(touches[rng.randi_range(0, 9)], true)
		if rng.randf() < 0.4:
			_clic(MOUSE_BUTTON_LEFT, true)
		await LT.images(self, rng.randi_range(1, 8))
		for k in touches:
			_touche(k, false)
		_clic(MOUSE_BUTTON_LEFT, false)
		await LT.images(self, rng.randi_range(0, 6))

func _ids_tenables() -> Array:
	var ui = m.get("inventaire_ui")
	var l: Array = []
	if ui == null:
		return l
	var inv = j.inventaire
	for id in (inv.objets as Dictionary).keys():
		if ui.tenable(String(id)):
			l.append(String(id))
	for s in ["vide", "torche", "epee", "bouclier"]:
		l.append(s)
	return l

func _a_equiper_animation() -> void:
	var ui = m.get("inventaire_ui")
	if ui == null:
		return
	var ids := _ids_tenables()
	for k in rng.randi_range(2, 6):
		_clic(MOUSE_BUTTON_LEFT, true)
		await LT.images(self, rng.randi_range(1, 10))
		var id: String = ids[rng.randi_range(0, ids.size() - 1)]
		ui.equiper(["gauche", "droite"][rng.randi_range(0, 1)], id)
		await LT.images(self, rng.randi_range(0, 4))
		_clic(MOUSE_BUTTON_LEFT, false)
		await LT.images(self, rng.randi_range(5, 40))

func _a_menus() -> void:
	_menu_autorise = true
	var touches := [KEY_TAB, KEY_I, KEY_K, KEY_J, KEY_M, KEY_ESCAPE, KEY_ESCAPE, KEY_T, KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_ENTER, KEY_E]
	for k in rng.randi_range(8, 60):
		await _taper(touches[rng.randi_range(0, touches.size() - 1)], rng.randi_range(1, 3))
		await LT.images(self, rng.randi_range(0, 20))
	_menu_autorise = false

func _a_pnj() -> void:
	if lieu != "dehors":
		await _sortir_lieu()
	var pnj: Array = get_nodes_in_group("villageois").filter(func(v): return is_instance_valid(v) and (v as Node3D).is_inside_tree() and (v as Node3D).visible)
	if pnj.is_empty():
		return
	var v: Node3D = pnj[rng.randi_range(0, pnj.size() - 1)]
	var face := v.global_basis.z
	face.y = 0.0
	j.global_position = v.global_position + face.normalized() * 1.4 + Vector3(0, 0.15, 0)
	j.velocity = Vector3.ZERO
	await LT.images(self, 3)
	_viser(v.global_position + Vector3(0, 1.5, 0))
	_menu_autorise = true
	for k in rng.randi_range(1, 25):     # E en rafale (T15) et choix au hasard
		await _taper([KEY_E, KEY_E, KEY_E, KEY_1, KEY_2, KEY_DOWN, KEY_ENTER, KEY_ESCAPE][rng.randi_range(0, 7)], 1)
		await LT.images(self, rng.randi_range(0, 30))
	_menu_autorise = false

func _a_interieur() -> void:
	if m.get("village") == null or (m.village.interieurs as Array).is_empty():
		return
	if lieu != "dehors":
		await _sortir_lieu()
	var ib: Node3D = m.village.interieurs[rng.randi_range(0, m.village.interieurs.size() - 1)]
	_transition = true
	lieu = "interieur:" + String(ib.get("id"))
	j.global_position = ib.to_global(Vector3(0.0, float(ib.get("sol_y")) + 0.05, 0.6))
	j.velocity = Vector3.ZERO
	await LT.images(self, 10)
	_transition = false
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < rng.randi_range(5000, 20000):
		j.rotation.y = rng.randf() * TAU
		_action_ev("avant", rng.randf() < 0.6)
		await LT.images(self, rng.randi_range(10, 40))
		if rng.randf() < 0.3:
			await _taper_e_hors_menu("interieur")
		_action_ev("avant", false)
	await _sortir_lieu()

## Crypte / grotte : la vraie porte (joueur posé devant, E) ; si l'entrée n'a pas eu lieu en 4 s, l'outil appelle _passer (compté).
func _a_crypte() -> void:
	await _donjon(m.tertre, "crypte")

func _a_grotte() -> void:
	await _donjon(m.grotte_acces, "grotte")

func _donjon(acces: Node3D, nom: String) -> void:
	if acces == null:
		return
	if lieu != "dehors":
		await _sortir_lieu()
	j.global_position = acces.porte_dehors + Vector3(0, 0.2, 0)
	j.rotation.y = acces.orientation + PI
	j.velocity = Vector3.ZERO
	await LT.images(self, 5)
	_transition = true
	_bascule_outil = true
	await _taper_e_hors_menu("porte")
	var t := Time.get_ticks_msec()
	while not acces.dedans and Time.get_ticks_msec() - t < 10000:   # 1re entrée : la grotte s'intègre d'un coup (image de ~1,6 s)
		await process_frame
	if not acces.dedans:
		compte_actions[nom + "_par_passer"] = int(compte_actions.get(nom + "_par_passer", 0)) + 1
		acces._passer(true)
		t = Time.get_ticks_msec()
		while not acces.dedans and Time.get_ticks_msec() - t < 30000:
			await process_frame
	_bascule_outil = false
	if not acces.dedans:
		_anomalie(nom + "_entree_impossible", "dedans=%s pos=%s pause=%s" % [acces.dedans, j.global_position, paused])
		_transition = false
		return
	lieu = nom
	await LT.secondes(self, 1.5)
	_transition = false
	# exploration : marche vers des points proches, combat contre ce qui se présente
	var t2 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t2 < rng.randi_range(15000, 45000) and acces.dedans:
		var e := _plus_proche_vivant(14.0)
		if e != null:
			await _combattre(rng.randf_range(4.0, 10.0))
		else:
			j.rotation.y = rng.randf() * TAU
			_action_ev("avant", true)
			_action_ev("course", rng.randf() < 0.5)
			await LT.images(self, rng.randi_range(30, 120))
			_relacher_tout()
		if rng.randf() < 0.1:
			await _taper_e_hors_menu("donjon")
	await _sortir_lieu()

func _sortir_lieu() -> void:
	_transition = true
	_bascule_outil = true
	if lieu == "crypte" and m.tertre.dedans:
		m.tertre._passer(false)
		var t := Time.get_ticks_msec()
		while m.tertre.dedans and Time.get_ticks_msec() - t < 8000:
			await process_frame
	elif lieu == "grotte" and m.grotte_acces.dedans:
		m.grotte_acces._passer(false)
		var t := Time.get_ticks_msec()
		while m.grotte_acces.dedans and Time.get_ticks_msec() - t < 8000:
			await process_frame
	elif lieu.begins_with("interieur"):
		# dehors, à > 60 m du village : l'intérieur paresseux est libéré (interieur.gd DIST_DECHARGE) ; on revient ensuite par la marche
		j.global_position = _sol(rng.randf_range(-rayon, -40.0), rng.randf_range(-rayon, -40.0))
		j.velocity = Vector3.ZERO
	await LT.secondes(self, 1.2)
	if (m.tertre != null and m.tertre.dedans) or (m.grotte_acces != null and m.grotte_acces.dedans):
		_anomalie("sortie_lieu_ratee", "%s (crypte.dedans=%s grotte.dedans=%s pos=%s)" % [lieu, m.tertre != null and m.tertre.dedans, m.grotte_acces != null and m.grotte_acces.dedans, j.global_position])
		_rentrer()
	lieu = "dehors"
	_transition = false
	_bascule_outil = false

func _a_ramasser_jeter() -> void:
	var inv = j.inventaire
	if inv.nombre("potion_soin") < 2:
		inv.ajouter("potion_soin", 3)
	var n := rng.randi_range(1, 3)
	var res := Lacher.lacher(j, m.hud, "potion_soin", n)
	await LT.images(self, 20)
	if res != "":
		return
	# reprendre le sac : on le regarde et on appuie sur E (fenêtre de butin), puis R (tout prendre) ou Échap
	var sacs := get_nodes_in_group("corps_butin")
	var proche: Node3D = null
	for s in sacs:
		if is_instance_valid(s) and (s as Node3D).global_position.distance_to(j.global_position) < 3.0:
			proche = s
	if proche != null:
		_viser(proche.global_position)
		_menu_autorise = true
		await _taper(KEY_E)
		await LT.images(self, rng.randi_range(5, 30))
		await _taper([KEY_R, KEY_ESCAPE, KEY_E][rng.randi_range(0, 2)])
		await LT.images(self, 10)
		_menu_autorise = false

func _a_telekinesie() -> void:
	var objs := get_nodes_in_group("telekinesable").filter(func(o): return is_instance_valid(o) and (o as Node3D).is_inside_tree())
	if not objs.is_empty() and lieu == "dehors":
		var o: Node3D = objs[rng.randi_range(0, objs.size() - 1)]
		if o.global_position.distance_to(Vector3.ZERO) < 300.0:
			j.global_position = _sol(o.global_position.x + 2.5, o.global_position.z)
			_viser(o.global_position)
	await _appuyer_action("telekinesie")
	await LT.images(self, 5)
	_action_ev("main_gauche", true)
	await LT.images(self, rng.randi_range(20, 120))
	j.rotation.y += rng.randf_range(-1.0, 1.0)
	_action_ev("main_gauche", false)
	await _cliquer(MOUSE_BUTTON_LEFT, 2)   # lancer
	await LT.images(self, 30)
	await _appuyer_action("telekinesie")   # rend la main d'avant

func _a_sauvegarde() -> void:
	var r := rng.randf()
	if r < 0.5:
		await _appuyer_action("sauvegarde_rapide")
	elif r < 0.85:
		m.autosauvegarder(true)            # chemin asynchrone du jeu (fil d'écriture), jamais couvert par la suite (E §3.3)
	elif _f9:
		await _appuyer_action("chargement_rapide")
		await LT.secondes(self, 10.0)
		if not is_instance_valid(m):
			m = current_scene as Node3D
			j = m.joueur if m != null else null
			_anomalie("monde_recharge", "F9 : référence du monde remplacée")
	else:
		m.sauvegarder()
	await LT.secondes(self, 1.0)

func _a_mort() -> void:
	if j.mort:
		return
	j.recevoir_coup(j.vie + 500.0, j.global_position + Vector3(1, 0, 0), {})
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < 20000:
		await process_frame
		if not j.mort and Time.get_ticks_msec() - t > 2000:
			break
	lieu = "dehors"
	if m.tertre != null and m.tertre.dedans:
		lieu = "crypte"

func _changer_meteo() -> void:
	var met: Node = m.get_node_or_null("Meteo")
	if met == null or not met.has_method("forcer"):
		return
	var etats: Array = Meteo.ETATS.keys()
	var e: String = etats[rng.randi_range(0, etats.size() - 1)]
	met.forcer(e)
	print("LT METEO %s t=%.0f s" % [e, _ecoule()])

# ------------------------------------------------------------------------------------------------ verdict

## Critères (ECHEC si un seul est vrai) :
##  - SCRIPT ERROR > 0 pendant la session (les ERROR moteur sont comptées et listées, échec seulement avec --strict) ;
##  - une anomalie d'invariant (time_scale, pause, dialogue, mort, bornes, entrée/sortie de lieu) ;
##  - orphelins au dernier relevé > référence + max(5, 1 %) ; référence = max de la 1re moitié (≥ 4 relevés), car le jeu en garde
##    ~450 hors de l'arbre par conception et la grotte y ajoute ses copies d'ennemis préparées à la 1re entrée ;
##  - nœuds en hausse continue : pente de la 2e moitié > 0,5 % de la référence par heure ET dernier relevé > référence + 5 % ;
##  - mémoire statique : pente de la 2e moitié > 1 Mo / 10 min (C §5.5), si mesurée (> 0) ;
##  - objets moteur (OBJECT_COUNT) : pente de la 2e moitié > 1 % de la référence par heure ;
##  - images > 250 ms hors transitions > 1 par 10 min en moyenne.
## La 2e moitié seulement (après chauffe) ; une session de moins de 10 relevés donne des pentes indicatives (« court »).
func _verdict() -> void:
	var echecs: Array[String] = []
	var court := s_t.size() < 10
	var moitie := s_t.size() / 2
	var t2 := s_t.slice(moitie)
	var pn := LT.pente(t2, s_noeuds.slice(moitie)) * 60.0
	var pm := LT.pente(t2, s_mem.slice(moitie)) * 10.0
	var po := LT.pente(t2, s_obj.slice(moitie)) * 60.0
	var pr := LT.pente(t2, s_res.slice(moitie)) * 60.0
	var pv := LT.pente(t2, s_video.slice(moitie)) * 60.0
	var ref_n := float(_ref.get("noeuds", 1))
	var ref_o := float(_ref.get("objets", 1))
	if err.script_err > 0:
		echecs.append("SCRIPT ERROR : %d" % err.script_err)
	if LT.arg("strict") != "" and err.moteur_err > 0:
		echecs.append("ERROR moteur : %d (--strict)" % err.moteur_err)
	for a in anomalies:
		echecs.append("invariant %s ×%d (1re pendant « %s » %s)" % [a, anomalies[a][0], anomalies[a][1], anomalies[a][2]])
	# orphelins : le jeu en garde hors de l'arbre par conception, et la 1re entrée dans la grotte ajoute son lot de copies d'ennemis
	# préparées (GrotteJeu._preparer_ennemis) : référence = MAX de la 1re moitié des relevés (≥ 4 relevés), sinon celle d'après stabilisation
	var ref_orph := int(_ref["orphelins"])
	if s_orph.size() >= 4:
		for k in moitie:
			ref_orph = maxi(ref_orph, int(s_orph[k]))
	if not s_orph.is_empty() and not LT.orphelins_ok(int(s_orph[-1]), ref_orph):
		echecs.append("orphelins au dernier relevé : %d (référence %d) — liste : lignes après « LT ORPHELINS »" % [s_orph[-1], ref_orph])
		print("LT ORPHELINS (Node.print_orphan_nodes ; référence %d, au repos %d) :" % [ref_orph, _ref["orphelins"]])
		Node.print_orphan_nodes()
	if court:
		print("LT BILAN pentes NON évaluées (moins de 10 relevés : lancer au moins 10 périodes pour juger nœuds / mémoire / objets)")
	elif not s_noeuds.is_empty() and pn > ref_n * 0.005 and float(s_noeuds[-1]) > ref_n * 1.05:
		echecs.append("nœuds en hausse : %+.0f /h (réf %d, fin %d)" % [pn, int(ref_n), s_noeuds[-1]])
	if not court and not s_mem.is_empty() and float(s_mem[-1]) > 0.0 and pm > 1.0:
		echecs.append("mémoire statique : %+.2f Mo / 10 min" % pm)
	if not court and po > ref_o * 0.01:
		echecs.append("objets moteur en hausse : %+.0f /h (réf %d)" % [po, int(ref_o)])
	var minutes := maxf(_ecoule() / 60.0, 1.0)
	if _tot_250 > maxi(1, int(minutes / 10.0)):
		echecs.append("images > 250 ms hors transitions : %d en %.0f min" % [_tot_250, minutes])
	print("LT BILAN durée %.0f s, %d relevés, actions %s" % [_ecoule(), s_t.size(), compte_actions])
	print("LT BILAN ennemis créés %d (vagues %d), pire image %.0f ms (pendant « %s »), images > 250 ms : %d hors transitions, %d en transition" % [_nb_ennemis_crees, _vague, _pire_ms, _pire_action, _tot_250, _tot_250_transition])
	print("LT BILAN pentes 2e moitié : nœuds %+.0f /h  objets %+.0f /h  ressources %+.0f /h  mem %+.2f Mo/10 min  vidéo %+.1f Mo/h%s" % [pn, po, pr, pm, pv, "  (COURT : indicatif)" if court else ""])
	if not s_t.is_empty():
		print("LT BILAN référence → fin : nœuds %d → %d  objets %d → %d  ressources %d → %d  mem %.1f → %.1f Mo  FPS moyen %.1f" % [_ref["noeuds"], s_noeuds[-1], _ref["objets"], s_obj[-1], _ref["ressources"], s_res[-1], _ref["mem_statique_mo"], s_mem[-1], _moy(s_fps)])
	print("LT BILAN erreurs : ", err.resume())
	for d in err.distincts(15):
		print("LT ERREUR ×%d %s" % [d[0], d[1]])
	for p in err.premiers.slice(0, 10):
		print("LT ERREUR_PREMIERE [%s] pendant « %s » : %s" % [p[0], p[2], p[1]])
	if echecs.is_empty():
		print("LT VERDICT OK")
	else:
		for e in echecs:
			print("LT ECHEC ", e)
		print("LT VERDICT ECHEC (%d critères)" % echecs.size())
	csv.close()
	quit(0 if echecs.is_empty() else 1)

func _moy(a: Array) -> float:
	var s := 0.0
	for x in a:
		s += float(x)
	return s / maxf(a.size(), 1)
