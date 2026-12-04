class_name CrypteDonjon
extends DonjonKit
## La crypte de Svanhild, assemblée avec le KIT de donjon (scripts/donjon_kit.gd) : `plan()` est une TABLE de modules (salles, couloirs,
## escaliers) avec leurs liaisons, leurs graines et leurs accroches gameplay (identifiants fixes) ; ce fichier ne contient ensuite que les
## récits propres à chaque salle (méthodes `_x_*`), en repère de la crypte (x est, z sud ; l'entrée est en z = +4, on s'enfonce vers -Z ;
## étage inférieur : y = -6). Les pièces maîtresses (arène, tombeau) sont aussi des modules, avec un `extra` spécifique.
## Construit dans un fil d'exécution, hors de l'arbre : ne produit que des maillages, collisions, lumières et des listes de données
## (interactions, gardiens, demandes de pièges/mécanismes, zones) que `tertre.gd` instancie ensuite. Plan des étages : docs/DONJONS.md.

# fragments de sceau (objets de l'inventaire) et événements
const FRAG_OS := "fragment_sceau_os"
const FRAG_GIVRE := "fragment_sceau_givre"
const FRAG_EAU := "fragment_sceau_eau"
const EVT_OS := "crypte:fragment_os"                 # marqueur « fragment pris » (l'interaction disparaît)
const EVT_GIVRE := "crypte:fragment_givre"
const EVT_EAU := "crypte:fragment_eau"
const REVEIL_OS := "ramasse:fragment_sceau_os"       # événement de quête qui réveille le gardien (émis à l'entrée dans le sac)
const REVEIL_GIVRE := "ramasse:fragment_sceau_givre"
const REVEIL_EAU := "ramasse:fragment_sceau_eau"
## L9 : épée couchée sur un râtelier (glb : +Y lame, +X tranchant) : lame le long de +x du présentoir, tranchant vertical, plat face au mur.
const EPEE_COUCHEE := Basis(Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1))

# ------------------------------------------------------------------ crypte v2 : tables de données (voir docs/DONJONS.md §13 et scripts/crypte_v2.gd)
# Positions en repère de la CRYPTE (comme les accroches). Salle et couloir pilotes de la refonte graphique (références/crypte_v2_planche.png, vues 2/6 et 3).
const V2_NICHES := {
	"auto": false,
	"arche": "arche_2p0", "pilier": "pilier_mur_1p6", "naissance": 1.6,
	"eboulis": [{"pos": Vector3(1.0, 0, -8.2), "mod": "eboulis_c", "lacet": 0.6}],      # audit 2026-10-23 : l'éboulis « a » entrait dans la niche ouest
	"dalles": [{"pos": Vector3(0.25, 0, -10.6), "mod": "dalles_a"}, {"pos": Vector3(-0.2, 0, -14.6), "mod": "dalles_b"}, {"pos": Vector3(0.0, 0, -17.4), "mod": "dalles_c"}],
	"appliques": [{"cote": "E", "z": -10.25}, {"cote": "O", "z": -13.75}],      # hors des niches (la torche était plantée dans le cadre de la niche est)
	"flaques": [{"pos": Vector3(-0.15, 0, -11.9), "r": 0.55, "graine": 3}],
}
const V2_RITUELLE := {
	"auto": false,
	"piliers": [-6.2, -3.4, 3.4, 6.2], "pilier": "pilier_mur_3p2", "naissance": 3.2, "arche": "arche_10p7",
	"statues": [{"pos": Vector3(-4.8, 0, -52.85), "lacet": 0.0}, {"pos": Vector3(4.8, 0, -52.85), "lacet": 0.0}],      # devant les panneaux (dos à 0,4 m du mur)
	"bannieres": [{"pos": Vector3(-4.8, 5.3, -53.7), "vers": Vector3(0, 0, 1), "long": 2.6}, {"pos": Vector3(4.8, 5.3, -53.7), "vers": Vector3(0, 0, 1), "long": 2.6}],
	"sarcophages": [{"pos": Vector3(-5.75, 0, -47.5), "lacet": PI * 0.5}],
	"bougies": [Vector3(-5.35, 0, -45.6), Vector3(-4.95, 0, -49.7)],      # hors du socle des sceaux
	"candelabres": [{"pos": Vector3(-5.9, 0, -45.85), "lumiere": true}, {"pos": Vector3(-3.55, 0, -52.3)}, {"pos": Vector3(3.55, 0, -52.3)}],
	"eboulis": [{"pos": Vector3(5.7, 0, -46.9), "mod": "eboulis_b", "lacet": 0.4}, {"pos": Vector3(-6.0, 0, -50.8), "mod": "eboulis_a", "lacet": 1.1}, {"pos": Vector3(5.7, 0, -43.3), "mod": "eboulis_c", "lacet": 2.6}],
	"dalles": [{"pos": Vector3(2.2, 0, -44.4), "mod": "dalles_a"}, {"pos": Vector3(-1.8, 0, -51.5), "mod": "dalles_b"}, {"pos": Vector3(5.2, 0, -50.6), "mod": "dalles_c"}],
	"flaques": [{"pos": Vector3(-2.7, 0, -43.9), "r": 0.9, "graine": 1}, {"pos": Vector3(3.9, 0, -52.0), "r": 0.8, "graine": 2}],
	"givre": 7,
}

## Réglages v2 des salles en mode auto (le reste est déduit de la forme de la salle) : pas de statue de plus là où le récit en a déjà
## (tombeau, trône, chapelle, antichambre) ni dans la galerie des statues (l'énigme doit rester lisible).
const V2_SALLES := {
	"reliquaires": {"statues_auto": 0},
	"tombeau": {"statues_auto": 0},
	"g4": {"statues_auto": 0},
	"lb2a": {"statues_auto": 0},
	"antichambre": {"statues_auto": 0},
	"arene": {"eviter_lustre": [Vector3(0, 0, -72.0)]},
	"prep": {"lumieres_statue": false},      # sa statue (déplacée hors de la table d'embaumement) éclairait le sol des niches et de s1 : 9 lumières sur un maillage      # oculus du récit : le lustre central passe à côté
}

## Lot C9 (atmosphère, docs/INSPIRATION_IGNITE.md §2.11) : champ `accent` des salles = couleur dominante (Lumieres.ACCENTS) ;
## `accent_pos` (repère de la crypte) : où poser la lumière d'accent (Rune / Cristal) si le budget le permet. Rune cyan : salles des
## sceaux ; glace bleue : trône de glace et salle piégée ; braise : salle de préparation et chapelle ; noir : ossuaire.
const ACCENTS := {
	"rituelle": {"accent": "rune", "accent_pos": Vector3(0.0, 2.2, -51.0)},
	"arene": {"accent": "rune"},
	"g4": {"accent": "glace", "accent_pos": Vector3(54.0, 1.6, -30.0)},
	"g1": {"accent": "glace"},
	"prep": {"accent": "braise"},
	"lb2a": {"accent": "braise"},
	"ossuaire": {"accent": "noir"},
	"ossuaire_secret": {"accent": "noir"},
}

func construire() -> void:
	d.sans_brume.append([Vector3(-16.0, BAS, -53.0), 1.3])     # corps du compagnon mort
	for m: Dictionary in plan():
		m.merge(ACCENTS.get(m["id"], {}), false)
		module(m)
		for k in ["accent", "accent_pos"]:
			if m.has(k):
				modules[m["id"]][k] = m[k]
	verifier()
	Lumieres.atmosphere(d, self)     # brume au sol, halos de brume, accents (avant CrypteDecor.finir : tampons encore ouverts)

## Portée de dessin ~30 m (bord proche) pour tous les maillages d'une racine de crypte. À appeler APRÈS `CrypteDecor.finir()` (les
## maillages fusionnés par case de 8 m n'existent pas avant : l'ancienne boucle de `construire()` ne voyait rien et la portée de 70 m
## n'a jamais été appliquée). La portée se mesure au centre de l'objet : on ajoute son demi-diamètre (borné). Au-delà, la brume
## (densité 0,028) noie déjà l'essentiel. Sans effet sur ce qui a déjà une portée.
const PORTEE_DESSIN := 30.0
static func limiter_portee(racine: Node) -> void:
	for n in racine.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if g.visibility_range_end > 0.0:
			continue
		var d := g.get_aabb().size.length() * 0.5
		if d > 30.0:
			continue
		g.visibility_range_end = PORTEE_DESSIN + d
		g.visibility_range_end_margin = 3.0

# ------------------------------------------------------------------ la table
func _salle(id: String, o: Vector2, dim: Vector2, h: float, theme: String, role: String, graine: int, ouv: Array, plus := {}) -> Dictionary:
	var m := {"id": id, "type": "salle", "o": o, "dim": dim, "h": h, "theme": theme, "role": role, "graine": graine, "ouv": ouv}
	m.merge(plus, true)
	return m

## Couloir : `o` = centre, `longueur` le long de l'axe ; rot 0 = le long de Z (N = nord), rot 1 = le long de X (N = ouest, S = est).
func _cl(id: String, o: Vector2, longueur: float, rot: int, h: float, theme: String, graine: int, vers_n: String, vers_s: String, plus := {}) -> Dictionary:
	var m := {"id": id, "type": "couloir", "o": o, "dim": Vector2(3.2, longueur), "h": h, "rot": rot, "theme": theme, "role": "passage", "graine": graine,
		"ouv": [["N", 0.0, 3.2, false, vers_n], ["S", 0.0, 3.2, false, vers_s]]}
	m.merge(plus, true)
	return m

func _es(id: String, o: Vector2, rot: int, y_haut: float, y_bas: float, longueur: float, vers_haut: String, vers_bas: String, theme := "tombeau") -> Dictionary:
	return {"id": id, "type": "escalier", "o": o, "dim": Vector2(3.2, longueur), "rot": rot, "y_haut": y_haut, "y_bas": y_bas, "theme": theme, "vers_haut": vers_haut, "vers_bas": vers_bas}

func _it(id: String, pos: Vector3, nom: String, verbe: String, genre: String, extra := {}) -> Dictionary:
	var it := {"id": id, "pos": pos, "nom": nom, "verbe": verbe, "genre": genre}
	it.merge(extra, true)
	return it

func _texte(id: String, pos: Vector3, nom: String, verbe: String, lignes: Array) -> Dictionary:
	return _it(id, pos, nom, verbe, "texte", {"texte": lignes})

## Texte tiré de data/quetes.json (quetes.texte(cle)) ; `plus` : lignes ajoutées.
func _cle(id: String, pos: Vector3, nom: String, verbe: String, cle: String, plus := []) -> Dictionary:
	return _it(id, pos, nom, verbe, "texte", {"cle": cle, "plus": plus})

func _e(id: String, type: String, pos: Vector3, lacet := 0.0, dort := true, debout := false, extra := {}) -> Dictionary:
	return {"id": id, "type": type, "pos": pos, "lacet": lacet, "dort": dort, "debout": debout, "extra": extra}

