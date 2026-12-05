extends SceneTree
## Lot M (NEW-M1, mémoire statique +12 Mo/h sur 8 h, `corps_butin` 29 → 70) : coût mémoire d'actions répétées, monde complet
## (LT.construire_monde, comme la session longue). Relevés de MEMORY_STATIC (médiane de 5 lectures), objets, ressources, sacs.
##   godot --headless --path . --script res://outils/test_croissance_m.gd -- --nouvelle --test-butin [--scenario=sacs|sauvegarde]
##         [--n=60] [--seuil-ko=200]
## Scénarios :
##   sacs : N sacs lâchés par le vrai chemin (Lacher.lacher, potion), sur une grille devant le joueur ; verdict : coût moyen par sac
##     ≤ --seuil-ko (défaut 200 Ko). Un sac = un Butin + une invite + une lueur, quelques nœuds : des Mo par sac signaleraient une
##     rétention cachée.
##   sauvegarde : N fois (sauvegarde manuelle synchrone m.sauvegarder() + autosauvegarde asynchrone m.autosauvegarder(true), comme
##     l'action « sauvegarde » du bot et les entrées/sorties de donjon) ; verdict : coût moyen par paire ≤ --seuil-ko (défaut 20 Ko).
##   ennemis : N cycles (6 draugrs guerrier/sbire créés à 8 m par monde.creer_draugr comme le bot, tués par recevoir_coup, dépouilles
##     retirées par Butin.retirer_depouille comme l'entretien) ; verdict : coût moyen par ennemi ≤ --seuil-ko (défaut 20 Ko).
##     8 h de bot = ~1 800 ennemis : 50 Ko retenus par ennemi feraient les ~90 Mo de NEW-M1.

const LT := preload("res://outils/lot_t_commun.gd")

var m: Node3D
var j: CharacterBody3D

func _init() -> void:
	_go.call_deferred()

func _mem() -> float:
	# médiane de 5 lectures espacées de 10 images (le bruit d'une image : tampons, fils de fond)
	var l: Array = []
	for i in 5:
		await LT.images(self, 10)
		l.append(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)
	l.sort()
	return l[2]

func _releve(nom: String) -> Dictionary:
	var r := {"mem": await _mem(), "objets": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"res": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)), "sacs": get_nodes_in_group("corps_butin").size(),
		"noeuds": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))}
	print("LM %s : mem %.2f Mo  objets %d  ressources %d  nœuds %d  sacs %d" % [nom, r["mem"], r["objets"], r["res"], r["noeuds"], r["sacs"]])
	return r

func _go() -> void:
	var sc := LT.arg("scenario", "sacs")
	var n := int(LT.arg("n", LT.arg("sacs", "60")))
	var seuil_ko := float(LT.arg("seuil-ko", "200" if sc == "sacs" else "20"))
	m = await LT.construire_monde(self)
	if m == null:
		quit(3)
		return
	j = m.joueur
	await LT.secondes(self, 20.0)
	if sc == "sauvegarde":
		await _sauvegardes(n, seuil_ko)
		return
	if sc == "ennemis":
		await _ennemis(n, seuil_ko)
		return
	if sc == "jours":
		await _jours(n, seuil_ko)
		return
	if sc == "etal":
		await _etal(n, seuil_ko)
		return
	var p0 := j.global_position
	# chauffe : 5 sacs (premier usage : invite, lueur, shaders, sons), hors mesure
	for k in 5:
		await _lacher(p0, k)
	await LT.secondes(self, 5.0)
	var a := await _releve("après chauffe")
	for k in n:
		await _lacher(p0, 5 + k)
		if (k + 1) % 20 == 0:
			await _releve("%d sacs" % (k + 1))
	await LT.secondes(self, 5.0)
	var b := await _releve("fin")
	var sacs := int(b["sacs"]) - int(a["sacs"])
	var d_mem: float = b["mem"] - a["mem"]
	var d_obj := int(b["objets"]) - int(a["objets"])
	var ko := d_mem * 1024.0 / maxf(sacs, 1)
	print("LM BILAN %d sacs : mémoire statique %+.2f Mo (%.0f Ko par sac), objets %+d (%.1f par sac), ressources %+d" % [sacs, d_mem, ko, d_obj, float(d_obj) / maxf(sacs, 1), int(b["res"]) - int(a["res"])])
	var ok := sacs >= n / 2 and ko <= seuil_ko
	print("LM VERDICT %s (seuil %.0f Ko par sac ; %d sacs créés sur %d demandés)" % ["OK" if ok else "ECHEC", seuil_ko, sacs, n])
	quit(0 if ok else 1)

