class_name Meteo
extends Node
## Météo dynamique (chantier fx/meteo, 2026-12-01). Un SEUL nœud, enfant du monde, qui :
##  1. tient l'ÉTAT du ciel (clair, neige légère, neige forte, blizzard, averse, orage, brume) et le change tout seul, au hasard pondéré par le
##     CLIMAT de l'endroit où se tient l'hôte ; les paramètres (densité, vent, brume, assombrissement, éclairs) glissent vers la cible en ~14 s ;
##  2. l'habille PAR ZONE : `climat_en(x, z)` mélange les climats (vallée pluvieuse, plaine, forêt, montagne neigeuse) d'après l'altitude et les zones
##     déclarées (`declarer_zone`) ; la neige devient pluie quand l'air est tiède et inversement (fondu `conv`) ; tout ne vit qu'AUTOUR DU JOUEUR
##     (gouttes, impacts, bancs de brume suivent la caméra) : coût indépendant de la taille de la carte ;
##  3. pilote les effets : flocons (PixelFxNeige ou EnvMaison), pluie (PixelFxPluie), pluie sur l'eau (PixelFxEau.pluie), éclairs lointains
##     (PixelFxEclair + flash du ciel + tonnerre décalé, sans dégât), lumière / ciel / brume (cycle.tempete, fin_brume), vent (`vent` lu par monde.gd → FeuFixe → EnvMaison) ;
##  4. coupe tout à l'ABRI (sous terre, maison : cycle._sous_abri) ; fondu de 0,5 s ;
##  5. RÉSEAU : l'hôte choisit, `exporter()` / `importer()` voyagent dans le dictionnaire du monde vivant (reseau_monde_vivant.gd), chaque éclair est un
##     évènement « mv_eclair » (azimut MONDE + graine : même trait chez tous).
## Options : réglage Options > Affichage « Météo dynamique » (défaut : oui) ; `--sans-meteo` ; `--meteo=<etat>` impose un état (captures, tests : instantané
## avec `--meteo-net`), `--meteo=auto` laisse le hasard ; en mode outil (tests, captures) la météo n'est installée QUE par `--meteo=…`.

const ETATS := {
	"clair": {"fam": "", "p": 0.0, "vent": 0.06, "brume": 0.0, "sombre": 0.0, "ecl": 0.0, "bancs": 0.0},
	"neige_legere": {"fam": "neige", "p": 0.55, "vent": 0.22, "brume": 0.12, "sombre": 0.06, "ecl": 0.0, "bancs": 0.0},
	"neige_forte": {"fam": "neige", "p": 0.85, "vent": 0.55, "brume": 0.42, "sombre": 0.24, "ecl": 0.0, "bancs": 0.0},
	"blizzard": {"fam": "neige", "p": 1.0, "vent": 1.0, "brume": 1.0, "sombre": 0.42, "ecl": 0.0, "bancs": 0.0},
	"averse": {"fam": "pluie", "p": 0.65, "vent": 0.3, "brume": 0.32, "sombre": 0.52, "ecl": 0.0, "bancs": 0.25},
	"orage": {"fam": "pluie", "p": 1.0, "vent": 0.65, "brume": 0.45, "sombre": 0.78, "ecl": 1.0, "bancs": 0.2},
	"brume": {"fam": "", "p": 0.0, "vent": 0.06, "brume": 0.78, "sombre": 0.12, "ecl": 0.0, "bancs": 1.0},
}
const ORDRE := ["clair", "neige_legere", "neige_forte", "blizzard", "averse", "orage", "brume"]
## « intensité » d'un état (sert à éviter de passer du clair au blizzard d'un coup : poids ×0,3 si l'écart dépasse 0,7).
const INTENSITE := {"clair": 0.0, "brume": 0.25, "neige_legere": 0.3, "averse": 0.5, "neige_forte": 0.6, "orage": 0.85, "blizzard": 1.0}