func plan() -> Array:
	var B := BAS
	var r: Array = []
	var serment := {"reveil_evt": "vague_gardiens", "vie_imposee": ReglagesCombat.vie("gardien_serment"), "degats_imposes": ReglagesCombat.degats("guerrier"), "nom_affiche": "Gardien du serment"}
	# ============================================================ COLONNE VERTÉBRALE (étage 0)
	# vestibule (entrée), alcôve d'Eirik et couloir de la herse : bâtis par tertre.gd (pièces uniques : levier, herse, corps d'Eirik)
	r.append(_cl("niches", Vector2(0, -12), 12.0, 0, 3.0, "tombeau", 3, "prep", "",
		{"role": "combat", "extra": "_x_niches", "detritus": false, "lum": {"appliques": 2},
		"v2": V2_NICHES,
		"ouv": [["N", 0.0, 3.2, false, "prep"], ["S", 0.0, 3.2, false, ""], ["O", 3.0, 3.2, false, "s1"]],
		"ennemis": [_e("cr_niches_1", "sbire", Vector3(0.7, 0, -13.0), -PI * 0.5, true, true), _e("cr_niches_2", "sbire", Vector3(-0.7, 0, -16.8), PI * 0.5, true, true)]}))
	r.append(_salle("prep", Vector2(0, -25), Vector2(14, 14), 4.6, "tombeau", "combat", 5,
		[["S", 0.0, 3.2, false, "niches"], ["N", 0.0, 3.2, false, ""], ["O", 0.0, 3.0, false, ""], ["O", 5.2, 3.2, false, "w1"], ["E", -4.7, 3.2, false, "g0"]],
		{"lum": {"braseros": 2, "appliques": 2}, "extra": "_x_prep",
		"garnitures": [["piliers", {"pts": [Vector3(-3.5, 0, -28.5), Vector3(-3.5, 0, -21.5), Vector3(3.5, 0, -28.5), Vector3(3.5, 0, -21.5)], "h": 4.6, "largeur": 0.9}], ["oculus", {"pos": Vector3(0, 0, -25)}]],
		"ennemis": [_e("cr_prep_1", "guerrier", Vector3(4.6, 0, -26.8), -PI * 0.5, false), _e("cr_prep_2", "sbire", Vector3(2.5, 0, -23.5), 2.0, true, false, {"zombie": true}), _e("cr_prep_3", "sbire", Vector3(-2.0, 0, -30.0), -0.8, true, false, {"zombie": true})],   # zombies : se relèvent du sol, mains nues (draugr.gd)
		"coffres": [{"id": "cof_prep", "pos": Vector3(-6.2, 0, -30.9), "lacet": PI * 0.5, "butin": {"pieces": 22, "os_draugr": 1, "table": "coffre_crypte"}}],
		"interactions": [_it("cach_prep", Vector3(-4.9, 0.45, -26.9), "Bandelettes cousues", "Défaire les bandelettes", "coffre", {"butin": {"pieces": 25, "poussiere_tombe": 1, "table": "sac"}, "coffre": Vector3(-4.9, 0, -26.9)})]}))
	# salle rituelle (hub) : trois socles, porte scellée de l'arène, rituel interrompu
	r.append(_salle("rituelle", Vector2(0, -48), Vector2(14, 12), 6.0, "tombeau", "enigme", 59,
		[["S", 0.0, 3.2, false, ""], ["N", 0.0, 4.0, false, "antichambre"]],
		{"lum": {"braseros": 1, "appliques": 2}, "extra": "_x_rituelle", "v2": V2_RITUELLE,
		"ennemis": [_e("cr_rituelle_1", "guerrier", Vector3(-2.7, 0, -52.0), 0.0, true, true), _e("cr_rituelle_2", "guerrier", Vector3(2.7, 0, -52.0), 0.0, true, true)],
		"meca": [{"genre": "socles", "id": "socles_rituel", "positions": [Vector3(-4.4, 0, -45.0), Vector3(4.4, 0, -45.0), Vector3(0, 0, -51.4)], "objets": [FRAG_OS, FRAG_GIVRE, FRAG_EAU]}]}))
	r.append(_salle("antichambre", Vector2(0, -58), Vector2(10, 8), 5.0, "tombeau", "repos", 61,
		[["S", 0.0, 4.0, false, "rituelle"], ["N", 0.0, 4.0, false, "arene"]],
		{"lum": {"braseros": 1, "appliques": 2}, "extra": "_x_antichambre",
		"coffres": [{"id": "cof_antichambre", "pos": Vector3(4.1, 0, -55.1), "lacet": -PI * 0.5, "nom": "Coffre de la Dame", "butin": {"pieces": 110, "amulette_givre": 1}}]}))
	r.append(_salle("arene", Vector2(0, -71), Vector2(24, 18), 8.0, "givre", "combat", 67,
		[["S", 0.0, 4.0, false, "antichambre"], ["E", -1.0, 3.2, false, "tombeau"]],
		{"lum": {"braseros": 0, "appliques": 0}, "extra": "_x_arene"}))
	r.append(_salle("tombeau", Vector2(18, -72), Vector2(12, 12), 5.0, "tombeau", "recit", 71,
		[["O", 0.0, 3.2, false, "arene"]],
		{"lum": {"braseros": 2, "appliques": 2}, "extra": "_x_tombeau", "sans_appliques": ["N", "S"],      # frise et bannière du récit
		"ennemis": [_e("cr_serment_1", "guerrier", Vector3(14.6, 0, -75.4), PI * 0.5, true, true, serment),
			_e("cr_serment_2", "guerrier", Vector3(14.6, 0, -68.6), PI * 0.5, true, true, serment),
			_e("cr_serment_3", "guerrier", Vector3(19.0, 0, -77.0), 0.0, true, true, serment)]}))

	# ============================================================ AILE OUEST : sceau des Os
	r.append(_cl("w1", Vector2(-10, -19.8), 6.0, 1, 3.0, "tombeau", 7, "ossuaire", "prep"))
	r.append(_cl("s1", Vector2(-7.3, -9), 11.4, 1, 3.0, "tombeau", 9, "ossuaire", "niches", {"extra": "_x_s1"}))
	r.append(_salle("ossuaire", Vector2(-21, -16), Vector2(16, 20), 5.0, "ossuaire", "combat", 11,
		[["N", -4.0, 3.2, false, "w3"], ["N", 5.0, 3.2, false, "u1"], ["E", -3.8, 3.2, false, "w1"], ["E", 7.0, 3.2, false, "s1"], ["O", 2.0, 2.4, true, "ossuaire_secret"]],
		{"usure": 1, "lum": {"braseros": 2, "appliques": 2}, "extra": "_x_ossuaire",
		"garnitures": [["piliers", {"pts": [Vector3(-24.5, 0, -21.0), Vector3(-24.5, 0, -11.0), Vector3(-17.5, 0, -21.0), Vector3(-17.5, 0, -11.0)], "h": 5.0, "largeur": 1.0}],
			["panneaux_os", {"murs": ["O", "S", "E", "N"], "max": 2}],
			["sarcophages", {"cote": "S", "n": 3, "pille": [1]}],
			["estrade", {"pos": Vector3(-27.0, 0, -11.0), "taille": Vector3(3.2, 0.9, 4.0), "rampe": "E"}],
			["oculus", {"pos": Vector3(-21, 0, -16), "cote": 1.4}]],
		"ennemis": [_e("cr_ossuaire_1", "sbire", Vector3(-23.0, 0, -22.5), 0.8),
			_e("cr_ossuaire_2", "guerrier", Vector3(-14.5, 0, -22.0), -1.2, true, true),
			_e("cr_ossuaire_3", "sbire", Vector3(-23.0, 0, -8.8), PI),
			_e("cr_ossuaire_sq1", "squelette", Vector3(-27.7, 0, -21.5), 1.5, true, true),
			_e("cr_ossuaire_sq2", "squelette", Vector3(-27.7, 0, -18.2), 1.5, true, true),
			_e("cr_ossuaire_sqa", "squelette_archer", Vector3(-27.0, 0.9, -11.0), -1.2, true, true, {"archer": true, "poste": true}),
			_e("cr_ossuaire_gardien", "guerrier", Vector3(-21.0, 0, -12.0), 0.0, true, false, {"reveil_evt": REVEIL_OS, "vie_imposee": ReglagesCombat.vie("gardien"), "degats_imposes": ReglagesCombat.degats("gardien"), "nom_affiche": "Gardien des Os"})],
		"coffres": [{"id": "cof_ossuaire", "pos": Vector3(-28.2, 0, -24.7), "lacet": PI * 0.5, "butin": {"pieces": 34, "os_draugr": 2, "poussiere_tombe": 1, "table": "coffre_crypte"}}],
		"interactions": [_it("urne_ossuaire", Vector3(-28.4, 0.5, -19.0), "Urne funéraire", "Fouiller l’urne", "coffre", {"butin": {"pieces": 9, "table": "urne"}, "coffre": Vector3(-28.4, 0, -19.0)}),
			_it("fragment_os", Vector3(-21.0, 1.9, -16.0), "Fragment du sceau des Os", "Prendre le fragment", "fragment", {"objet": FRAG_OS, "evt": EVT_OS,
				"texte": ["Un éclat d’os poli, gravé du sceau des Os. Il est glacé.", "Autour de vous, quelque chose bouge dans l’ombre des sarcophages…"]})],
		"meca": [{"genre": "mur_fragile", "id": "mur_ossuaire", "pos": Vector3(-29.0, 1.5, -14.0), "taille": Vector3(0.6, 3.0, 2.4), "lacet": 0.0, "materiau": "mur1"}]}))
	r.append(_salle("ossuaire_secret", Vector2(-31.5, -14), Vector2(5, 6), 3.2, "ossuaire", "tresor", 13,
		[["E", 0.0, 2.4, true, "ossuaire"]],
		{"lum": {"braseros": 0, "appliques": 1}, "extra": "_x_ossuaire_secret",
		"coffres": [{"id": "cof_mur1", "pos": Vector3(-33.2, 0, -16.2), "lacet": PI * 0.5, "nom": "Reliquaire des Os", "butin": {"pieces": 70, "lame_antique": 1, "relique_offrande": 1}}]}))
	r.append(_cl("w3", Vector2(-25, -30.5), 9.0, 0, 3.0, "tombeau", 15, "reliquaires", "ossuaire"))
	r.append(_es("u1", Vector2(-16, -32), 2, 0.0, B, 12.0, "ossuaire", "lb2"))
	r.append(_salle("reliquaires", Vector2(-29, -43), Vector2(14, 16), 4.6, "tombeau", "enigme", 17,
		[["S", 4.0, 3.2, false, "w3"], ["O", -1.0, 3.2, true, "tresor"]],
		{"usure": 1, "lum": {"braseros": 2, "appliques": 2}, "extra": "_x_galerie",
		"ennemis": [_e("cr_reliquaires_5", "guerrier", Vector3(-25.5, 0, -47.5), PI * 0.5, true, true)],
		"coffres": [{"id": "cof_reliq1", "pos": Vector3(-35.2, 0, -36.4), "lacet": PI * 0.5, "butin": {"pieces": 42, "lame_antique": 1, "table": "coffre_crypte"}},
			{"id": "cof_reliq2", "pos": Vector3(-35.2, 0, -49.8), "lacet": PI * 0.5, "butin": {"pieces": 26, "poussiere_tombe": 2, "table": "coffre_crypte"}}],
		"interactions": [_it("urne_reliq", Vector3(-22.8, 0.5, -36.6), "Urne funéraire", "Fouiller l’urne", "coffre", {"butin": {"pieces": 12, "os_draugr": 1, "table": "urne"}, "coffre": Vector3(-22.8, 0, -36.6)})],
		"meca": [{"genre": "statues", "id": "statues_galerie", "positions": [Vector3(-33.0, 0, -41.0), Vector3(-28.0, 0, -46.5), Vector3(-31.0, 0, -38.2)], "solution": [0, 1, 2]}]}))
	r.append(_salle("tresor", Vector2(-40.5, -44), Vector2(9, 8), 4.0, "tresor", "tresor", 19,
		[["E", 0.0, 3.2, true, "reliquaires"]],
		{"lum": {"braseros": 2, "appliques": 2}, "extra": "_x_tresor",
		"ennemis": [_e("cr_tresor_8", "guerrier", Vector3(-41.0, 0, -41.2), 0.0, true, true)],
		"coffres": [{"id": "cof_tresor1", "pos": Vector3(-44.2, 0, -41.3), "lacet": PI * 0.5, "nom": "Coffre du jarl", "butin": {"pieces": 120, "lame_antique": 1, "table": "coffre_crypte_riche"}},
			{"id": "cof_tresor2", "pos": Vector3(-44.2, 0, -46.7), "lacet": PI * 0.5, "nom": "Coffre du jarl", "butin": {"pieces": 90, "poussiere_tombe": 3, "table": "coffre_crypte_riche"}},
			{"id": "cof_tresor3", "pos": Vector3(-42.0, 0, -44.0), "lacet": PI * 0.5, "nom": "Grand coffre", "style": "royal", "butin": {"pieces": 160, "lame_antique": 2, "os_draugr": 3, "table": "coffre_crypte_riche"}}]}))

	# ============================================================ AILE EST : sceau du Givre
	r.append(_cl("g0", Vector2(12, -29.7), 10.0, 1, 3.2, "givre", 21, "prep", "g1"))
	r.append(_salle("g1", Vector2(26, -26), Vector2(18, 16), 5.2, "glace", "piege", 23,
		[["O", -3.7, 3.2, false, "g0"], ["E", -4.0, 3.2, false, "g3"], ["S", -2.0, 3.2, false, "g2"], ["N", -5.0, 3.2, false, "d1"]],
		{"lum": {"braseros": 2, "appliques": 2}, "extra": "_x_glaces",
		"garnitures": [["piliers", {"pts": [Vector3(22.0, 0, -22.0), Vector3(31.0, 0, -22.0)], "h": 5.2, "largeur": 1.0}]],
		"ennemis": [_e("cr_g1_9", "guerrier", Vector3(21.0, 0, -32.0), 0.4, true, true),
			_e("cr_g1_10", "sbire", Vector3(30.0, 0, -20.0), 3.5),
			_e("cr_g1_arch", "squelette_archer", Vector3(33.0, 0, -24.3), -1.9, true, true, {"archer": true}),
			_e("cr_g1_gardien", "guerrier", Vector3(28.0, 0, -19.6), 0.0, true, false, {"reveil_evt": REVEIL_GIVRE, "vie_imposee": ReglagesCombat.vie("gardien"), "degats_imposes": ReglagesCombat.degats("gardien"), "nom_affiche": "Gardien du Givre"})],
		"coffres": [{"id": "cof_g1", "pos": Vector3(34.3, 0, -19.0), "lacet": -PI * 0.5, "nom": "Coffre givré", "butin": {"pieces": 38, "poussiere_tombe": 1, "table": "coffre_crypte"}}],
		"interactions": [_it("fragment_givre", Vector3(33.2, 1.5, -32.2), "Fragment du sceau du Givre", "Prendre le fragment", "fragment", {"objet": FRAG_GIVRE, "evt": EVT_GIVRE,
			"texte": ["Un éclat de glace qui ne fond pas, gravé du sceau du Givre.", "Sous la glace du sol, un corps cuirassé s’éveille."]})],
		"meca": [{"genre": "souffle_givre", "id": "souffle_g1a", "pos": Vector3(27.0, 1.0, -33.55), "dir": Vector3(0, 0, 1), "longueur": 10.0, "periode": 4.2},
			{"genre": "souffle_givre", "id": "souffle_g1b", "pos": Vector3(31.0, 1.0, -33.55), "dir": Vector3(0, 0, 1), "longueur": 10.0, "periode": 3.1}]}))
	r.append(_cl("g2", Vector2(24, -13.5), 9.0, 0, 3.2, "givre", 25, "g1", "quartiers",
		{"coffres": [{"id": "cof_g2", "pos": Vector3(23.0, 0, -11.5), "lacet": PI * 0.5, "nom": "Coffre givré", "butin": {"pieces": 18, "table": "coffre_crypte"}}]}))
	r.append(_salle("quartiers", Vector2(21, -4), Vector2(12, 10), 3.6, "tombeau", "repos", 29,
		[["N", 3.0, 3.2, false, "g2"], ["O", 2.0, 3.2, false, "s2"], ["E", 0.0, 2.4, true, "armurerie"]],
		{"lum": {"braseros": 1, "appliques": 3}, "extra": "_x_quartiers",
		"coffres": [{"id": "cof_quartiers", "pos": Vector3(15.9, 0, -7.9), "lacet": PI * 0.5, "butin": {"pieces": 55, "os_draugr": 1, "poussiere_tombe": 2, "table": "coffre_crypte"}}],
		"interactions": [_cle("journal_quartiers", Vector3(24.4, 0.9, -1.1), "Journal de la garde", "Lire le journal", "journal_gardien"),
			_it("cach_quartiers", Vector3(19.5, 0.3, -1.4), "Planche disjointe", "Soulever la planche", "coffre", {"butin": {"pieces": 40, "amulette_givre": 1, "table": "sac"}, "coffre": Vector3(19.5, 0, -1.4)})],
		"meca": [{"genre": "mur_fragile", "id": "mur_quartiers", "pos": Vector3(27.0, 1.5, -4.0), "taille": Vector3(0.6, 3.0, 2.4), "lacet": 0.0, "materiau": "mur0"}]}))
	r.append(_salle("armurerie", Vector2(30, -4), Vector2(6, 6), 3.2, "tombeau", "tresor", 33,
		[["O", 0.0, 2.4, true, "quartiers"]],
		{"lum": {"braseros": 0, "appliques": 1}, "extra": "_x_armurerie",
		"coffres": [{"id": "cof_mur2", "pos": Vector3(31.8, 0, -6.0), "lacet": PI, "nom": "Coffre de l’armurerie", "butin": {"pieces": 90, "lame_antique": 1, "amulette_givre": 1, "table": "coffre_crypte_riche"}}]}))
	r.append(_cl("s2", Vector2(9, -2), 12.0, 1, 3.0, "givre", 35, "", "quartiers", {"extra": "_x_s2",
		"ennemis": [_e("cr_s2_11", "sbire", Vector3(10.0, 0, -2.0), PI * 0.5, true, true)]}))
	r.append(_cl("g3", Vector2(39, -30), 8.0, 1, 3.2, "glace", 37, "g1", "g4", {"extra": "_x_g3",
		"meca": [{"genre": "dalle_flechettes", "id": "piege_g3", "pos_dalle": Vector3(39.0, 0, -30.0), "pos_bouche": Vector3(39.0, 1.1, -31.3), "dir": Vector3(0, 0, 1)}]}))
	r.append(_salle("g4", Vector2(51, -30), Vector2(16, 16), 4.6, "glace", "combat", 31,
		[["O", 0.0, 3.2, false, "g3"]],
		{"usure": 1, "lum": {"braseros": 2, "appliques": 2}, "extra": "_x_trone",
		"garnitures": [["piliers", {"pts": [Vector3(47.0, 0, -34.0), Vector3(47.0, 0, -26.0), Vector3(53.0, 0, -34.0), Vector3(53.0, 0, -26.0)], "h": 4.6, "largeur": 0.9}]],
		"ennemis": [_e("jarl", "guerrier", Vector3(53.8, 0, -30.0), -PI * 0.5, true, true, {"boss": "jarl"}),
			_e("cr_g4_arch1", "squelette_archer", Vector3(56.2, 0, -35.8), -PI * 0.5, true, true, {"archer": true}),
			_e("cr_g4_arch2", "squelette_archer", Vector3(56.2, 0, -24.2), -PI * 0.5, true, true, {"archer": true}),
			# mage nordique (scripts/mage_nordique_ia.gd, extra « ia » ; ident en cr_ comme tout le donjon) près du coffre givré cof_g4b : garde 7-13 m, téléport borné à 22 m de ce poste
			_e("cr_g4_mage", "mage", Vector3(55.0, 0, -23.3), -PI * 0.5, false, true, {"ia": "mage_nordique"})],
		"coffres": [{"id": "cof_g4a", "pos": Vector3(57.9, 0, -36.8), "lacet": -PI * 0.5, "nom": "Coffre givré", "butin": {"pieces": 58, "lame_antique": 1, "table": "coffre_crypte"}},
			{"id": "cof_g4b", "pos": Vector3(57.9, 0, -23.2), "lacet": -PI * 0.5, "nom": "Coffre givré", "butin": {"pieces": 44, "os_draugr": 2, "table": "coffre_crypte"}},
			{"id": "cof_jarl", "pos": Vector3(57.9, 0, -34.3), "lacet": -PI * 0.5, "nom": "Coffre du Jarl", "style": "royal", "butin": {"pieces": 80, "table": "coffre_boss"}}]}))      # L9 : la hache est sur le trône (objet unique)
	r.append(_es("d1", Vector2(21, -40), 2, 0.0, B, 12.0, "g1", "lb1"))

	# ============================================================ ÉTAGE −1 : sceau de l'Eau
	r.append(_salle("lb2", Vector2(-14, -43), Vector2(16, 10), 4.4, "ossuaire", "recit", 37,
		[["S", -2.0, 3.2, false, "u1"], ["N", 0.0, 3.2, false, "lb2b"], ["O", 0.0, 3.2, false, "lb2w"], ["E", 0.0, 3.2, false, "lb2e"]],
		{"y": B, "usure": 2, "lum": {"braseros": 1, "appliques": 3}, "extra": "_x_archives",
		"ennemis": [_e("cr_lb2_17", "sbire", Vector3(-18.0, B, -45.0), PI * 0.5, false, false, {"patrouille": [Vector3(-18.0, B, -45.0), Vector3(-10.0, B, -45.0), Vector3(-10.0, B, -40.5)]})],
		"coffres": [{"id": "cof_archives", "pos": Vector3(-21.1, B, -46.8), "lacet": PI * 0.5, "nom": "Coffre des archivistes", "butin": {"pieces": 48, "poussiere_tombe": 2, "table": "coffre_crypte", "zone": "crypte_basse"}}],
		"interactions": [_it("cach_archives", Vector3(-17.2, B + 0.35, -41.0), "Rayon creux", "Fouiller le rayonnage", "coffre", {"butin": {"pieces": 35, "poussiere_tombe": 2, "table": "sac", "zone": "crypte_basse"}, "coffre": Vector3(-17.2, B, -41.0)}),
			_texte("notes_archives", Vector3(-9.0, B + 0.9, -45.2), "Registre des morts", "Lire le feuillet", [
			"Le registre des morts de la Dame Svanhild, rongé par l’humidité.",
			"Un feuillet récent, d’une autre main : « Eirik a brisé le sceau des Os, puis celui du Givre. Les morts se lèvent derrière nous. »",
			"« Nous nous retranchons dans la salle du fond. Que les dieux nous gardent. »"])]}))
	r.append(_salle("lb2b", Vector2(-14, -52), Vector2(8, 8), 3.6, "tombeau", "recit", 41,
		[["S", 0.0, 3.2, false, "lb2"]],
		{"y": B, "lum": {"braseros": 0, "appliques": 1}, "extra": "_x_barricade",
		"coffres": [{"id": "cof_lb2b", "pos": Vector3(-17.2, B, -54.8), "lacet": PI * 0.5, "nom": "Bagages de l’expédition", "butin": {"pieces": 60, "poussiere_tombe": 1, "table": "coffre_crypte", "zone": "crypte_basse"}}],
		"interactions": [_cle("note_compagnon_1", Vector3(-11.9, B + 0.9, -52.2), "Carnet d’un compagnon", "Lire le carnet", "note_compagnon_1"),
			_cle("note_compagnon_2", Vector3(-16.0, B + 0.5, -53.0), "Corps d’un compagnon", "Fouiller le corps", "note_compagnon_2"),
			_cle("note_compagnon_3", Vector3(-12.6, B + 0.5, -54.2), "Dernier mot", "Lire le mot", "note_compagnon_3",
				["Au dos : « La citerne : quatre braseros, à allumer dans l’ordre des bannières. L’Eau garde le dernier sceau. »"])]}))
	r.append(_cl("lb2w", Vector2(-25, -43), 6.0, 1, 3.2, "tombeau", 39, "lb3", "lb2", {"y": B, "extra": "_x_piege_lb2w",
		"meca": [{"genre": "dalle_flechettes", "id": "piege_lb2w", "pos_dalle": Vector3(-25.0, B, -43.0), "pos_bouche": Vector3(-25.0, B + 1.1, -44.3), "dir": Vector3(0, 0, 1)}]}))
	r.append(_salle("lb3", Vector2(-35, -43), Vector2(14, 14), 5.0, "eau", "enigme", 43,
		[["E", 0.0, 3.2, false, "lb2w"]],
		{"y": B, "usure": 1, "lum": {"braseros": 0, "appliques": 2}, "extra": "_x_cisterne",
		"ennemis": [_e("cr_lb3_18", "guerrier", Vector3(-33.0, B, -38.0), 0.0, true, true),
			_e("cr_lb3_19", "sbire", Vector3(-37.8, B, -47.6), 1.5),
			_e("cr_lb3_arch", "squelette_archer", Vector3(-40.6, B, -47.4), 0.8, true, true, {"archer": true, "poste": true}),
			_e("cr_lb3_noye", "guerrier", Vector3(-38.0, B, -39.6), 0.0, true, false, {"reveil_evt": REVEIL_EAU, "vie_imposee": ReglagesCombat.vie("gardien"), "degats_imposes": ReglagesCombat.degats("gardien"), "nom_affiche": "Gardien de l’Eau"})],
		"coffres": [{"id": "cof_lb3", "pos": Vector3(-28.6, B, -37.7), "lacet": -PI * 0.5, "butin": {"pieces": 47, "lame_antique": 1, "os_draugr": 2, "table": "coffre_crypte", "zone": "crypte_basse"}}],
		"interactions": [_it("fragment_eau", Vector3(-40.6, B + 1.5, -43.0), "Fragment du sceau de l’Eau", "Prendre le fragment", "fragment", {"objet": FRAG_EAU, "evt": EVT_EAU, "requiert": ["meca:braseros_cisterne:resolu"],
			"texte": ["Un éclat de pierre humide, gravé du sceau de l’Eau.", "Les eaux de la citerne frémissent derrière vous."]})],
		"meca": [{"genre": "braseros", "id": "braseros_cisterne", "positions": [Vector3(-39.2, B, -47.2), Vector3(-30.8, B, -47.2), Vector3(-39.2, B, -38.8), Vector3(-30.8, B, -38.8)], "ordre": [2, 0, 3, 1]}]}))
	r.append(_cl("lb2e", Vector2(-2, -43), 8.0, 1, 3.2, "tombeau", 45, "lb2", "lb2a", {"y": B, "extra": "_x_piege_lb2e",
		"meca": [{"genre": "dalle_flechettes", "id": "piege_lb2e", "pos_dalle": Vector3(-2.0, B, -43.0), "pos_bouche": Vector3(-2.0, B + 1.1, -41.7), "dir": Vector3(0, 0, -1)}]}))
	r.append(_salle("lb2a", Vector2(6, -48), Vector2(8, 16), 4.2, "tombeau", "repos", 47,
		[["O", 5.0, 3.2, false, "lb2e"], ["E", -4.0, 3.2, false, "lb1c"]],
		{"y": B, "lum": {"braseros": 1, "appliques": 2}, "extra": "_x_chapelle",
		"coffres": [{"id": "cof_lb2a", "pos": Vector3(9.4, B, -41.0), "lacet": -PI * 0.5, "butin": {"pieces": 31, "poussiere_tombe": 1, "table": "coffre_crypte", "zone": "crypte_basse"}}],
		"interactions": [_cle("inscription_chapelle", Vector3(6.0, B + 1.25, -53.9), "Inscription", "Lire l’inscription", "inscription_chapelle"),
			_it("cach_chapelle", Vector3(7.6, B + 0.35, -54.3), "Pierre descellée", "Soulever la pierre", "coffre", {"butin": {"pieces": 45, "amulette_givre": 1, "table": "sac", "zone": "crypte_basse"}, "coffre": Vector3(7.6, B, -54.3)})]}))
	r.append(_cl("lb1c", Vector2(13, -52), 6.0, 1, 3.2, "tombeau", 49, "lb2a", "lb1", {"y": B}))
	r.append(_salle("lb1", Vector2(22, -53), Vector2(12, 14), 4.6, "garde", "combat", 53,
		[["O", 1.0, 3.2, false, "lb1c"], ["S", -1.0, 3.2, false, "d1"]],
		{"y": B, "usure": 1, "lum": {"braseros": 2, "appliques": 2}, "extra": "_x_garde",
		"garnitures": [["couverts", {"n": 2}]],
		"ennemis": [_e("cr_lb1_15", "guerrier", Vector3(19.0, B, -57.0), 0.0, false, false, {"patrouille": [Vector3(19.0, B, -57.0), Vector3(25.0, B, -57.0), Vector3(25.0, B, -50.0)]}),
			_e("cr_lb1_16", "sbire", Vector3(18.0, B, -49.0), 2.5),
			_e("cr_lb1_arch", "squelette_archer", Vector3(22.0, B, -58.8), 0.0, true, true, {"archer": true})],
		"coffres": [{"id": "cof_lb1", "pos": Vector3(27.1, B, -58.6), "lacet": -PI * 0.5, "butin": {"pieces": 52, "lame_antique": 1, "table": "coffre_crypte", "zone": "crypte_basse"}},
			{"id": "cof_lb1b", "pos": Vector3(27.1, B, -56.3), "lacet": -PI * 0.5, "nom": "Coffre de la garde", "butin": {"pieces": 80, "amulette_givre": 1, "relique_offrande": 1}}]}))
	# crypte v2 (lot C4, 2026-10-23) : TOUTES les salles en style v2 ; sans table propre = mode auto (scripts/crypte_v2.gd)
	for mm: Dictionary in r:
		if not mm.has("v2"):
			mm["v2"] = (V2_SALLES.get(mm["id"], {}) as Dictionary).duplicate(true)
	return r

