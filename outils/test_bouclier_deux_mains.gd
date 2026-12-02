extends SceneTree
## Bouclier et armes à DEUX MAINS (régression de l'exe 10, 2026-12-02 : « le bouclier reste en main avec la claymore ») :
##   godot --headless --fixed-fps 60 --path . --script res://outils/test_bouclier_deux_mains.gd -- --nouvelle
## - épée + bouclier : bouclier visible en 1re personne (mains._modele_gauche) et sur le corps à la 3e personne (BouclierTps) ;
## - claymore, claymore longue, cœur de braise, grand marteau (toute arme deux_mains), puis l'arc : main gauche libérée, AUCUN
##   bouclier visible ni en 1re ni en 3e personne, et pas davantage sur l'avatar d'un joueur distant (même équipement rejoué) ;
## - retour à une arme à une main : le bouclier rangé par l'arme à deux mains revient au bras gauche (1P et 3P).
## Cause de la régression : le bloc qui rangeait torche et bouclier était resté APRÈS le `return` de _pole_coude_g_2m (code
## mort depuis la claymore v6) : le bouclier gardait la visibilité de sa dernière pose.

const CANDIDATS := ["claymore", "claymore_longue", "coeur_de_braise", "grand_marteau", "hache_guerre", "hache_kolbeinn"]

var _ok := true
var _n := 0
var s: Node
var j: CharacterBody3D
var mains: Node3D
var mg: MainSort
var tps: CorpsMainsTps

func _init() -> void:
	_tester.call_deferred()

func _verif(cond: bool, msg: String) -> void:
	_n += 1
	print(("OK     " if cond else "ECHEC  ") + msg)
	if not cond:
		_ok = false

func _images(n: int) -> void:
	for i in n:
		j.mana = j.mana_max
		await process_frame

func _equiper(m: String, id: String) -> void:
	var r: String = mg.equiper(m, id)
	if r != "":
		print("REFUS ", m, " ", id, " : ", r)

## Bouclier visible en 1re personne : le modèle de la main gauche existe et se voit (le nœud des mains compris).
func _bouclier_1p(m: Node3D = null) -> bool:
	var mm: Node3D = m if m != null else mains
	var b: Node3D = mm.get("_modele_gauche")
	return b != null and is_instance_valid(b) and b.is_visible_in_tree()

## Bouclier visible sur un corps à la 3e personne (copie BouclierTps de CorpsMainsTps).
func _bouclier_3p(t: CorpsMainsTps = null) -> bool:
	var tt: CorpsMainsTps = t if t != null else tps
	var b: Node3D = tt.get("_objet_g")
	return b != null and is_instance_valid(b) and b.is_visible_in_tree()

