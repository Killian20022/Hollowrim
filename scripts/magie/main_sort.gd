class_name MainSort
extends Node
## Magie du joueur et des deux mains (point d'accroche UNIQUE dans mains.gd : `mains.magie`). Docs : docs/MAGIE.md.
##   - EquipementMains : contenu de chaque main (arme, sort, bouclier, torche, vide, deux mains) et règles de
##     compatibilité data-driven (data/magie/regles_mains.json) ; raccourcis 1-0 (data/magie/raccourcis.json).
##   - Entrées : action « main_droite » (clic gauche) → main droite ; « main_gauche » (clic droit) → main gauche, SAUF si la
##     règle « garde » s'applique (main gauche vide / torche / bouclier et épée à droite…) : clic droit = GARDE comme avant.
##     Maintien = charger / canaliser ; relâcher = sort chargé ; les deux boutons dans la fenêtre de synchronisation
##     (0,15 s) avec le même sort = DOUBLE INCANTATION.
##   - Incantation (une par main) : machine à états ; LanceurSorts : exécution ; Elements / Statuts : dégâts, statuts,
##     réactions, combos (chemin unique DegatsCombat.appliquer).
##   - Poses FPS des mains qui incantent (PosesIncantation) appliquées APRÈS la pose de l'épée (mains.avancer), par
##     IK + orientation de la main + doigts : le geste de l'épée n'est jamais modifié.
##   - Contrat visuel : EffetsMagie (agent effets) ; HUD : signaux / propriétés du joueur (joueur.gd).

const MAINS := ["gauche", "droite"]
const ORIENTATION := preload("res://scripts/orientation_main.gd")

var mains: Node3D
var joueur: CharacterBody3D
var eq: EquipementMains
var lanceur: LanceurSorts
var inc := {"gauche": Incantation.new(), "droite": Incantation.new()}
## Transition repos → charge → lancer / jet → fin de chaque main (TransitionSort, docs/MAGIE_TRANSITIONS.md) : lue par les runes, l'aura
## et les effets de lancer ; mise à jour à chaque image par `_maj_transition`.
var transitions := {"gauche": TransitionSort.new(), "droite": TransitionSort.new()}
## Recharges en cours {id_sort: s restantes} (lu par le HUD).
var recharges := {}
## Enchantement de la lame : {"sort": DonneesSort, "reste": s} ou vide.
var enchantement := {}
## Dernière raison de refus par main (HUD : « pourquoi c'est indisponible »).
var refus := {"gauche": "", "droite": ""}
var horloge := 0.0
## Journal des événements (tests) : [[horloge, texte]].
var journal: Array = []
var regles := {}

var paume := {"gauche": null, "droite": null}
## 3e personne (scripts/corps_mains_tps.gd, via definir_paumes_effets) : paumes du CORPS visible d'où partent auras, runes, jets
## et projectiles ; null = paumes des mains FPS (`paume`, qui restent posées par _poser_mains).
var paumes_effets := {"gauche": null, "droite": null}
var _orient := {"gauche": null, "droite": null}
var _pose := {"gauche": {}, "droite": {}}
var _xf := {"gauche": Transform3D(), "droite": Transform3D()}
var _xf_ok := {"gauche": false, "droite": false}
var _repere_main := {"gauche": Basis(), "droite": Basis()}
var _doigts_repos := {}
## Modèle du bouclier tenu (celui de mains.gd, bouclier_nordique.glb) : gardé ici pour l'ancienne interface (tests).
var _bouclier: Node3D
## Influence de l'IK du bras droit quand un sort occupe la main droite : monte et retombe en fondu (pas de saut entre
## le clip de l'épée et la pose d'incantation).
var _infl_d := 0.0
var _infl_d_lin := 0.0
## Durée du fondu de l'IK droite (s).
const FONDU_IK_D := 0.3
var _aura := {"gauche": 0.0, "droite": 0.0}
var _ecole_aura := {"gauche": "", "droite": ""}
var _runes := {"gauche": null, "droite": null}
## Flammes de l'aura de feu en tenue « runes » (fraction de leur taille) : la boule tenue reste lisible.
const ECHELLE_FLAMMES_TENUE := 0.6
## Tenue « runes » : l'énergie flotte au creux de la main, plus loin de la paume (m, le long de sa normale), entre le
## pouce et les doigts courbés autour d'elle ; fondu `_paume_k` (0..1) pour que lancer reparte de la paume, sans saut.
const ECART_TENUE := 0.058
var _paume_base := {"gauche": Vector3.ZERO, "droite": Vector3.ZERO}
var _paume_n := {"gauche": Vector3.ZERO, "droite": Vector3.ZERO}
var _paume_d := {"gauche": Vector3.ZERO, "droite": Vector3.ZERO}
## … et un peu vers le bout des doigts (m) : la boule passe AU-DESSUS du pouce, sous l'index courbé (références).
const MONTEE_TENUE := 0.055
var _paume_k := {"gauche": 0.0, "droite": 0.0}
## Tenue « runes » : mains gantées un peu plus grandes (échelle de l'os hand_*, doigts compris), comme les mains en
## coupe de bras_feu_1100.jpg (1,25 avant le 2026-10-29 : mains monstrueuses avec les doigts longs) ; fondue avec `_paume_k`, rendue à 1 dès que la main quitte la tenue (épée, torche…).
const ECHELLE_MAIN_TENUE := 1.1
var _os_main := {"gauche": -1, "droite": -1}
## Tenue « runes » : épaule déplacée (repère CAMÉRA, m, main gauche ; miroir en X à droite) avant l'IK, pour que
## l'avant-bras traverse le coin bas de l'écran (EpauleTenue, scripts/magie/epaule_tenue.gd). Fondu `_epaule_k`.
const EPAULE_TENUE := Vector3(-0.15, 0.0, 0.08)
## … et pôle du coude (repère caméra) : coude bas et en dehors, à peu près à la profondeur du poignet.
const COUDE_TENUE := Vector3(-0.9, -0.45, -0.3)
var _epaule_k := {"gauche": 0.0, "droite": 0.0}
var _epaules: SkeletonModifier3D
var _echelle_main := {"gauche": 1.0, "droite": 1.0}
## Respiration de la tenue « runes » (poignet qui monte et descend, doigts qui jouent) ; les tests de raccord au repos
## (test_articulations_magie) la coupent : la pose de repos doit y être fixe pour être comparée.
var souffle_tenue := true
## Fondus d'entrée et de sortie de la tenue (s) : poids `_tenue_w` (pose, épaule, pôle du coude, main agrandie, griffe).
const ENTREE_TENUE := 0.5
const SORTIE_TENUE := 0.3
var _tenue_w := {"gauche": 0.0, "droite": 0.0}
var _arme_enchantee: Node3D
## Gestes des bras capturés (Mixamo) : lancer, charge, jet tenu, double incantation, zone (gestes_magie.gd).
var gestes := GestesMagie.new()
## Télékinésie (sort « telekinesie », scripts/magie/telekinesie.gd) : null avec --sans-telekinesie.
var tk: Telekinesie
## Main gauche d'avant le raccourci de test de la télékinésie (touche X), rendue au second appui.
var _avant_tk := ""
## Sorts de l'esprit (Répulsion, Lévitation d'ennemi, Attraction ; scripts/magie/sorts_esprit.gd) : null avec --sans-sorts-esprit.
var esprit: SortsEsprit
## Raccourcis de test des sorts de l'esprit (action -> id du sort), main gauche comme la télékinésie.
const RACCOURCIS_ESPRIT := {"repulsion": KEY_G, "levitation": KEY_N, "attraction": KEY_U}
## Pôle du coude de chaque main (lissé : pas de saut du coude entre un geste capturé et une pose fixe).
var _pole := {"gauche": Vector3(-0.75, -0.55, 0.25), "droite": Vector3(0.75, -0.55, 0.25)}

func _ready() -> void:
	name = "Magie"
	joueur = mains.joueur
	if joueur.get("est_local") != false:   # coop : l'avatar d'un autre joueur ne devient pas « le joueur » des éléments
		Elements.joueur = joueur
	ReseauProjectiles.installer()
	regles = EquipementMains._lire(EquipementMains.FICHIER_REGLES)
	eq = EquipementMains.new(mains.equipement, joueur.inventaire)
	eq.change.connect(_sur_change)
	lanceur = LanceurSorts.new(joueur, "ennemis")
	for m in MAINS:
		inc[m].main = m
	_actions()
	_preparer_os()
	joueur.touche.connect(_sur_touche)
	if Telekinesie.actif:
		tk = Telekinesie.new(self)
		add_child(tk)
	ArretTemps.obtenir()   # le gestionnaire du sort spécial écoute le réseau dès le chargement (l'hôte valide les demandes des invités)
	if SortsEsprit.actif:
		esprit = SortsEsprit.new(self)
		add_child(esprit)
	_signaler()

