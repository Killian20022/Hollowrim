extends SceneTree
## Test sans fenêtre des EFFETS DE MAIN (retour exe 10, 2026-12-02) :
##   godot --headless --fixed-fps 60 --path . --script res://outils/test_mains_aura.gd -- --nouvelle --pixelfx
## 1. feu / glace / électricité tenus : l'aura PixelFX SEULE (1 sprite par main), plus de flamme / particules de l'ancienne aura
##    (GestionMagie), ni runes, fils ou noyau 3D (RunesOrbite) ; en 1re ET en 3e personne.
## 2. changements d'équipement (sort -> autre sort, sort -> ténèbres, sort -> arme, -> mains nues / rengainé), 1P et 3P : à chaque
##    étape, 0 ou 1 aura PixelFX par main, jamais une aura d'une école qu'on ne tient plus.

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

func _equiper(g: String, d: String) -> void:
	magie.equiper("droite", d)
	magie.equiper("gauche", g)
	await _images(20)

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

func _tenue(vue: String) -> void:
	for sort in ["boule_feu", "eclat_glace", "arc_electrique"]:
		await _equiper(sort, "vide")
		var sd := magie.eq.sort("gauche")
		var ecole := sd.ecole if sd != null else "?"
		var anc := _ancien("gauche")
		var px := _aura_px("gauche")
		_verif(px == String(PixelFxLoin.AURA.get(ecole, "-")) and not anc[0] and not anc[1],
			"%s : %s tenu -> aura PixelFX seule (« %s »), ancienne aura %s, runes/noyau %s" % [vue, ecole, px, "OUI" if anc[0] else "non", "OUI" if anc[1] else "non"])
		_verif(PixelFxLoin.auras_actives() == 1, "%s : %s : une seule aura PixelFX active (%d)" % [vue, ecole, PixelFxLoin.auras_actives()])
	# ténèbres (rayon noir) : pas d'aura PixelFX, l'effet de main du jeu reste (inchangé)
	await _equiper(RayonNoir.ID, "vide")
	var at := _ancien("gauche")
	_verif(_aura_px("gauche") == "" and at[1], "%s : ténèbres tenues -> aucune aura PixelFX, effet de main du jeu gardé" % vue)

func _changements(vue: String) -> void:
	# 5 changements et plus : sort -> sort -> ténèbres -> arme -> mains nues -> deux sorts -> rengainé
	var suite := [["boule_feu", "vide"], ["eclat_glace", "vide"], ["arc_electrique", "boule_feu"], [RayonNoir.ID, "vide"],
		["boule_feu", "epee"], ["vide", "epee"], ["eclat_glace", "arc_electrique"], ["vide", "vide"], ["boule_feu", "vide"], ["vide", "vide"]]
	for e in suite:
		await _equiper(e[0], e[1])
		var attendu := 0
		var detail := []
		for m in ["gauche", "droite"]:
			var sd := magie.eq.sort(m)
			var ec := sd.ecole if sd != null else ""
			var px := _aura_px(m)
			var voulu := String(PixelFxLoin.AURA.get(ec, ""))
			if voulu != "":
				attendu += 1
			_verif(px == voulu, "%s : %s / %s, main %s : aura « %s » (attendue « %s »)" % [vue, e[0], e[1], m, px, voulu])
			detail.append(px)
		_verif(PixelFxLoin.auras_actives() == attendu and attendu <= 2, "%s : %s / %s : %d aura(s) PixelFX active(s) (attendu %d)" % [vue, e[0], e[1], PixelFxLoin.auras_actives(), attendu])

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
	_verif(PixelFxLoin.actif(), "PixelFX actif")
	magie.eq.apprendre_tout()
	await _tenue("1P")
	await _changements("1P")
	s.joueur.basculer_vue(true)
	await _images(10)
	await _tenue("3P")
	await _changements("3P")
	# retour en 1P avec un sort tenu : l'aura de la paume du corps est éteinte, celle de la main FPS reprend (1 seule)
	await _equiper("boule_feu", "vide")
	s.joueur.basculer_vue(false)
	await _images(10)
	_verif(PixelFxLoin.auras_actives() == 1 and _aura_px("gauche") == "boule_feu", "bascule 3P -> 1P, feu tenu : 1 aura, sur la main FPS (%d)" % PixelFxLoin.auras_actives())
	await _equiper("vide", "vide")
	_verif(PixelFxLoin.auras_actives() == 0, "mains nues : 0 aura")
	print("ECHECS : %d" % (0 if _ok else 1), "  (", _n, " vérifications)")
	quit(0 if _ok else 1)