func _tester() -> void:
	s = load("res://scenes/test_combat.tscn").instantiate()
	s.options = {"draugr": "aucun", "sans-aide": ""}
	root.add_child(s)
	j = s.joueur
	mains = j.mains
	mg = mains.magie
	mg.eq.apprendre_tout()
	tps = j.corps.mains_tps
	s.mannequin.process_mode = Node.PROCESS_MODE_DISABLED
	s.placer_joueur(Vector3(0, 0, 6.0), 0.0, 0.0)
	await _images(20)
	var deux: Array[String] = []
	for id in CANDIDATS:
		var a: DonneesArme = mg.eq.objet(id) as DonneesArme
		print("   %s : %s" % [id, "deux mains" if a != null and a.deux_mains else ("une main" if a != null else "inconnue")])
		if a != null and a.deux_mains:
			deux.append(id)
	_verif(deux.has("claymore") and deux.has("grand_marteau"), "armes à deux mains testées : %s" % ", ".join(deux))
	for vue_3p in [false, true]:
		var v := "3P" if vue_3p else "1P"
		j.basculer_vue(vue_3p)
		for id in deux:
			_equiper("droite", "epee")
			_equiper("gauche", "bouclier")
			await _images(30)
			_verif(vue_3p or _bouclier_1p(), "%s épée + bouclier : bouclier visible en 1re personne" % v)
			_verif(_bouclier_3p(), "%s épée + bouclier : bouclier sur le corps (3e personne)" % v)
			_equiper("droite", id)
			await _images(45)
			_verif(mg.eq.categorie("gauche") == "vide", "%s %s : main gauche libérée (%s)" % [v, id, mg.eq.categorie("gauche")])
			_verif(not _bouclier_1p(), "%s %s : AUCUN bouclier en 1re personne" % [v, id])
			_verif(not _bouclier_3p(), "%s %s : AUCUN bouclier sur le corps" % [v, id])
			_verif(not mains.porte_torche.visible, "%s %s : torche cachée" % [v, id])
			# coup à deux mains : le bouclier ne réapparaît pas pendant le geste
			mains.entrees.forcer_garde(0.6)
			var vu := false
			for k in 60:
				await process_frame
				vu = vu or _bouclier_1p() or _bouclier_3p()
			_verif(not vu, "%s %s : bouclier jamais visible pendant la garde" % [v, id])
			# retour à une arme à une main : le bouclier rangé revient
			_equiper("droite", "epee")
			await _images(45)
			_verif(mg.eq.categorie("gauche") == "bouclier", "%s %s → épée : le bouclier revient en main gauche (%s)" % [v, id, mg.eq.categorie("gauche")])
			_verif(vue_3p or _bouclier_1p(), "%s %s → épée : bouclier visible en 1re personne" % [v, id])
			_verif(_bouclier_3p(), "%s %s → épée : bouclier sur le corps" % [v, id])
		# arc (se tient à deux mains) avec le bouclier au bras
		_equiper("droite", "epee")
		_equiper("gauche", "bouclier")
		j.inventaire.ajouter("arc_chasseur", 1)
		j.inventaire.ajouter("fleche", 10)
		await _images(20)
		_verif(j.arc.equiper() == "" and j.arc.actif, "%s arc équipé" % v)
		await _images(30)
		_verif(not _bouclier_1p() or not mains.is_visible_in_tree(), "%s arc : aucun bouclier en 1re personne" % v)
		_verif(not _bouclier_3p(), "%s arc : aucun bouclier sur le corps" % v)
		j.arc.ranger()
		await _images(20)
	j.basculer_vue(false)
	# joueur distant : son équipement rejoué sur un avatar (même code que AvatarDistant.appliquer_equipement)
	await _distant()
	print("ECHECS : %d  (%d vérifications)" % [0 if _ok else 1, _n])
	print("RESULTAT : ", "OK" if _ok else "ECHEC")
	quit(0 if _ok else 1)

## Avatar d'un joueur distant (AvatarDistant.creer, comme le réseau) : équipement capturé sur le joueur local et rejoué.
func _distant() -> void:
	var av := AvatarDistant.creer(s, 77, "Distant", Vector3(3, 0, 6))
	await _images(20)
	var am: Node3D = av.noeud.mains
	var at: CorpsMainsTps = av.noeud.corps.mains_tps
	for etape in [["epee", "bouclier", true], ["claymore", "vide", false], ["grand_marteau", "vide", false], ["epee", "bouclier", true]]:
		_equiper("droite", etape[0])
		if etape[1] == "bouclier":
			_equiper("gauche", "bouclier")
		await _images(10)
		av.appliquer_equipement(AvatarDistant.capturer_equipement(j, "Distant"))
		await _images(40)
		var b1 := _bouclier_1p(am)
		var b3 := _bouclier_3p(at)
		var voulu: bool = etape[2]
		_verif(b3 == voulu and (voulu or not b1), "joueur distant %s : bouclier %s (corps %s, mains %s)" % [etape[0], "visible" if voulu else "absent", b3, b1])
	av.liberer()