## Actions reconfigurables (InputMap) : main_droite, main_gauche, raccourci_1 … raccourci_0.
func _actions() -> void:
	var boutons := {"main_droite": MOUSE_BUTTON_LEFT, "main_gauche": MOUSE_BUTTON_RIGHT}
	for a in boutons:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
			var e := InputEventMouseButton.new()
			e.button_index = boutons[a]
			InputMap.action_add_event(a, e)
	if Telekinesie.actif and not InputMap.has_action("telekinesie"):   # raccourci de test (Touches : remappable)
		InputMap.add_action("telekinesie")
		var et := InputEventKey.new()
		et.physical_keycode = KEY_X
		InputMap.action_add_event("telekinesie", et)
	if SortsEsprit.actif:
		for a in RACCOURCIS_ESPRIT:
			if not InputMap.has_action(a):   # raccourcis de test (Touches : remappables)
				InputMap.add_action(a)
				var ek := InputEventKey.new()
				ek.physical_keycode = RACCOURCIS_ESPRIT[a]
				InputMap.action_add_event(a, ek)
	if not InputMap.has_action(ArretTemps.ID):   # raccourci du sort spécial « Arrêt du temps » (Touches : remappable)
		InputMap.add_action(ArretTemps.ID)
		var ea := InputEventKey.new()
		ea.physical_keycode = KEY_Z
		InputMap.action_add_event(ArretTemps.ID, ea)
	if RayonNoir.actif and not InputMap.has_action(RayonNoir.ID):   # raccourci de test du rayon noir (Touches : remappable)
		InputMap.add_action(RayonNoir.ID)
		var er := InputEventKey.new()
		er.physical_keycode = KEY_Y
		InputMap.action_add_event(RayonNoir.ID, er)
	var touches := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0]
	for i in touches.size():
		var a := "raccourci_%d" % ((i + 1) % 10)
		if not InputMap.has_action(a):
			InputMap.add_action(a)
			var e := InputEventKey.new()
			e.physical_keycode = touches[i]
			InputMap.action_add_event(a, e)

# ------------------------------------------------------------------ entrées

## Appelé par mains._unhandled_input AVANT l'épée : vrai = l'événement est pris par la magie (l'épée ne le voit pas).
func intercepter(e: InputEvent) -> bool:
	if (e is InputEventKey and not e.echo) or e is InputEventJoypadButton:   # manette : croix = raccourcis 1 à 4 (scripts/manette.gd)
		if e.is_pressed():
			for i in 10:
				if e.is_action_pressed("raccourci_%d" % ((i + 1) % 10)):
					raccourci(i)
					return true
			if tk != null and InputMap.has_action("telekinesie") and e.is_action_pressed("telekinesie"):
				raccourci_telekinesie()
				return true
			if RayonNoir.actif and InputMap.has_action(RayonNoir.ID) and e.is_action_pressed(RayonNoir.ID):
				raccourci_sort_gauche(RayonNoir.ID)
				return true
			if InputMap.has_action(ArretTemps.ID) and e.is_action_pressed(ArretTemps.ID):
				raccourci_sort_gauche(ArretTemps.ID)
				return true
			if esprit != null:
				for a in RACCOURCIS_ESPRIT:
					if InputMap.has_action(a) and e.is_action_pressed(a):
						raccourci_sort_gauche(a)
						return true
		if e is InputEventKey:
			return false
	# télékinésie : la molette rapproche / éloigne l'objet tenu
	if tk != null and e is InputEventMouseButton and e.is_pressed() and (e as InputEventMouseButton).button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		for m in MAINS:
			if tk.tient(m):
				var st := eq.sort(m)
				var e2: Dictionary = tk.tenue[m]
				var pas := Telekinesie.PAS_MOLETTE * (1.0 if (e as InputEventMouseButton).button_index == MOUSE_BUTTON_WHEEL_UP else -1.0)
				e2["dist"] = clampf(float(e2["dist"]) + pas, st.distance_min, st.distance_max)
				return true
	if not (e is InputEventMouseButton or e is InputEventKey or e is InputEventJoypadButton or e is InputEventJoypadMotion):
		return false
	if e is InputEventJoypadMotion and not Manette.changement(e):
		return e.is_action("main_droite") or e.is_action("main_gauche")   # gâchette tenue : seuls l'appui et le relâchement comptent
	if e.is_action("main_droite"):
		var cat := eq.categorie("droite")
		if cat.begins_with("arme"):
			if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				return false   # l'épée lit le clic gauche elle-même (mains.gd)
			if e.is_pressed():
				mains.entrees.appuyer()
			else:
				mains.entrees.relacher()
			return true
		if cat == "sort":
			if e.is_pressed():
				appuyer("droite")
			else:
				relacher("droite")
		return true   # main vide, bouclier… : rien (jamais une « épée invisible »)
	if e.is_action("main_gauche"):
		if eq.clic_droit_garde():
			return false   # garde (lue par garde_tenue)
		if eq.categorie("gauche") == "sort":
			if e.is_pressed():
				appuyer("gauche")
			else:
				relacher("gauche")
		return true
	return false

## Garde demandée (lue par mains.avancer) : bouton de la main gauche tenu ET règle « garde » de regles_mains.json.
func garde_tenue() -> bool:
	return eq.clic_droit_garde() and Input.is_action_pressed("main_gauche")

## Arme qui pare (le bouclier s'il est porté) : lu par mains.defendre.
func arme_de_garde(defaut: DonneesArme) -> DonneesArme:
	return eq.arme_de_garde(defaut)

func raccourci(i: int) -> void:
	var conso := eq.conso_du_raccourci(i)
	if conso != "":   # potion / nourriture : utilisée sans toucher aux mains ni couper l'incantation
		utiliser_conso(conso)
		return
	_ranger_arc()
	for m in MAINS:
		_couper(m, false)
	var refuses := eq.raccourci(i)
	for r in refuses:
		_refuser(r[0], r[1])
	if i < eq.raccourcis.size():
		_noter("raccourci %s : %s" % [eq.raccourcis[i].get("touche", ""), eq.raccourcis[i].get("nom", "")])

## Un choix d'arme / de sort / de main nue range l'arc du joueur s'il est en main (sinon il bloquait tous les changements).
func _ranger_arc() -> void:
	var a: Variant = joueur.get("arc") if joueur != null else null
	if a != null:
		a.ranger_pour_changement()

## Raccourci de test (touche X) : la télékinésie dans la main gauche ; un second appui rend la main d'avant.
func raccourci_telekinesie() -> void:
	if tk == null:
		return
	if not eq.sorts_connus.has("telekinesie"):
		eq.sorts_connus.append("telekinesie")   # période de test : le sort s'apprend d'office avec son raccourci
	var actuel := String(eq.mains["gauche"].get("id", "vide"))
	if actuel == "telekinesie":
		equiper("gauche", _avant_tk if _avant_tk != "" and _avant_tk != "telekinesie" else "vide")
		return
	_avant_tk = actuel
	equiper("gauche", "telekinesie")
	_noter("raccourci télékinésie")

## Raccourci de test d'un sort de l'esprit (touches G / N / U) ou du rayon noir (Y) : dans la main gauche ; un second appui rend la main d'avant.
func raccourci_sort_gauche(id: String) -> void:
	if eq.sort_par_id(id) == null:
		return
	if not eq.sorts_connus.has(id):
		eq.sorts_connus.append(id)   # période de test : le sort s'apprend d'office avec son raccourci
	var actuel := String(eq.mains["gauche"].get("id", "vide"))
	if actuel == id:
		equiper("gauche", _avant_tk if _avant_tk != "" and _avant_tk != id else "vide")
		return
	if not (actuel in SortsEsprit.IDS or actuel == "telekinesie" or actuel == RayonNoir.ID or actuel == ArretTemps.ID):
		_avant_tk = actuel
	equiper("gauche", id)
	_noter("raccourci %s" % id)

## Utilise un consommable (raccourci 1-0) : avis « Potion de soin (reste 2) » ou refus dans le HUD. "" ou la raison.
func utiliser_conso(id: String) -> String:
	var r := Consommables.utiliser(joueur, id)
	var hud: Variant = joueur.get_parent().get("hud") if joueur.get_parent() != null else null
	var a_hud: bool = hud != null and is_instance_valid(hud) and hud.has_method("avis")
	if r != "":
		joueur.action_refusee.emit("droite", r)
		if a_hud:
			hud.avis(r)
		_noter("conso refusée %s : %s" % [id, r])
	else:
		if a_hud:
			hud.avis("%s (reste %d)" % [joueur.inventaire.nom(id), joueur.inventaire.nombre(id)])
		_noter("conso %s" % id)
	return r

func equiper(main: String, quoi: Variant) -> String:
	_ranger_arc()
	_couper(main, false)
	var r := eq.equiper(main, quoi)
	if r != "":
		_refuser(main, r)
	return r

# ------------------------------------------------------------------ incantation

## Appui sur le bouton d'une main qui tient un sort.
func appuyer(main: String) -> void:
	var i: Incantation = inc[main]
	i.tenu = true
	var s := eq.sort(main)
	if s == null:
		return
	if not i.libre():
		if i.etat == Incantation.RECUPERATION:
			i.tampon = horloge
		return
	var raison := _raison_indisponible(main, s)
	if raison == "memoriser":
		i.tampon = horloge   # coup d'épée en cours : l'appui est mémorisé (tampon_sort)
		return
	if raison != "":
		i.tenu = false
		_refuser(main, raison)
		return
	_commencer(main, s)

func relacher(main: String) -> void:
	inc[main].tenu = false

func _commencer(main: String, s: DonneesSort) -> void:
	var i: Incantation = inc[main]
	i.sort = s
	i.changer(Incantation.INCANTE)
	i.tampon = -1.0
	refus[main] = ""
	# double incantation : l'autre main a commencé LE MÊME sort il y a moins de la fenêtre de synchronisation
	var o: Incantation = inc[eq.autre(main)]
	var fenetre := float(regles.get("double", {}).get("fenetre", 0.15))
	if o.etat == Incantation.INCANTE and o.sort == s and o.t <= fenetre and not o.double and not s.double.is_empty():
		o.double = true
		o.meneuse = true
		i.double = true
		i.meneuse = false
		i.t = o.t
		EffetsMagie.double(s.ecole, true)
		_noter("double %s" % s.id)
	_noter("incante %s %s" % [main, s.id])

