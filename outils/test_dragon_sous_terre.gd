extends SceneTree
## Audit lot F, W5 (technical_audit/lots/LOT_F.md) : un joueur qui fuit sous terre (crypte y = -140, presque à la verticale du dragon)
## pendant l'attaque met fin au combat : le dragon retourne tournoyer, en_combat() devient faux (l'autosauvegarde n'est plus bloquée).
## Avant : la distance n'était mesurée qu'à l'horizontale -> PIQUE -> ATTERRIT -> DECOLLE sans fin.
##   godot --headless --fixed-fps 60 --path . --script res://outils/test_dragon_sous_terre.gd -- --nouvelle

class FauxInventaire extends RefCounted:
	func ajouter(_id: String, _n := 1) -> void:
		pass
	func nom(id: String) -> String:
		return id

class FauxHud extends Control:
	func avis(_texte: String) -> void:
		pass

class FauxJoueur extends CharacterBody3D:
	var vie := 100.0
	var vie_max := 100.0
	var mort := false
	var secousse := 0.0
	var inventaire := FauxInventaire.new()
	func recevoir_coup(_degats: float, _origine: Vector3, _options := {}) -> String:
		return "touche"

var d: CharacterBody3D
var j: FauxJoueur
var erreurs := 0
var n := 0

func _verifier(ok: bool, msg: String) -> void:
	n += 1
	print(("OK     " if ok else "ECHEC  ") + msg)
	if not ok:
		erreurs += 1

func _attendre(s: float) -> void:
	for i in int(s * 60.0 / Engine.time_scale):
		await physics_frame

func _attendre_etat(nom: String, max_s: float) -> bool:
	var t := 0.0
	while d.nom_etat() != nom and t < max_s:
		await _attendre(0.25)
		t += 0.25
	return d.nom_etat() == nom

func _initialize() -> void:
	Engine.time_scale = 2.0
	var monde := Node3D.new()
	root.add_child(monde)
	var sol := StaticBody3D.new()
	var f := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(600, 1, 600)
	f.shape = boite
	sol.position.y = -0.5
	sol.add_child(f)
	monde.add_child(sol)
	j = FauxJoueur.new()
	monde.add_child(j)
	j.position = Vector3(0, 0.1, 300)
	d = load("res://scripts/dragon.gd").new()
	d.joueur = j
	d.hud = FauxHud.new()
	d.hauteur_sol = func(_x: float, _z: float) -> float: return 0.0
	d.centre = Vector3.ZERO
	d.position = Vector3(60, 0, 0)
	monde.add_child(d)
	_lancer.call_deferred()

func _lancer() -> void:
	await physics_frame
	await _attendre(4.0)
	# le joueur arrive : le dragon attaque
	j.position = Vector3(0, 0.1, 20)
	_verifier(await _attendre_etat("PIQUE", 20.0), "joueur proche en surface : le dragon attaque (PIQUE)")
	_verifier(d.en_combat(), "en combat")
	# fuite dans la crypte, à la verticale (horizontalement tout près)
	j.position = Vector3(2, -140, 18)
	var etats := {}
	var t := 0.0
	var fini := false
	while t < 40.0:
		await _attendre(0.25)
		t += 0.25
		etats[d.nom_etat()] = true
		if d.nom_etat() == "TOURNOIE" and not d.en_combat():
			fini = true
			break
	print("états vus pendant la fuite : ", etats.keys(), " ; %.1f s" % t)
	_verifier(fini, "joueur sous terre : retour à TOURNOIE, en_combat() faux (en %.1f s)" % t)
	await _attendre(15.0)
	_verifier(d.nom_etat() == "TOURNOIE" and not d.en_combat(), "15 s plus tard : toujours hors combat (%s)" % d.nom_etat())
	# le joueur remonte : le combat reprend normalement
	j.position = Vector3(0, 0.1, 20)
	_verifier(await _attendre_etat("PIQUE", 25.0), "joueur remonté : le dragon attaque de nouveau")
	# au sol pendant la fuite -> il redécolle
	var au_sol := await _attendre_etat("AU_SOL", 120.0)
	_verifier(au_sol, "le dragon se pose")
	if au_sol:
		j.position = Vector3(d.global_position.x + 3.0, -140, d.global_position.z)
		_verifier(await _attendre_etat("DECOLLE", 3.0), "posé, joueur parti sous terre : il redécolle tout de suite")
		_verifier(await _attendre_etat("TOURNOIE", 30.0) and not d.en_combat(), "...puis tournoie hors combat")
	Engine.time_scale = 1.0
	print("ECHECS : %d" % erreurs, "  (", n, " vérifications)")
	quit(0 if erreurs == 0 else 1)
