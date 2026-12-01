extends "res://scripts/magie/galerie_magie.gd"
## Scène de démonstration PixelFX (scenes/demo_pixel_fx.tscn) : la galerie de la magie (même décor, même main de joueur en
## vue FPS, mêmes cibles) avec, pour chaque sort retenu, un plan AVANT (l'effet actuel du jeu, joué par EffetsMagie /
## GerbePixels / RunesOrbite) puis un plan APRÈS (la version PixelFX, PixelFx.jouer) aux mêmes instants. N'appelle AUCUN
## effet existant à la place d'un autre : les plans « px_* » ne touchent que scripts/fx/pixel_fx.gd.
##   godot --path . res://scenes/demo_pixel_fx.tscn -- [--lieu=crypte|dehors] [--plans=a,b] [--captures=<dossier>]
##       [--perf]   mesure : coût d'une salve PixelFX (n effets à la fois) en temps GPU et d'image, contre la base
##   Vidéo : --write-movie <fichier.avi> --fixed-fps 30 --resolution 1280x720 -- --lieu=crypte (fenêtre hors écran : godot_slot.sh)

## Plans : [nom, durée (s), instant de la capture (s), étiquette]. Les plans sans « px_ » sont ceux de la galerie (AVANT).
const PLANS_PX := [
	["boule_feu", 1.6, 0.16, "AVANT  boule de feu (jeu)"], ["px_boule_feu", 1.6, 0.16, "APRES  boule de feu (PixelFX)"],
	["explosion_feu", 1.8, 0.42, "AVANT  impact de feu (jeu)"], ["px_explosion_feu", 1.8, 0.42, "APRES  impact de feu (PixelFX)"],
	["lance_givre", 1.6, 0.3, "AVANT  lance de givre (jeu)"], ["px_lance_glace", 1.6, 0.3, "APRES  lance de givre (PixelFX)"],
	["eclat_glace", 1.8, 0.55, "AVANT  impact de glace (jeu)"], ["px_eclat_glace", 1.8, 0.55, "APRES  impact de glace (PixelFX)"],
	["chaine_eclairs", 1.6, 0.25, "AVANT  foudre en chaine (jeu)"], ["px_foudre", 1.6, 0.25, "APRES  foudre, impacts (PixelFX)"],
	["trait_ombre", 1.6, 0.3, "AVANT  rayon noir (jeu)"], ["px_rayon_noir", 1.6, 0.3, "APRES  rayon noir (PixelFX)"],
	["explosion_obscure", 2.2, 0.6, "AVANT  explosion obscure (jeu)"], ["px_explosion_obscure", 2.2, 0.6, "APRES  explosion obscure (PixelFX)"],
	["esprit_main", 1.8, 1.2, "AVANT  orbe d'esprit / telekinesie (jeu)"], ["px_orbe_esprit", 1.8, 1.2, "APRES  orbe d'esprit (PixelFX)"],
	["soin_cible", 2.2, 1.0, "AVANT  soin sur un allie (jeu)"], ["px_soin", 2.2, 1.0, "APRES  soin sur un allie (PixelFX)"],
	["lame_etincelles", 1.2, 0.2, "AVANT  etincelles de lame (jeu)"], ["px_etincelles", 1.2, 0.2, "APRES  etincelles de lame (PixelFX)"],
	["lame_poussiere", 1.4, 0.35, "AVANT  poussiere de coup (jeu)"], ["px_poussiere", 1.4, 0.35, "APRES  poussiere de coup (PixelFX)"],
	["px_flamme_esprit", 2.0, 1.0, "APRES  flamme d'esprit (PixelFX, hors comparaison)"],
	["px_parade", 1.2, 0.2, "APRES  parade, lame contre lame (PixelFX, hors comparaison)"],
]

var _px_proj: Array = []   # [PixelFx, depart, arrivee, t, duree, nom d'impact]
var _px_runes: RunesOrbite
var _px_tenus: Array[PixelFx] = []

func _ready() -> void:
	super._ready()
	if _arg("sans-pixelfx") != "":
		PixelFx.actif = false
	var filtre := _arg("plans")
	_plans.clear()
	for p in PLANS_PX:
		if filtre == "" or filtre.split(",").has(p[0]):
			_plans.append(p)
	PixelFx.prechauffer()

func _process(dt: float) -> void:
	_maj_px(dt)
	super._process(dt)