## "" = possible ; "memoriser" = coup d'épée en cours (appui gardé) ; sinon raison lisible du refus.
func _raison_indisponible(main: String, s: DonneesSort) -> String:
	if joueur.mort or joueur.en_dialogue:
		return "Impossible maintenant."
	if recharges.get(s.id, 0.0) > 0.0:
		return "Recharge : %.1f s" % recharges[s.id]
	if s.portee_mode == DonneesSort.Portee.ARRET_TEMPS:   # sort spécial : TOUTE la mana, barre pleine exigée
		var ra := ArretTemps.refus(joueur)
		if ra != "":
			return ra
	var besoin := (s.cout_par_seconde * 0.25 if s.canalise() else LanceurSorts.cout(s, 0.0)) * Progression.facteur_cout_sort(s.ecole)
	if joueur.mana + 0.001 < besoin:
		return "Pas assez de mana."
	if s.type == DonneesSort.Type.ENCHANT and eq.refus(main, s) != "":
		return eq.refus(main, s)
	# deux sorts différents à la fois : règles « simultane »
	var o: Incantation = inc[eq.autre(main)]
	if o.active() and o.sort != null:
		for r: Dictionary in regles.get("simultane", {}).get("incompatibles", []):
			if (r["a"] == s.id and r["b"] == o.sort.id) or (r["b"] == s.id and r["a"] == o.sort.id):
				return String(r.get("raison", "Incompatible avec l'autre main."))
	# épée + magie : pas de sort pendant un coup d'épée, ni au tout début de sa récupération
	var em: Dictionary = regles.get("epee_magie", {})
	if eq.categorie(eq.autre(main)).begins_with("arme"):
		var c: EtatCombat = mains.combat
		if c.attaque() and not em.get("sort_pendant_attaque", false):
			return "memoriser"
		if c.etat == EtatCombat.RECUPERATION and c.t < float(em.get("sort_apres_recuperation", 0.35)) * float(mains.get("_duree_recup")):
			return "memoriser"
		if c.etat == EtatCombat.DESEQUILIBRE:
			return "Déséquilibré."
	return ""

func _refuser(main: String, raison: String) -> void:
	if raison.begins_with("Pas assez de mana") or raison.begins_with("Mana épuisé"):
		SonsMagie.refus_mana()
	refus[main] = raison
	joueur.action_refusee.emit(main, raison)
	_noter("refus %s : %s" % [main, raison])

## Coupe l'incantation d'une main. `interruption` : par un coup reçu (récupération plus longue, message).
func _couper(main: String, interruption: bool) -> void:
	var i: Incantation = inc[main]
	if i.etat == Incantation.REPOS:
		return
	var s := i.sort
	if tk != null and Telekinesie.est_sort(s):
		tk.lacher(main)   # coupée (coup reçu, mana, changement de main) : l'objet tombe
	elif esprit != null and SortsEsprit.est_sort(s):
		if SortsEsprit.est_canalise(s):
			esprit.lacher(main)   # lévitation coupée : l'ennemi retombe
	else:
		lanceur.arreter_jet(s, _p(main), main)
	if i.double:
		EffetsMagie.double(s.ecole if s != null else "", false)
		i.double = false
		var autre := eq.autre(main)
		var o: Incantation = inc[autre]
		if o.double:
			o.double = false
			if o.active():
				lanceur.arreter_jet(o.sort, _p(autre), autre)
				o.duree_recup = 0.25
				o.changer(Incantation.RECUPERATION)
	if i.active():
		i.duree_recup = 0.5 if interruption else 0.2
		i.interrompue = interruption
		i.changer(Incantation.RECUPERATION)
	if interruption:
		_refuser(main, "Incantation interrompue.")

## Audit C1 (2026-12-03) : mort, dialogue, sommeil, « à terre » (joueur.en_dialogue) : plus rien n'est tenu. Avant, la canalisation, la
## charge et la télékinésie continuaient tant que `tenu` restait vrai (dégâts posthumes, PNJ brûlé pendant un dialogue = crime, objet
## tenu qui suivait le joueur jusqu'à sa réapparition, sort qui reprenait après la résurrection). Les mains sont relâchées SANS lancer
## (coupées), la télékinésie et la lévitation lâchent leur prise. Appelé à chaque image par avancer().
var _etait_hors_jeu := false

func _hors_jeu() -> bool:
	var hors: bool = joueur != null and (bool(joueur.get("mort")) or bool(joueur.get("en_dialogue")))
	if hors:
		tout_relacher(not _etait_hors_jeu)
	_etait_hors_jeu = hors
	return hors

## Relâche tout sans rien lancer : incantations des deux mains coupées, appuis oubliés ; `prises` : télékinésie et lévitation lâchées.
func tout_relacher(prises := true) -> void:
	for m in MAINS:
		var i: Incantation = inc[m]
		i.tenu = false
		i.tampon = -1.0
		if i.active():
			_couper(m, false)
	if prises:
		if tk != null:
			tk.tout_lacher()
		if esprit != null:
			esprit.tout_lacher()

func interrompre(cause := "coup") -> void:
	for m in MAINS:
		if inc[m].active():
			_couper(m, true)
	_noter("interrompu (%s)" % cause)

## Coup reçu (signal joueur.touche) : coupe une incantation dont le seuil est atteint (la protection n'est jamais coupée).
func _sur_touche(degats: float) -> void:
	for m in MAINS:
		var i: Incantation = inc[m]
		if i.active() and i.sort != null and degats >= i.sort.seuil_interruption:
			_couper(m, true)

## Paume d'où partent les effets de la main `m` : celle du corps à la 3e personne si elle est donnée, sinon celle des mains FPS.
func _p(m: String) -> Node3D:
	var pe = paumes_effets[m]
	if pe != null and is_instance_valid(pe):
		return pe
	return paume[m]

## Bascule de vue (corps_mains_tps.gd) : effets depuis les paumes du corps (3e personne) ou des mains FPS (null). L'aura, le jet et les
## runes en cours sont éteints sur l'ancienne paume et repartent de la nouvelle à l'image suivante.
func definir_paumes_effets(gauche: Node3D, droite: Node3D) -> void:
	var nouv := {"gauche": gauche, "droite": droite}
	for m in MAINS:
		var ancien := _p(m)
		paumes_effets[m] = nouv[m]
		if ancien == _p(m):
			continue
		if ancien != null and is_instance_valid(ancien):
			EffetsMagie.aura_main(ancien, "", 0.0)
			var i: Incantation = inc[m]
			if i.etat == Incantation.CANALISE and i.sort != null:
				lanceur.arreter_jet(i.sort, ancien, m)
		_ecole_aura[m] = ""
		_aura[m] = -1.0
		var r = _runes[m]
		if r != null and is_instance_valid(r):
			r.queue_free()
		_runes[m] = null

## Charge la plus haute que le mana permet de payer au relâchement (1 = pas de limite).
func _charge_payable(s: DonneesSort, dbl: bool) -> float:
	var fc := Progression.facteur_cout_sort(s.ecole, dbl)
	var c0 := LanceurSorts.cout(s, 0.0) * fc
	var c1 := LanceurSorts.cout(s, 1.0) * fc
	if joueur.mana + 0.001 >= c1 or c1 - c0 < 0.01:
		return 1.0
	return clampf((joueur.mana - c0) / (c1 - c0), 0.0, 1.0)

## Vitesse de déplacement du joueur (×, lu par joueur._physics_process) : ralentie pendant l'incantation et la charge d'un
## sort qui se charge (ChargeSort.vitesse_joueur) ; 1 sinon.
func facteur_vitesse() -> float:
	for m in MAINS:
		var i: Incantation = inc[m]
		if i.sort != null and i.sort.se_charge() and i.etat in [Incantation.INCANTE, Incantation.CHARGE]:
			return ChargeSort.vitesse_joueur()
	return 1.0

func charge(main: String) -> float:
	var i: Incantation = inc[main]
	if i.etat == Incantation.CHARGE:
		return i.charge
	return 0.0

# ------------------------------------------------------------------ une image

## Secondes depuis que le joueur incante, charge, canalise ou lance (les ennemis le lisent : ReglagesCombat.LANCEUR_MEMOIRE).
var t_sans_sort := 99.0

func est_lanceur() -> bool:
	return t_sans_sort < ReglagesCombat.LANCEUR_MEMOIRE

## Appelée par mains.avancer à la FIN de chaque image (après la pose de l'épée).
func avancer(dt: float) -> void:
	horloge += dt
	_hors_jeu()
	t_sans_sort = 0.0 if (inc["gauche"].active() or inc["droite"].active()) else t_sans_sort + dt
	lanceur.avancer(dt)
	for k in recharges.keys():
		recharges[k] = float(recharges[k]) - dt
		if recharges[k] <= 0.0:
			recharges.erase(k)
	_avancer_enchantement(dt)
	var deux_canal: bool = inc["gauche"].etat == Incantation.CANALISE and inc["droite"].etat == Incantation.CANALISE and not inc["gauche"].double
	for m in MAINS:
		_avancer_main(m, dt, deux_canal)
	if inc["gauche"].active() or inc["droite"].active():
		joueur.retenir_mana()
	_poser_mains(dt)