## Prop Quaternius (scripts/props_quaternius.gd) en coordonnées de la crypte : fondu dans le décor, emprise automatique, fer MAT.
func _q(nom: String, wx: float, wz: float, lacet_monde := 0.0, y := 0.0, solide := false, mats := {}, e := 1.0) -> void:
	PropsQuaternius.crypte(d, nom, _l(wx, wz, y), _ll(lacet_monde), e, solide, mats)

## props/maximum (2026-11-11) : COMPOSITION de props texturés posée d'un bloc (coin de vie, garde-manger, établi, autel…), en repère de
## la crypte : ancre (wx, wz, y), lacet de l'ancre (radians, 0 = l'avant des props vers +Z), items [id, droite, devant, lacet°, hauteur,
## solide, échelle, genre]. genre « tonneau » / « urne » : posé par CrypteDecor.tonneau / urne (cassable, butin) ; sinon _q (fondu, fer mat).
## Les items AU SOL vérifient tous : dans la salle (hors soubassement et panneaux), hors des voies des portes, des réserves de la table
## (ennemis, coffres, interactions, mécanismes), des rondes des gardiens et des emprises déjà posées. Refus = rien n'est posé ; essais
## décalés le long de `glisse` (m, repère de la crypte). Renvoie vrai si posé. Seulement avec les props texturés (PropsQuaternius.pq).
static var compos_posees := 0
static var bougies_allumees := 0
static var compos_refusees: Array = []
## `repli` : un autre emplacement sera essayé si celui-ci est refusé (pas d'avertissement, le refus ne compte pas).
func _compo(m: Dictionary, nom: String, items: Array, wx: float, wz: float, lacet: float, y := 0.0, glisse := Vector2.ZERO, repli := false) -> bool:
	if not PropsQuaternius.pq or d.muet:
		return false
	PropsQuaternius.preparer_crypte()
	var dim: Vector2 = m["dim"]
	var rondes: Array = []
	for e: Dictionary in m.get("ennemis", []):
		var pts: Array = (e.get("extra", {}) as Dictionary).get("patrouille", [])
		for k in pts.size():
			var a := lw(pts[k])
			var b := lw(pts[(k + 1) % pts.size()])
			rondes.append([Vector2(a.x, a.z), Vector2(b.x, b.z)])
	var raisons: Array = []
	for essai: float in [0.0, 1.0, -1.0, 2.0, -2.0, 3.0, -3.0]:
		var raison := ""
		var ax := wx + glisse.x * essai
		var az := wz + glisse.y * essai
		var b := Basis(Vector3.UP, lacet)
		var ok := true
		for it: Array in items:
			if float(it[4]) > 0.05:
				continue
			var e := float(it[6]) if it.size() > 6 else 1.0
			var bb := PropsQuaternius.boite(String(it[0]))
			if bb.size == Vector3.ZERO:
				ok = false
				break
			var lac := lacet + deg_to_rad(float(it[3]))
			var cw := Vector3(ax, y, az) + b * Vector3(float(it[1]), 0, float(it[2])) + Basis(Vector3.UP, lac) * (bb.get_center() * e)
			var cl := lw(cw)
			var ll := lw_lacet(lac)
			var demi := Vector2(bb.size.x, bb.size.z) * 0.5 * e
			var bl := Basis(Vector3.UP, ll)
			var ext := (bl * Vector3(demi.x, 0, 0)).abs() + (bl * Vector3(0, 0, demi.y)).abs()
			var r := demi.length() * 0.8
			var q := Vector2(cl.x, cl.z)
			if absf(cl.x) + ext.x > dim.x * 0.5 - 0.55 or absf(cl.z) + ext.z > dim.y * 0.5 - 0.55:
				ok = false
				raison = "hors salle " + String(it[0])
			for l: Array in _lanes:
				var la: Vector2 = l[0]
				var seg: Vector2 = (l[1] as Vector2) - la
				var t := clampf((q - la).dot(seg) / maxf(seg.length_squared(), 0.0001), 0.0, 1.0)
				if q.distance_to(la + seg * t) < r + 0.8:
					ok = false
					raison = "voie de porte " + String(it[0])
			for rv: Array in _reserves.slice(0, _n_res_accroches):
				if q.distance_to(rv[0]) < r + float(rv[1]) * 0.8:
					ok = false
					raison = "réserve " + String(it[0])
			for rd: Array in rondes:
				var ra: Vector2 = rd[0]
				var sg: Vector2 = (rd[1] as Vector2) - ra
				var t2 := clampf((q - ra).dot(sg) / maxf(sg.length_squared(), 0.0001), 0.0, 1.0)
				if q.distance_to(ra + sg * t2) < r + 0.7:
					ok = false
					raison = "ronde " + String(it[0])
			if ok and not d.rect_libre(cl, demi + Vector2(0.04, 0.04), ll, 0.03):
				ok = false
				raison = "emprise " + String(it[0])
				for ee: Array in d.emprises:
					if absf(float((ee[0] as Vector3).y) - cl.y) < 2.0 and CrypteDecor.dist_emprise(ee, cl) < r:
						raison += "/" + String(ee[4])
						break
			if not ok:
				break
		if not ok:
			raisons.append("%.0f:%s" % [essai, raison])
			continue
		for it: Array in items:
			var e := float(it[6]) if it.size() > 6 else 1.0
			var lac := lacet + deg_to_rad(float(it[3]))
			var pw := Vector3(ax, 0, az) + b * Vector3(float(it[1]), 0, float(it[2]))
			var genre: String = String(it[7]) if it.size() > 7 else ""
			match genre:
				"bougie":      # bougie allumée seulement si chaque maillage de 8 m touché garde 8 lumières au plus (rendu Mobile)
					var pb := _l(pw.x, pw.z, y + float(it[4]))
					var allumee := d.lumiere_possible(mw(pb), 4.0, 6)      # 2 de marge : le semis v2 (statues, grappes C8) pose encore des lumières
					d.bougie(pb, allumee)
					if allumee:
						bougies_allumees += 1
				"tonneau":
					d.tonneau(_l(pw.x, pw.z, y), e)
				"urne":
					d.urne(_l(pw.x, pw.z, y), e)
				_:
					var id := String(it[0])
					var gc: String = CASSABLES_COMPO.get(id, "")
					var pc := _l(pw.x, pw.z, y + float(it[4]))
					# cassables partout : caisses et tabourets des compositions du donjon cassables et saisissables (Cassable : son solide)
					if gc != "" and CasseObjets.actif and d.cassable_debut(gc, pc, e, PropsQuaternius.boite(id).size * e if gc == "caisse" else Vector3.ZERO):
						_q(id, pw.x, pw.z, lac, y + float(it[4]), false, {}, e)
						d.cassable_fin()
					else:
						_q(id, pw.x, pw.z, lac, y + float(it[4]), bool(it[5]), {}, e)
		compos_posees += 1
		print("PropsMax : composition posée %s / %s (%.1f, %.1f)" % [m["id"], nom, ax, az])
		return true
	if repli:
		if OS.get_cmdline_user_args().has("--compos-debug"):
			print("PropsMax debug : %s / %s refusée, repli suivant %s" % [m["id"], nom, raisons])
		return false
	compos_refusees.append(String(m["id"]) + ":" + nom)
	push_warning("composition refusée (pas de place libre) : %s / %s %s" % [m["id"], nom, raisons])
	if OS.get_cmdline_user_args().has("--compos-debug"):      # carte des emprises de la salle (repère de la crypte) pour choisir une ancre
		for ee: Array in d.emprises:
			var cw := mw(ee[0])
			print("  emprise %s (%.1f, %.1f) demi %s" % [ee[4], cw.x, cw.z, ee[1]])
	return false

# ------------------------------------------------------------------ outils des récits (coordonnées de la crypte -> repère du module)
func _l(wx: float, wz: float, y := 0.0) -> Vector3:
	return lw(Vector3(wx, y, wz))

func _ll(lacet: float) -> float:
	return lw_lacet(lacet)

## Dalle fendue + plaque de bouche dans le mur d'en face d'un piège à fléchettes (le piège lui-même est posé par tertre : Piege.dalle_flechettes).
func _indice_dalle(wx: float, wz: float, y: float, lacet_monde: float, bouche_w: Vector3) -> void:
	d.dalle_fendue(_l(wx, wz, y), _ll(lacet_monde))
	var vers := lw(bouche_w)
	d.boite("mur0", vers, Vector3(0.14, 0.46, 0.46), 0.0)
	d.boite("noir", vers, Vector3(0.15, 0.18, 0.18), 0.0)

# ------------------------------------------------------------------ colonne vertébrale
func _x_niches(_m: Dictionary) -> void:
	niche(1.3, -1.0, -1.0)
	niche(1.3, -4.8, -1.0)
	niche(-1.3, -4.8, 1.0)
	# embuscade lisible : os frais, sac d'expédition éventré, épée brisée devant les niches
	d.os_tas(Vector3(0.3, 0, -1.6), 4, 0.4)
	d.os_tas(Vector3(-0.4, 0, -3.8), 3, 0.35)
	d.sac_dechire(Vector3(0.5, 0, 1.8), 0.4)
	d.arme(Vector3(-0.3, 0, -0.6), 2.4)
	d.arme(Vector3(0.2, 0, -6.2), 0.5)
	d.boite("lame", Vector3(0.6, 0.012, -2.9), Vector3(0.35, 0.012, 0.06), 0.3)

