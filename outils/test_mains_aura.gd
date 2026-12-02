extends SceneTree
## Test sans fenêtre des EFFETS DE MAIN (retour exe 10, 2026-12-02) :
##   godot --headless --fixed-fps 60 --path . --script res://outils/test_mains_aura.gd -- --nouvelle --pixelfx
## Retour exe 10 v2 : l'utilisateur garde l'effet de main ORIGINAL (GestionMagie + RunesOrbite), PixelFxLoin.AURA_MAINS = false.
## 1. feu / glace / électricité tenus : l'effet original seul (aura GestionMagie et/ou runes / noyau de la bonne école), AUCUNE aura
##    PixelFX ; en 1re ET en 3e personne.
## 2. changements d'équipement (sort -> autre sort, sort -> ténèbres, sort -> arme, -> mains nues / rengainé), 1P et 3P : à chaque
##    étape, 0 ou 1 effet de main par main, toujours de l'école tenue (jamais un effet resté d'un sort qu'on ne tient plus),
##    0 en mains nues, et 0 aura PixelFX.

const SCENE := preload("res://scenes/test_magie.tscn")
const DT := 1.0 / 60.0

var _ok := true
var _n := 0
var s: Node3D
var mains: Node3D
var magie: MainSort

func _init() -> void:
	_tester.call_deferred()

func _verif(cond: bool, msg: String) -> void:
	_n += 1
	print(("OK     " if cond else "ECHEC  ") + msg)
	if not cond:
		_ok = false

func _images(n: int) -> void:
	for i in n:
		s.joueur.mana = s.joueur.mana_max
		mains.avancer(DT)
		await process_frame

func _equiper(g: String, d: String, n := 20) -> void:
	magie.equiper("droite", d)
	magie.equiper("gauche", g)
	await _images(n)

## Ancien effet visible dans la main `m` : [aura GestionMagie vivante, runes/fils/noyau visibles].
func _ancien(m: String) -> Array:
	var p := magie._p(m)
	var g := GestionMagie.obtenir()
	var aura_g: bool = g != null and p != null and g._auras.has(p.get_instance_id())
	var r = magie._runes[m]
	var dessin := false
	if r != null and is_instance_valid(r):
		var ro := r as RunesOrbite
		dessin = ro.noyau != null or not ro._runes.is_empty() or not ro._fils.is_empty()
	return [aura_g, dessin]

## Aura PixelFX de la main `m` : nom de la planche jouée ("" = aucune).
func _aura_px(m: String) -> String:
	var p := magie._p(m)
	if p == null:
		return ""
	var ex: PixelFx = PixelFxLoin._auras.get(p.get_instance_id(), null)
	if ex == null or not is_instance_valid(ex) or not ex.en_cours():
		return ""
	return ex._p.nom

## Effet de main original de la main `m` : écoles visibles ("" si rien) [école de l'aura GestionMagie, école des runes dessinées].
func _effet(m: String) -> Array:
	var anc := _ancien(m)
	var p := magie._p(m)
	var g := GestionMagie.obtenir()
	var eg := ""
	if anc[0]:
		eg = String(g._auras[p.get_instance_id()].ecole)
	var er := ""
	var r = magie._runes[m]
	if r != null and is_instance_valid(r) and not r.is_queued_for_deletion():
		er = String((r as RunesOrbite).ecole)
	return [eg, er]

## Nombre d'effets de main (0 ou 1 attendu) et vrai si tout ce qui est visible est de l'école `ec` ("" = rien ne doit rester).
func _verif_main(vue: String, quoi: String, m: String) -> int:
	var sd := magie.eq.sort(m)
	var ec := sd.ecole if sd != null else ""
	var e := _effet(m)
	var present: bool = e[0] != "" or e[1] != ""
	var bon := true
	if ec == "":
		bon = not present
	else:
		bon = present and (e[0] == "" or e[0] == magie_ecole_aura(ec)) and (e[1] == "" or e[1] == ec)
	_verif(bon and _aura_px(m) == "", "%s : %s, main %s (tient « %s ») : effet original aura « %s » runes « %s », PixelFX « %s »" % [vue, quoi, m, ec, e[0], e[1], _aura_px(m)])
	return 1 if present else 0

## École de l'aura GestionMagie pour une école tenue (mêmes règles que le jeu : esprit -> protection, école inconnue -> feu).
func magie_ecole_aura(ec: String) -> String:
	if ec == Telekinesie.ECOLE:
		ec = Telekinesie.ECOLE_VISUELLE
	return GestionMagie.obtenir()._ecole_ok(ec)

func _tenue(vue: String) -> void:
	for sort in ["boule_feu", "eclat_glace", "arc_electrique", RayonNoir.ID]:
		await _equiper(sort, "vide")
		var n := _verif_main(vue, sort + " tenu", "gauche")
		_verif(n == 1, "%s : %s tenu -> effet de main original présent" % [vue, sort])
		_verif(PixelFxLoin.auras_actives() == 0, "%s : %s : aucune aura PixelFX (%d)" % [vue, sort, PixelFxLoin.auras_actives()])

func _changements(vue: String) -> void:
	# 10 changements : sort -> sort -> ténèbres -> arme -> mains nues -> deux sorts -> rengainé
	var suite := [["boule_feu", "vide"], ["eclat_glace", "vide"], ["arc_electrique", "boule_feu"], [RayonNoir.ID, "vide"],
		["boule_feu", "epee"], ["vide", "epee"], ["eclat_glace", "arc_electrique"], ["vide", "vide"], ["boule_feu", "vide"], ["vide", "vide"]]
	for e in suite:
		await _equiper(e[0], e[1], 3)   # vérifié 3 images (0,05 s) après le changement : « tout de suite »
		var total := 0
		for m in ["gauche", "droite"]:
			total += _verif_main(vue, "%s / %s" % [e[0], e[1]], m)
		if e[0] == "vide" and e[1] == "vide":
			_verif(total == 0, "%s : mains nues : 0 effet de main (%d)" % [vue, total])
		_verif(PixelFxLoin.auras_actives() == 0, "%s : %s / %s : 0 aura PixelFX" % [vue, e[0], e[1]])

func _tester() -> void:
	RetourCoups.arret_actif = false
	RetourImpact.arret_actif = false
	s = SCENE.instantiate()
	s.options = {"draugr": "aucun", "sans-aide": ""}
	root.add_child(s)
	mains = s.joueur.mains
	magie = mains.magie
	mains.pas_manuel = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for i in 20:
		await physics_frame
	_verif(PixelFxLoin.actif() and not PixelFxLoin.AURA_MAINS, "PixelFX actif, aura PixelFX des mains coupée (AURA_MAINS = false)")
	magie.eq.apprendre_tout()
	await _tenue("1P")
	await _changements("1P")
	s.joueur.basculer_vue(true)
	await _images(10)
	await _tenue("3P")
	await _changements("3P")
	# retour en 1P avec un sort tenu : un seul effet, sur la main FPS
	await _equiper("boule_feu", "vide")
	s.joueur.basculer_vue(false)
	await _images(10)
	_verif(_verif_main("bascule 3P -> 1P", "feu tenu", "gauche") == 1, "bascule 3P -> 1P, feu tenu : effet original sur la main")
	await _equiper("vide", "vide")
	var n := 0
	for m in ["gauche", "droite"]:
		n += _verif_main("fin", "mains nues", m)
	_verif(n == 0 and PixelFxLoin.auras_actives() == 0, "mains nues : 0 effet, 0 aura PixelFX")
	print("ECHECS : %d" % (0 if _ok else 1), "  (", _n, " vérifications)")
	quit(0 if _ok else 1)