## COOP : copie DISTANTE (avatar d'un autre joueur, mains.pas_manuel : avancer() ne tourne jamais). Pose l'état d'incantation reçu
## (AvatarDistant.capturer_magie : [état, temps, charge, depuis le lancement, drapeaux] par main, gauche puis droite ; [] = repos) et ne rejoue
## que le VISUEL : bras du corps (CorpsMainsTps lit `inc`), aura / runes / orbe dans la paume, grand cercle du rayon noir, jet, rayon noir.
## Ni lancer, ni mana, ni dégât, ni télékinésie réelle ici : le propriétaire décide, les boules lancées et les objets saisis sont annoncés à part.
var _dist_prec := {"gauche": [Incantation.REPOS, null], "droite": [Incantation.REPOS, null]}

func appliquer_distant(recu: Array, dt: float) -> void:
	horloge += dt
	var vue := _vue_distante()
	for k in MAINS.size():
		var m: String = MAINS[k]
		var i: Incantation = inc[m]
		var s := eq.sort(m)
		var e: Array = recu[k] if recu.size() > k and recu[k] is Array and (recu[k] as Array).size() >= 5 else []
		var etat := int(e[0]) if (not e.is_empty() and s != null) else Incantation.REPOS
		var prec: Array = _dist_prec[m]
		var jet_avant := int(prec[0]) == Incantation.CANALISE and prec[1] != null
		if etat != i.etat or s != i.sort:
			if jet_avant and (etat != Incantation.CANALISE or prec[1] != s):
				lanceur.arreter_jet(prec[1], _p(m), m)   # le jet s'éteint à la fin de la canalisation (ou au changement de sort)
			i.changer(etat)
		i.sort = s
		if not e.is_empty() and s != null:
			i.t = float(e[1])
			i.charge = float(e[2])
			i.depuis_lancement = float(e[3])
			var fl := int(e[4])
			i.double = (fl & 1) != 0
			i.meneuse = (fl & 2) != 0
			i.interrompue = (fl & 4) != 0
			if i.etat == Incantation.CHARGE and i.pleine_t < 0.0 and ChargeSort.pleine(i.charge):
				i.pleine_t = i.t
		else:
			i.depuis_lancement = 9.0
		_dist_prec[m] = [i.etat, s]
		if s == null:
			_aura_vers(m, "", 0.0, dt)
			continue
		_aura_vers(m, s.ecole, _intensite(i, s), dt)
		_cercle_neant(m, s, i)
		if i.etat == Incantation.CANALISE and s.canalise() and not Telekinesie.est_sort(s) and not SortsEsprit.est_sort(s) and i.t >= 0.0:
			lanceur.canaliser_visuel(LanceurSorts.version_double(s) if i.double else s, _p(m), vue[0], vue[1], dt, m)
		_maj_transition(m, dt)

## Œil et direction de visée de l'avatar (sa caméra de tête suit le lacet et le tangage répliqués ; jamais « la caméra courante »).
func _vue_distante() -> Array:
	var cam: Camera3D = joueur.camera
	return [cam.global_position, -cam.global_transform.basis.z]

func _avancer_main(m: String, dt: float, deux_canal: bool) -> void:
	_avancer_main_etat(m, dt, deux_canal)
	_maj_transition(m, dt)

## Transition de la main `m` (TransitionSort) : à lire pour accorder un effet de lancer à la main.
func transition(m: String) -> TransitionSort:
	return transitions[m]

## Met à jour la transition : état, fusion des deux sources en double magie, visée pendant le jet / le départ.
func _maj_transition(m: String, dt: float) -> void:
	var tr: TransitionSort = transitions[m]
	var i: Incantation = inc[m]
	var s := eq.sort(m)
	tr.maj(dt, i, s)
	var p := _p(m)
	if p == null or not is_instance_valid(p):
		return
	var autre := _p(eq.autre(m))
	tr.poser_fusion(p.global_position, autre.global_position if autre != null and is_instance_valid(autre) else p.global_position)
	if s != null and (tr.canal > 0.001 or tr.depart_p < 1.0 or tr.fin_p < 1.0 or i.etat in [Incantation.CHARGE, Incantation.CANALISE]):
		var vue := _vue()
		var portee := minf(s.portee, 12.0)
		var v := lanceur.viser(vue[0], vue[1], portee)
		tr.viser(p.global_position + tr.source, v["point"], portee)
	var g = GestionMagie.obtenir()
	if g != null and "transitions_aura" in g:
		g.transitions_aura[p.get_instance_id()] = tr

func _avancer_main_etat(m: String, dt: float, deux_canal: bool) -> void:
	var i: Incantation = inc[m]
	var s := eq.sort(m)
	i.t += dt
	i.depuis_lancement += dt
	if s == null:
		if i.etat != Incantation.REPOS:
			_couper(m, false)
			i.changer(Incantation.REPOS)
		if tk != null:
			tk.oublier_visee(m)
		if esprit != null:
			esprit.oublier_visee(m)
		_aura_vers(m, "", 0.0, dt)
		return
	if i.sort != null and i.sort != s and i.etat != Incantation.REPOS:
		_couper(m, false)
	# épée + magie : une attaque d'épée coupe la canalisation de l'autre main (règle attaque_coupe_canalisation)
	if i.etat == Incantation.CANALISE and eq.categorie(eq.autre(m)).begins_with("arme") and mains.combat.attaque() \
			and regles.get("epee_magie", {}).get("attaque_coupe_canalisation", true):
		_couper(m, false)
	var suiveuse := i.double and not i.meneuse
	var o: Incantation = inc[eq.autre(m)]
	if suiveuse:
		# la main suiveuse reprend l'état de la meneuse ; si la meneuse a fini, elle se repose
		if not o.double:
			i.double = false
			if i.active():
				i.changer(Incantation.RECUPERATION)
				i.duree_recup = o.duree_recup
				i.depuis_lancement = o.depuis_lancement
		else:
			i.etat = o.etat
			i.charge = o.charge
			i.depuis_lancement = o.depuis_lancement
			if not i.tenu and o.tenu and i.etat in [Incantation.CHARGE, Incantation.CANALISE]:
				o.tenu = false   # double : relâcher l'une des deux mains termine le sort
		# la meneuse vient de lancer (elle quitte le double) : la suiveuse garde son énergie (récupération) au lieu de tomber
		# à 0 une image — ses runes, son noyau et la lueur de l'avant-bras étaient détruits puis recréés : main noire, éclat
		_aura_vers(m, s.ecole, _intensite(o, s) if o.double else _intensite(i, s), dt)
		return
	var sd := LanceurSorts.version_double(s) if i.double else s
	if i.double and not o.tenu and i.etat in [Incantation.CHARGE, Incantation.CANALISE]:
		i.tenu = false
	match i.etat:
		Incantation.REPOS:
			if i.tampon >= 0.0 and horloge - i.tampon <= float(regles.get("epee_magie", {}).get("tampon_sort", 0.35)):
				if _raison_indisponible(m, s) == "":
					_commencer(m, s)
			elif i.tampon >= 0.0:
				i.tampon = -1.0
		Incantation.INCANTE:
			if i.t >= s.incantation:
				if s.canalise():
					if i.tenu:
						i.changer(Incantation.CANALISE)
						_noter("canalise %s %s%s" % [m, s.id, " double" if i.double else ""])
					else:
						# un appui bref sur un sort canalisé : courte bouffée (0,25 s)
						i.changer(Incantation.CANALISE)
						i.t = -0.25
				elif s.se_charge():
					if i.tenu:
						i.changer(Incantation.CHARGE)
					else:
						_lancer(m, sd, 0.0)
				else:
					_lancer(m, sd, 1.0)
		Incantation.CHARGE:
			# charge commune (ChargeSort, data/magie/charge_sorts.json) : monte jusqu'au maximum, sans dépasser ce que le
			# mana permet de payer au relâchement ; au maximum, un signal (son, éclat) puis la pulsation (_intensite)
			var c := clampf(i.t / ChargeSort.temps_plein(s), 0.0, 1.0)
			i.charge = minf(c, _charge_payable(sd, i.double))
			if s.portee_mode == DonneesSort.Portee.REPULSION and i.palier < 2 and _p(m) != null and not EffetsMagie.muet:
				# Répulsion : un signal discret à ~1 s puis ~2 s de maintien (le son monte avec la charge)
				if i.charge >= SortsEsprit.PALIERS_REPULSION[2 + i.palier][0] - 0.001 and not ChargeSort.pleine(i.charge):
					i.palier += 1
					SonsMagie.esprit_palier((_p(m) as Node3D).global_position, i.palier)
			if i.pleine_t < 0.0 and ChargeSort.pleine(i.charge):
				i.pleine_t = i.t
				EffetsMagie.charge_pleine(_p(m), s.ecole)
				_noter("charge pleine %s %s" % [m, s.id])
			if not i.tenu:
				_lancer(m, sd, i.charge)
		Incantation.CANALISE when tk != null and Telekinesie.est_sort(s):
			# télékinésie : saisie / tenue (mana payé par Telekinesie), relâcher = lancer (geste capturé « lance »)
			var vue_tk := _vue()
			var r_tk := tk.maintenir(m, s, _p(m), vue_tk[0], vue_tk[1], dt)
			if r_tk != "":
				_couper(m, false)
				_refuser(m, r_tk)
				return
			t_sans_sort = 0.0
			if not i.tenu and i.t >= 0.0:
				if tk.relacher(m, s, vue_tk[0], vue_tk[1]):
					gestes.forcer(m, "lance", "depart")
					i.depuis_lancement = 0.0
				_couper(m, false)
				_noter("fin télékinésie %s" % m)
		Incantation.CANALISE when esprit != null and SortsEsprit.est_canalise(s):
			# lévitation d'ennemi : emprise / tenue (mana payé par SortsEsprit), relâcher = projeter (geste capturé « lance »)
			var vue_es := _vue()
			var r_es := esprit.maintenir(m, s, _p(m), vue_es[0], vue_es[1], dt)
			if r_es != "":
				_couper(m, false)
				_refuser(m, r_es)
				return
			t_sans_sort = 0.0
			if not i.tenu and i.t >= 0.0:
				if esprit.relacher(m, s, vue_es[0], vue_es[1]):
					gestes.forcer(m, "lance", "depart")
					i.depuis_lancement = 0.0
				_couper(m, false)
				_noter("fin lévitation %s" % m)
		Incantation.CANALISE:
			var mult := float(regles.get("simultane", {}).get("mult_deux_canalisations", 1.15)) if deux_canal else 1.0
			var cout := sd.cout_par_seconde * dt * mult * Progression.facteur_cout_sort(s.ecole, i.double)   # perks de coût (lot B)
			if not joueur.depenser_mana(cout):
				_couper(m, false)
				_refuser(m, "Mana épuisé.")
				return
			var vue := _vue()
			lanceur.canaliser(sd, _p(m), vue[0], vue[1], dt, m)
			if not i.tenu and i.t >= 0.0:
				_couper(m, false)
				_noter("fin canalisation %s" % m)
		Incantation.RECUPERATION:
			if i.t >= i.duree_recup:
				var tampon := i.tampon
				i.changer(Incantation.REPOS)
				i.tampon = tampon
	if tk != null:
		if Telekinesie.est_sort(s) and i.etat == Incantation.REPOS:
			var vue_s := _vue()
			tk.survoler(m, vue_s[0], vue_s[1], s, false)   # surbrillance de ce que la main saisirait
		elif not Telekinesie.est_sort(s) or i.etat == Incantation.RECUPERATION:
			tk.oublier_visee(m)
	if esprit != null:
		if SortsEsprit.est_sort(s):
			esprit.preparer_ragdolls(dt)
		if SortsEsprit.est_canalise(s) and i.etat == Incantation.REPOS:
			var vue_v := _vue()
			esprit.survoler(m, vue_v[0], vue_v[1], s)   # surbrillance de l'ennemi que la main soulèverait
		elif not SortsEsprit.est_canalise(s) or i.etat == Incantation.RECUPERATION:
			esprit.oublier_visee(m)
	_aura_vers(m, s.ecole, _intensite(i, s), dt)
	_cercle_neant(m, s, i)
	if i.double and i.etat in [Incantation.RECUPERATION, Incantation.REPOS]:
		EffetsMagie.double(s.ecole, false)
		i.double = false