func _x_prep(_m: Dictionary) -> void:
	for k in 3:      # voie processionnelle gravée
		d.boite("gravure", _l(0, -20.3 - k * 4.0, 0.015), Vector3(2.0, 0.03, 4.0), 0.0, true, Vector3(1.0, 0, 20.3 + k * 4.0))
	# tables d'embaumement : obstacles du combat, hors des passages (porte de l'alcôve à l'ouest, levier à l'est)
	d.table_embaumement(_l(-5.6, -28.2), PI * 0.5, true)      # audit : le long du mur, hors des piliers de la salle
	d.table_embaumement(_l(5.35, -21.8), 0.0, false)
	for tp: Vector2 in [Vector2(6.2, -23.0), Vector2(5.45, -23.1), Vector2(6.15, -23.8)]:      # loin du levier de la herse
		d.tonneau(_l(tp.x, tp.y), 0.9)
	d.urne(_l(-6.2, -21.0), 1.0)
	d.urne(_l(-6.2, -21.7), 0.8)
	d.parchemins_epars(_l(-3.0, -27.0), 1.6, 6)
	d.os_tas(_l(0.5, -23.5), 3, 0.5)
	d.arme(_l(2.0, -22.8), 2.3)
	d.crane(_l(-3.1, -29.4), 2.4)
	d.chaine(_l(-5.6, -28.7, 4.4), _l(-5.6, -28.7, 3.4))
	d.chaine(_l(-5.6, -27.7, 4.4), _l(-5.6, -27.7, 3.3))
	d.banniere(_l(-6.55, -23.0, 3.4), Vector3(1, 0, 0), 1.9, 0.8, Color(0.5, 0.42, 0.34), "os", 1)
	if PropsQuaternius.pq:      # props texturés (ajouts) : chaîne lovée sous les chaînes pendues, cage de fer et son crâne contre le mur ouest
		_q("pq_chaine", -4.6, -26.9, 0.7)
		_q("pq_cage", -5.85, -25.2, 0.2, 0.0, true)
		_q("q_crane", -5.85, -25.2, 1.0, 0.03)

func _x_rituelle(_m: Dictionary) -> void:
	# vasque centrale et cercle du rituel gravé au sol
	if d.v2:      # crypte v2 : vasque en blocs taillés, margelle et bassin (emplacement d'eau pour le lot eau)
		d.modele("vasque_rituel", _l(0, -47.5), 0.0)
		d.eau_slot(_l(0, -47.5, 0.74), 1.15, "vasque")
		# C4b : socles des trois sceaux en blocs taillés (module « socle_v2 » à l'encombrement du socle v1 : 0,9 m, 1,14 m de haut) ;
		# Mecanisme.socles ne pose alors que le creux, le fragment et la collision (ctx « socles_habilles », tertre._poser_meca)
		for a in (_m.get("meca", []) as Array):
			if a.get("genre", "") == "socles":
				for sp: Vector3 in a["positions"]:
					d.modele("socle_v2", _l(sp.x, sp.z), 0.0, Vector3(0.78, 1.14, 0.78))
	else:
		d.tour("mur0", _l(0, -47.5), [Vector2(2.2, 0.0), Vector2(2.2, 0.4), Vector2(1.7, 0.4), Vector2(1.7, 0.9)], 8, PI / 8.0, true)
		d.tour("gravure", _l(0, -47.5, 0.9), [Vector2(1.7, 0.0), Vector2(1.4, 0.0)], 8, PI / 8.0, true)
	d.solide(_l(0, -47.5, 0.45), Vector3(3.6, 0.9, 3.6))
	d.lumiere(_l(0, -47.5, 1.6), Color(0.4, 0.8, 1.0), 1.5, 7.0, 1.5, false)
	if CrypteV2.actif(_m):
		d.cercle_grave(_l(0, -47.5, 0.0), 2.55)      # crypte v2 : anneaux fins gravés (plus de grosses barres claires)
	else:
		d.embleme("cercle", _l(0, -47.5, 0.02), Vector3.UP, 7.4)
	# plaques des sceaux au pied de chaque socle (os, givre, eau) : l'objectif se lit au sol
	d.embleme("os", _l(-4.4, -46.4, 0.03), Vector3.UP, 1.1)
	d.embleme("givre", _l(4.4, -46.4, 0.03), Vector3.UP, 1.1)
	d.embleme("eau", _l(0, -52.9, 0.03), Vector3.UP, 1.1)
	# bannières des trois sceaux, déchirées
	var mb := 6.36 if d.v2 else 6.55      # v2 : devant les blocs des panneaux de maçonnerie
	d.banniere(_l(-mb, -44.5, 3.6), Vector3(1, 0, 0), 2.2, 0.9, Color(0.72, 0.62, 0.42), "os", 1)
	d.banniere(_l(mb, -44.5, 3.6), Vector3(-1, 0, 0), 2.2, 0.9, Color(0.45, 0.6, 0.82), "givre", 1)
	d.banniere(_l(-mb, -50.5, 3.6), Vector3(1, 0, 0), 2.2, 0.9, Color(0.3, 0.6, 0.55), "eau", 2)
	# porte de l'arène scellée : le cadre des trois sceaux sur sa face
	porte_coulissante("arene", _l(0, -54.0), "z", 4.0)
	d.frise(["os", "givre", "eau"], _l(0, -53.62, 1.6), Vector3(0, 0, 1), 0.8, 1.35)
	# rituel interrompu : brasero renversé, os, chaînes, bougies éteintes
	d.tour("mur0", _l(3.2, -49.8), [Vector2(0.36, 0.0), Vector2(0.32, 0.1), Vector2(0.24, 0.36)], 8, 0.0, false)
	d.boite("mur0", _l(3.8, -50.4, 0.15), Vector3(0.5, 0.3, 0.5), 0.7)
	d.os_tas(_l(-2.2, -49.5), 5, 0.6)
	d.os_tas(_l(2.0, -44.0), 4, 0.5)
	d.sac_dechire(_l(-4.8, -43.6), 1.0)      # hors du pilier engagé
	d.chaine(_l(-1.4, -51.6, 5.9), _l(-1.4, -51.6, 3.4))
	d.chaine(_l(1.4, -51.6, 5.9), _l(1.4, -51.6, 3.8))
	d.arme(_l(0.5, -43.6), 2.0)
	d.crane(_l(3.0, -45.4), 0.8)
	d.bougie(_l(-3.9, -46.3), false)
	d.bougie(_l(3.9, -46.3), false)
	d.bougie(_l(0.6, -53.0), false)
	interaction("inscription_rituel", _l(0, -53.0, 1.3), "Porte scellée", "Lire les sceaux", "texte", {"cle": "inscription_rituel"})
	interaction("rituel_interrompu", _l(3.5, -49.8, 0.7), "Brasero renversé", "Examiner le rituel", "texte", {"cle": "rituel_interrompu"})

func _x_antichambre(_m: Dictionary) -> void:
	d.tapis(_l(0, -58), Vector2(2.4, 7.2), 0.0, Color(0.34, 0.16, 0.18))
	d.ratelier_armes(_l(-4.62, -56.6), PI * 0.5, 1.8)
	d.ratelier_armes(_l(4.62, -56.6), -PI * 0.5, 1.8)
	d.statue(_l(-3.4, -60.6), 0.0, 1.15, "guerrier", true, "mur0")
	d.statue(_l(3.4, -60.6), 0.0, 1.15, "guerrier", true, "mur0")
	d.banniere(_l(-4.62, -59.5, 3.8), Vector3(1, 0, 0), 2.4, 0.9, Color(0.4, 0.5, 0.78), "couronne", 1)
	d.banniere(_l(4.62, -59.5, 3.8), Vector3(-1, 0, 0), 2.4, 0.9, Color(0.4, 0.5, 0.78), "couronne", 2)
	d.table(_l(-3.1, -55.0), 0.0)
	d.bougie(_l(-3.1, -55.0, 0.8), false)
	d.urne(_l(1.8, -61.2), 1.3)      # à côté de la statue (elle y entrait)
	d.os_tas(_l(0.6, -56.5), 2, 0.3)

# ------------------------------------------------------------------ arène : pièce maîtresse (estrade, piliers, glace)
func _x_arene(_m: Dictionary) -> void:
	for x in [-8.5, 8.5]:
		for z in [-66.0, -72.0, -77.5]:
			var p := _l(x, z)
			d.pilier(p.x, p.z, 8.0, 1.2)
	for z in [-66.0, -72.0, -77.5]:
		d.arc("mur0", "x", 0.0, _l(0, z).z, 15.8, 6.2, 1.4, 0.4, 0.6, 12)
	for x in [-8.5, 8.5]:
		d.arc("mur0", "z", _l(x, 0).x, _l(0, -69.0).z, 4.8, 6.2, 1.2, 0.4, 0.6)
		d.arc("mur0", "z", _l(x, 0).x, _l(0, -74.75).z, 4.3, 6.2, 1.2, 0.4, 0.6)
	# estrade à trois degrés de 0,2 m ; le sarcophage est posé par tertre.gd
	if d.v2:      # crypte v2 : degrés en blocs taillés (module Blender), MÊMES collisions
		d.solide(_l(0, -72.0, 0.1), Vector3(11.0, 0.2, 9.0))
		d.solide(_l(0, -72.0, 0.3), Vector3(8.0, 0.2, 7.0))
		d.solide(_l(0, -72.0, 0.5), Vector3(5.4, 0.2, 5.6))
		d.modele("degres_arene", _l(0, -72.0), 0.0)
	else:
		d.boite_pleine("dalle0", _l(0, -72.0, 0.1), Vector3(11.0, 0.2, 9.0))
		d.boite_pleine("dalle0", _l(0, -72.0, 0.3), Vector3(8.0, 0.2, 7.0))
		d.boite_pleine("dalle0", _l(0, -72.0, 0.5), Vector3(5.4, 0.2, 5.6))
	for k in 12:
		var a := TAU * k / 12.0
		stalagmite(_l(cos(a) * 7.2, -72.0 + sin(a) * 5.8), alea(0.5, 1.1), 0.14)
	for k in 16:
		glacon(_l(alea(-11.0, 11.0), alea(-78.0, -63.0), 8.0), alea(0.7, 1.8), 0.14)
	for c in [Vector2(-11.0, -79.0), Vector2(11.0, -79.0), Vector2(-11.0, -63.0), Vector2(11.0, -63.0)]:
		# audit : les congères d'angle avalaient piliers, urnes et braseros → plus petites au sud (braseros), réduites au nord (piliers)
		# angles sud : braseros de l'entrée → pas de congère (tirages conservés : la suite du récit ne bouge pas)
		var rc := alea(1.6, 2.3) * 0.72
		var hc := alea(0.6, 0.9) * 0.9
		d.muet = c.y > -70.0
		congere(_l(c.x, c.y), rc, hc)
		d.muet = false
	congere(_l(-5.0, -79.0), 1.0, 0.42)
	congere(_l(5.4, -79.0), 1.0, 0.45)
	d.urne(_l(-11.0, -66.6), 1.2)
	d.urne(_l(11.0, -66.6), 1.2)
	d.os_tas(_l(-5.0, -63.5), 5, 0.6)
	d.os_tas(_l(6.0, -77.0), 4, 0.6)
	d.arme(_l(3.0, -63.5), 0.4)
	d.arme(_l(-7.0, -76.0), 2.2)
	d.crane(_l(-3.0, -66.0), 0.5)
	d.crane(_l(4.0, -66.5), 2.0)
	# lumière : braseros chauds aux coins de l'entrée, lampes froides à l'estrade
	d.brasero(_l(-10.6, -63.4))
	d.brasero(_l(10.6, -63.4))
	d.brasero(_l(-5.6, -66.75))      # devant le premier degré (il y entrait de 20 cm)
	d.brasero(_l(5.6, -66.75))
	d.applique(_l(0, -79.4 if d.v2 else -79.7), Vector3(0, 0, 1), 3.0, 6.0, 1.6, true)
	d.oculus(_l(0, -72.0, 8.0), 2.0)
	d.rai(_l(0, -72.0, 0.7), 7.2, 2.0)
	d.flaque_froide(_l(0, -72.0, 0.62), 6.0)
	d.poussiere(_l(0, -72.0, 4.0), Vector3(1.0, 3.0, 1.4), 34)
	souffle(_l(0, -70.0, 0.8), Vector3(5.0, 0.5, 4.0), Vector3(0, 0.3, -1), 36)
	# porte du tombeau (côté est) : scellée jusqu'à la mort de Svanhild ; chaînes et sceau gravé
	porte_coulissante("tombe", _l(12.0, -72.0), "x", 3.2)
	d.boite("gravure", _l(11.55, -72.0, 3.55), Vector3(0.1, 0.5, 2.8), 0.0)
	for z in [-71.0, -73.0]:
		d.chaine(_l(11.7, z, 3.1), _l(11.7, z, 1.9))

# ------------------------------------------------------------------ tombeau : fresque, offrandes royales, choix moral
func _x_tombeau(_m: Dictionary) -> void:
	# fresque de Svanhild sur le mur du fond (nord) : la mer, la couronne, la hache, l'épée, le givre
	d.frise(["navire", "couronne", "hache", "epee", "givre"], _l(18.0, -77.68, 2.3), Vector3(0, 0, 1), 1.1, 1.25)      # entre les deux statues (débordait sur elles)
	# offrandes royales sur un autel le long du mur est : couronne, coupes, épée, or
	d.autel(_l(22.9, -72.0), -PI * 0.5, 5.2)
	d.tour("or", _l(22.9, -72.0, 1.0), [Vector2(0.24, 0.0), Vector2(0.28, 0.1), Vector2(0.26, 0.2), Vector2(0.3, 0.32)], 10, 0.0, false)
	for k in 5:
		d.boite("or", _l(22.9, -72.0 + (k - 2) * 0.1, 1.42), Vector3(0.06, 0.18, 0.06), 0.0)
	d.tour("or", _l(22.9, -73.7, 1.0), [Vector2(0.07, 0.0), Vector2(0.11, 0.12), Vector2(0.14, 0.24)], 8, 0.0, false)
	d.tour("or", _l(22.9, -70.3, 1.0), [Vector2(0.07, 0.0), Vector2(0.11, 0.12), Vector2(0.14, 0.24)], 8, 0.0, false)
	d.arme(_l(22.7, -74.3), PI * 0.5)
	or_tas(_l(20.9, -75.3), 0.8, 0.45)      # hors des statues d'angle
	or_tas(_l(20.9, -68.7), 0.7, 0.4)
	or_tas(_l(20.6, -72.0), 0.6, 0.3)
	d.statue(_l(14.0, -66.8), PI * 0.5, 1.1, "ancetre", true, "mur1")
	d.statue(_l(14.0, -77.2), PI * 0.5, 1.1, "ancetre", true, "mur1")
	d.statue(_l(22.0, -66.8), -PI * 0.5, 1.1, "jarl", true, "mur1")
	d.statue(_l(22.0, -77.2), -PI * 0.5, 1.1, "gardienne", true, "mur1")
	d.banniere(_l(18.0, -66.3 - (0.34 if d.v2 else 0.0), 3.9), Vector3(0, 0, -1), 2.2, 0.9, Color(0.45, 0.5, 0.75), "couronne", 0)
	d.tapis(_l(17.0, -72.0), Vector2(7.0, 2.2), 0.0, Color(0.34, 0.16, 0.18))
	d.lumiere(_l(22.6, -72.0, 1.8), Color(1.0, 0.8, 0.45), 0.8, 4.5, 1.6, false)
	d.bougie(_l(22.5, -69.7, 1.0), false)      # SUR l'autel (elles flottaient à côté)
	d.bougie(_l(22.5, -74.3, 1.0), false)
	# récit, choix moral : piller (beaucoup d'or, relique, gardiens du serment) ou respecter (bénédiction des ancêtres)
	interaction("fresque_svanhild", _l(18.0, -77.0, 1.3), "Fresque de Svanhild", "Lire la fresque", "texte", {"cle": "fresque_svanhild"})
	interaction("inscription_offrandes", _l(22.2, -72.0, 1.2), "Inscription des offrandes", "Lire l’inscription", "texte", {"cle": "inscription_offrandes"})
	var interdit := ["choix:piller_offrandes", "choix:respecter_offrandes"]
	interaction("piller_offrandes", _l(22.1, -74.6, 1.1), "Offrandes royales", "Piller les offrandes", "choix", {"choix": "piller_offrandes", "interdit": interdit})
	interaction("honorer_ancetres", _l(22.1, -69.4, 1.1), "Autel des ancêtres", "S’incliner devant les ancêtres", "choix", {"choix": "respecter_offrandes", "interdit": interdit})

# ------------------------------------------------------------------ aile ouest
func _x_s1(_m: Dictionary) -> void:
	porte_coulissante("s1", _l(-1.6, -9.0), "z")
	interaction("s1_barree", _l(-0.7, -9.0, 1.2), "Porte barrée", "Pousser la porte", "texte", {"texte": ["La porte est barrée de l’autre côté. Il doit y avoir une barre que l’on soulève."], "condition_non": "s1"})
	interaction("s1", _l(-3.0, -9.0, 1.2), "Barre de la porte", "Soulever la barre", "porte", {"condition_non": "s1"})
	d.os_tas(_l(-5.0, -9.4), 3, 0.4)
	d.sac_dechire(_l(-9.0, -9.2), 2.0)      # audit : à (-9 ; -8,2) il entrait de 17 cm dans le panneau de mur