## Un sac lâché : le joueur avance de 1,6 m le long de +X (sacs distincts), une potion lâchée devant lui.
func _lacher(p0: Vector3, k: int) -> void:
	var inv = j.inventaire
	if inv.nombre("potion_soin") < 1:
		inv.ajouter("potion_soin", 5)
	j.global_position = p0 + Vector3(float(k % 12) * 1.6, 0.0, float(k / 12) * 1.6)
	j.velocity = Vector3.ZERO
	await LT.images(self, 4)
	var r := Lacher.lacher(j, m.hud, "potion_soin", 1)
	if r != "":
		print("LM refus : ", r)
	await LT.images(self, 12)

func _une_sauvegarde() -> void:
	m.sauvegarder()
	await LT.images(self, 2)
	if m.autosauvegarder(true):
		for i in 120:              # le fil d'écriture se termine en quelques images ; monde._process le range (_suivre_autosauvegarde)
			await process_frame
			if int(m.get("_sauv_fil")) < 0:
				break
	await LT.images(self, 2)

func _sauvegardes(n: int, seuil_ko: float) -> void:
	for k in 5:
		await _une_sauvegarde()
	await LT.secondes(self, 3.0)
	var a := await _releve("après chauffe")
	for k in n:
		await _une_sauvegarde()
		if (k + 1) % 25 == 0:
			await _releve("%d paires" % (k + 1))
	await LT.secondes(self, 3.0)
	var b := await _releve("fin")
	var d_mem: float = b["mem"] - a["mem"]
	var ko := d_mem * 1024.0 / maxf(n, 1)
	print("LM BILAN %d paires sauvegarde + autosauvegarde : mémoire statique %+.2f Mo (%.1f Ko par paire), objets %+d, ressources %+d" % [n, d_mem, ko, int(b["objets"]) - int(a["objets"]), int(b["res"]) - int(a["res"])])
	var ok := ko <= seuil_ko
	print("LM VERDICT %s (seuil %.0f Ko par paire)" % ["OK" if ok else "ECHEC", seuil_ko])
	quit(0 if ok else 1)

var _nb_ennemis := 0
var _sans_mort := false       # --sans-mort (lot M2) : ennemis libérés vivants (bisection création / mort)

func _un_cycle_ennemis(c: int) -> void:
	var p0 := j.global_position
	for i in 6:
		var a := TAU * float(i) / 6.0 + 0.3 * float(c % 5)
		var p := p0 + Vector3(cos(a) * 8.0, 0.0, sin(a) * 8.0)
		var e: Node = m.creer_draugr(["guerrier", "sbire", "sbire"][i % 3], p, a + PI, false, {"ident": "lm_c%d_%d" % [c, i]})
		e.set_meta("exterieur", true)
		_nb_ennemis += 1
		await process_frame
	await LT.secondes(self, 2.0)
	j.vie = j.vie_max
	if _sans_mort:
		# (lot M2, bisection) libérés VIVANTS par le chemin de despawn du monde (ni mort, ni ragdoll, ni dépouille)
		for id in m.draugrs.keys():
			var e = m.draugrs.get(id)
			if String(id).begins_with("lm_") and is_instance_valid(e):
				e.queue_free()
		await LT.images(self, 2)
	else:
		await LT.achever_ennemis(self, m, j, "lm_", 2, 1)
	await LT.secondes(self, 3.0)
	for b in get_nodes_in_group("depouille_butin"):
		LT.BUTIN.retirer_depouille(b)
	for b in get_nodes_in_group("corps_butin"):
		LT.BUTIN.retirer_depouille(b)
	await LT.secondes(self, 1.0)
	j.vie = j.vie_max