## Sort à jet chargé (forme « rayon » : le rayon du néant) : le GRAND CERCLE RUNIQUE se trace devant la main, face à la visée, de la
## mi-charge à la pleine charge (CercleNeant). Posé ici à chaque image ; le tir le reprend (LanceurSorts._rayon_neant).
## Double magie : un seul cercle, plus grand, entre les deux paumes (posé par la main meneuse).
func _cercle_neant(m: String, s: DonneesSort, i: Incantation) -> void:
	if s.forme != "rayon" or s.type != DonneesSort.Type.CHARGE or _p(m) == null or EffetsMagie.muet:
		return
	if i.etat != Incantation.CHARGE or i.charge < CercleNeant.DEBUT * 0.8:
		return
	var c := CercleNeant.pour(_p(m), mains if paumes_effets[m] == null else _p(m), 1.0 if m == "gauche" else -1.0)
	c.charge = i.charge
	c.rayon = CercleNeant.RAYON * (1.3 if i.double else 1.0)
	var vue := _vue()
	var avant: Vector3 = vue[1]
	var centre: Vector3 = _p(m).global_position
	if i.double:
		var autre := eq.autre(m)
		if _p(autre) != null:
			centre = (centre + _p(autre).global_position) * 0.5
	# devant la main, ramené à moitié vers la ligne de visée : le cercle encadre la cible sans la masquer
	centre += avant * 0.5
	var sur_visee: Vector3 = vue[0] + avant * (centre - vue[0]).dot(avant)
	c.placer(centre.lerp(sur_visee, 0.2), avant)

func _intensite(i: Incantation, s: DonneesSort) -> float:
	# repos : l'énergie reste bien visible dans la main (flammes orange, givre, arcs, volutes : références
	# Jeux/references/avant_bras_magie), sans atteindre l'éclat de la charge
	var k := 0.6
	match i.etat:
		Incantation.INCANTE:
			k = 0.35 + 0.4 * clampf(i.t / maxf(s.incantation, 0.01), 0.0, 1.0)
		Incantation.CHARGE:
			k = 0.6 + 0.4 * i.charge
			if i.pleine_t >= 0.0:
				# charge pleine : l'énergie de la main pulse par paliers francs (ChargeSort.pulsation)
				k += ChargeSort.reglage("pulsation_amplitude", 0.28) * ChargeSort.pulsation(i.t - i.pleine_t)
		Incantation.CANALISE:
			k = 1.0
		Incantation.RECUPERATION:
			# la flamme et les runes reviennent en montant (et non en marche d'escalier) : fin de jet et lancer en douceur
			k = lerpf(0.3, 0.6, clampf(i.t / maxf(i.duree_recup, 0.05), 0.0, 1.0))
	return k * (1.5 if i.double else 1.0)

func _aura_vers(m: String, ecole: String, k: float, _dt: float) -> void:
	var k_runes := k
	var ecole_runes := ecole
	if ecole == Telekinesie.ECOLE:
		ecole = Telekinesie.ECOLE_VISUELLE   # l'école « esprit » prend l'aura bleu pâle de la protection
		k *= 0.0                             # ... plus de halo plat sur la paume : l'orbe d'esprit (OrbeEsprit) le remplace
	_runes_vers(m, ecole_runes, k_runes)     # (l'orbe d'esprit en main, lui, est dessiné par RunesOrbite / OrbeEsprit)
	if ecole != _ecole_aura[m] or absf(k - _aura[m]) > 0.02:
		_aura[m] = k
		_ecole_aura[m] = ecole
		if _p(m) != null:
			EffetsMagie.aura_main(_p(m), ecole, k)

## Runes en orbite autour de l'énergie tenue (RunesOrbite) : une orbite par main qui tient un sort de feu, glace,
## électricité ou ténèbres, de son éclat à la charge.
func _runes_vers(m: String, ecole: String, k: float) -> void:
	var r = _runes[m]
	if r != null and not is_instance_valid(r):
		r = null
	var voulu := ecole != "" and k > 0.001 and _p(m) != null and RunesOrbite.ECOLES.has(ecole) and not EffetsMagie.muet
	var sm_id := ""
	if eq.sort(m) != null:
		sm_id = eq.sort(m).id
	var sans_visuel := PixelFxLoin.aura_remplace(ecole)   # retour exe 10 : l'aura PixelFX seule (feu, glace, électricité)
	if r != null and (not voulu or r.ecole != ecole or (ecole == "esprit" and r.sort != sm_id) or r.sans_visuel != sans_visuel):
		r.queue_free()
		r = null
		_runes[m] = null
	if not voulu:
		return
	if r == null:
		r = RunesOrbite.new()
		r.name = "Runes_" + m
		r.ecole = ecole
		r.sort = sm_id
		r.sans_visuel = sans_visuel
		r.suivi = _p(m)
		r.cote = 1.0 if m == "gauche" else -1.0
		(mains if paumes_effets[m] == null else _p(m)).add_child(r)   # 3e personne : les mains FPS sont cachées
		_runes[m] = r
	var i: Incantation = inc[m]
	r.intensite = k
	r.transition = transitions[m]
	r.charge = i.charge if i.etat == Incantation.CHARGE else 0.0
	r.etat = i.etat
	# double magie : les runes de chaque main vont un peu plus vite et brillent un peu plus (la flamme, elle, reste à peu près la même)
	r.vitesse_k = 1.2 if i.double else 1.0
	r.lumi_k = 1.3 if i.double else 1.0
	var sm := eq.sort(m)
	r.taille_k = RayonNoir.TAILLE_ORBE if sm != null and sm.id == RayonNoir.ID else 1.0   # rayon noir : orbe réduit (il cachait la gauche de l'écran)
	r.clair = sm != null and sm.id == RayonNoir.ID
	r.double = i.double
	# tenue « runes » : les flammes de l'aura serrées autour de la boule tenue (cœur de l'aura de feu). La boule et
	# `echelles_aura` vivent dans gestion_magie.gd (branche fps/avant_bras_runes, pas encore portés) : sans elles, rien.
	var g = GestionMagie.obtenir()
	if g != null and "charges_aura" in g:
		g.charges_aura[(_p(m) as Node).get_instance_id()] = clampf(i.charge, 0.0, 1.0) if i.etat == Incantation.CHARGE else 0.0
	if g != null and "echelles_aura" in g:
		var id: int = (_p(m) as Node).get_instance_id()
		if _tenue_runes(m):
			g.echelles_aura[id] = ECHELLE_FLAMMES_TENUE if ecole == "feu" else 1.0
		else:
			g.echelles_aura.erase(id)