## Climats. froid : sous 0,2-0,45 la NEIGE tombe en PLUIE (vallée, forêt basse) ; au-dessus de 0,8-0,95 la PLUIE tombe en NEIGE (hautes montagnes) ; entre les deux chaque famille reste elle-même ; *_k : multiplicateurs locaux ; poids : tirage du prochain état.
const CLIMATS := {
	"vallee": {"froid": 0.12, "precip_k": 1.0, "vent_k": 0.8, "brume_k": 1.3,
		"poids": {"clair": 3.0, "neige_legere": 0.8, "neige_forte": 0.2, "blizzard": 0.0, "averse": 3.0, "orage": 1.2, "brume": 2.2}},
	"foret": {"froid": 0.38, "precip_k": 1.0, "vent_k": 0.7, "brume_k": 1.2,
		"poids": {"clair": 2.0, "neige_legere": 1.6, "neige_forte": 0.8, "blizzard": 0.2, "averse": 2.0, "orage": 0.6, "brume": 2.6}},
	"plaine": {"froid": 0.62, "precip_k": 1.0, "vent_k": 1.0, "brume_k": 1.0,
		"poids": {"clair": 3.0, "neige_legere": 2.4, "neige_forte": 1.3, "blizzard": 0.5, "averse": 1.0, "orage": 0.5, "brume": 1.0}},
	"montagne": {"froid": 1.0, "precip_k": 1.1, "vent_k": 1.35, "brume_k": 0.9,
		"poids": {"clair": 2.0, "neige_legere": 2.0, "neige_forte": 2.4, "blizzard": 2.4, "averse": 0.0, "orage": 0.3, "brume": 0.8}},
}
## Altitudes (m) de la carte actuelle (240 m de côté, relief de -6,6 à 31 m, médiane 13,6 ; village à 0, lac à -3,9) : sous H_VALLEE → vallée (le lac), au-dessus de H_MONTAGNE → montagne (~30 %).
## À recaler avec la carte agrandie, ou à remplacer par des `declarer_zone` (priment sur l'altitude).
const H_VALLEE := -1.5
const H_MONTAGNE := 19.0

const DUREE_TRANSITION := 14.0          # s pour parcourir 0 → 1
const DUREE_ETAT := Vector2(90.0, 230.0)
const PERIODE_ABRI := 0.25
const FLASH_CIEL := Color(0.70, 0.78, 1.0)

signal etat_change(etat: String)

var monde: Node
var cycle: Node
var joueur: Node3D
var hauteur: Callable                   # (x, z) -> y
var dynamique := true                   # changements automatiques
var etat := "neige_legere"
var etat_cible := "neige_legere"
var t_etat := 0.0
var duree_etat := 120.0
var cur := {"neige": 0.0, "pluie": 0.0, "vent": 0.0, "brume": 0.0, "sombre": 0.0, "ecl": 0.0, "bancs": 0.0}
var climat := {}                         # climat mélangé au joueur (lissé)
var zones: Array = []                    # [{centre: Vector2, rayon: float, climat: String}]
var abri_k := 0.0
var rng := RandomNumberGenerator.new()
var instantane := false                  # --meteo-net : la cible est atteinte tout de suite
# sorties lues par monde.gd / tests
var vent := 0.0                          # 0..1 : vent de la météo (monde.gd l'applique à FeuFixe)
var neige_amt := 0.0
var pluie_amt := 0.0
var brume_amt := 0.0
var flash := 0.0
var eclairs := 0                         # compteur (tests)
var tonnerres := 0                       # compteur (tests)
var pluie_fx: PixelFxPluie
var ruisseau_fx: PixelFxRuisseau   # impacts sur l'eau, gouttières, filets, flaques (fx/meteo_v2)
var _t_abri := 0.0
var _abri_cible := false
var _eclair_t := 8.0
var _tonnerre: Array = []                # [delai restant, puissance]
var _eclairs_vivants: Array = []
var _graine_eclair := 1
var _audio_pb: AudioStreamGeneratorPlayback
var _audio_gen: AudioStreamGenerator
var _brun := 0.0
var _brun2 := 0.0
var _gronde := 0.0                       # enveloppe du tonnerre en cours
var _gronde_t := 0.0
var t_acc := 1.0                         # accélérateur des fondus (captures : > 1)
var _env_maison: Node

# ------------------------------------------------------------------------------------------------ installation

## Installe la météo si les options le permettent ; null sinon (aucun nœud, coût nul).
static func installer(monde_: Node) -> Meteo:
	var args := OS.get_cmdline_user_args()
	var force := ""
	for a in args:
		if a.begins_with("--meteo="):
			force = a.substr(8)
	if "--sans-meteo" in args:
		return null
	if force == "" and (Jeu.mode_outil() or not bool(Jeu.option("affichage", "meteo_dynamique"))):
		return null
	var m := Meteo.new()
	m.name = "Meteo"
	m.monde = monde_
	m.process_priority = 50   # APRÈS le cycle (0) : on retouche l'éclairage de l'image
	if force != "" and force != "auto":
		m.dynamique = false
		m.etat = force if ETATS.has(force) else "clair"
		m.etat_cible = m.etat
		m.instantane = "--meteo-net" in args
	elif force == "auto":
		m.etat = "neige_legere"
	monde_.add_child(m)
	return m

