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