func _x_ossuaire(_m: Dictionary) -> void:
	# autel d'os central, où repose le fragment du sceau des Os
	if d.v2:      # crypte v2 : autel octogonal à deux degrés en blocs taillés
		d.modele("autel_octo", _l(-21, -16), 0.0)
	else:
		d.tour("dalle0", _l(-21, -16), [Vector2(2.6, 0.0), Vector2(2.6, 0.25), Vector2(2.0, 0.25), Vector2(2.0, 0.5)], 8, PI / 8.0, true)
	os_monticule(_l(-21, -16, 0.5), 1.5, 1.1)
	d.crane(_l(-21, -16, 1.6), 0.3)
	d.tour("os", _l(-21, -16, 1.6), [Vector2(0.08, 0.0), Vector2(0.14, 0.18), Vector2(0.06, 0.4)], 6, 0.2, true)
	d.lumiere(_l(-21, -16, 2.1), Color(0.88, 0.82, 0.62), 0.6, 4.0, 1.7, false)
	d.urne(_l(-26.5, -8.1), 1.1)      # devant les sarcophages (elles y entraient)
	d.urne(_l(-15.0, -8.1), 1.1)
	d.etagere(_l(-13.8, -14.5), -PI * 0.5, 1.8, 2.0)
	d.os_tas(_l(-18.0, -15.0), 5, 0.6)
	d.os_tas(_l(-24.0, -17.5), 5, 0.6)
	d.arme(_l(-19.0, -9.5), 1.0)
	d.arme(_l(-23.0, -24.5), 4.2)
	d.bougie(_l(-21.0, -17.9, 0.5), false)      # sur le degré de l'autel, hors du monticule d'os
	# les pillards de l'expédition sont passés par la porte de l'est : sac éventré, arme perdue
	d.sac_dechire(_l(-14.8, -18.6), 0.6)
	d.arme(_l(-15.6, -20.4), 2.8)
	# mur fragile (aile ouest) : fissures, gravats et courant d'air vers la chambre secrète
	d.fissures(_l(-28.66, -14.0, 1.4), Vector3(1, 0, 0), 2.2, 2.6, 3)
	souffle(_l(-28.4, -14.0, 0.3), Vector3(0.1, 0.12, 1.1), Vector3(1, 0, 0), 12)

func _x_ossuaire_secret(_m: Dictionary) -> void:
	d.sarcophage(_l(-32.0, -11.6), Vector3(2.2, 0.7, 0.9), 0.0)
	or_tas(_l(-33.0, -14.0), 0.7, 0.35)
	d.os_tas(_l(-31.0, -16.0), 4, 0.5)
	d.urne(_l(-29.75, -12.9), 1.0)
	d.crane(_l(-32.2, -15.0), 0.4)
	d.bougie(_l(-33.0, -12.0, 0.94 if d.v2 else 0.8), false)      # sur le couvercle du sarcophage v2

func _x_galerie(_m: Dictionary) -> void:
	# les trois gravures murales que les statues doivent regarder : couronne (nord), navire (est), hache (sud)
	d.embleme("couronne", _l(-30.6, -50.68, 2.0), Vector3(0, 0, 1), 1.5)      # à côté des appliques (elles s'y plantaient)
	d.embleme("navire", _l(-22.32, -44.7, 2.0), Vector3(-1, 0, 0), 1.5)
	d.embleme("hache", _l(-32.0, -35.32, 2.0), Vector3(0, 0, -1), 1.5)
	# plaque au sol près de chaque statue : le même symbole que le mur qu'elle doit regarder
	d.embleme("couronne", _l(-33.0, -42.4, 0.03), Vector3.UP, 0.9)
	d.embleme("navire", _l(-28.0, -48.0, 0.03), Vector3.UP, 0.9)
	d.embleme("hache", _l(-31.0, -39.6, 0.03), Vector3.UP, 0.9)
	# ancêtres de pierre, sarcophages, crâne-indice
	d.statue(_l(-34.0, -49.8), 0.0, 1.15, "ancetre", true, "mur1")
	d.statue(_l(-24.0, -49.8), 0.0, 1.15, "ancetre", true, "mur1")
	d.statue(_l(-22.9, -39.2), -PI * 0.5, 1.15, "gardienne", true, "mur1")
	d.statue(_l(-22.9, -46.6), -PI * 0.5, 1.15, "guerrier", true, "mur1")
	d.sarcophage(_l(-35.2, -47.4), Vector3(2.2, 0.7, 0.9), PI * 0.5)      # hors du coffre et de la statue de l'angle
	d.sarcophage(_l(-35.2, -39.4), Vector3(2.2, 0.7, 0.9), PI * 0.5)
	var sk := _l(-23.4, -35.9)
	d.socle(sk, Vector3(0.7, 1.0, 0.7))
	d.crane(sk + Vector3(0, 1.08, 0), -PI * 0.5)
	interaction("secret_indice", sk + Vector3(0, 1.4, 0), "Crâne descellé", "Examiner le crâne", "texte", {"texte": [
		"Le crâne a été tourné, comme pour fixer la salle. Il regarde des gravures.",
		"« Que les visages de pierre regardent les anciens : la couronne au nord, le navire à l’est, la hache au sud. »"]})
	d.table(_l(-33.0, -36.4), 0.0)
	d.parchemins_epars(_l(-30.0, -44.0), 2.4, 5)
	d.os_tas(_l(-26.5, -41.5), 4, 0.5)
	d.arme(_l(-27.5, -37.5), 0.6)
	# pivot du mur secret : charnière au nord de l'ouverture (z = -45,3), bat vers l'ouest dans la chambre du trésor
	var pv := Node3D.new()
	var w := mw(_l(-36.0, -45.3))
	pv.position = Vector3(w.x, 0.0, w.z)
	d.racine.add_child(pv)
	var sb := StaticBody3D.new()
	pv.add_child(sb)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.6, 3.0, 3.2)
	cs.shape = bs
	cs.position = Vector3(0, 1.5, 1.6 - 0.3)
	sb.add_child(cs)
	var saved := d.xf
	d.xf = Transform3D.IDENTITY
	d.instance_boite(pv, "mur0", Vector3(0.56, 3.0, 2.6), Vector3(-0.02, 1.5, 1.3)).name = "PanneauSecret"
	d.instance_boite(pv, "mur1", Vector3(0.62, 0.3, 2.6), Vector3(0.03, 0.15, 1.3))
	d.xf = saved
	portes["secret"] = pv

func _x_tresor(_m: Dictionary) -> void:
	or_tas(_l(-42.4, -42.0), 0.9, 0.5)
	or_tas(_l(-42.4, -45.4), 0.7, 0.4)      # audit 2026-11-04 : à (-42,8 ; -46,2) il chevauchait le vase q_vase_2 (0,41 m)
	or_tas(_l(-38.6, -41.2), 0.6, 0.3)
	d.table(_l(-38.2, -46.6), 0.0)
	for k in 4:
		d.arme(_l(-41.0 + k * 0.5, -47.5), 1.6)
	d.urne(_l(-37.2, -47.0), 1.2)
	d.urne(_l(-37.2, -41.0), 1.0)
	d.os_tas(_l(-40.0, -44.6), 3, 0.5)
	d.lumiere(_l(-42.0, -44.0, 1.0), Color(1.0, 0.8, 0.4), 0.8, 4.5, 1.6, false)
	d.banniere(_l(-44.65, -44.0, 3.2), Vector3(1, 0, 0), 1.8, 0.9, Color(0.7, 0.55, 0.25), "couronne", 1)
	# props Quaternius (props/placement, lot 4) : or répandu au pied des coffres, calice et clé sur la table, vases contre les murs,
	# urne renversée au pied des armes ; angles laissés aux braseros (DonjonKit les pose aux coins), rien de solide devant la porte est ni sur l'allée centrale
	var ORQ := {"fer": "or"}
	var ARG := {"fer": "argile"}
	_q("q_tas_pieces", -43.4, -42.35, 0.3, 0.0, false, ORQ)
	_q("q_tas_pieces_2", -43.3, -45.75, 1.1, 0.0, false, ORQ)
	for p: Vector3 in [Vector3(-41.5, 0.4, -43.1), Vector3(-39.4, 1.7, -42.4), Vector3(-40.7, 2.6, -45.5), Vector3(-43.0, 0.9, -43.6)]:
		_q("q_pieces", p.x, p.z, p.y, 0.0, false, ORQ)
	_q("q_calice", -38.0, -46.45, 0.0, 0.8, false, ORQ)
	_q("q_cle_or", -38.5, -46.75, 0.7, 0.8, false, ORQ)
	_q("q_vase_2", -43.3, -47.55, 0.4, 0.0, true, ARG)
	_q("q_vase_4", -39.85, -40.5, 1.3, 0.0, true, ARG)
	_q("q_tas_pieces_2", -42.8, -42.8, 2.4, 0.0, false, ORQ)
	_q("q_urne_brisee", -40.3, -46.5, 0.2, 0.0, false, ARG)          # urne renversée au pied des armes (les angles restent aux braseros)
	if PropsQuaternius.lot4:      # props/lot4 : coffre décoratif ouvert, rempli d'or, entre les deux coffres du jarl (les coffres L1 ne changent pas)
		_q("q_coffre_or", -44.3, -44.0, PI * 0.5, 0.0, true)

# ------------------------------------------------------------------ aile est
func _x_glaces(_m: Dictionary) -> void:
	# dais de glace central et lampe
	d.j0("estrade_glace")
	d.tour("dalle4", _l(26.5, -26.0), [Vector2(2.5, 0.0), Vector2(2.5, 0.2), Vector2(2.0, 0.3), Vector2(1.1, 0.4)], 8, PI / 8.0, true)
	d.j1()
	d.emprise("estrade_glace", _l(26.5, -26.0), Vector2(2.5, 2.5), 0.0, 0.4)      # pas de flaque ni de détritus dessous
	for k in 6:
		var a := TAU * k / 6.0 + 0.3
		stalagmite(_l(26.5 + cos(a) * 1.35, -26.0 + sin(a) * 1.35, 0.38), 0.7 + alea(0.0, 0.7), 0.16)      # posées sur la pente de l'estrade
	lampe_glace(_l(26.5, -26.0, 0.4), 1.4)
	# les deux bouches de souffle dans le mur nord : cadres de pierre, givre au sol sur la zone balayée (contournable par le sud)
	for x in [27.0, 31.0]:
		var p := _l(x, -33.55, 1.0)
		d.boite("mur0", p + Vector3(0, 0.38, 0), Vector3(0.62, 0.14, 0.2))
		d.boite("mur0", p - Vector3(0, 0.38, 0), Vector3(0.62, 0.14, 0.2))
		d.boite("mur0", p + Vector3(0.38, 0, 0), Vector3(0.14, 0.9, 0.2))
		d.boite("mur0", p - Vector3(0.38, 0, 0), Vector3(0.14, 0.9, 0.2))
		d.boite("neige", _l(x, -28.6, 0.011), Vector3(1.9, 0.02, 9.3), 0.0, true)
		d.boite("dalle4", _l(x, -28.6, 0.012), Vector3(1.4, 0.02, 9.0), 0.0, true)
	# fragment du Givre sur son socle (coin nord-est), cristal et lueur froide
	d.socle(_l(33.2, -32.2), Vector3(0.8, 1.0, 0.8), 0.0, "mur4")
	d.tour("mur4", _l(33.2, -32.2, 1.14), [Vector2(0.1, 0.0), Vector2(0.16, 0.18), Vector2(0.08, 0.42), Vector2(0.0, 0.58)], 6, 0.3, false)
	d.lumiere(_l(33.2, -32.2, 1.9), Color(0.55, 0.85, 1.0), 0.9, 4.0, 1.6, false)
	d.embleme("givre", _l(34.38, -32.2, 1.9), Vector3(-1, 0, 0), 0.9)
	congere(_l(34.1, -29.2), 1.1, 0.55)      # hors du socle du fragment
	d.urne(_l(17.8, -32.5), 1.0)
	d.os_tas(_l(33.5, -22.0), 4, 0.5)
	d.arme(_l(19.5, -20.5), 0.8)
	d.crane(_l(24.0, -32.4), 0.9)
	d.banniere(_l(17.3, -26.0, 3.9), Vector3(1, 0, 0), 2.4, 1.0, Color(0.45, 0.58, 0.8), "givre", 2)

func _x_g3(_m: Dictionary) -> void:
	_indice_dalle(39.0, -30.0, 0.0, -PI * 0.5, Vector3(39.0, 1.1, -31.3))

func _x_s2(_m: Dictionary) -> void:
	porte_coulissante("s2", _l(3.0, -2.0), "z")
	interaction("s2_barree", _l(2.0, -2.0, 1.2), "Porte barrée", "Pousser la porte", "texte", {"texte": ["La porte est barrée de l’autre côté. La barre est hors de portée d’ici."], "condition_non": "s2"})
	interaction("s2", _l(4.4, -2.0, 1.2), "Barre de la porte", "Soulever la barre", "porte", {"condition_non": "s2"})
	d.os_tas(_l(6.5, -2.4), 3, 0.4)

func _x_quartiers(_m: Dictionary) -> void:
	# lits (deux rangées), râteliers, boucliers : le calme avant le Givre
	for x in [17.8, 20.0, 23.4]:
		d.lit(_l(x, 0.2), 0.0, Color(0.5, 0.4, 0.34))
	for x in [17.8, 20.0]:
		d.lit(_l(x, -8.2), PI, Color(0.46, 0.4, 0.4))
	d.ratelier_armes(_l(26.62, -7.0), -PI * 0.5, 1.8)
	d.ratelier_armes(_l(26.62, -0.6), -PI * 0.5, 1.4)
	d.bouclier_mural(_l(15.3, -4.0, 1.7), Vector3(1, 0, 0), 0.34, Color(0.55, 0.3, 0.25))
	d.bouclier_mural(_l(15.3, -5.2, 1.7), Vector3(1, 0, 0), 0.34, Color(0.3, 0.38, 0.55))
	d.bouclier_mural(_l(22.0, -8.7, 1.8), Vector3(0, 0, 1), 0.34, Color(0.5, 0.4, 0.3))
	# audit 2026-11-04 : la garniture de la table (livres, fioles) évite les chopes posées plus bas (leurs disques sont déclarés AVANT la table, à la hauteur du pied de la table : voir CrypteDecor._table_lot4)
	var disques_table: Array = d.get_meta("c6_disques", [])
	for pc: Vector3 in [_l(24.0, -1.25), _l(24.9, -0.95)]:
		disques_table.append([pc, 0.12, []])
	d.set_meta("c6_disques", disques_table)
	d.table(_l(24.4, -1.1), 0.0)      # hors du lit (le lit, écarté du mur, y entrait)
	d.boite("parchemin", _l(24.4, -1.1, 0.82), Vector3(0.34, 0.012, 0.26), 0.4)
	d.bougie(_l(24.7, -1.2, 0.8), false)
	d.urne(_l(26.0, -8.0), 1.0)
	d.tonneau(_l(16.2, -1.2), 0.9)
	d.boite("bois", _l(19.5, -1.4, 0.02), Vector3(0.9, 0.02, 0.2), 0.1)     # la planche disjointe (cachette)
	d.os_tas(_l(21.0, -4.5), 2, 0.3)
	# props Quaternius (props/placement, lot 4) : la table de garde servie (chopes, écuelle), tabouret, caisse de vivres entre deux lits
	_q("q_chope", 24.0, -1.25, 0.4, 0.8)
	_q("q_chope", 24.9, -0.95, 2.2, 0.8)
	_q("q_assiette", 24.1, -0.88, 0.0, 0.8)
	_q("q_tabouret", 23.5, -1.55, 0.5, 0.0, true)
	_q("q_caisse", 18.9, -6.6, 0.15, 0.0, true, {}, 0.85)          # au pied des lits (entre eux elle entrait dans leurs boîtes de collision ; les angles restent aux braseros)
	if PropsQuaternius.lot4 and not PropsQuaternius.pq:      # props/lot4 : coffre de soldat décoratif (fermé) au pied du lit sud (props/maximum : place des réserves)
		_q("q_coffre_d", 22.0, -8.5, PI, 0.0, true)
	# mur fragile : fissures et poussière au pied du mur est, courant d'air
	d.fissures(_l(26.66, -4.0, 1.4), Vector3(-1, 0, 0), 2.2, 2.6, 3)
	souffle(_l(26.4, -4.0, 0.3), Vector3(0.1, 0.12, 1.1), Vector3(-1, 0, 0), 12)