func _ready() -> void:
	cycle = monde.get("cycle") if monde != null else null
	joueur = monde.get("joueur") if monde != null else null
	if monde != null and monde.has_method("hauteur"):
		hauteur = Callable(monde, "hauteur")
	rng.randomize()
	_graine_eclair = rng.randi()
	climat = _climat_pur("plaine")
	if cur["neige"] == 0.0 and cur["pluie"] == 0.0:
		_sauter_a_la_cible()
	duree_etat = rng.randf_range(DUREE_ETAT.x, DUREE_ETAT.y)
	# effets
	var eau_libre := func(x: float, z: float) -> bool:
		var inst := PixelFxEau.instance
		return inst != null and is_instance_valid(inst) and inst.surface.is_valid() and not is_nan(float(inst.surface.call(x, z)))
	pluie_fx = PixelFxPluie.creer(monde, hauteur, eau_libre)
	var niveau_eau := func(x: float, z: float) -> float:
		var inst := PixelFxEau.instance
		return float(inst.surface.call(x, z)) if inst != null and is_instance_valid(inst) and inst.surface.is_valid() else NAN
	ruisseau_fx = PixelFxRuisseau.creer(monde, hauteur, niveau_eau)
	PixelFx.prechauffer(["foudre_ciel", "eau_pas"])   # planches lues au chargement : le premier éclair ne lit pas de JSON
	_audio()
	var r := _reseau()
	if r != null:
		r.abonner("mv_eclair", _sur_eclair)

func _exit_tree() -> void:
	var r := _reseau()
	if r != null:
		r.desabonner("mv_eclair", _sur_eclair)

func _reseau() -> Node:
	var arbre := Engine.get_main_loop() as SceneTree
	return arbre.root.get_node_or_null("Reseau") if arbre != null and arbre.root != null else null

var invite_force := false                # tests : se comporter en invité sans réseau réel

func est_hote() -> bool:
	if invite_force:
		return false
	var r := _reseau()
	return r == null or not r.est_en_ligne() or r.est_hote()

# ------------------------------------------------------------------------------------------------ climats et zones

static func _climat_pur(nom: String) -> Dictionary:
	return (CLIMATS[nom] as Dictionary).duplicate(true)

## Déclare une zone de la carte (centre XZ, rayon en m, nom d'un climat) ; le bord est un fondu de 25 % du rayon. Les zones déclarées priment sur l'altitude.
func declarer_zone(centre: Vector2, rayon: float, nom_climat: String) -> void:
	if CLIMATS.has(nom_climat):
		zones.append({"centre": centre, "rayon": rayon, "climat": nom_climat})

## Climat (mélange pondéré) au point (x, z) : zones déclarées d'abord, le reste d'après l'altitude.
func climat_en(x: float, z: float) -> Dictionary:
	var poids := {}
	var reste := 1.0
	for zn: Dictionary in zones:
		var d := Vector2(x, z).distance_to(zn["centre"])
		var r: float = zn["rayon"]
		var w := (1.0 - smoothstep(r * 0.75, r, d)) * reste
		if w > 0.0:
			poids[zn["climat"]] = float(poids.get(zn["climat"], 0.0)) + w
			reste -= w
	if reste > 0.001:
		var h := float(hauteur.call(x, z)) if hauteur.is_valid() else (H_VALLEE + H_MONTAGNE) * 0.5
		var wm := smoothstep(H_MONTAGNE - 2.5, H_MONTAGNE + 2.5, h)
		var wv := 1.0 - smoothstep(H_VALLEE - 1.0, H_VALLEE + 2.0, h)
		var wp := maxf(1.0 - wm - wv, 0.0)
		for pair in [["montagne", wm], ["vallee", wv], ["plaine", wp]]:
			poids[pair[0]] = float(poids.get(pair[0], 0.0)) + reste * float(pair[1])
	return _melange(poids)

