class_name PixelFxMagie
## PixelFX v3 (fx/pixelfx_v2) : les effets de la MAGIE (feu, glace, électricité, soin) en sprites pixel : zones, réactions, décharges,
## chaînes, en plus des impacts / projectiles / statuts de PixelFxLoin. EXCLUS (restent ceux du jeu, jamais d'appel ici) : ténèbres
## (rayon noir, explosion obscure...), force (télékinésie, répulsion, attraction : « esprit »), protection (boucliers, parades magiques).
## Nouvelles planches (catalogue ci-dessous, exportées par outils/pixelfx/config_v3.json) ; le lecteur PixelFx les lit comme les autres.
## Même règle de distance que PixelFxLoin (le jeu seul près de l'œil, PixelFX seul au-delà de 8 m, fondu entre).

const CATALOGUE := {
	"eau_geyser": {"mode": "mix", "m_px": 0.03, "eclat": 1.35},
	"foudre_tonnerre": {"mode": "mix", "m_px": 0.017, "eclat": 1.15},
	"foudre_frappe": {"mode": "add", "m_px": 0.02, "eclat": 1.3},
	"feu_pilier": {"mode": "mix", "m_px": 0.016, "eclat": 1.25},
	"feu_anneau": {"mode": "mix", "m_px": 0.02, "eclat": 1.25},
	"glace_nova": {"mode": "mix", "m_px": 0.018, "eclat": 1.2},
	"glace_pics": {"mode": "mix", "m_px": 0.018, "eclat": 1.2},
	"glace_eclats": {"mode": "mix", "m_px": 0.016, "eclat": 1.2},
	"vapeur_nuage": {"mode": "mix", "m_px": 0.04, "eclat": 1.2},   # passe 3 : nuage de vapeur (smoke-bomb sans la bombe)
	"feu_tornade": {"mode": "mix", "m_px": 0.03, "eclat": 1.25},   # passe 3 : colonne de flammes tournante (décharge incendiaire)
	# v4 (fx/magie_v4, scripts/fx/pixel_fx_v4.gd, outils/pixelfx/config_v4.json + gen_foudre_v4.gd) : foudre de zone / de corps, ténèbres (catégorie shadow)
	"foudre_coup": {"mode": "mix", "monde": true, "m_px": 0.02, "eclat": 1.3, "plafond": 1.2},
	"foudre_arc": {"mode": "mix", "monde": true, "m_px": 0.016, "eclat": 1.35, "plafond": 1.25},
	"foudre_etincelles": {"mode": "mix", "monde": true, "m_px": 0.02, "eclat": 1.35, "plafond": 1.25},
	"ombre_vortex": {"mode": "mix", "monde": true, "m_px": 0.014, "eclat": 1.2, "plafond": 1.0},
	"ombre_flammes": {"mode": "mix", "monde": true, "m_px": 0.02, "eclat": 1.15, "plafond": 1.1},
	"ombre_voile": {"mode": "mix", "monde": true, "m_px": 0.026, "eclat": 1.15, "plafond": 1.1},
	"ombre_fissures": {"mode": "mix", "monde": true, "m_px": 0.035, "eclat": 1.1, "plafond": 1.1},
	"ombre_tentacules": {"mode": "mix", "monde": true, "m_px": 0.02, "eclat": 1.15, "plafond": 1.1},
	"ombre_mains": {"mode": "mix", "monde": true, "m_px": 0.02, "eclat": 1.15, "plafond": 1.1},
	"ombre_sceau": {"mode": "mix", "monde": true, "m_px": 0.016, "eclat": 1.25, "plafond": 1.0},
	"ombre_malediction": {"mode": "mix", "monde": true, "m_px": 0.03, "eclat": 1.25, "plafond": 1.0},
	"ombre_aspiration": {"mode": "mix", "monde": true, "m_px": 0.016, "eclat": 1.25, "plafond": 1.0},
	"comete_ombre": {"mode": "mix", "monde": true, "m_px": 0.016, "eclat": 1.25, "plafond": 1.0},
	"explosion_obscure_m": {"fichier": "explosion_obscure", "mode": "mix", "monde": true, "m_px": 0.02, "eclat": 1.2, "plafond": 1.0},
}

## Luminosité de base (multiplie « eclat ») : les lieux sombres (crypte, nuit) montent pour garder la même lisibilité qu'en plein jour.
static func gain_lieu() -> float:
	return PixelFxLoin.gain_lieu()