func _ennemis(n: int, seuil_ko: float) -> void:
	# chauffe : 6 cycles (36 ennemis : premières variantes, caches de modèles et d'armes, pools) — mesuré le 2026-12-05 : +8,4 Mo
	# sur les 30 premiers ennemis, puis +1,1 Mo sur les 150 suivants
	var chauffe := int(LT.arg("chauffe", "6"))
	_sans_mort = LT.arg("sans-mort") != ""
	for c in chauffe:
		await _un_cycle_ennemis(c)
	await LT.secondes(self, 3.0)
	var a := await _releve("après chauffe (%d cycles)" % chauffe)
	var liste: Array = []
	var cont0 := LT.conteneurs(self, liste)
	var inv0 := LT.inventaire(self)
	var rep := root.get_node_or_null("Replicateur")
	var rep0: int = (rep.get("_ent") as Dictionary).size() if rep != null else 0
	var e0 := _nb_ennemis
	for c in n:
		await _un_cycle_ennemis(chauffe + c)
		if (c + 1) % 5 == 0:
			await _releve("%d cycles (%d ennemis)" % [c + 1, _nb_ennemis - e0])
	await LT.secondes(self, 3.0)
	var b := await _releve("fin")
	LT.inventaire_ecarts(inv0, LT.inventaire(self), 15, "LM INV")
	LT.inventaire_ecarts(cont0, LT.conteneurs(self, liste), 15, "LM CONT")
	var ne := _nb_ennemis - e0
	var d_mem: float = b["mem"] - a["mem"]
	var ko := d_mem * 1024.0 / maxf(ne, 1)
	print("LM BILAN %d ennemis créés, tués, retirés : mémoire statique %+.2f Mo (%.1f Ko par ennemi), objets %+d, ressources %+d, nœuds %+d" % [ne, d_mem, ko, int(b["objets"]) - int(a["objets"]), int(b["res"]) - int(a["res"]), int(b["noeuds"]) - int(a["noeuds"])])
	# registre du Replicateur (lot CORR M) : une entrée par ennemi VIVANT, aucune pour les ennemis libérés
	var rep1: int = (rep.get("_ent") as Dictionary).size() if rep != null else 0
	var rep_ok := rep1 - rep0 <= 2
	print("LM %s Replicateur._ent %d → %d pour %d ennemis libérés (≤ +2)" % ["OK    " if rep_ok else "ECHEC ", rep0, rep1, ne])
	var ok := ko <= seuil_ko
	print("LM VERDICT %s (seuil %.0f Ko par ennemi ; registre du Replicateur %s)" % ["OK" if ok and rep_ok else "ECHEC", seuil_ko, "borné" if rep_ok else "EN HAUSSE"])
	ok = ok and rep_ok
	quit(0 if ok else 1)

## (lot M2) Jours de jeu accélérés : l'heure du cycle avance de --pas-h heures par image (0,02 h : une journée ≈ 20 s au lieu de
## 40 min), joueur immobile au point de départ, rien d'autre. Mesure ce qui grossit PAR JOUR / PAR HEURE de jeu (emplois du temps,
## marchands, sommeil, quêtes du jour…) : une session de 8 h = 12 jours, qu'aucun isolement de 25 min ne couvrait.
## Verdict : coût moyen par jour ≤ --seuil-ko (défaut 20 ; 12 jours × 5 Mo feraient la pente des sessions de 8 h).
func _jours(n: int, seuil_ko: float) -> void:
	var cyc: Node = m.cycle
	var pas := float(LT.arg("pas-h", "0.02"))
	var chauffe := int(LT.arg("chauffe", "2"))
	var liste: Array = []
	var a: Dictionary = {}
	var cont0 := {}
	var inv0 := {}
	var jour0 := int(cyc.jour)
	for d in chauffe + n:
		if d == chauffe:
			a = await _releve("après chauffe (%d jours)" % chauffe)
			cont0 = LT.conteneurs(self, liste)
			inv0 = LT.inventaire(self)
		var j_avant := int(cyc.jour)
		while int(cyc.jour) == j_avant:
			cyc.heure = cyc.heure + pas
			if cyc.heure >= 24.0:
				cyc.heure -= 24.0
				cyc.jour += 1
			j.vie = j.vie_max
			await process_frame
		if d >= chauffe and (d - chauffe + 1) % 3 == 0:
			await _releve("%d jours (jour de jeu %d)" % [d - chauffe + 1, int(cyc.jour)])
	await LT.secondes(self, 3.0)
	var b := await _releve("fin")
	LT.inventaire_ecarts(inv0, LT.inventaire(self), 15, "LM INV")
	LT.inventaire_ecarts(cont0, LT.conteneurs(self, liste), 25, "LM CONT")
	var d_mem: float = b["mem"] - a["mem"]
	var ko := d_mem * 1024.0 / maxf(n, 1)
	print("LM BILAN %d jours de jeu (jour %d → %d) : mémoire statique %+.2f Mo (%.0f Ko par jour), objets %+d, ressources %+d, nœuds %+d" % [n, jour0, int(cyc.jour), d_mem, ko, int(b["objets"]) - int(a["objets"]), int(b["res"]) - int(a["res"]), int(b["noeuds"]) - int(a["noeuds"])])
	var ok := ko <= seuil_ko
	print("LM VERDICT %s (seuil %.0f Ko par jour)" % ["OK" if ok else "ECHEC", seuil_ko])
	quit(0 if ok else 1)