func _melange(poids: Dictionary) -> Dictionary:
	var tot := 0.0
	for k: String in poids:
		tot += float(poids[k])
	if tot <= 0.0:
		return _climat_pur("plaine")
	var res := {"froid": 0.0, "precip_k": 0.0, "vent_k": 0.0, "brume_k": 0.0, "poids": {}}
	for k: String in poids:
		var w: float = float(poids[k]) / tot
		var c: Dictionary = CLIMATS[k]
		for cle in ["froid", "precip_k", "vent_k", "brume_k"]:
			res[cle] += w * float(c[cle])
		for e: String in c["poids"]:
			res["poids"][e] = float(res["poids"].get(e, 0.0)) + w * float(c["poids"][e])
	return res

func _lisser_climat(cible: Dictionary, k: float) -> void:
	for cle in ["froid", "precip_k", "vent_k", "brume_k"]:
		climat[cle] = lerpf(float(climat.get(cle, cible[cle])), float(cible[cle]), k)
	if not climat.has("poids"):
		climat["poids"] = {}
	for e: String in cible["poids"]:
		climat["poids"][e] = lerpf(float(climat["poids"].get(e, cible["poids"][e])), float(cible["poids"][e]), k)

# ------------------------------------------------------------------------------------------------ états

## Fixe l'état (capture, test, hôte). `net` : sans fondu.
func forcer(nom: String, net := false) -> void:
	if not ETATS.has(nom):
		return
	etat_cible = nom
	etat = nom
	t_etat = 0.0
	etat_change.emit(nom)
	if net:
		_sauter_a_la_cible()
		vider_particules()
		if ruisseau_fx != null:
			ruisseau_fx.tremper(clampf(float(_cible()["pluie"]) * 1.25, 0.0, 1.0))

## Repart d'un ciel vide (changement d'état SANS fondu : captures, tests) : les flocons et gouttes déjà en l'air disparaissent.
func vider_particules() -> void:
	var neige: GPUParticles3D = monde.get("neige") if monde != null else null
	if neige != null and is_instance_valid(neige):
		neige.restart()
	if _env_maison != null and is_instance_valid(_env_maison) and _env_maison.get("flocons") != null:
		(_env_maison.get("flocons") as GPUParticles3D).restart()
	if pluie_fx != null and pluie_fx.gouttes != null:
		pluie_fx.gouttes.restart()

func _sauter_a_la_cible() -> void:
	var c := _cible()
	for k: String in c:
		cur[k] = c[k]

## Cible des paramètres bruts de l'état courant (avant le climat) : neige/pluie = intensité de la famille de l'état.
func _cible() -> Dictionary:
	var e: Dictionary = ETATS[etat_cible]
	return {"neige": float(e["p"]) if e["fam"] == "neige" else 0.0, "pluie": float(e["p"]) if e["fam"] == "pluie" else 0.0,
		"vent": float(e["vent"]), "brume": float(e["brume"]), "sombre": float(e["sombre"]), "ecl": float(e["ecl"]), "bancs": float(e["bancs"])}

## Prochain état : tirage pondéré par le climat de l'hôte ; l'état en cours est exclu, les sauts trop brusques sont découragés.
func tirer_etat() -> String:
	var poids: Dictionary = climat.get("poids", {})
	var total := 0.0
	var w := {}
	for e: String in ORDRE:
		if e == etat_cible:
			continue
		var p := float(poids.get(e, 1.0))
		if absf(float(INTENSITE[e]) - float(INTENSITE[etat_cible])) > 0.7:
			p *= 0.3
		w[e] = p
		total += p
	if total <= 0.0:
		return "clair"
	var r := rng.randf() * total
	for e: String in w:
		r -= float(w[e])
		if r <= 0.0:
			return e
	return "clair"

# ------------------------------------------------------------------------------------------------ réseau

## Instantané pour le dictionnaire du monde vivant (reseau_monde_vivant.gd) : l'état et le temps écoulé.
func exporter() -> Dictionary:
	return {"e": etat_cible, "t": snappedf(t_etat, 0.1)}

func importer(d: Dictionary) -> void:
	if d.is_empty() or est_hote() or not d.has("e"):
		return
	var e := String(d["e"])
	if ETATS.has(e) and e != etat_cible:
		etat_cible = e
		etat = e
		etat_change.emit(e)
	t_etat = float(d.get("t", t_etat))

func _sur_eclair(_expediteur: int, _id: Variant, d: Variant) -> void:
	if d is Dictionary and not est_hote():
		lancer_eclair(float(d["a"]), float(d["d"]), int(d["g"]))