func _x_armurerie(_m: Dictionary) -> void:
	d.ratelier_armes(_l(32.62, -2.8), -PI * 0.5, 1.8)
	d.ratelier_armes(_l(32.62, -5.2), -PI * 0.5, 1.4)
	# L9 : l'épée d'obsidienne, arme unique, sur son râtelier au mur sud (présentoir fondu dans le décor, sans emprise : la pose auto
	# ne bouge pas ; l'épée est un nœud à part qui disparaît quand on la prend)
	var br := Basis(Vector3.UP, _ll(PI))
	var pied := _l(30.0, -1.05)
	if d.murs_cb.is_valid():        # dos hors du soubassement (même calcul que _ecarter, sans poussée enregistrée : le reste ne bouge pas)
		pied += d.murs_cb.call(pied + br * Vector3(0, 0, 0.05), Vector2(0.6, 0.08), _ll(PI))
	var rat := Transform3D(br, pied + Vector3(0, 1.45, 0))
	d.modele("presentoir_ratelier", rat.origin, _ll(PI), Vector3.ONE, {}, false)
	unique("epee_obsidienne", rat * Transform3D(EPEE_COUCHEE, Vector3(-0.42, 0.03, 0.075)))
	if not PropsQuaternius.pq:      # props/maximum : l'arme au sol fait place au mannequin d'armurier
		d.arme(_l(30.0, -2.4), 0.5)
	d.arme(_l(29.0, -6.0), 2.1)
	d.bouclier_mural(_l(31.4, -6.7, 1.8), Vector3(0, 0, 1), 0.34, Color(0.5, 0.35, 0.3))
	d.os_tas(_l(29.5, -4.0), 3, 0.4)
	d.urne(_l(28.0, -6.2), 1.0)      # plus dans le coffre

func _x_trone(_m: Dictionary) -> void:
	d.trone(_l(56.5, -30.0), -PI * 0.5, "mur4")
	# L9 : la hache de Kolbeinn couchée en travers de l'assise du trône (objet unique, à prendre une fois le Jarl vaincu)
	if d.has_meta("trone_assise"):
		var assise: Transform3D = d.get_meta("trone_assise")
		# dressée contre le devant de l'assise, fer en haut, tranchant vers l'extérieur (repère de l'assise : +z = devant, y = 0 au dessus
		# de l'assise, estrade à -0,56) : pied du manche sur l'estrade, tête appuyée au rebord (lisible depuis l'entrée de la salle)
		var dresse := Basis(Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0))      # module couché -> manche vertical
		var bh := Basis(Vector3.RIGHT, -0.2) * Basis(Vector3.BACK, 0.08) * dresse
		var pied_h := Vector3(0.42, -0.56, 0.72)
		unique("hache_kolbeinn", d.xf.affine_inverse() * assise * Transform3D(bh, pied_h + bh * Vector3(0.535, -0.023, 0.0)), {"requiert": ["tue:jarl"]})
	else:
		push_warning("trône sans assise v2 : hache de Kolbeinn non posée")
	d.statue(_l(44.2, -36.6), 0.0, 1.2, "guerrier", true, "mur4")
	d.statue(_l(44.2, -23.4), PI, 1.2, "guerrier", true, "mur4")
	d.statue(_l(50.0, -37.2), 0.0, 1.2, "jarl", true, "mur4")
	d.statue(_l(50.0, -22.8), PI, 1.2, "ancetre", true, "mur4")
	d.sarcophage(_l(58.0, -26.6), Vector3(2.2, 0.7, 0.9), PI * 0.5)
	lampe_glace(_l(54.8, -33.5), 1.2)
	lampe_glace(_l(54.8, -26.5), 1.2)
	d.tapis(_l(50.0, -30.0), Vector2(10.0, 2.4), 0.0, Color(0.3, 0.38, 0.55))
	d.banniere(_l(58.66, -34.4, 3.9), Vector3(-1, 0, 0), 2.4, 1.0, Color(0.45, 0.58, 0.8), "couronne", 1)
	d.banniere(_l(58.66, -25.6, 3.9), Vector3(-1, 0, 0), 2.4, 1.0, Color(0.45, 0.58, 0.8), "epee", 2)
	d.os_tas(_l(48.0, -30.0), 5, 0.6)
	d.arme(_l(52.0, -32.5), 2.0)
	d.crane(_l(46.0, -27.5), 0.9)
	interaction("inscription_jarl", _l(50.0, -36.0, 1.4), "Stèle du Jarl", "Lire la stèle", "texte", {"cle": "inscription_jarl"})

# ------------------------------------------------------------------ étage -1
func _x_archives(_m: Dictionary) -> void:
	var y := BAS
	# rayonnages debout contre les murs nord et sud, renversés au centre : archives en ruine
	d.etagere(_l(-19.7, -38.5, y), PI, 1.8, 2.0)
	d.etagere(_l(-10.5, -38.5, y), PI, 1.8, 2.0)
	d.etagere(_l(-19.5, -47.5, y), 0.0, 1.8, 2.0)
	d.etagere(_l(-9.0, -47.5, y), 0.0, 1.8, 2.0)
	d.etagere_renversee(_l(-17.2, -42.0, y), 0.5, 1.8)
	d.etagere_renversee(_l(-9.4, -41.0, y), -0.4, 1.6)
	d.parchemins_epars(_l(-14.0, -43.0, y), 4.2, 22)
	d.table(_l(-9.0, -45.4, y), PI * 0.5)
	d.boite("parchemin", _l(-9.0, -45.2, y + 0.82), Vector3(0.3, 0.012, 0.24), 0.3)
	d.bougie(_l(-8.8, -45.7, y + 0.8), false)
	d.boite("bois", _l(-8.0, -39.6, y + 0.35), Vector3(3.4, 0.3, 0.3), 0.5)       # poutre tombée
	d.os_tas(_l(-12.0, -44.8, y), 3, 0.4)
	d.banniere(_l(-6.34, -42.0, y + 3.5), Vector3(-1, 0, 0), 2.0, 0.9, Color(0.3, 0.6, 0.55), "eau", 2)
	if PropsQuaternius.pq:      # props texturés (ajouts) : lutrin contre les rayonnages sud, candélabre éteint près de la table
		_q("pq_lutrin", -14.3, -46.9, 0.0, y, true)
		_q("pq_chandelier_pied", -10.4, -46.4, 0.4, y)

func _x_barricade(_m: Dictionary) -> void:
	var y := BAS
	# barricade de l'intérieur contre la porte, brèche à l'est ; les compagnons d'Eirik sont morts ici
	d.barricade(_l(-14.0, -49.1, y), PI, 3.0, 1.3, -0.9)      # tonneau et table renversée côté salle (ils entraient dans le mur) ; même brèche
	d.ombre_cranes = true      # salle du compagnon : crânes au sol avec une ombre de contact (ils semblaient flotter)
	d.os_tas(_l(-17.1, -54.1, y), 5, 0.6)      # écarté du point de fouille : le corps du compagnon y gît (un crâne tombait sur son torse)
	# « Corps d'un compagnon » (interaction note_compagnon_2) : il lui fallait un corps. Pieds 0,6 m devant l'interaction : allongé sur le
	# dos (Death01), son torse est sous le point de fouille
	_compagnon_mort(pos_compagnon(), LACET_COMPAGNON)
	d.os_tas(_l(-12.6, -54.2, y), 4, 0.5)
	d.os_tas(_l(-15.0, -51.4, y), 4, 0.5)
	d.ombre_cranes = false
	d.sac_dechire(_l(-16.8, -52.2, y), 0.5)
	d.sac_dechire(_l(-11.5, -50.8, y), 2.0)
	d.arme(_l(-13.6, -52.6, y), 1.5)
	d.table(_l(-11.9, -52.2, y), PI * 0.5)
	d.bougie(_l(-11.9, -51.7, y + 0.8), true)
	d.boite("parchemin", _l(-11.9, -52.5, y + 0.82), Vector3(0.3, 0.012, 0.22), 0.1)
	d.etagere_renversee(_l(-16.6, -50.4, y), PI * 0.5, 1.4)
	d.tonneau(_l(-11.2, -54.8, y), 0.8)

## Compagnon d'Eirik mort (pos dans le repère de la crypte, pas du module : le nœud est posé sous la racine) : un aventurier en
## armure de fer MAISON (GardeMaison : corps du Gardien + pièces d'armure du jeu, sans livrée ni arme : son épée est au sol). Pose :
## d'abord la dernière image du clip capturé Death01 (draugr.gd figer_pose_allongee : bâti hors de l'arbre, la pose est rejouée à
## l'entrée dans l'arbre, sinon il restait DEBOUT bras en croix, pose de repos), puis _affaler (chute finie par le ragdoll, figé).
## Autour : sang séché sous le torse, torche éteinte tombée de sa main, pas de nappe de brume sur lui (CrypteDecor.sans_brume).
## Retour arrière : `--compagnon-ancien` (Guerrier d'origine, PnjNordique) ; `--compagnon-sans-ragdoll` (Death01 seul).
const LACET_COMPAGNON := 0.9 + PI
## Origine du compagnon (repère de la crypte) : la première image de Releve_Ventre le couche DEVANT son origine (torse vers +z local,
## ~(-0,33 ; 1,4) m après la chute) : origine reculée d'autant pour que son torse soit sous le point de fouille (-16 ; -53).
const TORSE_LOCAL := Vector3(-0.33, 0.0, 1.4)
static func pos_compagnon() -> Vector3:
	return Vector3(-16.0, BAS + 0.02, -53.0) - Basis(Vector3.UP, LACET_COMPAGNON) * TORSE_LOCAL
const COMPAGNON := {"role": "epee", "ensemble": "fer", "tabard": "", "arme": "", "bouclier": "", "poil": 2, "peau": 1}
func _compagnon_mort(pos: Vector3, lacet: float) -> void:
	var ancien := OS.get_cmdline_user_args().has("--compagnon-ancien") or not GardeMaison.actif()
	var c: Node3D = PnjNordique.creer("garde") if ancien else GardeMaison.creer(COMPAGNON)
	c.name = "CorpsCompagnon"
	c.position = pos
	c.rotation.y = lacet
	d.racine.add_child(c)
	(load("res://scripts/draugr.gd") as GDScript).call("figer_pose_allongee", c)      # draugr.gd sans class_name (comme Butin)
	if not ancien:
		teint_mort(c)
	if ancien or d.muet:
		return
	if not OS.get_cmdline_user_args().has("--compagnon-sans-ragdoll"):
		c.tree_entered.connect(_affaler.bind(c), CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	# sang séché, torche éteinte, épée et bouclier : posés une fois le corps FIGÉ, d'après la pose finale (_apres_chute) — le ragdoll
	# ne retombe pas au millimètre près d'un chargement à l'autre, et un objet posé d'avance finissait sous ou en travers du corps

## Pose : clip CAPTURÉ puis physique, rien de posé à la main. Death01 seul finissait en étoile, bras levés (« une croix couchée ») ;
## Death01 à 37 % + ragdoll restait sur le dos, grand écart, bras écartés (retour 2026-11-26 : « en étoile, trop symétrique »).
## Retenu après essai de 20 chutes (outils/essai_chute_compagnon.gd : Death01, Releve_Ventre/Dos, Fin_*) : première image de
## Releve_Ventre (capture « se relever depuis le ventre » : face contre terre) lâchée au ragdoll avec une petite poussée vers son flanc :
## face contre terre, jambe gauche repliée (genoux 172° / 119°), un bras allongé devant, l'autre contre le corps ; aucun os
## physique sans appui (plus bas sommet du corps < 3 cm du sol pour chacun). Figé (corps statiques) ~2 à 7 s après l'entrée dans l'arbre.
const CHUTE_CLIP := "Releve_Ventre"
const CHUTE_COMPAGNON := 0.0
const CHUTE_POUSSEE := Vector3(0.3, 0.0, 0.0)
const CHUTE_FORCE := 8.0
const CHUTE_OS := "spine_03"
func _affaler(c: Node3D) -> void:
	var rd := affaler(c, CHUTE_CLIP, CHUTE_COMPAGNON, CHUTE_POUSSEE, CHUTE_FORCE, CHUTE_OS)
	if rd != null:
		rd.fige.connect(_apres_chute.bind(c, rd), CONNECT_ONE_SHOT | CONNECT_DEFERRED)

## Chute finie par la physique : `clip` capturé figé à `fraction` de sa durée, ragdoll poussé de `force` N·s vers `dir_local` (repère
## du corps) sur l'os `os_touche`, figé une fois immobile. Statique : outils/essai_chute_compagnon.gd compare les variantes.
static func affaler(c: Node3D, clip: String, fraction: float, dir_local: Vector3, force: float, os_touche: String, sommeil := 2.0) -> Ragdoll:
	if not is_instance_valid(c) or not c.is_inside_tree():
		return null
	var ap := c.get_node_or_null("Animations") as AnimationPlayer
	var sq := c.find_child("Skeleton3D", true, false) as Skeleton3D
	if ap == null or sq == null or not ap.has_animation(clip):
		return null
	ap.play(clip)
	ap.seek(ap.get_animation(clip).length * fraction, true)
	ap.pause()
	sq.force_update_all_bone_transforms()
	var rd := Ragdoll.equiper(c) as Ragdoll
	if rd == null:
		return null
	rd.endormir_apres(sommeil)
	var sol_y := c.global_position.y - 0.02
	rd.fige.connect(func() -> void: ombre_contact(c, rd, sol_y), CONNECT_ONE_SHOT)
	var flanc := c.global_basis * dir_local
	rd.declencher(flanc.normalized() * force, c.global_position + Vector3.UP * 0.4, os_touche)
	return rd

## Après la chute (corps figé) : flaque de sang séché en partie sous le torse et tache près de la tête, torche éteinte échappée de la
## main, épée tombée à 0,5-1 m d'une main, bouclier posé à côté. Chaque objet est cherché autour de sa cible (angles et distances
## dans un ordre fixe) sur du dallage LIBRE : hors du corps (segments des os physiques + marge) et sans meuble (rayon vers le bas qui
## touche le sol). Repère : monde, puis rangé sous la racine de la crypte.
const EPEE_SOL := preload("res://assets/modeles/joueur/epee_nordique.glb")
const BOUCLIER_SOL := "res://assets/modeles/armes/bouclier_nordique.glb"
func _apres_chute(c: Node3D, rd: Ragdoll) -> void:
	if not is_instance_valid(c) or not c.is_inside_tree():
		return
	var sol := c.global_position.y - 0.02
	var P := func(n: String) -> Vector3: return (rd.pose_monde(n) as Transform3D).origin
	var bassin: Vector3 = P.call("pelvis")
	var tete: Vector3 = P.call("Head")
	var torse := (bassin + (P.call("spine_03") as Vector3)) * 0.5
	var axe := Vector3(tete.x - bassin.x, 0, tete.z - bassin.z).normalized()
	var cote := axe.cross(Vector3.UP)      # vers la droite de l'axe bassin -> tête vu de dessus
	var segs: Array = []
	for ch: Array in [["pelvis", "spine_03", "Head"], ["upperarm_l", "lowerarm_l", "hand_l"], ["upperarm_r", "lowerarm_r", "hand_r"],
			["pelvis", "thigh_l", "calf_l", "foot_l"], ["pelvis", "thigh_r", "calf_r", "foot_r"], ["spine_03", "upperarm_l"], ["spine_03", "upperarm_r"]]:
		for k in ch.size() - 1:
			var r := 0.2 if String(ch[0]) == "pelvis" and k == 0 and ch.size() == 3 else 0.1
			segs.append([P.call(ch[k]), P.call(ch[k + 1]), r])
	var espace := c.get_world_3d().direct_space_state
	var libre := func(q: Vector3, marge: float) -> bool:
		for sg: Array in segs:
			var a2 := Vector2((sg[0] as Vector3).x, (sg[0] as Vector3).z)
			var b2 := Vector2((sg[1] as Vector3).x, (sg[1] as Vector3).z)
			var ab := b2 - a2
			var q2 := Vector2(q.x, q.z)
			var t := clampf((q2 - a2).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
			if (a2 + ab * t).distance_to(q2) < float(sg[2]) + marge:
				return false
		var rq := PhysicsRayQueryParameters3D.create(Vector3(q.x, sol + 1.2, q.z), Vector3(q.x, sol - 0.3, q.z), 0xFFFFFFFF & ~Ragdoll.CALQUE_OS)
		var hit := espace.intersect_ray(rq)
		return not hit.is_empty() and absf((hit["position"] as Vector3).y - sol) < 0.03
	# cherche un point (et une direction) d'un objet allongé de demi-longueur `demi` : tous ses points d'échantillon libres
	var chercher := func(centre: Vector3, vers: Vector3, d0: float, d1: float, demi: float, marge: float, cap: float, disque := false) -> Array:
		for dist in [d0, (d0 + d1) * 0.5, d1]:
			for da in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5, 2.2, -2.2]:
				var dir := vers.rotated(Vector3.UP, da)
				var q: Vector3 = centre + dir * dist
				for dc in [cap, cap + 0.6, cap - 0.6, cap + 1.3]:
					var l := dir.rotated(Vector3.UP, dc)
					var ok := true
					var ech: Array = [l * -demi, l * -demi * 0.5, Vector3.ZERO, l * demi * 0.5, l * demi]
					if disque:
						for k in 8:
							ech.append(l.rotated(Vector3.UP, k * TAU / 8.0) * demi)
					for o: Vector3 in ech:
						if not libre.call(q + o, marge):
							ok = false
							break
					if ok:
						return [q, l]
		return []
	var racine := d.racine
	# sang : grande flaque décalée d'un côté du torse (elle dépasse du corps), tache plus petite sous la tête
	var cote_sang := cote if libre.call(torse + cote * 0.6, 0.0) else -cote
	var axe_r := racine.global_basis.inverse() * axe
	var lac := atan2(axe_r.x, axe_r.z)
	_sang_seche(racine.to_local(torse + cote_sang * 0.22 - axe * 0.05) + Vector3(0, 0.012, 0), 1.35, lac, 0)
	_sang_seche(racine.to_local(tete - cote_sang * 0.1 + axe * 0.12) + Vector3(0, 0.014, 0), 0.5, lac + 1.1, 1)
	var main_r: Vector3 = P.call("hand_r")
	var main_l: Vector3 = P.call("hand_l")
	# torche éteinte : échappée de la main droite, tombée à 25-55 cm, vers l'extérieur du corps
	var ext_r := Vector3(main_r.x - torse.x, 0, main_r.z - torse.z).normalized()
	var tr: Array = chercher.call(main_r, ext_r, 0.3, 0.55, 0.3, 0.04, 0.9)
	if not tr.is_empty():
		var n := Node3D.new()
		n.name = "TorcheCompagnon"
		var l: Vector3 = tr[1]
		var manche := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.035, 0.035, 0.55)
		manche.mesh = bm
		manche.material_override = d.mat("bois")
		n.add_child(manche)
		var tete_t := MeshInstance3D.new()
		var bt := BoxMesh.new()
		bt.size = Vector3(0.095, 0.09, 0.17)
		tete_t.mesh = bt
		tete_t.material_override = d.mat("noir")
		tete_t.position = Vector3(0, 0.0275, 0.31)
		n.add_child(tete_t)
		_poser_au_sol(racine, n, tr[0], Basis.looking_at(-l, Vector3.UP), sol)
	# épée : tombée à 0,5-1 m de la main qui a le plus de place, lame à plat
	var ext_l := Vector3(main_l.x - torse.x, 0, main_l.z - torse.z).normalized()
	var ep: Array = chercher.call(main_l, ext_l, 0.6, 0.85, 0.5, 0.05, 1.5)
	if ep.is_empty():
		ep = chercher.call(main_r, ext_r, 0.6, 0.85, 0.5, 0.05, 1.5)
	if not ep.is_empty():
		var e: Node3D = EPEE_SOL.instantiate()
		e.name = "EpeeCompagnon"
		GardeTripo._matieres_epee(e)
		var lame: Vector3 = ep[1]
		var b := Basis(lame.cross(Vector3.UP), lame, Vector3.UP).rotated(lame, 0.12)      # sur le plat, un peu calée par la garde
		_poser_au_sol(racine, e, ep[0], b, sol)
	# bouclier : posé à côté du torse, retourné, du côté libre (rayon ~0,36 m)
	var bo: Array = chercher.call(torse, -cote_sang, 0.75, 1.0, 0.36, 0.1, 0.0, true)
	if bo.is_empty():
		bo = chercher.call(torse, cote_sang, 0.85, 1.1, 0.36, 0.1, 0.0, true)
	if not bo.is_empty() and ResourceLoader.exists(BOUCLIER_SOL):
		var sb: Node3D = (load(BOUCLIER_SOL) as PackedScene).instantiate()
		sb.name = "BouclierCompagnon"
		BouclierNordique.habiller(sb)
		var h: Vector3 = bo[1]
		# tombé sur sa face : le dos de planches brutes en l'air (la face peinte rouge vif criait sous la torche ; teintée, elle
		# lisait comme une assiette claire)
		_poser_au_sol(racine, sb, bo[0], Basis(Vector3.DOWN, h, Vector3.DOWN.cross(h)).rotated(h, 0.1), sol)