func _debut(nom: String) -> void:
	for p in _plans:
		if p[0] == nom:
			_texte.text = p[3]
	var sol_c := Vector3(0, 0, -6.2)
	match nom:
		# ---- AVANT : le jeu tel qu'il est (effets existants, non modifiés)
		"esprit_main":
			_px_runes = RunesOrbite.new()
			_px_runes.ecole = "esprit"
			_px_runes.sort = "telekinesie"
			_px_runes.suivi = paume_g
			_px_runes.cote = 1.0
			_px_runes.intensite = 1.0
			_px_runes.etat = 3
			paume_g.add_child(_px_runes)
		"soin_cible":
			EffetsMagie.aura_main(paume_g, "soin", 1.0)
			EffetsMagie.zone("soin", Vector3(0, 0, -3.6), 1.6, 2.2)
		"lame_etincelles":
			GerbePixels.emettre(self, Vector3(0.2, 1.1, -3.2), Vector3(0.3, 0.4, 1.0).normalized(), "etincelles", 1.4)
		"lame_poussiere":
			GerbePixels.emettre(self, Vector3(0.2, 0.15, -3.2), Vector3.UP, "poussiere", 1.4)
		# ---- APRES : PixelFX
		"px_boule_feu":
			EffetsMagie.aura_main(paume_g, "feu", 1.0)   # l'aura de main reste celle du jeu : seul le projectile change
			_px_tirer("boule_feu", _vise(), 0.45, "")
		"px_explosion_feu":
			EffetsMagie.aura_main(paume_g, "feu", 1.0)
			_px_tirer("boule_feu", _vise(), 0.3, "explosion_feu")
		"px_lance_glace":
			EffetsMagie.aura_main(paume_g, "glace", 1.0)
			_px_tirer("lance_glace", _vise(), 0.55, "eclat_glace")
		"px_eclat_glace":
			EffetsMagie.aura_main(paume_g, "glace", 1.0)
			for k in 3:
				_px_tirer("lance_glace", _vise(k), 0.35 + k * 0.05, "eclat_glace", 0.45)
		"px_foudre":
			EffetsMagie.aura_main(paume_g, "electricite", 1.0)
			for k in 3:
				var c: int = [1, 0, 2][k]
				PixelFx.jouer("foudre_impact", _vise(c), {"retard": 0.06 * k, "echelle": 1.1})
		"px_rayon_noir":
			EffetsMagie.aura_main(paume_g, "tenebres", 1.0)
			var a := paume_g.global_position
			var b := _vise()
			var d := b - a
			# le rayon est un sprite long (pivot à la main) : échelle pour qu'il atteigne la cible
			var pl := PixelFx.charger("rayon_noir")
			var ech := d.length() / ((pl.taille.x - pl.pivot.x) * pl.m_px)
			_px_tenus.append(PixelFx.jouer("rayon_noir", a, {"axe": d, "echelle": ech, "boucle": true, "duree": 0.6, "fondu_oeil": false}))
		"px_explosion_obscure":
			PixelFx.jouer("explosion_obscure", sol_c + Vector3(0, 0.05, 0), {"echelle": 1.4})
		"px_orbe_esprit":
			_px_tenus.append(PixelFx.jouer("orbe_esprit", paume_g.global_position, {"suit": paume_g, "decalage": Vector3(0, 0.12, 0), "boucle": true, "echelle": 1.0, "fondu_oeil": false}))
		"px_flamme_esprit":
			_px_tenus.append(PixelFx.jouer("flamme_esprit", Vector3(0, 0.0, -4.5), {"boucle": true, "echelle": 1.2}))
		"px_soin":
			EffetsMagie.aura_main(paume_g, "soin", 1.0)
			PixelFx.jouer("soin_zone", Vector3(0, 0.02, -3.6), {"echelle": 1.0})
		"px_etincelles":
			PixelFx.jouer("etincelles_lame", Vector3(0.2, 1.1, -3.2), {"echelle": 1.4, "axe": Vector3(0.3, 0.4, 1.0)})
		"px_poussiere":
			PixelFx.jouer("poussiere_sol", Vector3(0.2, 0.0, -3.2), {"echelle": 0.9})
		"px_parade":
			PixelFx.jouer("parade_lames", Vector3(0.2, 1.3, -3.2), {"echelle": 1.4})
		_:
			super._debut(nom)
	if _i >= 0 and _i < _plans.size():
		_texte.text = String(_plans[_i][3])

func _fin(nom: String) -> void:
	super._fin(nom)
	if _px_runes != null and is_instance_valid(_px_runes):
		_px_runes.queue_free()
		_px_runes = null
	for n in _px_tenus:
		if is_instance_valid(n):
			n.arreter()
	_px_tenus.clear()
	for e in _px_proj:
		if is_instance_valid(e[0]):
			e[0].arreter()
	_px_proj.clear()
	PixelFx.tout_arreter()
	EffetsMagie.aura_main(paume_g, "glace", 0.0)
	EffetsMagie.aura_main(paume_g, "electricite", 0.0)
	EffetsMagie.aura_main(paume_g, "tenebres", 0.0)
	EffetsMagie.aura_main(paume_g, "soin", 0.0)