## Tenue « runes » des avant-bras : sort au repos et l'autre main sans arme (sort ou vide).
## Retour utilisateur 2026-10-29 (« mains de robots », pince / griffe) : tenue coupée ; à deux sorts, chaque main prend
## la pose de la main qui tient un sort seule (paume ouverte, doigts détendus), plus basse et plus écartée (DEUX_SORTS).
const TENUE_RUNES := false
func _tenue_runes(m: String) -> bool:
	return TENUE_RUNES and inc[m].etat == Incantation.REPOS and eq.categorie(eq.autre(m)) in ["sort", "vide"]

## Deux sorts au repos (tenue runes coupée) : la pose « repos » de chaque main, décalée vers le coin bas de l'écran
## (repère caméra, main gauche ; miroir en X à droite) et un peu plus ouverte.
const DEUX_SORTS_DECALAGE := Vector3(-0.05, -0.015, 0.0)
const DEUX_SORTS_FERMETURE := -0.06
const DEUX_SORTS_DROITE_ANCIEN := 0.85   # part de l'ancienne pose (main droite, deux sorts)
func _deux_sorts_repos(m: String) -> bool:
	return not TENUE_RUNES and inc[m].etat == Incantation.REPOS and eq.categorie(eq.autre(m)) in ["sort", "vide"]

## Œil et direction de visée (caméra du joueur).
## 3e personne (paumes du corps actives) : visée de la caméra à l'épaule — le centre de l'écran, pas l'axe de la tête décalé de
## 0,5 m — avec un œil ramené sur ce rayon à hauteur de la tête (portée inchangée, rien entre la caméra et le joueur n'est visé).
func _vue() -> Array:
	var cam: Camera3D = joueur.camera
	var tp = joueur.get("camera_tp")
	# (caméra tournée autour du joueur pour les captures, camera_tp._orbite : on garde l'axe de la tête)
	if paumes_effets["gauche"] != null and joueur.get("troisieme") and tp != null and tp.get("camera") != null \
			and absf(float(tp.get("_orbite"))) < 0.01:
		var c: Camera3D = tp.camera
		var avant := -c.global_transform.basis.z
		var o := c.global_position + avant * maxf(avant.dot(cam.global_position - c.global_position), 0.0)
		return [o, avant]
	return [cam.global_position, -cam.global_transform.basis.z]

func _lancer(m: String, s: DonneesSort, charge: float) -> void:
	var i: Incantation = inc[m]
	var fc := Progression.facteur_cout_sort(s.ecole, i.double)   # perks de coût (lot B) ; 1,0 sans perk
	var arret := s.portee_mode == DonneesSort.Portee.ARRET_TEMPS
	var cout := LanceurSorts.cout(s, charge) * fc
	if arret:
		cout = joueur.mana_max   # toute la barre ; refusé si elle n'est plus pleine au moment du départ
		if ArretTemps.refus(joueur) != "":
			_couper(m, false)
			_refuser(m, ArretTemps.refus(joueur))
			return
	if not joueur.depenser_mana(cout):
		# pas assez pour la charge atteinte : on lance ce que le mana permet (au minimum la charge nulle)
		var c0 := LanceurSorts.cout(s, 0.0) * fc
		if s.se_charge() and joueur.mana >= c0:
			charge = clampf((joueur.mana - c0) / maxf(LanceurSorts.cout(s, 1.0) * fc - c0, 0.01), 0.0, 1.0)
			joueur.depenser_mana(LanceurSorts.cout(s, charge) * fc)
		else:
			_couper(m, false)
			_refuser(m, "Pas assez de mana.")
			return
	if s.type == DonneesSort.Type.ENCHANT:
		_enchanter(s)
	elif arret:
		var vue_a := _vue()
		ArretTemps.lancer(vue_a[0], vue_a[1], joueur)
		t_sans_sort = 0.0
	else:
		var vue := _vue()
		if esprit != null and SortsEsprit.est_sort(s):
			# sorts de l'esprit lancés : onde de choc (Répulsion, charge) ou point qui aspire (Attraction)
			if s.portee_mode == DonneesSort.Portee.REPULSION:
				esprit.repulsion(s, charge, _p(m), vue[0], vue[1])
			else:
				esprit.attraction(s, _p(m), vue[0], vue[1])
		else:
			lanceur.lancer(s, _p(m), vue[0], vue[1], charge, (transitions[m] as TransitionSort).source)
		t_sans_sort = 0.0
	if s.recharge > 0.0:
		recharges[s.id] = s.recharge
	i.depuis_lancement = 0.0
	i.duree_recup = s.recuperation
	i.changer(Incantation.RECUPERATION)
	if i.double:
		i.double = true   # la suiveuse suit jusqu'à la fin de la récupération
	_noter("lance %s %s charge=%.2f%s" % [m, s.id, charge, " double" if i.double else ""])

# ------------------------------------------------------------------ enchantement (phase 5)

func _enchanter(s: DonneesSort) -> void:
	if not enchantement.is_empty() and is_instance_valid(_arme_enchantee):
		EffetsMagie.enchant_arme(_arme_enchantee, (enchantement["sort"] as DonneesSort).ecole, false)
	enchantement = {"sort": s, "reste": s.duree_enchant}
	var a = mains.get("_modele_arme_d")
	_arme_enchantee = a if is_instance_valid(a) else null
	if _arme_enchantee != null:
		EffetsMagie.enchant_arme(_arme_enchantee, s.ecole, true)
	_noter("enchantement %s" % s.id)

func enchantement_actif() -> Dictionary:
	if enchantement.is_empty() or not eq.categorie("droite").begins_with("arme"):
		return {}
	return enchantement

func _avancer_enchantement(dt: float) -> void:
	if enchantement.is_empty():
		return
	enchantement["reste"] = float(enchantement["reste"]) - dt
	if not is_instance_valid(_arme_enchantee):
		_arme_enchantee = null   # le modèle de l'épée a été libéré (changement d'arme)
	var arme_v = mains.get("_modele_arme_d")
	var arme: Node3D = arme_v if is_instance_valid(arme_v) else null
	if float(enchantement["reste"]) <= 0.0 or not eq.categorie("droite").begins_with("arme"):
		if _arme_enchantee != null:
			EffetsMagie.enchant_arme(_arme_enchantee, (enchantement["sort"] as DonneesSort).ecole, false)
		enchantement = {}
		_arme_enchantee = null
		_noter("fin enchantement")
	elif arme != _arme_enchantee and arme != null:
		# l'épée a changé de modèle (Skarnholt…) : l'enchantement passe sur la nouvelle
		_arme_enchantee = arme
		EffetsMagie.enchant_arme(arme, (enchantement["sort"] as DonneesSort).ecole, true)

## Bonus du coup d'épée qui suit un sort sur la même cible (Elements.avant_coup).
func bonus_apres_sort(cible: Node) -> float:
	var em: Dictionary = regles.get("epee_magie", {})
	return lanceur.bonus_apres_sort(cible, float(em.get("fenetre_combo_apres_sort", 1.2)), float(em.get("bonus_combo_apres_sort", 1.15)))

# ------------------------------------------------------------------ protection

## Coup reçu par le joueur (joueur.recevoir_coup) : une protection canalisée de face en absorbe une part contre du mana.
func absorber(degats: float, origine: Vector3, options: Dictionary) -> float:
	degats = ReseauProjectiles.absorber_allie(degats, options)   # coop : protection lancée par un allié proche (sans effet en solo)
	if degats <= 0.0:
		return 0.0
	for m in MAINS:
		var i: Incantation = inc[m]
		var s := eq.sort(m)
		if s == null or i.etat != Incantation.CANALISE or s.reduction_physique <= 0.0 or (i.double and not i.meneuse):
			continue
		var sd := LanceurSorts.version_double(s) if i.double else s
		var vers := origine - joueur.global_position
		vers.y = 0.0
		var avant := -joueur.global_transform.basis.z
		if vers.length() > 0.01 and rad_to_deg(avant.angle_to(vers.normalized())) > sd.cone * 0.5:
			continue
		var magique := String(options.get("type", "")) in ["feu", "glace", "electricite", "tenebres", "magique"]
		var part := sd.reduction_magique if magique else sd.reduction_physique
		var absorbe := degats * part
		var mpa := sd.mana_par_absorbe * maxf(0.0, 1.0 - Progression.bonus_global("cout_protection"))   # perk Garde runique (lot B)
		var cout := absorbe * mpa
		if joueur.mana < cout:
			absorbe = joueur.mana / maxf(mpa, 0.001)
			cout = joueur.mana
		joueur.depenser_mana(cout)
		Progression.pratiquer_global("restauration", absorbe * 0.06)   # coup absorbé par la protection (lot B)
		EffetsMagie.impact("protection", joueur.global_position + Vector3(0, 1.4, 0) + vers.normalized() * 0.6, vers.normalized(), absorbe / 10.0)
		_noter("protection absorbe %.1f" % absorbe)
		return degats - absorbe
	return degats

## Effets actifs du joueur (HUD) : protection, enchantement, double, lenteur.
func statuts_actifs() -> Array:
	var r := []
	for m in MAINS:
		var i: Incantation = inc[m]
		if i.etat == Incantation.CANALISE and i.sort != null and i.sort.ecole == "protection":
			r.append({"nom": "protection", "duree": -1.0, "ecole": "protection"})
		if i.double and i.meneuse and i.sort != null:
			r.append({"nom": "double", "duree": -1.0, "ecole": i.sort.ecole})
	if not enchantement.is_empty():
		var s: DonneesSort = enchantement["sort"]
		r.append({"nom": s.id, "duree": float(enchantement["reste"]), "ecole": s.ecole})
	if joueur.lenteur > 0.0:
		r.append({"nom": "lenteur", "duree": joueur.lenteur, "ecole": "glace"})
	return r