# ------------------------------------------------------------------------------------------------ boucle

func _process(dt: float) -> void:
	if cycle == null or joueur == null or not is_instance_valid(joueur):
		return
	var sous_terre: bool = monde.get("_sous_terre_actif") == true
	# l'hôte tient l'horloge de l'état
	t_etat += dt
	if dynamique and est_hote() and t_etat >= duree_etat:
		duree_etat = rng.randf_range(DUREE_ETAT.x, DUREE_ETAT.y)
		var nv := tirer_etat()
		forcer(nv)   # les invités reçoivent l'état avec l'instantané du monde vivant (1 s)
	# climat au joueur (toutes les 0,5 s environ, lissé)
	_t_abri -= dt
	if _t_abri <= 0.0:
		_t_abri = PERIODE_ABRI
		_abri_cible = sous_terre or bool(cycle.call("_sous_abri"))
		var p := joueur.global_position
		_lisser_climat(climat_en(p.x, p.z), 0.35)
	abri_k = move_toward(abri_k, 1.0 if _abri_cible else 0.0, dt * 2.0)
	# glissement des paramètres vers la cible
	var c := _cible()
	var pas := 1.0 if instantane else dt * t_acc / DUREE_TRANSITION
	for k: String in cur:
		cur[k] = move_toward(float(cur[k]), float(c[k]), pas)
	# manifestation locale : famille + climat
	var froid := float(climat.get("froid", 0.55))
	var conv := smoothstep(0.2, 0.45, froid)     # part de la neige qui reste neige (sinon : pluie)
	var conv_p := smoothstep(0.8, 0.95, froid)   # part de la pluie qui devient neige (très haut)
	var pk := float(climat.get("precip_k", 1.0))
	var n_brut := float(cur["neige"])
	var p_brut := float(cur["pluie"])
	var libre := 1.0 - abri_k
	neige_amt = clampf((n_brut * conv + p_brut * conv_p * 0.8) * pk, 0.0, 1.0) * libre
	pluie_amt = clampf((p_brut * (1.0 - conv_p) + n_brut * (1.0 - conv) * 0.85) * pk, 0.0, 1.0) * libre
	vent = clampf(float(cur["vent"]) * float(climat.get("vent_k", 1.0)), 0.0, 1.0)
	brume_amt = clampf(float(cur["brume"]) * float(climat.get("brume_k", 1.0)), 0.0, 1.0)
	var bancs := float(cur["bancs"]) * float(climat.get("brume_k", 1.0)) * libre
	_eclairs(dt, float(cur["ecl"]) * libre if not sous_terre else 0.0)
	_effets(dt, sous_terre, bancs)
	_lumiere(sous_terre)
	_son(sous_terre)

# ------------------------------------------------------------------------------------------------ effets

func _effets(_dt: float, sous_terre: bool, bancs: float) -> void:
	var cam: Camera3D = joueur.get("camera") if joueur.get("camera") != null else null
	var avant := Vector3(0, 0, -1)
	if cam != null:
		avant = -cam.global_transform.basis.z
		avant.y = 0.0
		avant = avant.normalized() if avant.length() > 0.01 else Vector3(0, 0, -1)
	var jour := smoothstep(7.5, 10.0, float(cycle.get("heure"))) * (1.0 - smoothstep(16.5, 18.5, float(cycle.get("heure"))))
	var vent_v := Vector3(0.82, 0.0, 0.36) * vent
	# flocons : EnvMaison (vent visible) s'il est là, sinon PixelFxNeige / neige du jeu
	var neige: GPUParticles3D = monde.get("neige")
	if _env_maison == null or not is_instance_valid(_env_maison):
		_env_maison = monde.get_node_or_null("EnvMaison")
	var dense := 0.0 if sous_terre else neige_amt
	if _env_maison != null and _env_maison.get("flocons") != null:
		_env_maison.set("densite_meteo", dense)
	elif neige != null:
		if neige.has_meta("pixelfx_neige"):
			PixelFxNeige.regler(neige, dense, clampf(vent * 1.15 * smoothstep(0.1, 0.9, neige_amt + 0.2), 0.0, 1.0))
		else:
			neige.emitting = dense > 0.01
			neige.amount_ratio = clampf(dense, 0.02, 1.0)
	# pluie et brume basse
	var cl := float(cycle.call("clarte"))
	var teinte := Color(0.30, 0.38, 0.52).lerp(Color(0.78, 0.85, 0.94), cl)   # un peu plus claire que la brume : un banc se lit sur la neige, de jour comme de nuit
	if pluie_fx != null:
		pluie_fx.regler(0.0 if sous_terre else pluie_amt, 0.0 if sous_terre else bancs, vent_v, teinte, jour)
		pluie_fx.visible = not sous_terre
		pluie_fx.centrer(joueur.global_position, avant)
	if ruisseau_fx != null:
		ruisseau_fx.regler(0.0 if sous_terre else pluie_amt, jour, cam.global_position if cam != null else joueur.global_position, avant)
		ruisseau_fx.visible = not sous_terre
	# pluie sur l'eau : averse = anneaux épars ; neige forte / blizzard : quelques-uns, rares
	PixelFxEau.pluie(pluie_amt + 0.16 * smoothstep(0.55, 1.0, neige_amt))