## (lot M2) Réassorts des étals : N périodes de stock (Marchand.stock_tire, la graine du jeu) des marchands à étal, chaque fois les
## pièces choisies (EtalMarchand.choisir) exposées par ObjetMonde.exposer sur un plateau temporaire comme l'étal, puis libérées.
## Une 2e passe sur les mêmes périodes mesure ce qui reste quand tout est déjà vu. En fin, ATTRIBUTION : chaque cache statique de
## matières / modèles est vidé l'un après l'autre (destructif : fin de test seulement) et la baisse de MEMORY_STATIC est notée.
## Verdict : ArmureVisible._mats ne retient pas plus de --seuil-mo (2 Mo) une fois les pièces libérées.
func _etal(n: int, seuil_ko: float) -> void:
	var marchands: Array = []
	for mid: String in EtalMarchand.ETALS:
		if Marchand.est_marchand(mid):
			marchands.append(mid)
	var plateau := Node3D.new()
	m.add_child(plateau)
	plateau.global_position = j.global_position + Vector3(3, 0, 0)
	var vus := {}
	var a := await _releve("départ")
	for passe in 2:
		for p in n:
			for mid: String in marchands:
				var ids := EtalMarchand.choisir(Marchand.stock_tire(mid, 1000 + p))
				for oid in ids:
					vus[oid] = true
				var pieces := ObjetMonde.exposer(plateau, ids, 1.6, 0.9)
				await LT.images(self, 6)
				for x in pieces:
					if is_instance_valid(x):
						x.free()
				for c in plateau.get_children():
					c.free()
			if (p + 1) % 5 == 0:
				await _releve("passe %d, %d périodes (%d pièces distinctes)" % [passe + 1, p + 1, vus.size()])
	await LT.secondes(self, 2.0)
	var b := await _releve("fin (%d pièces distinctes)" % vus.size())
	var d_mem: float = b["mem"] - a["mem"]
	print("LM BILAN %d périodes × 2 passes, %d pièces distinctes : mémoire statique %+.2f Mo (%.0f Ko par pièce distincte), objets %+d, ressources %+d" % [n, vus.size(), d_mem, d_mem * 1024.0 / maxf(vus.size(), 1), int(b["objets"]) - int(a["objets"]), int(b["res"]) - int(a["res"])])
	var caches := [[ArmureVisible, "_mats"], [ArmureVisible, "_filtres"], [ArmureVisible, "_vides"], [ArmureVisible, "_fps_mats"],
		[ObjetsQuat, "_cache"], [ObjetsQuat, "_mats_objet"], [ObjetsQuat, "_par_ancien"], [PersosQuat, "_scenes"], [PersosQuat, "_mats_tex"],
		[ClaymoreMateriaux, "_mats"], [CatalogueArmes, "_cache"]]
	var m0: float = b["mem"]
	var retenu_mats := 0.0
	for e in caches:
		var d: Dictionary = (e[0] as Script).get(e[1])
		var t := d.size()
		d.clear()
		await LT.images(self, 5)
		var r := await _releve("vidé %s.%s (%d entrées)" % [(e[0] as Script).resource_path.get_file(), e[1], t])
		print("LM ATTRIB %s.%s : %d entrées, %+.2f Mo, ressources %+d" % [(e[0] as Script).resource_path.get_file(), e[1], t, float(r["mem"]) - m0, int(r["res"]) - int(b["res"])])
		if e[1] == "_mats" and e[0] == ArmureVisible:
			retenu_mats = m0 - float(r["mem"])
		m0 = r["mem"]
	# verdict : ce que le cache des matières d'armures garde quand plus aucune pièce n'est exposée (avant lot M2 : 43 Mo pour 36 glb)
	var seuil_mo := float(LT.arg("seuil-mo", "2"))
	var ok := retenu_mats <= seuil_mo
	print("LM VERDICT %s (ArmureVisible._mats retient %.2f Mo une fois les pièces libérées ; seuil %.1f Mo)" % ["OK" if ok else "ECHEC", retenu_mats, seuil_mo])
	quit(0 if ok else 1)