## Zone d'un sort (EffetsMagie.zone) : retourne le poids PixelFX (0 près, 1 loin) pour que l'appelant réduise l'effet du jeu.
## feu : anneau de flammes ; glace : nova de pics ; électricité : éclairs du ciel au hasard dans le rayon ; soin : cercle doré.
static func zone(ecole: String, centre: Vector3, rayon: float, duree: float) -> float:
	if not PixelFxLoin.magie():
		return 0.0
	var k := PixelFxLoin.poids(centre)
	var d := clampf(duree, 0.6, 3.0)
	var b := PixelFxLoin.boost(centre)
	match ecole:
		"feu":
			PixelFx.jouer("feu_anneau", centre + Vector3(0, 0.05, 0), {"echelle": _echelle(rayon, 194, 0.02) * b, "vitesse": 2.8 / d})
		"glace":
			PixelFx.jouer("glace_nova", centre + Vector3(0, 0.05, 0), {"echelle": _echelle(rayon, 259, 0.018) * b, "vitesse": 2.6 / d})
			PixelFx.jouer("glace_pics", centre + Vector3(0, 0.05, 0), {"echelle": _echelle(rayon, 261, 0.018) * 0.9 * b, "retard": 0.1})
		"electricite":
			if PixelFxV4.actif():
				PixelFxV4.zone_foudre(centre, rayon, d)
				return k
			for i in clampi(int(rayon * 0.8), 1, 4):
				var a := randf() * TAU
				var r := sqrt(randf()) * rayon * 0.8
				PixelFx.jouer("foudre_frappe", centre + Vector3(cos(a) * r, 0.05, sin(a) * r), {"echelle": 0.9 * b, "retard": 0.12 + i * 0.35})
		"tenebres":
			if PixelFxV4.actif():
				PixelFxV4.zone_tenebres(centre, rayon, d)
		"soin":
			PixelFx.jouer("soin_zone", centre + Vector3(0, 0.05, 0), {"echelle": _echelle(rayon, 218, 0.014) * b, })
	return k

## Réaction entre deux écoles (EffetsMagie.reaction) : seules celles SANS ténèbres sont reprises (vapeur, décharge, décharge incendiaire).
static func reaction(nom: String, point: Vector3, rayon: float) -> float:
	if not PixelFxLoin.magie():
		return 0.0
	var k := PixelFxLoin.poids(point)
	var red := PixelFxLoin.REDUIT
	var b := PixelFxLoin.boost(point)
	var e := clampf(rayon * 0.5, 0.6, 1.8) * b
	match nom:
		"vapeur":
			var g := clampf(rayon * 0.9, 1.3, 2.6) * b
			PixelFx.jouer("vapeur_nuage", point + Vector3(0, 0.05, 0), {"echelle": g, "reduit_proche": red})
			PixelFx.jouer("vapeur_nuage", point + Vector3(0.5, 0.05, -0.3), {"echelle": g * 0.75, "reduit_proche": red, "retard": 0.25})
		"decharge":
			PixelFx.jouer("foudre_frappe", point + Vector3(0, 0.05, 0), {"echelle": 1.1 * b, "reduit_proche": red})
			PixelFx.jouer("foudre_tonnerre", point + Vector3(0, 0.05, 0), {"echelle": e * 1.5, "reduit_proche": red, "retard": 0.1})
		"decharge_incendiaire":
			PixelFx.jouer("foudre_frappe", point + Vector3(0, 0.05, 0), {"echelle": 1.1 * b, "reduit_proche": red})
			PixelFx.jouer("foudre_tonnerre", point + Vector3(0, 0.05, 0), {"echelle": e * 1.3, "reduit_proche": red, "retard": 0.1})
			PixelFx.jouer("feu_anneau", point + Vector3(0, 0.05, 0), {"echelle": maxf(_echelle(rayon, 194, 0.02), 1.4) * b, "reduit_proche": red, "retard": 0.2})
			PixelFx.jouer("feu_tornade", point + Vector3(0, 0.05, 0), {"echelle": clampf(rayon * 0.9, 1.3, 2.4) * b, "reduit_proche": red, "retard": 0.2})
			PixelFx.jouer("feu_pilier", point + Vector3(0, 0.05, 0), {"echelle": e * 1.2, "reduit_proche": red, "retard": 0.3})
		_:
			if PixelFxV4.actif() and PixelFxV4.reaction(nom, point, rayon):
				return k
			return 0.0   # cristaux_corrompus, flammes_obscures, arcs_violets : ténèbres, gardés tels quels
	return k

## Éclair du ciel (décharge d'un sort à charge) : un trait du ciel au point touché.
static func decharge(ecole: String, fin: Vector3, k: float) -> void:
	if ecole != "electricite" or not PixelFxLoin.magie():
		return
	if PixelFxV4.actif():
		var c := PixelFxV4.corps_proche(fin, 0.8)
		if c != null:
			PixelFxV4.corps_foudre(c, fin, k)
	PixelFx.jouer("foudre_frappe", fin + Vector3(0, 0.03, 0), {"echelle": clampf(0.7 + 0.4 * k, 0.7, 1.4) * PixelFxLoin.boost(fin), "reduit_proche": PixelFxLoin.REDUIT})

## Chaîne d'éclairs : une petite onde électrique sur chaque cible touchée (le tracé reste celui du jeu).
static func chaine(ecole: String, points: Array[Vector3]) -> void:
	if ecole != "electricite" or not PixelFxLoin.magie():
		return
	var i := 0
	for p in points:
		if i > 0 and not (PixelFxV4.actif() and PixelFxV4.corps_proche(p, 0.8) != null):   # v4 : sur un corps, c'est l'impact (arcs le long du squelette) qui parle
			PixelFx.jouer("foudre_tonnerre", p + Vector3(0, 0.05, 0), {"echelle": 0.6, "reduit_proche": PixelFxLoin.REDUIT, "retard": i * 0.06})
		i += 1

## Échelle pour qu'une planche de `px` pixels de large (m_px mètres par pixel) couvre un diamètre de 2 x rayon.
static func _echelle(rayon: float, px: float, m_px: float) -> float:
	return clampf(2.8 * rayon / (px * m_px), 0.6, 4.0)   # 1,4 x le diamètre réel : lisible à 10-15 m