# ------------------------------------------------------------------ HUD et sauvegarde

func _sur_change(_main: String) -> void:
	_signaler()

func _signaler() -> void:
	joueur.etat_mains_change.emit(eq.resume("gauche"), eq.resume("droite"))

func exporter() -> Dictionary:
	var d := eq.exporter()
	d["mana"] = joueur.mana
	if not enchantement.is_empty():
		d["enchantement"] = [(enchantement["sort"] as DonneesSort).id, enchantement["reste"]]
	return d

func importer(d: Dictionary) -> void:
	if d.is_empty():
		return
	eq.importer(d)
	joueur.mana = clampf(float(d.get("mana", joueur.mana_max)), 0.0, joueur.mana_max)
	var en: Array = d["enchantement"] if d.get("enchantement") is Array else []   # audit E-06
	if en.size() == 2 and eq.sort_par_id(String(en[0])) != null:
		_enchanter(eq.sort_par_id(String(en[0])))
		enchantement["reste"] = float(en[1])
	_signaler()

func _noter(texte: String) -> void:
	journal.append([snappedf(horloge, 0.001), texte])
	if journal.size() > 400:
		journal.pop_front()

# ------------------------------------------------------------------ poses des mains (fichier PosesIncantation)

## Repères de l'os de chaque main (doigts, paume) et nœuds « paume » d'où partent les sorts.
func _preparer_os() -> void:
	var sq: Skeleton3D = mains.get("_sq")
	if sq == null:
		return
	for m in MAINS:
		var c := "l" if m == "gauche" else "r"
		var i01 := sq.find_bone("middle_01_" + c)
		var i02 := sq.find_bone("middle_02_" + c)
		var ii := sq.find_bone("index_01_" + c)
		var ip := sq.find_bone("pinky_01_" + c)
		if i01 < 0 or i02 < 0 or ii < 0 or ip < 0:
			continue
		var r01 := sq.get_bone_rest(i01)
		var d := r01.origin.normalized()
		var doigts: Dictionary = mains.get("_doigts")
		var poing01: Quaternion = doigts.get(i01, r01.basis.get_rotation_quaternion())
		var bout_poing := r01.origin + Basis(poing01) * sq.get_bone_rest(i02).origin
		var bout_ouvert := r01.origin + r01.basis * sq.get_bone_rest(i02).origin
		var n := bout_poing - bout_ouvert
		n = (n - d * n.dot(d)).normalized()
		_repere_main[m] = Basis(d, n.cross(d).normalized(), n).orthonormalized()   # colonnes : doigts, travers, paume
		# nœud « paume » : au creux de la main, un peu devant la paume
		var p := Node3D.new()
		p.name = "Paume_" + m
		var accroche: Node3D = mains.get("_accroche_g" if m == "gauche" else "_accroche_d")
		accroche.add_child(p)
		p.position = (r01.origin * 0.55 + sq.get_bone_rest(ii).origin * 0.15 + sq.get_bone_rest(ip).origin * 0.15) + n * 0.035
		paume[m] = p
		_os_main[m] = sq.find_bone("hand_" + c)
		_paume_base[m] = p.position
		_paume_n[m] = n
		_paume_d[m] = d
	for i in sq.get_bone_count():
		var nom := sq.get_bone_name(i)
		if nom.begins_with("thumb") or nom.begins_with("index") or nom.begins_with("middle") or nom.begins_with("ring") or nom.begins_with("pinky"):
			_doigts_repos[i] = sq.get_bone_rest(i).basis.get_rotation_quaternion()
	_epaules = SkeletonModifier3D.new()
	_epaules.set_script(preload("res://scripts/magie/epaule_tenue.gd"))
	_epaules.name = "EpaulesTenue"
	sq.add_child(_epaules)
	sq.move_child(_epaules, 0)   # avant l'IK des bras
	for o in sq.get_children():
		if o is SkeletonModifier3D and o.get_script() == ORIENTATION:
			_orient["gauche" if String(o.get("os")) == "hand_l" else "droite"] = o

## Pose voulue d'une main ({} = la main n'est pas à nous : épée, torche… restent à mains.gd).
func _pose_voulue(m: String, dt := 0.0) -> Dictionary:
	var cat := eq.categorie(m)
	var o := eq.autre(m)
	# tenue « runes » : poids continu 0..1 (pas de bascule) ; le geste capturé et la tenue se fondent l'un dans l'autre
	var cible := 1.0 if cat == "sort" and _tenue_runes(m) else 0.0
	_tenue_w[m] = move_toward(float(_tenue_w[m]), cible, dt / (ENTREE_TENUE if cible > 0.5 else SORTIE_TENUE))
	if cat != "sort":   # bouclier : posé par mains.gd (GestesBouclier), comme la torche
		gestes.oublier(m)
		return {}
	var i: Incantation = inc[m]
	var s := eq.sort(m)
	# geste capturé (Mixamo) s'il y en a un pour ce sort et cet état, sinon pose fixe
	var p := {}
	if i.etat == Incantation.CHARGE and s != null and s.profil == "poing":
		# flamme runique tenue pendant la charge : on garde la paume ouverte vers le haut (PosesIncantation « charge »),
		# le geste capturé la basculait derrière le poignet et cachait la flamme
		gestes.oublier(m)
	else:
		p = gestes.pose(m, i, s, dt)
	var capture := not p.is_empty()
	if not capture:
		PosesIncantation.gauche_miroir = not eq.categorie(eq.autre(m)).begins_with("arme")
		p = PosesIncantation.pour(i.nom(), s.profil if s != null else "paume", i.charge, i.depuis_lancement, i.t, m)
		if _deux_sorts_repos(m):
			if true:
				# deux sorts (les DEUX mains, en miroir) : pose intermédiaire entre la paume-en-haut de la flamme runique et l'ancienne pose (miroir de la
				# gauche) : le départ des gestes à deux mains (double jet) ne vrille pas le poignet de plus de 140°
				var v0: Dictionary = PosesIncantation.POSES["repos"]
				var ancien: Dictionary = v0 if m == "gauche" else PosesIncantation.miroir(v0)
				p = PosesIncantation.melange(p, ancien, DEUX_SORTS_DROITE_ANCIEN)
			p = p.duplicate()
			var dx := DEUX_SORTS_DECALAGE
			p["pos"] = Vector3(p["pos"]) + Vector3(dx.x * (1.0 if m == "gauche" else -1.0), dx.y, dx.z)
			p["fermeture"] = maxf(float(p["fermeture"]) + DEUX_SORTS_FERMETURE, 0.0)
	var w := smoothstep(0.0, 1.0, float(_tenue_w[m]))
	if w > 0.0:
		# au repos sans arme dans l'autre main : tenue « runes » des avant-bras (mains vers le centre, énergie tenue en
		# griffe), vivante : respiration (le poignet monte et descend), doigts qui jouent un peu, chaque main à son rythme.
		# Fondue avec le geste qui finit (le lancer s'achève dans la tenue) ou qui commence (il en part).
		var t := PosesIncantation.pose("repos_runes", m).duplicate()
		var ph := 0.0 if m == "gauche" else 1.7
		var hl := horloge if souffle_tenue else 0.0
		var souffle := sin(hl * 1.9 + ph)
		t["pos"] = Vector3(t["pos"]) + Vector3(0.002 * sin(hl * 0.83 + ph), 0.006 * souffle, 0.003 * sin(hl * 1.1 + ph))
		t["fermeture"] = float(t["fermeture"]) + 0.05 * sin(hl * 1.3 + ph * 2.0) + 0.02 * sin(hl * 3.1 + ph)
		var q := PosesIncantation.melange(p, t, w)
		for cle in ["coude", "suivi"]:
			if p.has(cle):
				q[cle] = p[cle]
		q["griffe"] = w
		p = q
	# l'épée de l'autre main frappe : la main du sort s'écarte (contrepoids), sauf si elle canalise
	if eq.categorie(o).begins_with("arme") and (mains.combat.attaque() or mains.combat.etat == EtatCombat.RECUPERATION) and i.etat != Incantation.CANALISE:
		var k := 1.0 if mains.combat.attaque() else clampf(1.0 - mains.combat.t / maxf(float(mains.get("_duree_recup")), 0.05), 0.0, 1.0)
		p = PosesIncantation.melange(p, PosesIncantation.pose("ecartee", m), k * 0.85)
	if i.double and not capture:   # le geste capturé à deux mains rapproche déjà les mains
		p = p.duplicate()
		var v: Vector3 = p["pos"]
		# (pas dans la tenue « runes » : ses mains ont leur propre écart)
		p["pos"] = v + Vector3(PosesIncantation.RAPPROCHE_DOUBLE * (1.0 if m == "gauche" else -1.0) * (1.0 - w), 0.0, 0.0)
	if i.etat in [Incantation.CANALISE] or (i.etat == Incantation.CHARGE and i.charge >= 1.0):
		p = p.duplicate()
		p["pos"] = Vector3(p["pos"]) + Vector3(sin(horloge * 53.0), cos(horloge * 47.0), 0.0) * PosesIncantation.TREMBLE
	return p