func _lumiere(sous_terre: bool) -> void:
	if sous_terre:
		return
	if cycle.process_mode == Node.PROCESS_MODE_DISABLED:
		cycle.call("_process", 0.0)   # capture : le cycle est figé, on le rejoue pour repartir de la lumière de base
	cycle.set("tempete", clampf(brume_amt, 0.0, 1.0))
	var s := clampf(float(cur["sombre"]) * (1.0 - 0.5 * abri_k), 0.0, 1.0)
	var env: Environment = cycle.get("env")
	var lum: DirectionalLight3D = cycle.get("lumiere")
	var gris_k := clampf(s * 2.0 + brume_amt * 0.25, 0.0, 0.92)
	var clarte := float(cycle.call("clarte"))
	var gris := Color(0.28, 0.32, 0.40).lerp(Color(0.36, 0.41, 0.50), clarte)
	var haut := Color(0.10, 0.12, 0.18).lerp(Color(0.30, 0.35, 0.45), clarte)
	var ciel: ShaderMaterial = cycle.get("ciel")
	if env != null:
		env.ambient_light_energy *= (1.0 - 0.45 * s)
		env.tonemap_exposure *= (1.0 - 0.3 * s)
		env.fog_light_color = env.fog_light_color.lerp(gris, gris_k * 0.9)
		env.ambient_light_energy += 0.9 * flash
		env.fog_light_color = env.fog_light_color.lerp(FLASH_CIEL, flash * 0.5)
	if lum != null:
		lum.light_energy *= (1.0 - 0.92 * s)
		lum.light_energy += 0.6 * flash
	if ciel != null:
		var hor: Color = ciel.get_shader_parameter("horizon_courant")
		var hch: Color = ciel.get_shader_parameter("horizon_chaud")
		var hau: Color = ciel.get_shader_parameter("haut_courant")
		ciel.set_shader_parameter("horizon_courant", hor.lerp(gris, gris_k).lerp(FLASH_CIEL, flash * 0.65))
		ciel.set_shader_parameter("horizon_chaud", hch.lerp(gris, gris_k).lerp(FLASH_CIEL, flash * 0.65))
		ciel.set_shader_parameter("haut_courant", hau.lerp(haut, gris_k).lerp(Color(0.34, 0.40, 0.62), flash * 0.7))
		ciel.set_shader_parameter("jour", float(ciel.get_shader_parameter("jour")) * (1.0 - 0.85 * s))   # nuages plus sombres
		ciel.set_shader_parameter("aurore_force", lerpf(1.0, 0.0, clampf(s * 3.0 + brume_amt * 0.5, 0.0, 1.0)))
	var post = monde.get("post")
	if post != null:
		post.set_shader_parameter("etal_sat", float(post.get_shader_parameter("etal_sat")) * (1.0 - 0.28 * s))

# ------------------------------------------------------------------------------------------------ éclairs