func _pendant(nom: String, t: float) -> void:
	if nom.begins_with("px_") or nom == "esprit_main" or nom.begins_with("lame_") or nom == "soin_cible":
		return
	super._pendant(nom, t)

## Projectile PixelFX : le sprite orienté suit la trajectoire de la paume à la cible, puis l'impact PixelFX prend le relais
## (c'est la logique du sort qui déplace et libère, comme pour projectile_visuel).
func _px_tirer(nom: String, cible: Vector3, duree: float, impact: String, echelle := 1.0) -> void:
	var dep := paume_g.global_position + _dir_vers(paume_g, cible) * 0.15
	var p := PixelFx.jouer(nom, dep, {"boucle": true, "orienter_vitesse": true, "echelle": echelle, "axe": cible - dep})
	if p != null:
		_px_proj.append([p, dep, cible, 0.0, duree, impact])

func _maj_px(dt: float) -> void:
	var i := _px_proj.size() - 1
	while i >= 0:
		var e: Array = _px_proj[i]
		e[3] += dt
		var k := clampf(e[3] / e[4], 0.0, 1.0)
		var p: PixelFx = e[0]
		if is_instance_valid(p):
			p.global_position = (e[1] as Vector3).lerp(e[2], k)
		if k >= 1.0:
			if is_instance_valid(p):
				p.arreter()
			if String(e[5]) != "":
				var n := ((e[1] as Vector3) - (e[2] as Vector3)).normalized()
				PixelFx.jouer(String(e[5]), e[2], {"echelle": 1.0 if e[5] == "explosion_feu" else 1.1, "decalage": n * 0.05})
			_px_proj.remove_at(i)
		i -= 1

# ---------------------------------------------------------------- mesure (--perf)

## Coût de PixelFX, temps GPU (fenêtre + couche fine) et temps d'image :
##   base (aucun effet) ; UN effet (explosion de feu, le plus grand) ; 8 effets en boucle à la fois ; puis, pour comparer,
##   4 zones d'école du jeu à la fois (feu, glace, électricité, ténèbres : EffetsMagie.zone) dans la même scène.
func _perf() -> void:
	await get_tree().create_timer(1.5).timeout
	var base := await _mesurer(240, func() -> void: pass)
	var un := PixelFx.jouer("explosion_feu", Vector3(0, 0.6, -4.0), {"boucle": true, "echelle": 1.0})
	await get_tree().create_timer(0.5).timeout
	var m1 := await _mesurer(240, func() -> void: pass)
	un.arreter()
	var noms := ["boule_feu", "lance_glace", "foudre_impact", "explosion_obscure", "soin_zone", "eclat_glace", "etincelles_lame", "explosion_feu"]
	var lot: Array[PixelFx] = []
	for k in 8:
		lot.append(PixelFx.jouer(noms[k], Vector3(-2.4 + k * 0.7, 1.0, -3.2 - (k % 3) * 0.8), {"boucle": true, "echelle": 1.3, "axe": Vector3.RIGHT}))
	await get_tree().create_timer(0.5).timeout
	var m8 := await _mesurer(240, func() -> void: pass)
	var st := PixelFx.stats()
	PixelFx.tout_arreter()
	await get_tree().create_timer(0.8).timeout
	EffetsMagie.prechauffer()
	for e in ["feu", "glace", "electricite", "tenebres"]:
		EffetsMagie.zone(e, Vector3(-2.4 + ["feu", "glace", "electricite", "tenebres"].find(e) * 1.6, 0, -4.5), 1.8, 60.0)
	await get_tree().create_timer(0.8).timeout
	var jeu := await _mesurer(240, func() -> void: pass)
	var s2 := EffetsMagie.stats()
	print("PERF_PIXELFX %s : sans effet %.2f ms (GPU %.2f) ; 1 effet PixelFX %.2f ms (GPU %.2f) ; 8 effets PixelFX %.2f ms (%d appels, GPU %.2f ; %s) ; 4 zones du jeu %.2f ms (%d appels, GPU %.2f ; %d particules, %d emetteurs)" % [
		lieu, base[0], base[2], m1[0], m1[2], m8[0], m8[1], m8[2], st, jeu[0], jeu[1], jeu[2], s2.particules, s2.emetteurs])
	get_tree().quit()