func _poser_mains(dt: float) -> void:
	var sq: Skeleton3D = mains.get("_sq")
	if sq == null:
		return
	var ik_d = mains.get("_ik_d")   # bras droit : clips à images clés, sauf quand un sort l'occupe (IK allumée ici)
	for m in MAINS:
		var p := _pose_voulue(m, dt)
		var o = _orient[m]
		var pivot: Node3D = mains.get("pivot_torche" if m == "gauche" else "pivot_epee")
		if m == "droite":
			_infl_d_lin = move_toward(_infl_d_lin, 0.0 if p.is_empty() else 1.0, dt / FONDU_IK_D)
			_infl_d = smoothstep(0.0, 1.0, _infl_d_lin)   # courbe en S : pas d'à-coup au début ni à la fin du fondu
			if ik_d != null:
				ik_d.active = _infl_d > 0.0
				ik_d.influence = _infl_d
				var couche = mains.get("_couche_passive")
				if ik_d.active and couche != null and not p.is_empty():
					couche.decalage = Transform3D()   # passifs déjà dans la cible (dec ci-dessous) : pas de double couche
			if o != null:
				o.active = _infl_d > 0.0
				o.influence = _infl_d
		# épaule de la tenue « runes » : fondu vers la pose normale dès que la main (ou l'autre) prend autre chose
		_epaule_k[m] = _tenue_w[m]
		var we := smoothstep(0.0, 1.0, float(_epaule_k[m]))
		var sx := 1.0 if m == "gauche" else -1.0
		if _epaules != null:
			var cam: Camera3D = joueur.camera
			var d_cam := Vector3(EPAULE_TENUE.x * sx, EPAULE_TENUE.y, EPAULE_TENUE.z) * we
			_epaules.decalages["upperarm_" + ("l" if m == "gauche" else "r")] = sq.global_basis.inverse() * cam.global_basis * d_cam
		if p.is_empty():
			var pas = mains.get("passifs")
			if m == "droite" and _xf_ok[m] and _infl_d > 0.0 and pas != null:
				# sort -> épée : le manche (pivot_epee, réécrit chaque image par le clip dans mains.gd) retombe en fondu sur la
				# même courbe que l'IK du bras, au lieu de sauter d'un coup de la pose du sort au clip ; _xf_ok reste vrai jusqu'à la fin du fondu
				var dernier: Transform3D = (pas.decalage_d as Transform3D) * (_xf[m] as Transform3D) * (mains.get("PRISE_D") as Transform3D)
				pivot.transform = dernier.interpolate_with(pivot.transform, 1.0 - _infl_d)
			else:
				_xf_ok[m] = false
			_echelle(sq, m, 1.0)
			if o != null and not (m == "droite" and _infl_d > 0.0):
				o.angle_min = -1.0
				o.angle_max = -1.0
				o.flexion_max = deg_to_rad(55.0)
			continue
		# repère voulu de la main (caméra) : colonnes doigts / travers / paume, comme _repere_main
		var dg: Vector3 = (p["doigts"] as Vector3).normalized()
		var pa: Vector3 = (p["paume"] as Vector3)
		pa = (pa - dg * pa.dot(dg)).normalized()
		var voulu: Basis = Basis(dg, pa.cross(dg).normalized(), pa) * _repere_main[m].inverse()
		var xf := Transform3D(voulu.orthonormalized(), p["pos"])
		var passifs = mains.get("passifs")
		var dec: Transform3D = passifs.decalage_g if m == "gauche" else passifs.decalage_d
		var prise: Transform3D = mains.get("PRISE_G" if m == "gauche" else "PRISE_D")
		if not _xf_ok[m]:
			# la main part de là où elle est (torche, bouclier, épée) : pas de saut à la prise en main
			_xf[m] = dec.affine_inverse() * pivot.transform * prise.affine_inverse()
			_xf[m] = Transform3D(_xf[m].basis.orthonormalized(), _xf[m].origin)
			_xf_ok[m] = true
		var k := 1.0 - exp(-float(p.get("suivi", 16.0)) * dt)
		var a: Transform3D = _xf[m]
		var qa := a.basis.get_rotation_quaternion()
		# geste capturé, tenue « runes » (et son fondu) : rotation bornée (pas de main qui vrille d'un coup en y entrant)
		var borne := p.has("suivi") or float(_tenue_w[m]) > 0.0
		var kr := GestesMagie.pas_rotation(qa, xf.basis.get_rotation_quaternion(), k, dt) if borne else k
		_xf[m] = Transform3D(Basis(qa.slerp(xf.basis.get_rotation_quaternion(), kr)), a.origin.lerp(xf.origin, k))
		pivot.transform = dec * _xf[m] * prise
		if o != null:
			o.angle_min = 0.0
			o.angle_max = PI
			o.flexion_max = PI
		var coude: Node3D = mains.get("_coude_g" if m == "gauche" else "_coude_d")
		# pôle par défaut ; tenue « runes » : coude bas et en dehors (COUDE_TENUE), en fondu avec l'épaule
		var pole_cible: Vector3 = (p.get("coude", Vector3(-0.75 * sx, -0.55, 0.25)) as Vector3).lerp(Vector3(COUDE_TENUE.x * sx, COUDE_TENUE.y, COUDE_TENUE.z), we)
		var pole_voulu := (_pole[m] as Vector3).lerp(pole_cible, k)
		_pole[m] = GestesMagie.limiter_pole(m, _pole[m], pole_voulu, dt) if borne else pole_voulu
		coude.position = _pole[m]
		_poser_doigts(sq, m, float(p["fermeture"]), float(p.get("griffe", 0.0)))
		var pm: Node3D = paume[m]
		if pm != null:
			_paume_k[m] = _tenue_w[m]
			pm.position = Vector3(_paume_base[m]) + (Vector3(_paume_n[m]) * ECART_TENUE + Vector3(_paume_d[m]) * MONTEE_TENUE) * smoothstep(0.0, 1.0, float(_paume_k[m]))
			_echelle(sq, m, lerpf(1.0, ECHELLE_MAIN_TENUE, smoothstep(0.0, 1.0, float(_paume_k[m]))))
	# objets de la main gauche : torche seulement si c'est elle ; le bouclier (modèle et visibilité) est géré par mains.gd
	var porte: Node3D = mains.get("porte_torche")
	if porte != null:
		porte.visible = eq.categorie("gauche") == "torche"
	_afficher_bouclier(eq.categorie("gauche") == "bouclier")

## Échelle de l'os de la main (tenue « runes ») ; rien n'est écrit tant qu'elle reste à 1 (clips de l'épée intacts).
func _echelle(sq: Skeleton3D, m: String, e: float) -> void:
	var i: int = _os_main[m]
	if i < 0 or absf(e - float(_echelle_main[m])) < 0.0005:
		return
	_echelle_main[m] = e
	sq.set_bone_pose_scale(i, Vector3.ONE * e)

## Doigts entre la main ouverte (repos des os) et le poing (mains.gd). `griffe` > 0 (tenue « runes ») : main HUMAINE
## détendue autour de l'énergie (retour « on dirait Fiddlesticks », 2026-10-29) : chaque doigt fléchi un peu plus que
## son voisin côté index (FLEXION_TENUE), chaque phalange à sa part de la flexion du poing (FLEXION_PHALANGES : la
## jointure du milieu plie le plus, le bout reste presque droit, jamais crochu), doigts légèrement écartés, pouce opposé
## sans crochet ; ils jouent un peu, chaque main à son rythme.
const FLEXION_TENUE := {"thumb": 1.0, "index": 0.90, "middle": 0.96, "ring": 1.04, "pinky": 1.12}
const FLEXION_PHALANGES := {1: 0.80, 2: 1.0, 3: 0.62}
## Pouce (métacarpe, 1re phalange, bout) : opposé, en C autour de l'énergie, le bout à peine plié.
const FLEXION_POUCE := {1: 0.85, 2: 0.75, 3: 0.5}
const ECART_TENUE_DOIGTS := {"index": -0.13, "middle": -0.04, "ring": 0.05, "pinky": 0.14}
func _poser_doigts(sq: Skeleton3D, m: String, fermeture: float, griffe := 0.0) -> void:
	var suffixe := "_l" if m == "gauche" else "_r"
	var poings: Dictionary = mains.get("_doigts")
	var ph := 0.0 if m == "gauche" else 2.3
	for i in _doigts_repos:
		var nom := sq.get_bone_name(i)
		if not nom.ends_with(suffixe):
			continue
		var q: Quaternion = _doigts_repos[i]
		var qp: Quaternion = poings.get(i, q)
		var f := clampf(fermeture, 0.0, 1.0)
		if griffe > 0.0:
			var d := nom.get_slice("_", 0)
			var rang := int(nom.get_slice("_", 1))
			var k: float = FLEXION_TENUE.get(d, 1.0) * (FLEXION_POUCE if d == "thumb" else FLEXION_PHALANGES).get(rang, 1.0)
			var jeu := 0.04 * sin(horloge * (1.1 + 0.17 * k) + ph + k * 2.0)
			f = clampf(f * lerpf(1.0, k, griffe) + jeu * griffe, 0.0, 1.0)
			var r := q.slerp(qp, f)
			if rang == 1 and d != "thumb":
				# éventail léger : rotation autour de (axe de l'os × axe de flexion), dans le repère de l'os au repos
				var flex := (q.inverse() * qp).get_axis()
				var ecart := Vector3.UP.cross(flex)
				if ecart.length() > 0.01:
					r = r * Quaternion(ecart.normalized(), float(ECART_TENUE_DOIGTS.get(d, 0.0)) * griffe)
			sq.set_bone_pose_rotation(i, r)
			continue
		sq.set_bone_pose_rotation(i, q.slerp(qp, f))

func _afficher_bouclier(_oui: bool) -> void:
	# le vrai bouclier (bouclier_nordique.glb) est installé et posé par mains.gd ; on garde sa référence (ancienne interface)
	_bouclier = mains.get("_modele_gauche")
