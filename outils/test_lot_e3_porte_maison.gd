extends SceneTree
## LOT E3 — sortie d'une maison fermée à clé DE L'INTÉRIEUR (reproduction ; recherche demandée après « sortie_lieu_ratee »).
##   godot --headless --path . --script res://outils/test_lot_e3_porte_maison.gd -- --nouvelle --test-butin [--maison=grima]
##
## Scénario du jeu (sans téléportation de sortie) : le joueur est DANS une maison du village dont la serrure suit la règle « nuit »
## (data/batiments.json : grima, halle, sigrun, chasseurs, forge…), la porte est fermée (le joueur l'a refermée derrière lui, ou
## l'habitant rentré l'a refermée : Villageois._refermer_porte ne regarde que l'embrasure), et le foyer est rentré (heure de nuit :
## Interieur.verrou_actuel() > 0). Le joueur, face à la porte, appuie sur E (la vraie touche, par l'InputMap).
## Attendu : la porte s'ouvre (on sort de chez quelqu'un sans crochet). Avant le correctif : « Crocheter la porte » — sans crochet,
## avis « Il te faut un crochet » et la porte reste fermée (le joueur ne sort qu'en attendant le matin) ; avec un crochet, crochetage
## de la porte DEPUIS L'INTÉRIEUR, compté comme intrusion s'il est vu (Crime._intrusion).
## Contrôle : la même porte, vue du DEHORS, reste fermée à clé la nuit (le correctif ne touche pas la serrure).
## Sortie : « E3M OK » / « E3M ECHEC <raison> » ; code 0 / 1 (3 = monde non prêt).

const LT := preload("res://outils/lot_t_commun.gd")
var m: Node3D
var j: CharacterBody3D
var echecs: Array[String] = []

func _init() -> void:
	_go.call_deferred()

func _touche(code: Key, appuye: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = appuye
	Input.parse_input_event(e)

func _taper(code: Key) -> void:
	_touche(code, true)
	await LT.images(self, 2)
	_touche(code, false)
	await process_frame

## Place le joueur à `d` m de la porte (repère de l'intérieur : porte côté +Z ; d < 0 = dedans), face à elle.
func _poser(ip: Interieur, d: float) -> void:
	var pz: float = ip.porte_locale.z
	j.global_position = ip.to_global(Vector3(ip.porte_locale.x, ip.sol_y + 0.05 if d < 0.0 else ip.sol_y, pz + d))
	if d > 0.0:
		var p := j.global_position
		j.global_position = Vector3(p.x, m.hauteur(p.x, p.z) + 0.15, p.z)
	var vers := ip.to_global(Vector3(ip.porte_locale.x, 1.4, pz)) - j.global_position
	j.rotation.y = atan2(-vers.x, -vers.z)
	j.tete.rotation.x = 0.0
	j.velocity = Vector3.ZERO

func _essai(ip: Interieur, d: float, attendu_ouverte: bool, nom: String) -> void:
	if ip.ouverte:
		ip.basculer(false, false)
	await LT.images(self, 40)
	_poser(ip, d)
	await LT.secondes(self, 0.6)              # balayage des interactifs (0,1 s) + invite de la porte
	var dedans: bool = ip.dedans(ip.to_local(j.global_position))
	var inv: Array = (m.dialogue._invites as Array).filter(func(p): return is_instance_valid(p)).map(func(p): return String(p.get("verbe")))
	print("E3M %s : joueur %s (dedans=%s), verrou=%d, invites=%s" % [nom, j.global_position, dedans, ip.verrou_actuel(), inv])
	if ip.interactif == null or not ip.interactif in (m.dialogue._invites as Array):
		echecs.append("%s : la porte n'est pas proposée (invite absente)" % nom)
		return
	await _taper(KEY_E)
	await LT.secondes(self, 1.0)
	for k in 6:                               # fenêtre éventuelle (crochetage) : refermée comme un joueur
		if not paused:
			break
		await _taper(KEY_ESCAPE)
		await LT.images(self, 6)
	print("E3M %s : après E, porte ouverte=%s (attendu %s), pause=%s" % [nom, ip.ouverte, attendu_ouverte, paused])
	if ip.ouverte != attendu_ouverte:
		echecs.append("%s : porte ouverte=%s, attendu %s" % [nom, ip.ouverte, attendu_ouverte])

func _go() -> void:
	m = await LT.construire_monde(self)
	if m == null:
		quit(3)
		return
	j = m.joueur
	var id := LT.arg("maison", "grima")
	var ip: Interieur = m.village.interieur(id) if m.get("village") != null else null
	if ip == null:
		print("E3M ECHEC intérieur « %s » introuvable" % id)
		quit(1)
		return
	# une heure où le foyer est rentré (serrure de nuit active)
	var h_nuit := -1.0
	for k in 48:
		var h := k * 0.5
		if ip.foyer_rentre(h):
			h_nuit = h
			if h >= 21.0 or h <= 4.0:
				break
	if h_nuit < 0.0 or ip.difficulte <= 0:
		print("E3M ECHEC « %s » n'est jamais fermée à clé (difficulté %d)" % [id, ip.difficulte])
		quit(1)
		return
	m.cycle.heure = h_nuit
	ip.deverrouille = false
	j.inventaire.retirer("crochet", j.inventaire.nombre("crochet"))
	print("E3M maison %s, heure %.1f, difficulté %d, crochets %d" % [id, h_nuit, ip.difficulte, j.inventaire.nombre("crochet")])
	await LT.secondes(self, 1.0)
	await _essai(ip, -1.1, true, "dedans, porte fermée, nuit")
	await _essai(ip, 1.3, false, "dehors (contrôle), porte fermée, nuit")
	if echecs.is_empty():
		print("E3M OK")
		quit(0)
	else:
		for e in echecs:
			print("E3M ECHEC ", e)
		quit(1)