## Range `n` sous `racine`, orienté (monde) par `b`, centré en `q` et posé : le bas de ses maillages au niveau du sol.
func _poser_au_sol(racine: Node3D, n: Node3D, q: Vector3, b: Basis, sol: float) -> void:
	racine.add_child(n)
	n.global_transform = Transform3D(b, q)
	var bb := AABB()
	var premier := true
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var x := mi.global_transform * mi.get_aabb()
		bb = x if premier else bb.merge(x)
		premier = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not premier:
		var ctr := bb.get_center()
		n.global_position += Vector3(q.x - ctr.x, sol - bb.position.y, q.z - ctr.z)

## Teint de mort : la peau (visage, cou) du corps perd sa couleur (saturation 0,22) et tire vers un gris froid ; le reste du jeu
## (draugrs, cadavres) a des chairs grises, pas le rose chaud des vivants que la torche rendait rougeâtre (retour 2026-11-26).
const TEINT_MORT := Color(0.80, 0.83, 0.88)
static func teint_mort(c: Node3D) -> void:
	var sq := c.find_child("Skeleton3D", true, false) as Skeleton3D
	var peau := sq.get_node_or_null("peau") as MeshInstance3D if sq else null
	if peau == null or peau.mesh == null:
		return
	for s in peau.mesh.get_surface_count():
		var m := peau.get_surface_override_material(s)
		if not (m is ShaderMaterial):
			continue
		var m2 := (m as ShaderMaterial).duplicate() as ShaderMaterial
		var te: Variant = m2.get_shader_parameter("teinte")
		m2.set_shader_parameter("teinte", (te if te is Color else Color.WHITE) * TEINT_MORT)
		m2.set_shader_parameter("saturation", 0.22)
		Palette.suivre(m2)
		Palette._appliquer(m2, Palette._ps1_actif)
		peau.set_surface_override_material(s, m2)
	peau.set_meta("teint_mort", true)

## Ombre de contact (le jeu n'a pas d'ombre portée sous la torche : le corps semblait flotter au-dessus des dalles) : UN plan au ras
## du sol sous le corps figé, image 4 px / 10 cm (pixels PS1) peinte d'après les os physiques couchés (distance aux segments),
## noir à 45 % au plus, fondu en 3 paliers. Posée une fois le ragdoll figé (signal fige).
static func ombre_contact(c: Node3D, rd: Ragdoll, sol_y: float) -> void:
	if not is_instance_valid(c) or rd == null:
		return
	var chaines := [["pelvis", "spine_01", "spine_03", "Head"], ["upperarm_l", "lowerarm_l", "hand_l"], ["upperarm_r", "lowerarm_r", "hand_r"],
		["pelvis", "thigh_l", "calf_l", "foot_l"], ["pelvis", "thigh_r", "calf_r", "foot_r"], ["spine_03", "upperarm_l"], ["spine_03", "upperarm_r"]]
	var segs: Array = []
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	for ch: Array in chaines:
		for k in ch.size() - 1:
			var a: Variant = rd.pose_monde(ch[k])
			var b: Variant = rd.pose_monde(ch[k + 1])
			if a == null or b == null:
				continue
			var pa := (a as Transform3D).origin
			var pb := (b as Transform3D).origin
			if minf(pa.y, pb.y) - sol_y > 0.25:      # membre relevé (bras posé sur le corps) : pas d'ombre de contact
				continue
			var r := 0.16 if String(ch[0]) == "pelvis" and ch.size() == 4 and String(ch[1]) == "spine_01" else 0.09
			segs.append([Vector2(pa.x, pa.z), Vector2(pb.x, pb.z), r])
			for q: Vector2 in [Vector2(pa.x, pa.z), Vector2(pb.x, pb.z)]:
				mn = mn.min(q - Vector2.ONE * 0.3)
				mx = mx.max(q + Vector2.ONE * 0.3)
	if segs.is_empty():
		return
	var px := 0.025
	var w := ceili((mx.x - mn.x) / px)
	var h := ceili((mx.y - mn.y) / px)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)   # créée à zéro : (0, 0, 0, 0) partout
	# Lot E5 (opti saccades) : chaque segment n'est évalué que dans SA boîte (élargie de r + 0,1 m, au-delà l'alpha est nul) au lieu
	# de tous les segments sur toute l'image (~15x moins de calcul, ~70 ms -> quelques ms) ; même formule, même minimum (ordre
	# indifférent), mêmes seuils : image identique au pixel près. Ce calcul tourne dans le pas de physique où le ragdoll se fige.
	var dm := PackedFloat64Array()
	dm.resize(w * h)
	dm.fill(INF)
	for sg: Array in segs:
		var a2: Vector2 = sg[0]
		var b2: Vector2 = sg[1]
		var ab := b2 - a2
		var l2 := maxf(ab.length_squared(), 1e-6)
		var lim := float(sg[2]) + 0.1
		var x0 := clampi(floori((minf(a2.x, b2.x) - lim - mn.x) / px - 0.5) - 1, 0, w - 1)
		var x1 := clampi(ceili((maxf(a2.x, b2.x) + lim - mn.x) / px - 0.5) + 1, 0, w - 1)
		var y0 := clampi(floori((minf(a2.y, b2.y) - lim - mn.y) / px - 0.5) - 1, 0, h - 1)
		var y1 := clampi(ceili((maxf(a2.y, b2.y) + lim - mn.y) / px - 0.5) + 1, 0, h - 1)
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				var q := mn + Vector2(x + 0.5, y + 0.5) * px
				var t := clampf((q - a2).dot(ab) / l2, 0.0, 1.0)
				var dd := (a2 + ab * t).distance_to(q) - float(sg[2])
				var i := y * w + x
				if dd < dm[i]:
					dm[i] = dd
	for y in h:
		for x in w:
			var dmin := dm[y * w + x]
			if dmin < 0.1:
				img.set_pixel(x, y, Color(0, 0, 0, 0.45 if dmin < 0.0 else (0.28 if dmin < 0.05 else 0.12)))
	var mi := MeshInstance3D.new()
	mi.name = "OmbreContact"
	var pm := PlaneMesh.new()
	pm.size = Vector2(w * px, h * px)
	mi.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.albedo_color = Color(0, 0, 0)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.render_priority = -1
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.get_parent().add_child(mi)
	var ctr := (mn + mx) * 0.5
	mi.global_position = Vector3(ctr.x, sol_y + 0.006, ctr.y)
	mi.global_rotation = Vector3.ZERO

## Tache de sang SÉCHÉ (permanente, contrairement aux traces de combat de Sang qui s'effacent) : plan au ras du sol, texture propre
## (_img_sang_seche : bord découpé en lobes et coulures, cœur presque noir, croûte brun rouge sur le pourtour, gouttes autour),
## mate, découpe alpha nette (pixels PS1). Retour 2026-11-26 : l'ancienne (flaque de Sang teintée) lisait comme de la boue plate.
func _sang_seche(p: Vector3, taille: float, lacet: float, variante: int) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "SangSeche_%d" % variante
	var pm := PlaneMesh.new()
	pm.size = Vector2(taille, taille * 0.75)
	mi.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_texture = texture_sang_seche(variante)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.roughness = 0.9
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = p
	mi.rotation.y = lacet
	d.racine.add_child(mi)

static var _tex_sang := {}
static func texture_sang_seche(variante: int) -> ImageTexture:
	if not _tex_sang.has(variante):
		_tex_sang[variante] = ImageTexture.create_from_image(_img_sang_seche(variante))
	return _tex_sang[variante]

static func _img_sang_seche(variante: int) -> Image:
	var n := 64
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("sang_seche_%d" % variante)
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var lobes := FastNoiseLite.new()
	lobes.seed = rng.randi()
	lobes.frequency = 0.9
	var grain := FastNoiseLite.new()
	grain.seed = rng.randi()
	grain.frequency = 0.25
	var coeur := Color(0.055, 0.012, 0.010)       # sang caillé épais : presque noir
	var milieu := Color(0.10, 0.022, 0.016)
	var croute := Color(0.17, 0.05, 0.03)        # pourtour fin, séché plus vite : brun rouge
	var c := Vector2(n, n) * 0.5
	var r0 := n * 0.34
	var rayon := func(a: float) -> float:
		return r0 * (0.62 + 0.55 * (lobes.get_noise_2d(cos(a) * 1.6, sin(a) * 1.6) * 0.5 + 0.5) + 0.12 * lobes.get_noise_2d(cos(a) * 5.0, sin(a) * 5.0))
	for y in n:
		for x in n:
			var v := Vector2(x + 0.5, y + 0.5) - c
			var a := atan2(v.y, v.x)
			var rr: float = rayon.call(a)
			var dd := v.length()
			if dd < rr:
				var bord := rr - dd
				var g := grain.get_noise_2d(x * 2.0, y * 2.0)
				var col := coeur.lerp(milieu, clampf(0.5 + g, 0.0, 1.0) * 0.6)
				if bord < 1.6:
					col = croute
				elif bord < 3.0:
					col = milieu
				img.set_pixel(x, y, col)
	# coulures (le sang a filé entre les dalles) et gouttes satellites
	for k in 3:
		var a := rng.randf() * TAU
		var r: float = rayon.call(a)
		var l := rng.randf_range(4.0, 9.0)
		for t in int(l):
			var p := c + Vector2(cos(a), sin(a)) * (r - 1.0 + t)
			var w := 1 if t > l * 0.5 else 2
			for ox in w:
				for oy in w:
					var q := Vector2i(int(p.x) + ox, int(p.y) + oy)
					if q.x >= 0 and q.y >= 0 and q.x < n and q.y < n:
						img.set_pixelv(q, milieu if t < l - 2 else croute)
	for k in 9:
		var a := rng.randf() * TAU
		var p := c + Vector2(cos(a), sin(a)) * (float(rayon.call(a)) + rng.randf_range(2.0, 7.0))
		var q := Vector2i(int(p.x), int(p.y))
		if q.x >= 1 and q.y >= 1 and q.x < n - 1 and q.y < n - 1:
			img.set_pixelv(q, croute)
			if rng.randf() < 0.4:
				img.set_pixelv(q + Vector2i(1, 0), milieu)
	return img

func _x_piege_lb2w(_m: Dictionary) -> void:
	_indice_dalle(-25.0, -43.0, BAS, PI * 0.5, Vector3(-25.0, BAS + 1.1, -44.3))

func _x_piege_lb2e(_m: Dictionary) -> void:
	_indice_dalle(-2.0, -43.0, BAS, -PI * 0.5, Vector3(-2.0, BAS + 1.1, -41.7))

func _x_cisterne(_m: Dictionary) -> void:
	var y := BAS
	d.bassin(_l(-35.0, -43.0, y), 5.0, 4.4, 0.5)
	# emblèmes des quatre braseros au sol (cercle, triangle, croix, vague) ; les bannières du mur nord donnent l'ordre : croix, cercle, vague, triangle
	var bp := [Vector2(-39.2, -47.2), Vector2(-30.8, -47.2), Vector2(-39.2, -38.8), Vector2(-30.8, -38.8)]
	var sy := ["cercle", "triangle", "croix", "vague"]
	var ordre := [2, 0, 3, 1]
	for i in 4:
		var b: Vector2 = bp[i]
		d.embleme(sy[i], _l(b.x, b.y + (1.0 if b.y < -43.0 else -1.0), y + 0.03), Vector3.UP, 0.9)
	var teintes := [Color(0.3, 0.6, 0.55), Color(0.35, 0.55, 0.65), Color(0.4, 0.6, 0.55), Color(0.32, 0.5, 0.6)]
	for k in 4:
		d.banniere(_l(-39.6 + k * 2.4, -49.66, y + 3.8), Vector3(0, 0, 1), 2.3, 0.9, teintes[k], sy[ordre[k]], 1 if k != 2 else 2)
	# fragment de l'Eau sur son socle contre le mur ouest (accessible quand les braseros sont allumés dans l'ordre)
	d.socle(_l(-40.6, -43.0, y), Vector3(0.8, 1.0, 0.8), 0.0, "mur2")
	d.tour("mur2", _l(-40.6, -43.0, y + 1.14), [Vector2(0.12, 0.0), Vector2(0.16, 0.16), Vector2(0.08, 0.4), Vector2(0.0, 0.55)], 6, 0.3, false)
	d.lumiere(_l(-40.6, -43.0, y + 1.8), Color(0.3, 0.8, 0.75), 0.9, 4.0, 1.6, false)
	d.embleme("eau", _l(-41.68, -43.0, y + 1.9), Vector3(1, 0, 0), 0.9)
	for k in 4:     # cuves et tonneaux contre le mur sud
		d.tonneau(_l(-35.0 + (k - 1.5) * 1.2, -36.8, y), 1.1)
	d.os_tas(_l(-38.0, -43.0, y), 4, 0.6)
	d.arme(_l(-33.0, -37.6, y), 2.0)
	d.crane(_l(-36.0, -41.0, y + 0.535), 0.0)      # sur la margelle du bassin (il flottait ; ossuaire v2 : crâne anatomique, base plus haute)
	d.parchemins_epars(_l(-33.0, -48.0, y), 1.4, 5)