func _eclairs(dt: float, force: float) -> void:
	_eclairs_vivants = _eclairs_vivants.filter(func(e: Variant) -> bool: return is_instance_valid(e))
	var f := 0.0
	for e: PixelFxEclair in _eclairs_vivants:
		f = maxf(f, e.flash)
	flash = f
	for t in _tonnerre.duplicate():
		t[0] -= dt
		if t[0] <= 0.0:
			_tonnerre.erase(t)
			_gronde = float(t[1])
			_gronde_t = 0.0
			tonnerres += 1
	if force < 0.5 or not est_hote():
		return
	_eclair_t -= dt
	if _eclair_t > 0.0:
		return
	_eclair_t = rng.randf_range(4.0, 12.0) / maxf(force, 0.5)
	# direction MONDE : devant le joueur dans 70 % des cas (on le voit), sinon sur les côtés
	var cam: Camera3D = joueur.get("camera")
	var base := 0.0
	if cam != null:
		var av := -cam.global_transform.basis.z
		base = atan2(av.x, -av.z)
	var az := base + (rng.randf_range(-0.7, 0.7) if rng.randf() < 0.7 else rng.randf_range(-PI, PI))
	var dist := rng.randf_range(24.0, 42.0) if rng.randf() < 0.22 else rng.randf_range(58.0, 84.0)   # fx/meteo_v2 : 1 éclair sur 5 tombe PROCHE (flash plus fort, tonnerre plus vite)
	_graine_eclair = rng.randi()
	var r := _reseau()
	if r != null and r.est_en_ligne():
		r.envoyer_evenement("mv_eclair", 0, {"a": az, "d": dist, "g": _graine_eclair})
	lancer_eclair(az, dist, _graine_eclair)

## Un éclair loin (aucun dégât) + son tonnerre décalé : délai = 1 s + distance ressentie (la distance de dessin est trompeuse : 70 m ressentis 300-1500 m).
func lancer_eclair(azimut: float, dist: float, graine: int) -> void:
	if joueur == null or not is_instance_valid(joueur):
		return
	var cam: Camera3D = joueur.get("camera")
	var pos := cam.global_position if cam != null else joueur.global_position
	var e := PixelFxEclair.lancer(monde, pos, azimut, dist, graine, pos)
	_eclairs_vivants.append(e)
	eclairs += 1
	var r2 := RandomNumberGenerator.new()
	r2.seed = graine
	var ressentie := r2.randf_range(0.3, 1.5) * (dist / 70.0)   # km
	_tonnerre.append([1.0 + ressentie * 2.6, clampf(1.2 - ressentie * 0.45, 0.35, 1.0)])

# ------------------------------------------------------------------------------------------------ son : pluie (bruit filtré) et tonnerre (grondement)

## Voir monde.gd (_audio) : le générateur n'est JAMAIS libéré avant la fin du processus (reference()), sinon plantage natif à la fermeture.
func _audio() -> void:
	var p := AudioStreamPlayer.new()
	_audio_gen = AudioStreamGenerator.new()
	_audio_gen.mix_rate = 22050
	_audio_gen.buffer_length = 0.25
	_audio_gen.reference()
	p.stream = _audio_gen
	p.volume_db = -12.0
	add_child(p)
	p.play()
	_audio_pb = p.get_stream_playback()

func _son(sous_terre: bool) -> void:
	if _audio_pb == null:
		return
	var n := _audio_pb.get_frames_available()
	if n <= 0:
		return
	var pluie_v := pluie_amt * (0.0 if sous_terre else 1.0)
	var sourd := 1.0 - 0.55 * abri_k   # à l'abri, la pluie est étouffée
	var buf := PackedVector2Array()
	buf.resize(n)
	if pluie_v < 0.005 and _gronde <= 0.0:
		_audio_pb.push_buffer(buf)   # silence
		return
	var brun := _brun
	var brun2 := _brun2
	var g := _gronde
	var gt := _gronde_t
	for i in n:
		var blanc := randf() * 2.0 - 1.0
		# pluie : bruit blanc adouci (passe-haut léger), crépitements aléatoires
		brun = brun * 0.55 + blanc * 0.45
		var s := (blanc - brun) * 0.5 * pluie_v * sourd * 0.55
		# tonnerre : bruit brun très filtré, attaque brève puis longue décroissance qui roule
		if g > 0.0:
			gt += 1.0 / 22050.0
			var env := minf(gt / 0.08, 1.0) * exp(-gt * 0.9) * (0.75 + 0.25 * sin(gt * 9.0))
			brun2 = brun2 * 0.985 + blanc * 0.015
			s += brun2 * 14.0 * env * g * (1.0 - 0.4 * abri_k)
			if gt > 5.0:
				g = 0.0
		buf[i] = Vector2(s, s)
	_brun = brun
	_brun2 = brun2
	_gronde = g
	_gronde_t = gt
	_audio_pb.push_buffer(buf)