func _x_chapelle(_m: Dictionary) -> void:
	var y := BAS
	d.autel(_l(6.0, -55.15, y), 0.0, 2.4)
	d.embleme("eau", _l(6.0, -55.66, y + 2.2), Vector3(0, 0, 1), 1.3)
	for k in 3:   # bancs
		d.table(_l(4.2, -43.5 - k * 2.2, y), PI * 0.5)
		d.table(_l(7.8, -43.5 - k * 2.2, y), PI * 0.5)
	d.banniere(_l(2.34, -48.0, y + 3.3), Vector3(1, 0, 0), 2.0, 0.9, Color(0.3, 0.6, 0.55), "eau", 1)
	d.banniere(_l(9.66, -48.0, y + 3.3), Vector3(-1, 0, 0), 2.0, 0.9, Color(0.3, 0.6, 0.55), "eau", 2)
	d.statue(_l(3.3, -53.4, y), 0.0, 1.1, "ancetre", true, "mur1")
	d.statue(_l(8.7, -53.4, y), 0.0, 1.1, "gardienne", true, "mur1")
	d.bougie(_l(4.2, -43.7, y + 0.8), false)      # sur le banc (elle flottait)
	d.os_tas(_l(5.5, -47.0, y), 2, 0.3)

func _x_garde(_m: Dictionary) -> void:
	var y := BAS
	# salle de garde : réserve de tonneaux, râtelier, table de jeu ; le butin est au fond
	for k in 4:
		d.tonneau(_l(27.0, -48.0 - k * 0.9, y), 1.0)
	d.tonneau(_l(27.0, -49.0, y + 1.0), 1.0)
	d.ratelier_armes(_l(16.62, -57.0, y), PI * 0.5, 1.8)
	d.table(_l(18.5, -52.0, y), 0.0)
	d.arme(_l(21.0, -50.0, y), 1.1)
	d.os_tas(_l(23.4, -51.6, y), 4, 0.5)
	if PropsQuaternius.lot4:      # props/lot4 : coffre décoratif contre le mur ouest de la salle de garde
		_q("q_coffre_d", 16.75, -48.6, PI * 0.5, y, true)
	# props/maximum v3 : en mode pq le sac éventré passe au pied des tonneaux (mêmes tirages) : le mur est reçoit le râtelier garni
	d.sac_dechire(_l(26.3, -51.7, y) if PropsQuaternius.v3 else _l(26.0, -54.0, y), 0.8)
	if PropsQuaternius.pq:      # props texturés (ajouts) : candélabre éteint au bout de la table de jeu, chaîne lovée au pied du râtelier
		_q("pq_chandelier_pied", 20.1, -52.0, 0.3, y)
		_q("pq_chaine", 17.6, -55.2, 2.0, y)
	d.bouclier_mural(_l(24.6, -59.7, y + 1.9), Vector3(0, 0, 1), 0.34, Color(0.5, 0.4, 0.3))      # pas sur l'applique

# ------------------------------------------------------------------ props/maximum : compositions texturées par salle
## Compositions types (repère de la composition : x = droite, z = devant ; l'avant des props regarde +Z, donc la pièce quand l'ancre
## est contre un mur). Items : [id, droite, devant, lacet°, hauteur, solide, échelle, genre].
const T_PLATEAU := 0.76      # dessus de pq_grande_table
## Cassables partout : items de composition rendus cassables (genre Cassable).
const CASSABLES_COMPO := {"pq_caisse": "caisse", "pq_caisse_fer": "caisse", "pq_tabouret": "tabouret", "pq_cageot_vide": "caisse", "pq_cageot_carottes": "caisse"}
const C_GARDE_MANGER := [["pq_support_tonneau", 0.0, 0.36, 0.0, 0.0, true], ["pq_tonneau", 1.15, 0.42, 0.0, 0.0, false, 0.9, "tonneau"],
	["pq_caisse", -1.05, 0.4, 8.0, 0.0, true], ["pq_caisse", -1.05, 0.4, -14.0, 0.71, false], ["pq_cageot_vide", -1.05, 0.4, 6.0, 1.42, false],
	["pq_sac", 0.6, 1.05, 35.0, 0.0, false], ["pq_sac", 1.15, 1.1, -20.0, 0.0, false], ["pq_seau_bois", -0.35, 0.95, 0.0, 0.0, false]]
const C_RATELIER := [["pq_rack_armes", 0.0, 0.75, 0.0, 0.0, true], ["pq_epee_mur", -0.42, 0.75, 0.0, 0.08, false], ["pq_hache_outil", 0.0, 0.75, 0.0, 0.08, false], ["pq_epee_mur", 0.42, 0.75, 6.0, 0.08, false], 
	["pq_pierre_aiguiser", -1.5, 0.5, 15.0, 0.0, true],
	["pq_caisse_fer", 1.35, 0.42, -10.0, 0.0, true], ["pq_bouclier_bois", 1.35, 0.42, -4.0, 0.7, false],
	["pq_epee_mur", 0.95, 0.12, 0.0, 0.0, false], ["pq_hache_outil", -0.95, 0.12, 0.0, 0.0, false]]
const C_RATELIER_SEUL := [["pq_rack_armes", 0.0, 0.75, 0.0, 0.0, true], ["pq_epee_mur", -0.42, 0.75, 0.0, 0.08, false], ["pq_hache_outil", 0.0, 0.75, 0.0, 0.08, false], ["pq_epee_mur", 0.42, 0.75, 6.0, 0.08, false], 
	["pq_caisse_fer", 1.35, 0.42, -10.0, 0.0, true],
	["pq_bouclier_bois", 1.35, 0.42, -4.0, 0.7, false], ["pq_epee_mur", -0.95, 0.12, 0.0, 0.0, false]]
const C_AUTEL_COURT := [["pq_buffet", 0.0, 0.2, 0.0, 0.0, true], ["pq_bougeoir_triple", -0.32, 0.18, 0.0, 1.0, false],
	["pq_calice", 0.12, 0.22, 0.0, 1.0, false], ["pq_assiette", 0.42, 0.2, 0.0, 1.0, false], ["bougie", 0.0, 0.26, 0.0, 1.0, false, 1.0, "bougie"]]
const C_SCRIBE := [["pq_lutrin", 0.0, 0.45, 0.0, 0.0, true], ["pq_bibliotheque", 1.15, 0.2, 0.0, 0.0, true],
	["pq_pile_livres", -0.6, 0.35, 25.0, 0.0, false], ["pq_chandelier_pied", -1.05, 0.5, 0.0, 0.0, false],
	["bougie", -0.6, 0.35, 0.0, 0.19, false, 1.0, "bougie"]]
## Quartiers : un tonneau sert de table de jeu entre les deux rangées de lits ; caisses empilées dans le creux des lits du mur sud.
const C_TABLE_TONNEAU := [["pq_tonneau", 0.0, 0.0, 0.0, 0.0, true], ["pq_tabouret", -0.7, 0.05, 0.0, 0.0, true], ["pq_tabouret", 0.68, -0.1, 30.0, 0.0, true],
	["pq_chope", -0.15, 0.1, 20.0, 0.96, false], ["pq_chope", 0.18, -0.12, 80.0, 0.96, false], ["pq_tas_pieces", 0.05, 0.18, 0.0, 0.96, false],
	["bougie", 0.12, 0.15, 0.0, 0.96, false, 1.0, "bougie"]]
const C_CAISSES := [["pq_caisse", 0.0, 0.38, 6.0, 0.0, true], ["pq_caisse", 0.0, 0.38, 22.0, 0.71, false], ["pq_cageot_carottes", 0.05, 0.4, -15.0, 1.42, false], ["pq_sac", 0.15, 1.0, 40.0, 0.0, false]]
const C_CAISSES_V2 := [["pq_caisse", 0.0, 0.38, 6.0, 0.0, true], ["pq_caisse_fer", 0.0, 0.38, 22.0, 0.71, false], ["pq_sac", 0.15, 1.0, 40.0, 0.0, false]]
const C_MANNEQUIN := [["pq_mannequin", 0.0, 0.32, 0.0, 0.0, true], ["pq_bouclier_bois", 0.62, 0.12, -12.0, 0.0, false]]
const C_BIVOUAC := [["pq_sac", 0.0, 0.32, 0.0, 0.0, false], ["pq_sac", 0.55, 0.38, 40.0, 0.0, false],
	["pq_marmite", -0.6, 0.55, 0.0, 0.0, false], ["pq_seau_bois", -1.05, 0.32, 0.0, 0.0, false], ["pq_corde_2", 0.35, 0.95, 0.0, 0.0, false]]

## DonjonKit.module : appelé après le récit de la salle et ses poses différées (braseros, lumières : ils ne bougent plus, les
## compositions s'en écartent), avant CrypteV2.finir (le semis v2 de détritus, os, gravats s'écarte des compositions).
func _apres_module(m: Dictionary) -> void:
	_compos_pq(m)

func _compos_pq(m: Dictionary) -> void:
	if not PropsQuaternius.pq:
		return
	var y := float(m.get("y", 0.0))
	match String(m["id"]):
		"lb1":      # salle de garde (étage −1, sa table de jeu existe) : garde-manger contre le mur sud, râtelier contre le mur nord
			_compo(m, "garde_manger", C_GARDE_MANGER, 24.6, -46.6, PI, y, Vector2(-0.6, 0))
			# v3 : le mur nord est pris par les réserves (accroches) et le brasero ; repli sur les murs ouest puis est
			var v3 := PropsQuaternius.v3
			if not _compo(m, "ratelier", C_RATELIER_SEUL, 18.9, -59.4, 0.0, y, Vector2(0.5, 0), v3) and v3:
				if not _compo(m, "ratelier_o", C_RATELIER_SEUL, 16.6, -53.0, PI * 0.5, y, Vector2(0, 0.7), true):
					# mur est (l'angle sud est une réserve : butin) ; la statue encapuchonnée du semis v2 qui s'y tenait s'en écarte (une de moins)
					_compo(m, "ratelier_e", C_RATELIER_SEUL, 27.4, -55.6, -PI * 0.5, y, Vector2(0, -0.5))
		"antichambre":      # offrandes à la Dame contre le mur ouest, entre le râtelier et la statue
			_compo(m, "autel", C_AUTEL_COURT, -4.4, -58.8, PI * 0.5, y, Vector2(0, 0.3))
		"g4":      # salle du trône : râteliers de la garde du jarl de part et d'autre de l'entrée
			_compo(m, "ratelier_n", C_RATELIER_SEUL, 53.2, -37.4, 0.0, y, Vector2(-0.4, 0))      # entre la statue du jarl et le coffre givré
			_compo(m, "ratelier_s", C_RATELIER_SEUL, 53.2, -22.6, PI, y, Vector2(-0.4, 0))
		"prep":
			_compo(m, "ratelier", C_RATELIER, 3.6, -31.4, 0.0, y, Vector2(0.8, 0))
		"reliquaires":      # coin du gardien des reliques contre le mur nord
			_compo(m, "scribe", C_SCRIBE, -26.5, -50.4, 0.0, y, Vector2(0.8, 0))
		"quartiers":      # table de jeu sur tonneau entre les lits ; caisses dans le creux des lits du mur sud
			_compo(m, "table_tonneau", C_TABLE_TONNEAU, 19.0, -5.3, 0.0, y, Vector2(0.6, 0))
			_compo(m, "caisses", C_CAISSES if PropsQuaternius.v3 else C_CAISSES_V2, 21.7, 0.35, PI, y, Vector2(0.3, 0))
		"armurerie":      # mannequin d'armurier contre le mur sud, à côté du présentoir
			_compo(m, "mannequin", C_MANNEQUIN, 28.4, -1.65, PI, y, Vector2(0.3, 0))
		"lb2b":      # bivouac de l'expédition retranchée, contre le mur nord
			_compo(m, "bivouac", C_BIVOUAC, -14.3, -55.4, 0.0, y, Vector2(0.5, 0))
	if PropsQuaternius.v5:
		_compos_v5(m)

# ------------------------------------------------------------------ props/crypte_v5 : compositions de donjon (Medieval / Modular Dungeon)
## Mêmes règles que les compositions v2/v3 (_compo : refus si un item au sol touche une voie de porte, une réserve, une ronde, une emprise
## ou sort de la salle) ; ancre cherchée AUTOMATIQUEMENT le long des murs (_compo_mur). Coffres de décor fermés (pas de butin : les coffres
## à butin restent ceux de la table des salles), urnes CASSABLES (même logique que toutes les urnes de la crypte), os, vases, colonne brisée.
const C5_DEPOT := [["pq_coffre_ferme", 0.0, 0.3, 0.0, 0.0, true, 1.3], ["q_vase_4", 0.9, 0.32, 0.0, 0.0, false, 0.85, "urne"],
	["q_vase_2", -0.9, 0.34, 15.0, 0.0, false, 0.9], ["q_os_tas_2", 0.25, 0.95, 30.0, 0.0, false, 1.2], ["pq_bougie_d", -0.22, 0.3, 0.0, 0.515, false]]
const C5_OSSEMENTS := [["q_os_tas", 0.0, 0.35, 0.0, 0.0, false, 1.3], ["q_vase_4", 0.7, 0.3, 0.0, 0.0, false, 0.8, "urne"],
	["q_urne_brisee", -0.75, 0.5, 25.0, 0.0, false, 0.9], ["q_os_tas_2", 0.35, 0.95, -40.0, 0.0, false, 1.1]]
const C5_TRESOR := [["pq_coffre_or", 0.0, 0.36, 90.0, 0.0, true, 1.0], ["q_tas_pieces_2", -0.55, 0.3, 20.0, 0.0, false, 1.3],
	["pq_bourse", 0.5, 0.3, 40.0, 0.0, false]]
const C5_RUINE := [["q_colonne_brisee", 0.0, 0.62, 90.0, 0.0, true, 1.0], ["q_colonne_brisee_2", -1.15, 0.5, 20.0, 0.0, true, 0.75],
	["q_roc_3", 0.9, 0.35, 40.0, 0.0, false, 0.9], ["q_brique_2", 0.75, 1.0, 70.0, 0.0, false, 1.0], ["q_brique_4", -0.5, 1.15, 10.0, 0.0, false, 1.0]]
## props/realisme_v5 : dépôt funéraire moins « vitrine » (le v5 était symétrique : vase, coffre droit, vase) : coffre de biais, le vase de
## gauche renversé et brisé, os glissés au pied  ; emprise du dépôt v5 (urne brisée à la place du vase de gauche, rentrée de 15 cm : plus large, elle sortait de la salle).
const C5_DEPOT_R := [["pq_coffre_ferme", 0.06, 0.3, 6.0, 0.0, true, 1.3], ["q_vase_4", 0.9, 0.32, -12.0, 0.0, false, 0.85, "urne"],
	["q_urne_brisee", -0.74, 0.5, 30.0, 0.0, false, 0.8], ["q_os_tas_2", 0.3, 0.95, 52.0, 0.0, false, 1.2],
	["pq_bougie_d", -0.12, 0.28, 0.0, 0.515, false]]
static var compos_v5 := 0

func _compos_v5(m: Dictionary) -> void:
	match String(m["id"]):
		"ossuaire":
			_compo_mur(m, "v5_ossements", C5_OSSEMENTS)
			_compo_mur(m, "v5_depot", C5_DEPOT_R if PropsRealisme.actif else C5_DEPOT, ["S", "E", "O", "N"])
		"tombeau", "reliquaires", "lb2a":
			_compo_mur(m, "v5_depot", C5_DEPOT_R if PropsRealisme.actif else C5_DEPOT)
		"tresor":
			_compo_mur(m, "v5_tresor", C5_TRESOR)
		"arene":
			_compo_mur(m, "v5_ossements", C5_OSSEMENTS, ["S", "N", "E", "O"])
	# Rejetés sur planches (2026-11-19) : la colonne brisée C5_RUINE (arène, lb3 ; blocs gris illisibles) et les ossements de lb2 chassaient
	# la statue encapuchonnée, le candélabre et les gravats du semis v2 posés APRÈS (perte nette de décor validé).

## Essaie la composition contre chaque mur de `murs` (ancre à 0,75 m du plan du mur, au milieu puis à ±30 % de sa longueur, glissements
## de 0,9 m) ; un seul avertissement si tout est refusé.
func _compo_mur(m: Dictionary, nom: String, items: Array, murs: Array = ["N", "S", "O", "E"]) -> bool:
	var o: Vector2 = m["o"]
	var dim: Vector2 = m["dim"]
	var y := float(m.get("y", 0.0))
	for c: String in murs:
		for f: float in [0.0, 0.3, -0.3]:
			var ax := o.x
			var az := o.y
			var lac := 0.0
			var gl := Vector2(0.9, 0.0)
			match c:
				"N":
					az = o.y - dim.y * 0.5 + 0.75
					ax += f * dim.x
				"S":
					az = o.y + dim.y * 0.5 - 0.75
					ax += f * dim.x
					lac = PI
				"O":
					ax = o.x - dim.x * 0.5 + 0.75
					az += f * dim.y
					lac = PI * 0.5
					gl = Vector2(0.0, 0.9)
				_:
					ax = o.x + dim.x * 0.5 - 0.75
					az += f * dim.y
					lac = -PI * 0.5
					gl = Vector2(0.0, 0.9)
			if _compo(m, nom, items, ax, az, lac, y, gl, true):
				compos_v5 += 1
				return true
	compos_refusees.append(String(m["id"]) + ":" + nom)
	push_warning("composition v5 refusée (aucun mur libre) : %s / %s" % [m["id"], nom])
	return false
