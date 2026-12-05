extends Node3D
## Test visuel : forêt nordique de nuit (brouillard, neige, aurore, rendu PS1).
## Tout est généré par code pour l'instant ; les vrais modèles viendront de Blender.
##
## Capture d'écran sans jouer (pour les tests) :
##   godot --path . -- --capture=C:/chemin/image.png [--pose=x,z,lacet,tangage] [--sans-ps1]
##   [--heure=12] [--sans-particules] [--paisible] [--biome=ancien|nouveau]
##   LOT : godot --path . --disable-vsync -- --captures=poses.txt --sortie=dossier [--paisible --sans-particules --sans-mains --attente=200]
##   (plusieurs vues en un lancement ; format du fichier : voir _lot_captures plus bas ; sauvegarde de test : voir fichier_sauvegarde)

# Étendue, grille et lieux : source unique EtendueMonde (scripts/etendue_monde.gd, étape 1 de l'agrandissement). Les noms restent
# ici pour les lectures existantes (monde.TAILLE, monde.CERCLE…) ; valeurs inchangées.
const TAILLE := EtendueMonde.TAILLE      # côté du terrain (m)
const CASES := EtendueMonde.CASES        # cases par côté
const MORCEAU := EtendueMonde.MORCEAU    # cases par morceau de terrain (4x4 morceaux)
const RAYON_CLAIRIERE := 9.0
const CERCLE := EtendueMonde.CERCLE      # cercle de pierres runiques
const VILLAGE := EtendueMonde.VILLAGE    # Skarnholt

const CIEL := preload("res://shaders/ciel_nuit.gdshader")
const POST := preload("res://shaders/ps1_post.gdshader")
const JOUEUR := preload("res://scripts/joueur.gd")
const DRAUGR := preload("res://scripts/draugr.gd")
const HUD := preload("res://scripts/hud.gd")
const VILLAGE_SCRIPT := preload("res://scripts/village.gd")
const CYCLE := preload("res://scripts/cycle.gd")
const VILLAGEOIS := preload("res://scripts/villageois.gd")
const DIALOGUE := preload("res://scripts/dialogue.gd")
const QUETES := preload("res://scripts/quetes.gd")
const TERTRE := preload("res://scripts/tertre.gd")
const GROTTE_ACCES := preload("res://scripts/grotte_acces.gd")
const DRAGON := preload("res://scripts/dragon.gd")
const MONDE_LEGER := preload("res://scripts/monde_leger.gd")   # lot L : --monde=leger (tests) ; sans argument, tout est bâti
const TUMULUS := EtendueMonde.TUMULUS  # façade du tertre, au nord du cercle

var bruit := FastNoiseLite.new()
var bruit_detail := FastNoiseLite.new()
var bruit_densite := FastNoiseLite.new()
var rng := RandomNumberGenerator.new()
var h_centre := 0.0
var h_cercle := 0.0
var h_tumulus := 0.0  # hauteur au pied de la façade du tertre (lot C)
const TUMULUS_DISQUE := EtendueMonde.TUMULUS_DISQUE  # centre du disque aplani derrière la façade
const CUVETTE := EtendueMonde.CUVETTE   # collines du pourtour (relief en cuvette, étape 3)
const CUVETTE_HAUTEUR := EtendueMonde.CUVETTE_HAUTEUR
var h_village := 0.0
var h_grotte := 0.0  # niveau de la terrasse devant la bouche de la grotte (relief d'avant l'aplanissement)
var grotte_acces: Node3D
var village: Node3D
var cycle: Node
var arriere_plan: Node3D  # montagnes/château lointains (ArrierePlan), masqués sous terre
var calque: CanvasLayer
var dialogue: Control
var quetes: Node
var aides: Aides
var narration: Narration
var vie: Vie            # lot vie_pnj : horloge du village (planning, fuite, répliques)
var crime: Crime        # crime et justice (témoins, primes, garde, crochetage) : scripts/crime.gd
var rangs: Rangs        # factions humaines jouables : réputation et rangs par faction (scripts/rangs.gd, data/factions_joueur.json)
var sommeil: Sommeil    # lot sommeil : lits (marqueurs « emplacement_lit »), dormir / attendre, PNJ au lit
var tertre: Node3D
var chemins: Chemins
var arbres: Array = []  # transforms de tous les arbres (pour Sol)
var mat_terrain: ShaderMaterial
## Hauteurs des nœuds du maillage du terrain ((CASES + 1)², rangée par rangée), calculées une fois par _terrain() : relues par
## DetailsSol.hauteur_maillage (dallages, abords, rues, mobilier, sous-bois…) au lieu de rappeler hauteur() (4 appels par point).
var hauteurs_maillage := PackedFloat64Array()
var dragon: CharacterBody3D = null
var dragon_vaincu := false
var _env: Environment
var _temoins_shaders: Array = []      # matériaux témoins gardés en vie : leurs shaders intégrés restent compilés (Piege.temoins_shaders)
var _ciel: ShaderMaterial

var tex_neige: ImageTexture
var tex_roche: ImageTexture
var tex_aiguilles: ImageTexture
var tex_ecorce: ImageTexture

var joueur: CharacterBody3D
var neige: GPUParticles3D
var meteo: Meteo   # null : météo coupée (option, mode outil sans --meteo) ; l'ancienne neige de `cycle.tempete` reste alors seule
var feu_lumiere: OmniLight3D
var feu_pixels: FeuFixe
var post: ShaderMaterial
var hud: Control
var sbire: CharacterBody3D
var depart_joueur := Vector3.ZERO
var draugrs := {}  # identifiant → draugr (ennemis présents ; une entrée libérée en sort, lot D)
## Étape 2 de l'agrandissement (P-1) : ensemble EXPLICITE des ennemis morts, par identifiant de DONNÉE (id → true). Écrit à la mort
## (signal `mort`, _sur_mort_ennemi), relu de la sauvegarde (importer_monde) ; jamais déduit de l'absence d'une instance : un ennemi
## VIVANT libéré (morceau déchargé, lieu rendu dormant) n'est pas mort. Remplace la règle « libéré = mort » du lot D (morts_purges).
## Sauvegardé sous « draugrs_morts » (même clé, mêmes identifiants : liste_morts). API : est_mort, marquer_mort, oublier_mort.
var ennemis_morts := {}
var _n_idents := 0      # numéro des identifiants d'ordre (« guerrier_12 », tests et outils seulement) : ne redescend jamais (voir _numero_ident)
var _minuterie_sauvegarde := 0.0
const SAUVEGARDE_REELLE := Sauvegardes.SAUVEGARDE_REELLE
## La vraie partie reste sur sauvegarde.json (emplacement 1) ; tout lancement avec arguments utilisateur (après « -- »),
## en --script ou sans fenêtre (tests, captures, --nouvelle…) lit et écrit sauvegarde_test_<dossier>.json :
## un fichier par copie du projet, pour que les tests de deux worktrees lancés en même temps ne s'écrasent pas.
## Emplacements (3 manuels + 1 automatique) : voir Sauvegardes.
static func fichier_test() -> String:
	return Sauvegardes.fichier_test()
## Fichier de la partie en cours (emplacement Sauvegardes.actif ; l'emplacement 1 par défaut).
static func fichier_sauvegarde() -> String:
	return Sauvegardes.fichier(Sauvegardes.actif)
var _t := 0.0

var _audio_vent: AudioStreamGeneratorPlayback
var _audio_feu: AudioStreamGeneratorPlayback
var _brun := 0.0
var _brun2 := 0.0
var _crepite := 0.0
var _t_audio := 0.0

func _ready() -> void:
	Resilience.annoncer_chargement(true)   # invité déjà en ligne : l'hôte ne doit pas nous croire « muets » pendant la construction (~13 s, boucle bloquée)
	Chrono.demarre()
	DiagCharge.etape("Monde : _ready commence")
	PropsQuaternius.prechauffer_pq()      # matériaux des props texturés (pq_*) créés ici, pas dans les fils de construction
	Prechargement.lancer()
	Sons.precharger()                     # opti saccades : bruitages lus en tâche de fond (--sans-opti-sons : A/B)
	if Jeu.chargement_etale and not _arguments().has("sans-fonds"):
		GrotteAcces.prelancer()   # la grotte se bâtit en fil PENDANT la construction du monde (voir _terminer_fonds)
	# variante du biome, lue AVANT toute génération (--biome=… ou set_meta("biome", …))
	var biome: String = str(get_meta("biome")) if has_meta("biome") else str(_arguments().get("biome", "nouveau"))
	ZoneBiome.actif = (biome == "nouveau")
	rng.seed = 1234
	bruit.seed = 7
	bruit.frequency = 0.009
	bruit.fractal_octaves = 4
	bruit_detail.seed = 11
	bruit_detail.frequency = 0.06
	bruit_densite.seed = 3
	bruit_densite.frequency = 0.02
	h_centre = _hauteur_brute(0.0, 0.0)
	for k in 8:
		var a := TAU * k / 8.0
		h_village += _hauteur_brute(VILLAGE.x + cos(a) * 30.0, VILLAGE.z + sin(a) * 30.0) / 8.0
		h_cercle += _hauteur_brute(CERCLE.x + cos(a) * 16.0, CERCLE.z + sin(a) * 16.0) / 8.0
	h_grotte = _hauteur_ancienne(GrotteAcces.SITE.x - 1.0, GrotteAcces.SITE.y)
	chemins = Chemins.new(self)
	if ZoneBiome.actif:
		h_tumulus = _hauteur_sans_tumulus(TUMULUS.x, TUMULUS.z)
	_preparer_terrasses()   # passe D : après h_village / h_grotte / h_tumulus (les cibles en dépendent)

	tex_neige = Palette.pailleter(Palette.texture(64, Palette.NEIGE, 3, 1, 0.12, rng), 0.012)
	Palette.tex_neige = tex_neige
	tex_roche = Palette.texture(32, Palette.ROCHE, 4, 2, 0.45, rng)
	tex_aiguilles = Palette.texture(32, Palette.AIGUILLES, 8, 3, 0.7, rng)
	tex_ecorce = Palette.texture(32, Palette.ECORCE, 4, 4, 0.4, rng)
	_chrono("textures de base")
	await _souffle()

	_environnement()
	_lune()
	_chrono("  environnement+lune")
	await _souffle()
	if MONDE_LEGER.construit("arriere_plan") and not _arguments().has("sans-arriere-plan"):  # --sans-arriere-plan : mesures A/B de performance
		arriere_plan = ArrierePlan.creer(self)
		add_child(arriere_plan)
	_chrono("  arriere-plan")
	await _souffle()
	await _terrain()
	_chrono("terrain")
	await _souffle()
	if MONDE_LEGER.construit("foret"): arbres = await Vegetation.creer(self)
	_chrono("arbres (placement+modeles+MultiMesh)")
	await _souffle()
	if MONDE_LEGER.construit("foret"): await Rochers.creer(self)
	_chrono("  rochers")
	await _souffle()
	if MONDE_LEGER.construit("foret"): SousBois.creer(self)  # lot E : après les rochers (touffes collées aux pierres)
	_chrono("  sous-bois")
	await _souffle()
	if MONDE_LEGER.construit("foret"): await SolV2.creer(self)  # extérieurs v2 : touffes et rochers de la portion témoin
	_chrono("  sol v2 (touffes, rochers)")
	await _souffle()
	if MONDE_LEGER.construit("foret"): CercleRunique.creer(self)
	_chrono("rochers+sous-bois+cercle")
	await _souffle()
	if MONDE_LEGER.construit("foret"): Sol.appliquer(mat_terrain, self, arbres)   # lot L : la carte de sol (et sa signature de cache) dépend des arbres
	if MONDE_LEGER.construit("foret"): SolV2.appliquer(self)
	if _arguments().has("sol-debug"):
		mat_terrain.set_shader_parameter("sol_debug", int(_arguments()["sol-debug"]))
	_chrono("carte de sol")
	await _souffle()
	if MONDE_LEGER.construit("foret"): DetailsSol.creer(self)  # lot 3 : cailloux du sol (après la carte de sol)
	_chrono("details du sol")
	await _souffle()
	if MONDE_LEGER.construit("village") and not _arguments().has("sans-abords"): await AbordsVillage.creer(self)  # refonte : abords de l'entrée du village (avant le fil des intérieurs ; --sans-abords : A/B)
	_chrono("abords du village")
	await _souffle()
	if MONDE_LEGER.construit("village") and not _arguments().has("sans-rues"):  # C7a : pavés, escaliers, murs, champs, mobilier du village v2 (--sans-rues : A/B)
		RuesVillage.creer(self)
		_chrono("rues du village")
		await _souffle()
		MobilierVillage.creer(self)
		_chrono("mobilier du village")
		await _souffle()
	if MONDE_LEGER.construit("village"): await _village()
	_chrono("village (bati)")
	await _souffle()
	var eau_v: EauVillage = null   # lot L : absente en monde léger sans village (PixelFxEau.installer accepte null)
	if MONDE_LEGER.construit("village"): eau_v = await EauVillage.creer(self)  # C7c : rivière, pont, quai, moulin à eau, lac fermé (--sans-eau-village : rien n'est posé, A/B)
	PixelFxEau.installer(self, eau_v)   # PixelFX v2 (--pixelfx) : clapotis lointains et gerbes sur l'eau libre
	_chrono("eau du village")
	await _souffle()
	if MONDE_LEGER.construit("feu"): _feu_de_camp()
	await _souffle()
	_joueur()
	_chrono("joueur")
	await _souffle()
	_neige()
	await _souffle()
	_interface()
	_chrono("neige+interface")
	await _souffle()
	if MONDE_LEGER.construit("ennemis"): await _draugrs()
	_chrono("draugrs du cercle")
	if MONDE_LEGER.construit("faune"): await _betes()
	_chrono("betes")
	await _souffle()
	await _villageois()
	_chrono("villageois")
	await _souffle()
	if Chrono.actif:   # corps d'archétypes relus du cache disque (CachePersos) / bâtis puis rangés ; dernier corps non rangé et pourquoi
		print("CHRONO cache des corps : %d lus, %d à écrire en sortant%s" % [CachePersos.lus, CachePersos.en_attente(), (" ; refus : " + CachePersos.refus) if CachePersos.refus != "" else ""])
	_guerrier_pilote()
	_mage_pilote()
	_chasseresse_pilote()
	await _souffle()
	_gardien_pilote()
	_troll_pilote()
	_draugr_pilote()
	await _souffle()
	_persos_tous()
	await _souffle()
	if MONDE_LEGER.construit("tertre"): await _tertre()
	_chrono("tertre+crypte")
	await _souffle()
	if MONDE_LEGER.construit("grotte"): _grotte_acces()
	_chrono("entree de la grotte")
	await _souffle()
	_temoins_shaders = Piege.temoins_shaders()   # shaders des pièges compilés ici (pendant le chargement), pas à leur pose en pleine marche
	await _souffle()
	if MONDE_LEGER.construit("abords"): AbordsTumulus.creer(self)  # lot F : abords du tertre (après sa création)
	await _souffle()
	if MONDE_LEGER.construit("abords"): await Dallage.poser(self)  # C1b : sentiers en dalles hors zone témoin + dalles du village moins enneigées
	await _souffle()
	if MONDE_LEGER.construit("abords"): await AbordsProps.creer(self)  # props/maximum v3 : compositions des abords (mode pq seulement)
	await _souffle()
	if _arguments().has("res"):  # résolution interne : 640x360 par défaut (project.godot) ; --res=480x270 pour comparer
		var wh := String(_arguments()["res"]).split("x")
		get_window().content_scale_size = Vector2i(int(wh[0]), int(wh[1]))
		_ciel.set_shader_parameter("angle_pixel", deg_to_rad(72.0) / maxf(float(wh[1]), 1.0))  # nuages : finesse max du détail
	if not _arguments().has("capture"):
		_musique()
	ButinTables.reinitialiser()   # nouvelle partie : aucun contenant pillé (charger() relit l'état de la sauvegarde)
	Marchand.reinitialiser()      # lot L8 : stocks et bourses des marchands neufs, horloge à 0
	Stockage.reinitialiser()      # RPG : coffres sûrs vides
	ObjetsVivants.reinitialiser()  # objets de décor vivants : rien de pris ni de déplacé
	if not _arguments().has("capture") and not _arguments().has("nouvelle") and not _arguments().has("persos-tous") and not Jeu.nouvelle_partie:
		charger()   # pose partie_relue à la toute fin (même en cas de refus : les écritures restent alors bloquées)
	else:
		partie_relue = true   # partie neuve : rien à relire
	_test_butin()
	if not _arguments().has("capture"):
		_audio()
	await _souffle()
	_cacher_particules()
	_cacher_particules()
	_rendre_paisible()
	_capture()
	DiagCharge.etape("Monde : attente des travaux de fond (donjon, grotte, village, ennemis en fil)")
	await _terminer_fonds()        # chargement étalé : donjon, ennemis, grotte et préchauffages FINIS ici, derrière l'écran de chargement
	DiagCharge.etape("Monde : préchauffage du rendu (vues dans des SubViewport)")
	_prechauffer_rendu()
	await _attendre_prechauffes()
	if DisplayServer.get_name() != "headless" and not _arguments().has("sans-opti-runes"):
		SonsMagie._n()   # opti saccades : nœud des sons de magie (20 lecteurs 3D) créé au chargement, pas au 1er sort
	DiagCharge.etape("Monde : couche de neige")
	EffetsSol.preparer_couche(self)   # opti saccades : couche de neige (variante de shader, 36 tuiles) sous l'écran de chargement
	if inventaire_ui != null and not _arguments().has("sans-opti-menu"):
		DiagCharge.etape("Monde : menu du personnage (carte, livre)")
		inventaire_ui.preparer_ouverture()   # lot E5 : maquette de la carte et livre bâtis ici, pas à la 1re ouverture (M / Tab) en jeu
	if not _arguments().has("sans-opti-bouclier"):
		# lot E5 : textures dessinées du bouclier nordique (3 x 128 px au bruit, cache statique) et du sang séché, faites ici. Sans
		# cela, le 1er à s'en servir était le corps du compagnon de la crypte (CrypteDonjon._apres_chute, quand son ragdoll se
		# fige ~10 s après le chargement, même loin de la crypte) : une image de ~0,9-1,9 s en jeu. Mêmes matériaux, même cache.
		DiagCharge.etape("Monde : matériaux du bouclier et du sang séché")
		BouclierNordique.materiaux()
		CrypteDonjon.texture_sang_seche(0)
		CrypteDonjon.texture_sang_seche(1)
	# bugs/pnj_popin (2026-11-26) : aucun villageois ne doit rester « à naître » quand le joueur prend la main ; sinon il naissait en jeu
	# seulement HORS de la vue (_naissances_differees) : rue vide devant soi, puis tout le village présent après un demi-tour.
	while not _pnj_differes.is_empty():
		_naissance_au_chargement()
		await _souffle()
	Chrono.total()
	pret = true
	for texte in _avis_en_attente:   # LOT_S2 : avis du chargement (récupération, refus) montrés une fois l'écran de chargement levé
		hud.avis(texte)
	_avis_en_attente.clear()
	Resilience.annoncer_chargement(false)
	PiloteGraphique.monde_pret()   # lancement jugé réussi (repli après plantage : voir PiloteGraphique)
	if joueur != null and joueur.mains != null and joueur.mains.get("magie") != null and joueur.mains.magie.get("eq") != null:
		joueur.mains.magie.eq.precharger_modeles()   # opti saccades : modèles des armes équipables lus en fil (--sans-opti-armes : A/B)
	_brancher_rejoindre()   # lot 2a : instantané pour un invité qui rejoint en cours de partie
	ApportPersonnage.installer(self)   # lot 5b : l'invité apporte SON personnage à l'hôte (inerte hors ligne)
	_installer_avatars_coop()   # coop : les autres joueurs (avatars distants) ; JAMAIS branché avant le 2026-11-24 -> personne ne se voyait en jeu réel
	_installer_avatars_a_la_connexion()   # monde construit HORS LIGNE puis connecté (hôte qui ouvre sa partie, invité qui rejoint après coup)
	if not _arguments().has("capture"):
		_accueil()   # prologue (nouvelle partie), premier objectif, bulles d'aide ; sinon hud.demarrer() seul (lot L7)
	_aller_crypte()
	_aller_interieur()
	if _arguments().has("grotte") and not _arguments().has("capture"):
		_aller_grotte(_arguments()["grotte"])

## Accueil du joueur. Nouvelle partie (jamais en mode outil/test, sauf --prologue) : courte arrivée passable, puis le premier
## objectif (quête « bienvenue » : aller voir Gunnar, marqueur de la boussole), le cartouche des touches et les bulles d'aide.
## Partie chargée : comme avant (cartouche 60 s) ; les aides ne reviennent que si la sauvegarde les connaît.
func _accueil() -> void:
	var narre := not Jeu.mode_outil() or _arguments().has("prologue")
	aides.dialogue = dialogue
	aides.brancher(crime, rangs, cycle, sbire)   # vol vu / prime / rang de faction / nuit, et le draugr du premier combat guidé
	quetes.evenement.connect(_sur_evenement_histoire)
	if narre and (Jeu.nouvelle_partie or _arguments().has("prologue")) and not quetes.vus.has("prologue_vu"):
		hud.demarrer(false)
		narration.fini.connect(func() -> void:
			quetes.signaler("prologue_vu")
			hud.aide_t = hud.AIDE_DUREE
			aides.actif = true, CONNECT_ONE_SHOT)
		narration.lancer(quetes.texte("prologue_titre")[0], quetes.texte("prologue"))
		return
	hud.demarrer()
	aides.actif = narre or _arguments().has("aides")

## Fin de l'histoire du premier chapitre : une fois l'anneau rendu et Gunnar écoutée, court écran de fin avec le teaser du sud.
func _sur_evenement_histoire(evt: String) -> void:
	if evt != "fini:anneau_givre" or quetes.vus.has("epilogue_vu") or (Jeu.mode_outil() and not _arguments().has("prologue")):
		return
	quetes.vus["epilogue_vu"] = true
	while bool(joueur.en_dialogue):
		await get_tree().process_frame
	await get_tree().create_timer(0.8).timeout
	narration.lancer(quetes.texte("epilogue_titre")[0], quetes.texte("epilogue"), quetes.texte("epilogue_sous_titre")[0])

func _chrono(etape: String) -> void:
	Chrono.marque(etape)
	DiagCharge.etape("Chargement : " + etape.strip_edges())   # journal vidé à chaque étape (plantage : dernière étape atteinte)
	Jeu.etapes_chargement += 1
	Jeu.etape_chargement = etape

## Vrai à la fin de _ready (monde entièrement bâti) : l'écran de chargement de l'écran titre attend ce moment.
var pret := false
var _dernier_souffle := 0
## Audit lot S (E-01/B-01) : vrai quand la partie est entièrement relue (charger() allé jusqu'au bout) ou qu'il s'agit d'une
## partie neuve. Avant, la fermeture de la fenêtre pendant l'écran de chargement écrivait un monde NEUF sur l'emplacement actif.
var partie_relue := false
## Audit lot S (E-06/E-10/B-07) : raison pour laquelle plus rien ne doit être écrit dans cette session ("" = écriture permise) :
## sauvegarde refusée au chargement, chargement interrompu à mi-chemin, ou fichier d'une version plus récente (lecture seule).
var sauvegarde_bloquee := ""
## LOT_S2 (P1 n°5) : erreurs de script relevées pendant le dernier import de charger() (« fichier:ligne : message »), vide sinon.
var erreurs_chargement: Array = []
var _avis_en_attente: Array[String] = []

## Avis au joueur : tout de suite si le monde est prêt, sinon gardé jusqu'à la fin du chargement (il ne s'éteint pas derrière
## l'écran de chargement).
func _avis_joueur(texte: String) -> void:
	if pret and hud != null:
		hud.avis(texte)
	else:
		_avis_en_attente.append(texte)

## Relève les erreurs de SCRIPT du fil principal pendant l'import (LOT_S2 : une erreur dans un importeur imbriqué n'interrompt que
## cette fonction ; l'étape appelante renvoyait quand même vrai et l'état partiel était ensuite réécrit sur la bonne partie).
class _ErreursImport extends Logger:
	var erreurs: Array = []
	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == Logger.ERROR_TYPE_SCRIPT and OS.get_thread_caller_id() == OS.get_main_thread_id():
			erreurs.append("%s:%d : %s" % [file, line, rationale if rationale != "" else code])
	func _log_message(_message: String, _error: bool) -> void:
		pass
## Audit B-06 : ce monde est (ou a été) le MIROIR de la partie d'un hôte : jamais écrit dans un emplacement de partie solo.
var _monde_miroir := false
var _t_miroir := 0.0

## Chargement étalé (Jeu.chargement_etale, posé par l'écran de chargement de l'écran titre) : rend une image entre deux étapes de
## _ready (au plus toutes les 40 ms) pour que l'écran de chargement continue de s'animer. Sinon (tests, outils, captures) ne fait
## rien et _ready reste d'un seul bloc. Images normales de la boucle principale (PAS RenderingServer.force_draw : voir _prechauffer_rendu).
func _souffle() -> void:
	if not Jeu.chargement_etale or Time.get_ticks_msec() - _dernier_souffle < 40:
		return
	await get_tree().process_frame
	_dernier_souffle = Time.get_ticks_msec()

## Travaux de fond (saccades, 2026-11-10) : le donjon de la crypte, la grotte (extérieur, décor, intérieur), les modèles de leurs ennemis
## et les intérieurs du village sont bâtis par des fils d'exécution puis posés par tranches. Lancés après l'entrée du monde, ils
## ralentissaient TOUTES les images de moitié pendant ~15 s (mesuré : 20 à 40 images de 35-90 ms par fil, sans pic isolé : le processeur et
## l'iGPU partagent la même enveloppe de puissance). Pendant le chargement étalé on les mène donc à terme AVANT `pret` : l'arbre est en
## pause, ces nœuds passent en `PROCESS_MODE_ALWAYS` le temps de l'attente (leur propre _process fait la pose), puis reprennent leur mode.
## Sans chargement étalé (tests, outils, captures) rien ne change : ils continuent en fond comme avant.
const DELAI_FONDS_MAX_MS := 90000

func _terminer_fonds() -> void:
	if not Jeu.chargement_etale or _arguments().has("sans-fonds"):   # --sans-fonds : ancien comportement (A/B)
		return
	var t0 := Time.get_ticks_msec()
	var acteurs: Array = []
	for n in [village, tertre, grotte_acces]:
		if n != null and is_instance_valid(n):
			acteurs.append(n)
			(n as Node).process_mode = Node.PROCESS_MODE_ALWAYS
	if grotte_acces != null:
		grotte_acces.hater()
	var etat_prec := ""
	var vu_village := false
	var vu_donjon := false
	var vu_grotte := false
	while Time.get_ticks_msec() - t0 < DELAI_FONDS_MAX_MS:
		if Chrono.actif:
			var et := "village=%s donjon_fil=%s donjon_ennemis=%s donjon=%s grotte_ext=%s grotte_fil=%s grotte=%s" % [str(village.get("prets")), str(tertre._tache >= 0), str(tertre._tache_en >= 0), str(tertre._donjon_pret()),
				str(grotte_acces._tache_ext >= 0), str(grotte_acces._tache >= 0), str(grotte_acces.fonds_prets())]
			if et != etat_prec:
				etat_prec = et
				print("CHRONO fonds +%d ms : %s" % [Time.get_ticks_msec() - t0, et])
		var fini := true
		if village != null and village.get("prets") != true:
			fini = false
		elif not vu_village:
			vu_village = true
			_etape_fond("intérieurs du village")
		if tertre != null and not tertre._donjon_pret():
			fini = false
		elif not vu_donjon:
			vu_donjon = true
			_etape_fond("donjon de la crypte")
		if grotte_acces != null and not grotte_acces.fonds_prets():
			fini = false
		elif not vu_grotte:
			vu_grotte = true
			_etape_fond("grotte")
		if fini:
			break
		_vider_file_rendu(8000)
		if not _pnj_differes.is_empty():   # le fil principal attend les fils : il en profite pour faire naître un villageois
			_naissance_au_chargement()
		await get_tree().process_frame
	if Chrono.actif:
		print("CHRONO travaux de fond terminés après %d ms" % (Time.get_ticks_msec() - t0))
	for n in acteurs:
		if is_instance_valid(n):
			(n as Node).process_mode = Node.PROCESS_MODE_INHERIT
	# villageois à naissance différée (_naissances_differees : une toutes les 0,15 s hors de la vue, ~200 ms chacune sur le fil principal =
	# 4 gels visibles dans les 6 premières secondes de jeu) : nés ici, un par image, derrière l'écran de chargement
	while not _pnj_differes.is_empty():
		_naissance_au_chargement()
		await get_tree().process_frame
	_etape_fond("villageois")

func _naissance_au_chargement() -> void:
	var v: CharacterBody3D = _pnj_differes.pop_front()
	add_child(v)
	if vie != null:
		vie.ajouter(v)

## Avancement de l'écran de chargement pendant l'attente des travaux de fond (FONDS_ETAPES marques, voir EcranChargement.ETAPES_MONDE).
func _etape_fond(quoi: String) -> void:
	_chrono("travaux de fond : " + quoi)

## Les fils de construction font des appels au serveur de rendu qui ATTENDENT une réponse (surface_get_arrays, get_aabb…) ; ils ne sont
## servis que quand le fil principal vide la file de commandes, une fois par image : à 60 images par seconde, chaque appel coûte une
## image au fil. Pendant l'attente on vide donc la file en boucle (comme FilVerrou.attendre) : les fils vont à leur vitesse propre.
func _vider_file_rendu(duree_us: int) -> void:
	var t := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t < duree_us:
		RenderingServer.force_sync()
		OS.delay_usec(300)

## Préchauffages de rendu (PrechauffeRendu : une vue par image) menés à leur fin pendant le chargement étalé (sinon ~50 images plus
## lourdes pendant la 1re seconde de jeu). Ils tournent pendant la pause (ALWAYS) ; le monde est ensuite remis en mode normal.
func _attendre_prechauffes() -> void:
	if not Jeu.chargement_etale or _arguments().has("sans-fonds"):
		return
	var t0 := Time.get_ticks_msec()
	var liste := find_children("*", "PrechauffeRendu", true, false)
	for p in liste:
		(p as Node).process_mode = Node.PROCESS_MODE_ALWAYS
		(p as PrechauffeRendu).pause = 0.0
	while Time.get_ticks_msec() - t0 < 30000:
		var en_cours := false
		for p in liste:
			if is_instance_valid(p) and not (p as PrechauffeRendu).fini:
				en_cours = true
		if not en_cours:
			break
		await get_tree().process_frame
	_etape_fond("préchauffage du rendu")
	if Chrono.actif:
		print("CHRONO préchauffages terminés après %d ms (%d)" % [Time.get_ticks_msec() - t0, liste.size()])

## Points de vue du préchauffage de dehors : [point (x, z), nombre de directions] — le feu de camp (départ), le sentier et la place du
## village, le chemin de la grotte.
## Préchauffage de la crypte : points de l'axe principal (repère de la crypte, z de l'entrée à l'arène), regard vers l'avant et l'arrière.
const VUES_CRYPTE_Z := [-0.5, -10.0, -22.0, -35.0, -48.0, -60.0, -71.0]
const VUES_PRECHAUFFE := [[Vector2(2.5, 8.5), 8], [Vector2(19.0, 17.5), 4], [Vector2(35.0, 30.0), 4], [Vector2(39.5, 42.0), 8],
	[Vector2(60.0, -20.0), 4], [Vector2(84.0, -27.0), 4]]

## Préchauffage du rendu de dehors et de la crypte dès la fin du chargement (PrechauffeRendu, une vue par image dans un SubViewport
## minuscule qui partage le monde) : dehors, la caméra passe par les points de VUES_PRECHAUFFE ; la crypte (décor du tertre ; le donjon,
## bâti plus tard, emploie les mêmes shaders) est montrée le temps de ses vues, avec l'environnement de dessous et sans soleil. Ce qu'on
## regarde pour la 1re fois coûtait sinon sur le fil principal au moment où on le regarde (pipelines, jeux d'uniformes des matériaux,
## envois au GPU) : 1re image de marche ~130-200 ms, place du village saccadée au 1er passage. Coût : ~50 images un peu plus lourdes
## pendant la 1re seconde. Rien en --headless ni en capture (--sans-prechauffe : A/B).
## NB : un essai par RenderingServer.force_draw pendant le chargement laissait des jeux d'uniformes périmés
## (« Parameter "uniform_set" is null » à chaque image dans la crypte) : ne pas y revenir.
func _prechauffer_rendu() -> void:
	PrechauffeCombat.caches()        # textures de sang peintes par code, sons de combat : plus rien à faire au premier coup
	if DisplayServer.get_name() == "headless" or _arguments().has("capture") or _arguments().has("sans-prechauffe"):
		return
	var pts: Array = []
	for v: Array in VUES_PRECHAUFFE:
		var p: Vector2 = v[0]
		var y := hauteur(p.x, p.y) + 1.6
		for k in int(v[1]):
			pts.append(Transform3D(Basis(Vector3.UP, TAU * k / float(v[1])), Vector3(p.x, y, p.y)))
	PrechauffeRendu.lancer(null, self, pts, null, null, 0.0)
	if tertre != null and tertre.crypte != null and not tertre.dedans:
		var cr: Node3D = tertre.crypte
		var pc: Array = []
		for z: float in VUES_CRYPTE_Z:
			for lacet: float in [0.0, PI]:
				pc.append(cr.global_transform * Transform3D(Basis(Vector3.UP, lacet), Vector3(0.0, 1.6, z)))
		PrechauffeRendu.lancer(cr, self, pc, cycle.lumiere, env_prechauffe(), 0.0)
	# effets de combat (giclées, éclats, traces, plaies, traînée) : rendus une fois dehors (soleil) et sous terre (crypte), hors écran
	if not _arguments().has("sans-prechauffe-combat"):
		PrechauffeCombat.lancer(self, Vector3(0.0, hauteur(0.0, 0.0) - 30.0, 0.0))
		if tertre != null and tertre.crypte != null:
			PrechauffeCombat.lancer(self, tertre.crypte.global_position + Vector3(0, -25.0, 0), cycle.lumiere, env_prechauffe())

# --- relief ---------------------------------------------------------------

func _hauteur_brute(x: float, z: float) -> float:
	var h := bruit.get_noise_2d(x, z) * 14.0 + bruit_detail.get_noise_2d(x, z) * 1.0
	# collines sur le pourtour : une cuvette boisée
	h += smoothstep(CUVETTE.x, CUVETTE.y, Vector2(x, z).length()) * CUVETTE_HAUTEUR
	return h

## Vrai si (x, z) est à moins de `marge` m du sentier qui relie le feu à la porte du village.
func _pres_du_chemin(x: float, z: float, marge: float) -> bool:
	var porte := Vector2(VILLAGE.x, VILLAGE.z) - Vector2(VILLAGE.x, VILLAGE.z).normalized() * 22.0
	var debut := Vector2(VILLAGE.x, VILLAGE.z).normalized() * (RAYON_CLAIRIERE - 2.0)
	var p := Vector2(x, z)
	var t := clampf((p - debut).dot(porte - debut) / (porte - debut).length_squared(), 0.0, 1.0)
	return p.distance_to(debut.lerp(porte, t)) < marge

func _village() -> void:
	village = Node3D.new()
	village.set_script(VILLAGE_SCRIPT)
	village.position = Vector3(VILLAGE.x, h_village, VILLAGE.z)
	var vers_feu := -Vector2(VILLAGE.x, VILLAGE.z).normalized()
	village.rotation.y = atan2(vers_feu.x, vers_feu.y)
	add_child(village)
	if not village.get("bati"):   # chargement étalé : le _ready du village rend la main entre ses bâtiments (Village._souffle)
		await Signal(village, "bati_fini")

## Relief d'avant le biome (identique au bit près) : seule référence hors de la zone témoin.
func _hauteur_ancienne(x: float, z: float) -> float:
	var h := _hauteur_brute(x, z)
	# clairière du feu et clairière du cercle aplanies
	h = lerpf(h_centre, h, smoothstep(RAYON_CLAIRIERE, RAYON_CLAIRIERE + 14.0, Vector2(x, z).length()))
	h = lerpf(h_cercle, h, smoothstep(9.0, 26.0, Vector2(x - CERCLE.x, z - CERCLE.z).length()))
	return ReliefVillage.aplani(x, z, h, h_village)  # C7a : enceinte, terrasses et lit de la rivière (remplace le disque r 25)

## Relief de la zone sans chemin ni tumulus : plateaux du feu et du cercle à bords bruités (lot C).
func hauteur_sans_chemin(x: float, z: float) -> float:
	var m := ZoneBiome.masque(x, z)
	if m <= 0.0 or chemins == null:
		return _hauteur_ancienne(x, z)
	var h := _hauteur_brute(x, z)
	var d_feu := chemins.distance_bruitee(x, z, Vector2(x, z).length(), m)
	h = lerpf(h_centre, h, smoothstep(RAYON_CLAIRIERE, RAYON_CLAIRIERE + 14.0, d_feu))
	var d_cercle := chemins.distance_bruitee(x, z, Vector2(x - CERCLE.x, z - CERCLE.z).length(), m)
	h = lerpf(h_cercle, h, smoothstep(9.0, 26.0, d_cercle))
	return ReliefVillage.aplani(x, z, h, h_village)

## Avec chemins (profil lissé sur 4 m + ornière) mais sans l'aplanissement du tumulus.
func _hauteur_sans_tumulus(x: float, z: float) -> float:
	var m := ZoneBiome.masque(x, z)
	var h := hauteur_sans_chemin(x, z)
	var dist := chemins.distance(x, z)
	if dist < Chemins.LARGEUR_PROFIL.x:
		var w := smoothstep(Chemins.LARGEUR_PROFIL.x, Chemins.LARGEUR_PROFIL.y, dist) * m * 0.85
		h = lerpf(h, chemins.hauteur_axe(x, z), w)
		h -= Chemins.ORNIERE * smoothstep(1.0, 0.2, dist) * m
	return h

func hauteur(x: float, z: float) -> float:
	return _terrasses_fermes(x, z, _hauteur_sans_fermes(x, z))

func _hauteur_sans_fermes(x: float, z: float) -> float:
	var m := ZoneBiome.masque(x, z)
	if m <= 0.0 or chemins == null:
		return GrotteAcces.aplani(x, z, _hauteur_ancienne(x, z), h_grotte)
	var h := _hauteur_sans_tumulus(x, z)
	# tumulus : disque plat (r ≤ 8) à la hauteur du pied de la façade, raccord jusqu'à r 14
	var r := Vector2(x - TUMULUS_DISQUE.x, z - TUMULUS_DISQUE.y).length()
	return lerpf(h, lerpf(h_tumulus, h, smoothstep(8.0, 14.0, r)), m)

## Passe D : terrasse sous la ferme A, la ferme B et la grange B (VillageBati.EXTERIEURS 0, 2, 3) : le bâtiment était posé à
## mi-pente et s'enfonçait de 0,8 à 2,3 m côté amont (ferme B, granges). Plat sur l'emprise + 2,5 m, raccord sur 3,5 m ;
## hauteur = celle que VillageBati choisissait déjà (milieu de la pente + 0,1 m) : le bâti ne bouge pas, le relief se range.
const TERRASSE_MARGE := 2.5   # > 1 case du maillage (2 m) : les 9 points de pose de VillageBati.maison tombent sur du plat
const TERRASSE_RACCORD := 3.5
var _cibles_fermes := PackedFloat32Array()

func _preparer_terrasses() -> void:
	_cibles_fermes = PackedFloat32Array()
	for k in 4:
		var e: Array = VillageBati.EXTERIEURS[k]
		var bas := Basis(Vector3.UP, deg_to_rad(float(e[4])))
		var hmin := INF
		var hmax := -INF
		for sx in [-1.0, 0.0, 1.0]:
			for sz in [-1.0, 0.0, 1.0]:
				var c := Vector3(float(e[0]), 0, float(e[1])) + bas * Vector3(sx * (float(e[2]) * 0.5 + 0.3), 0, sz * (float(e[3]) * 0.5 + 0.3))
				var hc := _hauteur_sans_fermes(c.x, c.z)
				hmin = minf(hmin, hc)
				hmax = maxf(hmax, hc)
		_cibles_fermes.append(_hauteur_sans_fermes(float(e[0]), float(e[1])) if hmax - hmin < 0.3 else (hmin + hmax) * 0.5 + 0.1)
	# grange A (4,7 m de pente sur l'emprise, à 1 m de la ferme A) : pas de terrasse — entre les deux plateaux, la marche de 2,8 m
	# faisait un talus étiré ; elle garde son socle de pierre côté aval, la terrasse de la ferme A s'y raccorde
	_cibles_fermes[1] = NAN

func _terrasses_fermes(x: float, z: float, h: float) -> float:
	if _cibles_fermes.is_empty():
		return h
	# bâtiment le plus proche (distance hors de son emprise) : entre deux voisins, la frontière passe au milieu
	var k_min := -1
	var d_min := INF
	for k in 4:
		if is_nan(_cibles_fermes[k]):
			continue
		var e: Array = VillageBati.EXTERIEURS[k]
		var dx := x - float(e[0])
		var dz := z - float(e[1])
		if absf(dx) > 12.0 or absf(dz) > 12.0:
			continue
		var l := Vector2(dx, dz).rotated(deg_to_rad(float(e[4])))
		var ex := maxf(absf(l.x) - float(e[2]) * 0.5, 0.0)
		var ez := maxf(absf(l.y) - float(e[3]) * 0.5, 0.0)
		var d := sqrt(ex * ex + ez * ez)
		if d < d_min:
			d_min = d
			k_min = k
	if k_min >= 0 and d_min < TERRASSE_MARGE + TERRASSE_RACCORD:
		h = lerpf(_cibles_fermes[k_min], h, smoothstep(TERRASSE_MARGE, TERRASSE_MARGE + TERRASSE_RACCORD, d_min))
	return h

# --- ambiance ----------------------------------------------------------------

func _environnement() -> void:
	var ciel := ShaderMaterial.new()
	ciel.shader = CIEL
	var sky := Sky.new()
	sky.sky_material = ciel
	sky.radiance_size = Sky.RADIANCE_SIZE_32

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.4, 0.62)
	env.ambient_light_energy = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.1
	env.fog_enabled = true  # lot 7 : brouillard en profondeur, réglé chaque image par cycle.gd (appliquer_brume)
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.05, 0.075, 0.13)
	env.fog_density = 1.0
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 0.9
	# halos de flammes nets : seuls les niveaux serrés (2 et 3) restent, plus de voile large
	for i in 7:
		env.set_glow_level(i, 1.0 if (i == 1 or i == 2) else 0.0)

	_env = env
	_ciel = ciel
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

func _lune() -> void:
	# lune haute au nord-est, face au joueur à l'apparition : contre-jour sur la neige
	var vers_lune := Vector3(0.35, 0.55, -0.75).normalized()
	var lune := DirectionalLight3D.new()
	lune.basis = Basis.looking_at(-vers_lune, Vector3.UP)
	lune.light_color = Color(0.62, 0.72, 1.0)
	lune.light_energy = 0.75
	lune.shadow_enabled = true
	lune.shadow_bias = 0.08
	lune.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	lune.directional_shadow_max_distance = 62.0  # lot 7 : ombres jusqu'à la fin du brouillard de nuit claire
	add_child(lune)
	cycle = Node.new()
	cycle.set_script(CYCLE)
	cycle.env = _env
	cycle.lumiere = lune
	cycle.ciel = _ciel
	cycle.appliquer_brume()
	var h: String = _arguments().get("heure", "")
	if h != "":
		cycle.heure = float(h)
	add_child(cycle)
	# en capture, le temps reste figé (images comparables), même avec une heure imposée
	if _arguments().has("capture"):
		cycle.process_mode = Node.PROCESS_MODE_DISABLED
		cycle._process(0.0)  # applique l'éclairage (de l'heure demandée, sinon celle de départ) une fois

# --- terrain -----------------------------------------------------------------

func _terrain() -> void:
	var n := CASES + 1
	var pas := TAILLE / CASES
	var demi := TAILLE * 0.5
	var hs := PackedFloat32Array()
	hs.resize(n * n)
	var h64 := PackedFloat64Array()   # mêmes hauteurs en double précision (hauteur() renvoie un float 64 bits) : DetailsSol.hauteur_maillage
	h64.resize(n * n)
	for j in n:
		for i in n:
			var h := hauteur(i * pas - demi, j * pas - demi)
			hs[j * n + i] = h
			h64[j * n + i] = h
		if j % 16 == 15:
			await _souffle()
	hauteurs_maillage = h64
	await _souffle()   # chargement étalé : une image après les hauteurs, puis entre les morceaux (sans effet hors chargement)

	var m := Palette.materiau(tex_roche)
	m.set_shader_parameter("uv_monde", true)
	m.set_shader_parameter("monde_echelle", 0.11)
	m.set_shader_parameter("tex_macro", Palette.texture_macro())
	m.set_shader_parameter("macro_force", 1.0)
	mat_terrain = m
	# terrain découpé en morceaux : chacun reçoit ses propres lumières (8 max par objet
	# avec le rendu Mobile) et les morceaux hors champ ne sont pas dessinés
	var corps := StaticBody3D.new()
	add_child(corps)
	set_meta("corps_terrain", corps)      # props/maximum v3 : exclu des requêtes d'emprise des compositions des abords
	for mj in range(0, CASES, MORCEAU):
		for mi_ in range(0, CASES, MORCEAU):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for j in range(mj, mj + MORCEAU + 1):
				for i in range(mi_, mi_ + MORCEAU + 1):
					var hg := hs[j * n + maxi(i - 1, 0)]
					var hd := hs[j * n + mini(i + 1, n - 1)]
					var hh := hs[maxi(j - 1, 0) * n + i]
					var hb := hs[mini(j + 1, n - 1) * n + i]
					var normale := Vector3(hg - hd, 2.0 * pas, hh - hb).normalized()
					var x := i * pas - demi
					var z := j * pas - demi
					# la roche affleure sur les pentes raides ; un peu de bruit casse la limite
					var roche := 1.0 - normale.y + bruit_detail.get_noise_2d(x * 3.0, z * 3.0) * 0.12
					var clair := 0.93 + bruit_detail.get_noise_2d(x * 0.7, z * 0.7) * 0.07
					# neige tassée sur le chemin du feu au village
					if _pres_du_chemin(x, z, 1.4 + bruit_detail.get_noise_2d(x * 2.0, z * 2.0) * 0.6):
						clair *= 0.84
					st.set_color(Color(clair, clair, clair, 1.0 if roche > 0.2 else 0.0))
					st.set_normal(normale)
					st.add_vertex(Vector3(x, hs[j * n + i], z))
			var cote := MORCEAU + 1
			for j in MORCEAU:
				for i in MORCEAU:
					var a := j * cote + i
					var b := a + 1
					var c := a + cote
					var d := c + 1
					st.add_index(a); st.add_index(b); st.add_index(c)
					st.add_index(b); st.add_index(d); st.add_index(c)
			var mesh := st.commit()
			var morceau := MeshInstance3D.new()
			morceau.mesh = mesh
			morceau.material_override = m
			add_child(morceau)
			var forme := CollisionShape3D.new()
			forme.shape = mesh.create_trimesh_shape()
			corps.add_child(forme)
			await _souffle()

# --- feu de camp ---------------------------------------------------------------

func _feu_de_camp() -> void:
	var sol := Vector3(0, h_centre, 0)
	# lot L7 : couronne de pierres, bûches en tipi noircies, lit de braises et deux troncs-bancs en modules Blender
	# (mobilier_village.py : feu_camp, tronc_banc), fusionnés par matière (3 maillages au lieu de 16 nœuds) ; collisions d'avant.
	var poses: Array = [["feu_camp", Transform3D(Basis(), sol)]]
	var corps := StaticBody3D.new()
	add_child(corps)
	# règle unique ObjetsVivants.mobile : les troncs-bancs et les réserves du bivouac sont des objets physiques (télékinésie, casse), plus fondus
	var bancs_mobiles := PropsQuaternius.remplace and ObjetsVivants.regle_unique and ObjetsVivants.capte_meuble("q_tronc")
	for a in [0.4, 2.6]:
		# couché (axe X), tangent au cercle autour du feu
		var xf_banc := Transform3D(Basis(Vector3.UP, -a + PI * 0.5) * Basis(Vector3(0, 0, 1), PI * 0.5), sol + Vector3(cos(a) * 2.6, 0.18, sin(a) * 2.6))
		poses.append(["tronc_banc", Transform3D(Basis(Vector3.UP, -a + PI * 0.5), sol + Vector3(cos(a) * 2.6, -0.03, sin(a) * 2.6))])
		if bancs_mobiles:
			continue
		var forme := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.23
		cyl.height = 2.4
		forme.shape = cyl
		forme.transform = xf_banc
		corps.add_child(forme)
	var vivants_camp: Array = []
	var racine_camp := MobilierVillage.noeud_modules(poses, "FeuDeCamp", vivants_camp if ObjetsVivants.regle_unique else null)
	add_child(racine_camp)
	if FeuBuches.actif:      # fx/feux_buches : tas de bûches maison + couronne de pierres (à la place des bûches et briques Quaternius)
		var foyer := FeuBuches.noeud(true, true)
		foyer.position = sol
		racine_camp.add_child(foyer)
	if not vivants_camp.is_empty():
		ObjetsVivants.peupler(racine_camp, vivants_camp, "camp")
	if PropsQuaternius.lot4 and PropsQuaternius.existe("q_tente"):      # lot 4 : tente du camp (posée par MobilierVillage.substitut("feu_camp"), lacet 0 : entrée vers le feu)
		var ft := CollisionShape3D.new()
		var bt := BoxShape3D.new()
		bt.size = Vector3(2.9, 2.1, 5.0)
		ft.shape = bt
		ft.transform = Transform3D(Basis(Vector3.UP, 0.0), sol + Vector3(0.5, 1.05, -5.4))
		corps.add_child(ft)
		if PropsQuaternius.pq and vivants_camp.is_empty():      # réserves du bivouac fondues (--sans-tk-partout) : une boîte pour tonneaux et caisse
			var fr := CollisionShape3D.new()
			var br := BoxShape3D.new()
			br.size = Vector3(0.8, 0.95, 2.6)
			fr.shape = br
			fr.transform = Transform3D(Basis(), sol + Vector3(-2.4, 0.47, -5.4))
			corps.add_child(fr)

	# grand feu en gros pixels (scripts/feu_fixe.gd) : cinq langues, lit de braises, braises qui montent, fumée, halo de chaleur, lumière à paliers
	feu_pixels = FeuFixe.camp(self, sol)
	feu_lumiere = feu_pixels.lumiere

# --- joueur, neige, interface ------------------------------------------------

func _joueur() -> void:
	joueur = CharacterBody3D.new()
	joueur.set_script(JOUEUR)
	add_child(joueur)
	var depart := Vector3(2.5, 0, 8.5)
	var lacet := atan2(depart.x, depart.z)  # regarde le feu
	var tangage := 0.12
	var pose: String = _arguments().get("pose", "")
	if pose != "":
		var v := pose.split_floats(",")
		depart = Vector3(v[0], 0, v[1])
		lacet = deg_to_rad(v[2])
		tangage = deg_to_rad(v[3]) if v.size() > 3 else 0.0
	joueur.position = Vector3(depart.x, hauteur(depart.x, depart.z) + 0.1, depart.z)
	joueur.rotation.y = lacet
	joueur.tete.rotation.x = tangage
	depart_joueur = joueur.position
	joueur.touche.connect(_joueur_touche)
	joueur.deces.connect(_joueur_mort)

func _joueur_touche(_degats: float) -> void:
	if _paisible():
		return  # --paisible : pas de vignette de dégâts
	var t := create_tween()
	t.tween_method(func(v: float) -> void: post.set_shader_parameter("degat", v), 0.8, 0.0, 0.6)

func _joueur_mort() -> void:
	Effets.reinitialiser_temps()        # un arrêt sur image / ralenti en cours ne survit pas à la mort (fondu à vitesse normale)
	var t := create_tween()
	t.tween_method(func(v: float) -> void: post.set_shader_parameter("fondu", v), 0.0, 1.0, 2.0)
	t.tween_interval(1.5)
	t.tween_callback(func() -> void:
		if tertre != null: tertre.reinitialiser()            # mort dans la crypte : ennemis, bourses et portes selon la sauvegarde
		if grotte_acces != null: grotte_acces.reinitialiser()      # mort sous terre : la grotte se referme, le monde reprend sa lumière
		joueur.ressusciter(depart_joueur, atan2(depart_joueur.x, depart_joueur.z)))
	t.tween_method(func(v: float) -> void: post.set_shader_parameter("fondu", v), 1.0, 0.0, 1.5)

# --- villageois ------------------------------------------------------------------

func _villageois() -> void:
	dialogue = Control.new()
	dialogue.set_script(DIALOGUE)
	dialogue.joueur = joueur
	calque.add_child(dialogue)
	quetes = Node.new()
	quetes.set_script(QUETES)
	quetes.joueur = joueur
	quetes.hud = hud
	add_child(quetes)
	hud.quetes = quetes
	if village == null:   # lot L : monde léger sans village (dialogue et quêtes seuls ; vie, sommeil, crime restent null)
		return
	village.activer_interieurs(joueur, dialogue)   # portes des maisons (touche E)
	for ip in village.interieurs:   # autosauvegarde : porte d'une maison, fin de quête
		ip.porte_actionnee.connect(func(_ouverte: bool) -> void: demander_autosauvegarde("maison", 1.5))
	quetes.quete_terminee.connect(func(_id: String) -> void: demander_autosauvegarde("quête", 1.0))
	services.poser(village, dialogue)              # lot E RPG : coffre loué chez Grima, coffre et râtelier de la maison
	RecitsVillage.poser(self)                      # quêtes sans combat : serrure du grenier, trappe de la grange de l'est (scripts/recits_village.gd)
	objets_vivants = ObjetsVivants.creer(self)     # petits objets de décor vivants : viser, prendre / voler, saisir, lancer
	_uniques_village()
	EtalMarchand.poser_village(village, self, not _arguments().has("capture"))   # pièces exposées après le chargement (EtalMarchand : exposition différée) ; objets monde : étals de Brodd et de Grima (stock du moment en 3D)
	var promenade: Array = village.promenade
	var rng_pts := RandomNumberGenerator.new()
	rng_pts.seed = 20261020          # promenades des villageois reproductibles (captures)
	for d in VILLAGEOIS.charger():
		var poste: Vector3 = village.lieux.get(d.get("lieu", "place"), village.lieux["place"])
		if d.has("pos"):          # habitant anonyme (data/habitants.json) : poste propre en (x, z) monde
			var pz: Array = d["pos"]
			poste = Vector3(float(pz[0]), hauteur(float(pz[0]), float(pz[1])), float(pz[1]))
		var points: Array[Vector3] = [poste]
		if not village.sedentaires.has(d.get("lieu", "place")) and not d.get("sedentaire", false):   # le forgeron reste dans sa forge (porte fermée la nuit, murs)
			for p in promenade.duplicate():
				if p != poste and rng_pts.randf() < 0.4 and points.size() < 4:
					points.append(p)
		var v := CharacterBody3D.new()
		v.set_script(VILLAGEOIS)
		v.donnees = d
		v.joueur = joueur
		v.dialogue = dialogue
		v.quetes = quetes
		v.points = points
		v.position = poste + Vector3(0, 0.05, 0)
		if Jeu.chargement_etale and not _arguments().has("capture"):
			_pnj_differes.append(v)   # naissance après le chargement, hors de la vue du joueur (_naissances_differees)
		else:
			add_child(v)
			await _souffle()
	if not _arguments().has("sans-gardes"):   # D/gardes_village : la garde du village (data/gardes.json) ; --sans-gardes : A/B
		_chrono("  villageois : PNJ")
		GardesVillage.peupler(self)
		_chrono("  villageois : gardes")
	vie = Vie.peupler(self)     # lot vie_pnj : planning jour/nuit, fuite, répliques (data/vie/) ; --sans-vie : A/B
	ReseauMondeVivant.installer(self)   # multijoueur lot 2b : PNJ en marionnettes chez l'invité, heure partagée (inactif en solo)
	sommeil = Sommeil.installer(self)   # lot sommeil : lits posés sur les marqueurs, fenêtre Dormir / Attendre (T), PNJ couchés
	_chrono("  villageois : vie")
	rangs = Rangs.creer(self) if Factions.ACTIVES else null   # factions jouables (désactivées : Factions.ACTIVES) : rangs et réputation par faction (scripts/rangs.gd)
	crime = Crime.peupler(self)   # crime et justice : témoins, primes, garde hostile, arrestation, crochetage (scripts/crime.gd)

## Villageois dont la naissance est reportée APRÈS le chargement (écran de chargement : Jeu.chargement_etale) : créer leur corps
## coûte 1,5 s (caches chauds) à 6 s (premier lancement) au chargement. Chacun naît dès qu'il est hors de la vue du joueur (trop loin
## pour le brouillard, ou hors du champ de la caméra) : jamais d'apparition à l'écran ; au bout de DELAI_PNJ_MAX s tout naît quand même.
## Un par image au plus, au rythme d'un toutes les 0,15 s (naissances espacées). La sauvegarde et le chargement de partie les voient
## (`_tous_les_villageois`).
const DELAI_PNJ_MAX := 1.5     # bugs/pnj_popin : était 25 s (rue vide jusqu'au demi-tour) ; filet seulement, la liste est vide à `pret`
var _pnj_differes: Array[CharacterBody3D] = []
var _pnj_pause := 0.0
var _pnj_attente := 0.0

func _tous_les_villageois() -> Array:
	return get_tree().get_nodes_in_group("villageois") + _pnj_differes

func _hors_de_vue(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null or joueur == null:
		return true
	if joueur.global_position.distance_to(p) > 65.0:   # au-delà du brouillard (50-60 m)
		return true
	for dy in [0.0, 0.9, 1.9]:
		if cam.is_position_in_frustum(p + Vector3(0, dy, 0)):
			return false
	return true

func _naissances_differees(dt: float) -> void:
	if _pnj_differes.is_empty() or not pret:
		return
	_pnj_attente += dt
	_pnj_pause -= dt
	if _pnj_pause > 0.0:
		return
	var tout := _pnj_attente > DELAI_PNJ_MAX
	for i in _pnj_differes.size():
		var v := _pnj_differes[i]
		if tout or _hors_de_vue(v.global_position if v.is_inside_tree() else v.position):
			_pnj_differes.remove_at(i)
			add_child(v)
			if vie != null:
				vie.ajouter(v)   # lot vie_pnj × chargement : le civil né après le chargement rejoint l'emploi du temps
			_pnj_pause = 0.15
			return

# --- guerrier pilote (refonte des personnages) ------------------------------------

## --guerrier-pilote[=x,z,lacet°] : Guerrier nordique pilote (GuerrierNordique) debout en Idle près de l'entrée du village,
## pour les captures en jeu ; par défaut à 4 m devant la pose commune « entree » (outils/poses_refonte.txt), tourné vers elle.
## --guerrier-casque : casque à nasal ; --guerrier-anim=Nom : animation (Sword_Idle par défaut : debout, garde basse armée). Aucun effet sans l'option.
## Dans un lot --captures : type de vue `pilote d,az°[,cible_y]` (caméra à d m du guerrier, az = 0 de face, 180 de dos)
## et options de ligne `anim=Nom:t` (pose figée à la fraction t du clip), `decal=m` (caméra décalée sur le côté).
const PILOTE_DEFAUT := Vector3(24.76, 22.51, -132.3)
var pilote: Node3D

func _guerrier_pilote() -> void:
	if not _arguments().has("guerrier-pilote"):
		return
	var p := PILOTE_DEFAUT
	var a: String = _arguments()["guerrier-pilote"]
	if a != "":
		var f := a.split_floats(",")
		p = Vector3(f[0], f[1], f[2] if f.size() > 2 else p.z)
	pilote = GuerrierNordique.creer({"casque": _arguments().has("guerrier-casque")})
	add_child(pilote)
	pilote.global_position = Vector3(p.x, hauteur(p.x, p.y), p.y)
	pilote.rotation.y = deg_to_rad(p.z)
	var ap := pilote.get_node("Animations") as AnimationPlayer
	ap.play(String(_arguments().get("guerrier-anim", "Sword_Idle")))
	if _arguments().has("capture"):
		_pilote_animer(String(_arguments().get("guerrier-anim", "Sword_Idle")), 0.25)

## --chasseresse-pilote[=x,z,lacet°] : Chasseresse nordique (ChasseresseNordique), même usage que --guerrier-pilote (vues « pilote »)
## et --chasseresse-anim=Nom (Idle par défaut) ; avec --guerrier-pilote en plus, elle se tient à 1,3 m à la droite du guerrier (côte à côte).
func _chasseresse_pilote() -> void:
	if not _arguments().has("chasseresse-pilote"):
		return
	var p := PILOTE_DEFAUT
	var a: String = _arguments()["chasseresse-pilote"]
	if a != "":
		var f := a.split_floats(",")
		p = Vector3(f[0], f[1], f[2] if f.size() > 2 else p.z)
	var c := ChasseresseNordique.creer({})
	add_child(c)
	if pilote != null:
		var q := pilote.global_position - pilote.global_basis.x * 1.3
		p = Vector3(q.x, q.z, rad_to_deg(pilote.rotation.y))
	else:
		pilote = c
	c.global_position = Vector3(p.x, hauteur(p.x, p.y), p.y)
	c.rotation.y = deg_to_rad(p.z)
	var an := String(_arguments().get("chasseresse-anim", "Idle"))
	var ap := c.get_node("Animations") as AnimationPlayer
	ap.play(an)
	if _arguments().has("capture") or _arguments().has("captures"):
		ap.seek(ap.get_animation(an).length * 0.3, true)
		ap.pause()
## --draugr-pilote[=x,z,lacet°] : Draugr nordique (DraugrNordique) debout au même endroit (ou x,z,lacet) ; --draugr-anim=Nom
## (Sword_Idle par défaut). Seul, il devient le « pilote » des vues `pilote` de --captures ; avec --guerrier-pilote, il se
## tient à côté (comparaison de famille) et le guerrier reste le pilote. Aucun effet sans l'option.
func _draugr_pilote() -> void:
	if not _arguments().has("draugr-pilote"):
		return
	var p := PILOTE_DEFAUT
	var a: String = _arguments()["draugr-pilote"]
	if a != "":
		var f := a.split_floats(",")
		p = Vector3(f[0], f[1], f[2] if f.size() > 2 else p.z)
	var d := DraugrNordique.creer({})
	add_child(d)
	d.global_position = Vector3(p.x, hauteur(p.x, p.y), p.y)
	d.rotation.y = deg_to_rad(p.z)
	var anim := String(_arguments().get("draugr-anim", "Sword_Idle"))
	(d.get_node("Animations") as AnimationPlayer).play(anim)
	if pilote == null:
		pilote = d
		if _arguments().has("capture"):
			_pilote_animer(anim, 0.25)

## --persos-tous : essai « galerie vivante ». Les 6 persos refondus (guerrier, mage, chasseresse, gardien, troll, draugr) en Idle,
## côte à côte (2,5 m) à l'entrée du village (poste de PILOTE_DEFAUT), face au joueur, qui est posé 5 m devant eux et peut marcher
## librement (ZQSD/WASD ou flèches, Maj = course, Espace = saut). Un nom flotte au-dessus de chacun. Avec des arguments, la partie
## utilise la sauvegarde de TEST (jamais user://sauvegarde.json) ; ici on ne la charge même pas (comme --nouvelle).
## Les nœuds sont dans le groupe « persos_tous » (méta « nom »).
const PERSOS_TOUS := [
	["Guerrier", "GuerrierNordique"], ["Mage", "MageNordique"], ["Chasseresse", "ChasseresseNordique"],
	["Gardien", "GardienNordique"], ["Troll de givre", "TrollGivre"], ["Draugr", "DraugrNordique"]]
const ECART_PERSOS := 2.5
func _persos_tous() -> void:
	if not _arguments().has("persos-tous"):
		return
	var yaw := deg_to_rad(PILOTE_DEFAUT.z)
	var centre := Vector2(PILOTE_DEFAUT.x, PILOTE_DEFAUT.y)
	var droite := Vector2(cos(yaw), -sin(yaw))     # axe X local du lacet
	var devant := Vector2(sin(yaw), cos(yaw))      # axe +Z local : le côté vers lequel les persos regardent
	for i in PERSOS_TOUS.size():
		var nom: String = PERSOS_TOUS[i][0]
		var n: Node3D
		match PERSOS_TOUS[i][1]:
			"GuerrierNordique": n = GuerrierNordique.creer({})
			"MageNordique": n = MageNordique.creer({})
			"ChasseresseNordique": n = ChasseresseNordique.creer({})
			"GardienNordique": n = GardienNordique.creer({})
			"TrollGivre": n = TrollGivre.creer({})
			_: n = DraugrNordique.creer({})
		add_child(n)
		var q := centre + droite * (i - (PERSOS_TOUS.size() - 1) * 0.5) * ECART_PERSOS
		n.global_position = Vector3(q.x, hauteur(q.x, q.y), q.y)
		n.rotation.y = yaw
		n.add_to_group("persos_tous")
		n.set_meta("nom", nom)
		var ap := n.get_node("Animations") as AnimationPlayer
		for an in ["Idle", "Sword_Idle"]:
			if ap.has_animation(an):
				ap.play(an)
				break
		var l := Label3D.new()
		l.text = nom
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.shaded = false
		l.double_sided = true
		l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		l.font_size = 40
		l.pixel_size = 0.006
		l.outline_size = 14
		l.outline_modulate = Color(0.05, 0.04, 0.03)
		l.modulate = Color(1.0, 0.93, 0.75)
		l.position = Vector3(0, 2.7 if nom == "Troll de givre" else 2.25, 0)
		n.add_child(l)
	# le joueur 5 m devant la rangée, regardant vers elle
	var j := centre + devant * 5.0
	joueur.position = Vector3(j.x, hauteur(j.x, j.y) + 0.1, j.y)
	joueur.rotation.y = yaw
	joueur.tete.rotation.x = 0.05
	depart_joueur = joueur.position

func _pilote_animer(nom: String, t: float) -> void:
	var ap := pilote.get_node("Animations") as AnimationPlayer
	if not ap.has_animation(nom):
		push_error("guerrier pilote : animation inconnue " + nom)
		return
	ap.play(nom)
	ap.seek(ap.get_animation(nom).length * t, true)
	ap.pause()

## --mage-pilote[=x,z,lacet°] : Mage nordique (MageNordique) au même poste que le guerrier pilote ; devient la cible des vues
## « pilote » (le guerrier, s'il est là aussi, est posé 1,1 m à sa gauche, même orientation : planche de famille).
## --mage-anim=Nom : animation (Idle par défaut ; signature : Spell_Simple_Shoot). Aucun effet sans l'option.
func _mage_pilote() -> void:
	if not _arguments().has("mage-pilote"):
		return
	var p := PILOTE_DEFAUT
	var a: String = _arguments()["mage-pilote"]
	if a != "":
		var f := a.split_floats(",")
		p = Vector3(f[0], f[1], f[2] if f.size() > 2 else p.z)
	var guerrier := pilote
	pilote = MageNordique.creer({})
	add_child(pilote)
	pilote.global_position = Vector3(p.x, hauteur(p.x, p.y), p.y)
	pilote.rotation.y = deg_to_rad(p.z)
	if guerrier:
		var q := pilote.global_position + pilote.global_basis.x * 1.1
		guerrier.global_position = Vector3(q.x, hauteur(q.x, q.z), q.z)
		guerrier.rotation.y = pilote.rotation.y
	var nom := String(_arguments().get("mage-anim", "Idle"))
	(pilote.get_node("Animations") as AnimationPlayer).play(nom)
	if _arguments().has("capture"):
		_pilote_animer(nom, 0.25)
## --gardien-pilote[=x,z,lacet°] : Gardien nordique (GardienNordique), même emplacement par défaut que le guerrier pilote ; seul, il
## devient la cible des vues « pilote » ; avec --guerrier-pilote, il se tient à côté (comparaison de famille). --gardien-anim=Nom (Idle =
## garde en faction par défaut). Aucun effet sans l'option.
var gardien: Node3D

func _gardien_pilote() -> void:
	if not _arguments().has("gardien-pilote"):
		return
	var p := PILOTE_DEFAUT
	var a: String = _arguments()["gardien-pilote"]
	if a != "":
		var f := a.split_floats(",")
		p = Vector3(f[0], f[1], f[2] if f.size() > 2 else p.z)
	gardien = GardienNordique.creer({})
	add_child(gardien)
	gardien.global_position = Vector3(p.x, hauteur(p.x, p.y), p.y)
	gardien.rotation.y = deg_to_rad(p.z)
	var nom := String(_arguments().get("gardien-anim", "Idle"))
	var ap := gardien.get_node("Animations") as AnimationPlayer
	ap.play(nom)
	if _arguments().has("capture"):
		ap.seek(ap.get_animation(nom).length * 0.25, true)
		ap.pause()
	if pilote == null:
		pilote = gardien
## --troll-pilote[=x,z,lacet°] : Troll de givre (TrollGivre) à la place du guerrier pour les vues « pilote » (le guerrier, s'il est
## demandé aussi, reste à sa place : planche d'échelle). --troll-anim=Nom (Idle par défaut). Vue grotte + option `troll=d` : le troll
## est posé à d m devant la caméra, tourné vers elle. Aucun effet sans l'option.
func _troll_pilote() -> void:
	if not _arguments().has("troll-pilote"):
		return
	var p := PILOTE_DEFAUT
	var a: String = _arguments()["troll-pilote"]
	if a != "":
		var f := a.split_floats(",")
		p = Vector3(f[0], f[1], f[2] if f.size() > 2 else p.z)
	pilote = TrollGivre.creer({})
	add_child(pilote)
	pilote.global_position = Vector3(p.x, hauteur(p.x, p.y), p.y)
	pilote.rotation.y = deg_to_rad(p.z)
	_pilote_animer(String(_arguments().get("troll-anim", "Idle")), 0.25)

func _troll_grotte(d: float, anim: String) -> void:
	var av := -joueur.global_basis.z
	av.y = 0.0
	var pos := joueur.global_position + av.normalized() * d
	var r := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 2.0, pos + Vector3.DOWN * 4.0))
	pilote.global_position = r["position"] if r else pos
	pilote.rotation.y = atan2(-av.x, -av.z)   # face (+Z) tournée vers la caméra
	var an := anim.split(":")
	_pilote_animer(an[0], float(an[1]) if an.size() > 1 else 0.25)

# --- le tertre ----------------------------------------------------------------------

func _tertre() -> void:
	tertre = Node3D.new()
	tertre.set_script(TERTRE)
	tertre.monde = self
	tertre.joueur = joueur
	tertre.dialogue = dialogue
	tertre.quetes = quetes
	tertre.hud = hud
	tertre.position = Vector3(TUMULUS.x, hauteur(TUMULUS.x, TUMULUS.z), TUMULUS.z)
	tertre.porte_dehors = tertre.position + Vector3(0, 0, 2.8)
	tertre.orientation = PI  # en sortant, on regarde vers le cercle, au sud
	add_child(tertre)
	if not tertre.get("bati"):   # chargement étalé : le _ready du tertre rend la main entre les pièces de la crypte
		await Signal(tertre, "bati_fini")
	tertre.entree.connect(_sous_terre)
	tertre.entree.connect(func(_dedans: bool) -> void: demander_autosauvegarde("donjon", 2.5))   # entrée et sortie de la crypte
	# le sommeil de Svanhild rescellé, un dragon de givre vient tourner au-dessus du hameau
	quetes.change.connect(func() -> void:
		if quetes.etat.get("anneau_givre", 0) >= 6 and dragon == null and not dragon_vaincu:
			_dragon())
	hud.lieu_nomme(tertre.porte_dehors, 8.0, "Tertre de Svanhild")

## Entrée de la grotte des bandits (flanc est) : bouche de roche, passage fondu, grotte bâtie en fil d'exécution.
func _grotte_acces() -> void:
	grotte_acces = Node3D.new()
	grotte_acces.set_script(GROTTE_ACCES)
	grotte_acces.monde = self
	grotte_acces.joueur = joueur
	grotte_acces.dialogue = dialogue
	grotte_acces.quetes = quetes
	grotte_acces.hud = hud
	grotte_acces.position = Vector3(GrotteAcces.SITE.x, h_grotte, GrotteAcces.SITE.y)
	grotte_acces.rotation.y = GrotteAcces.LACET
	add_child(grotte_acces)
	grotte_acces.entree.connect(func(dedans: bool) -> void:
		demander_autosauvegarde("donjon", 2.5)   # entrée et sortie de la grotte
		_sous_terre(dedans)
		if dedans:
			grotte_acces.grotte.ambiance(_env))
	hud.lieu_nomme(grotte_acces.porte_dehors, 10.0, "Grotte des bandits")

func _dragon() -> void:
	dragon = CharacterBody3D.new()
	dragon.set_script(DRAGON)
	dragon.joueur = joueur
	dragon.hud = hud
	dragon.centre = Vector3(46.0, h_village, 50.0)   # C7b : centre du village v2 (plan §8)
	dragon.hauteur_sol = hauteur
	if _paisible():
		dragon.process_mode = Node.PROCESS_MODE_DISABLED  # --paisible : dragon figé
	dragon.vaincu.connect(func() -> void:
		dragon_vaincu = true
		quetes.signaler("tue:dragon")
		hud.avis("Le dragon de givre est vaincu"))
	add_child(dragon)
	if _sous_terre_actif:
		_geler_exterieur(true)
	hud.avis("Un rugissement fait trembler la forêt…")

## Sous terre : ni lune, ni neige, ni ciel ; une brume noire et froide.
func _sous_terre(dedans: bool) -> void:
	cycle.lumiere.visible = not dedans
	if arriere_plan != null:
		arriere_plan.visible = not dedans
	neige.visible = not dedans
	cycle.process_mode = Node.PROCESS_MODE_DISABLED if dedans else Node.PROCESS_MODE_INHERIT
	_env.background_mode = Environment.BG_COLOR if dedans else Environment.BG_SKY
	_env.background_color = Color(0.0, 0.0, 0.0)
	# Lot 7a : pénombre bleutée lisible (ambiant plus clair), brume courte et froide, pas de glow (halos nets,
	# dessinés dans la crypte) et tramage du post-traitement adouci (le Bayer 4x4 grésille dans le sombre).
	_env.glow_enabled = not dedans
	_sous_terre_actif = dedans
	_env.fog_mode = Environment.FOG_MODE_EXPONENTIAL if dedans else Environment.FOG_MODE_DEPTH
	post.set_shader_parameter("tramage", 0.45 if dedans else 1.0)
	post.set_shader_parameter("etal_mix", 0.45 if dedans else 1.0)  # lot 2 : étalonnage atténué sous terre
	_geler_exterieur(dedans)
	if dedans:
		env_sous_terre(_env)
	else:
		cycle._process(0.0)

## Réglages d'environnement sous terre (crypte ; la grotte y ajoute Grotte.ambiance). Aussi appliqué à une COPIE de l'environnement
## pour la caméra du préchauffage (PrechauffeRendu) : brume exponentielle, fond uni et pas de soleil = autres variantes de pipelines
## que dehors ; préchauffer avec l'environnement de dehors laissait 24 pipelines à compiler à la 1re image dans la grotte.
static func env_sous_terre(e: Environment) -> void:
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.0, 0.0, 0.0)
	e.glow_enabled = false
	e.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	e.ambient_light_color = Color(0.40, 0.45, 0.62)
	e.ambient_light_energy = 0.9
	e.fog_light_color = Color(0.03, 0.045, 0.08)
	e.fog_density = 0.028
	e.fog_height_density = 0.0
	e.fog_sky_affect = 1.0
	BrumePortee.appliquer(e, 4.0, 1.0)   # crypte : brume pleine à la portée de dessin (30 m)

## Copie de l'environnement de jeu réglée comme sous terre (préchauffage des lieux cachés).
func env_prechauffe() -> Environment:
	var e: Environment = _env.duplicate()
	env_sous_terre(e)
	return e

## Monde extérieur GELÉ sous terre (village, abords, villageois, draugrs et dragon de dehors, interactifs de surface) : plus de
## _process ni de physique pour eux (≈ -5 ms par image mesurés dans la crypte, -7 ms dans la grotte), mais leur COLLISION reste
## (un corps désactivé par process_mode ne quitte pas le monde physique : le terrain, la grotte et la crypte restent solides).
## Dégel à la sortie : les PNJ reprennent là où ils étaient. Seuls les nœuds en mode hérité sont touchés (les ennemis rendus
## paisibles ou désactivés par ailleurs ne sont jamais réveillés ici). Un ennemi de dehors qui est en pleine poursuite n'est pas gelé
## tout de suite (le HUD le compterait « en combat » pour toujours) : il est mis de côté (_gel_attente) et _process retente de le geler
## une fois par seconde. Ce nouvel essai ne refait PAS le tour du monde : le parcours complet (find_children sur tout l'arbre) coûtait
## ~35 ms et donnait sous terre une saccade régulière, une image par seconde.
var _gel_ext: Array = []
var _gel_ext_t := 0.0
var _gel_attente: Array = []

func _geler_exterieur(geler: bool) -> void:
	if not geler:
		for n in _gel_ext:
			if is_instance_valid(n):
				n.process_mode = Node.PROCESS_MODE_INHERIT
		_gel_ext.clear()
		_gel_attente.clear()
		return
	var cibles: Array = [village, dragon]
	for c in get_children():
		var sc: Script = c.get_script()
		if sc != null and sc.resource_path.get_file() == "abords_village.gd":
			cibles.append(c)
	cibles.append_array(get_tree().get_nodes_in_group("villageois"))
	_purger_registre()      # audit lot D : une instance libérée faisait planter la boucle typée (gel de dehors sauté)
	for d in draugrs.values():
		if is_instance_valid(d) and (d as Node).has_meta("exterieur"):
			cibles.append(d)
	var dedans: Array = [tertre, tertre.crypte, grotte_acces, grotte_acces.grotte, grotte, village]
	for c in find_children("*", "Node3D", true, false):    # interactifs et intérieurs de surface hors du village (feu, cercle…)
		var sc: Script = c.get_script()
		if sc != null and sc.resource_path.get_file() in ["interactif.gd", "interieur.gd"]:
			var sous := false
			for r in dedans:
				if r != null and r.is_ancestor_of(c):
					sous = true
					break
			if not sous:
				cibles.append(c)
	_geler_liste(cibles)

## Gèle les nœuds de `cibles` (mode hérité seulement) ; ceux qui sont en combat attendent dans _gel_attente.
func _geler_liste(cibles: Array) -> void:
	for n in cibles:
		if n == null or not is_instance_valid(n) or n in _gel_ext or n.process_mode != Node.PROCESS_MODE_INHERIT:
			_gel_attente.erase(n)
			continue
		if n.has_method("en_combat") and n.en_combat():
			if not n in _gel_attente:
				_gel_attente.append(n)
			continue
		_gel_attente.erase(n)
		n.process_mode = Node.PROCESS_MODE_DISABLED
		_gel_ext.append(n)

# --- draugrs ---------------------------------------------------------------------

func _draugr(type: String, x: float, z: float, dort: bool, lacet := 0.0, ident := "") -> CharacterBody3D:
	var d := creer_draugr(type, Vector3(x, hauteur(x, z) + 0.05, z), lacet, dort, {"ident": ident} if ident != "" else {})
	d.set_meta("exterieur", true)   # gelé sous terre (_geler_exterieur)
	return d

## Crée un draugr ; `options` règle ses propriétés (ident, echelle, vie_imposee, debout…) et les options de donjon documentées
## en tête de draugr.gd : patrouille (Array[Vector3] monde), archer, poste, degats_tir, reveil_evt, boss ("svanhild"|"hrafn"|"jarl").
func creer_draugr(type: String, position_: Vector3, lacet: float, dort: bool, options := {}) -> CharacterBody3D:
	var d := CharacterBody3D.new()
	d.set_script(DRAUGR)
	d.type = type
	d.dort = dort and not _arguments().has("reveiller")
	d.joueur = joueur
	d.hud = hud
	d.ident = _ident_de(options, type, true)
	d.quetes = quetes
	for cle in options:
		d.set(cle, options[cle])
	_enregistrer_ennemi(d)
	d.position = position_
	d.rotation.y = lacet
	d.mort.connect(func(id: String) -> void: quetes.signaler("tue:" + id))
	add_child(d)
	return d

## Crée un ennemi à IA propre (socle EnnemiBase : scripts/troll_givre_ia.gd, scripts/mage_nordique_ia.gd…) : mêmes branchements
## qu'un draugr (joueur, hud, quetes, ident) et enregistré dans `draugrs` : sa mort est sauvegardée (draugrs_morts) et signalée
## aux quêtes (« tue:<ident> »). `options` : propriétés posées avant add_child (vie_imposee, degats_imposes, dort…).
func creer_ennemi(script: Script, position_: Vector3, lacet: float, options := {}) -> CharacterBody3D:
	var d := CharacterBody3D.new()
	d.set_script(script)
	d.joueur = joueur
	d.hud = hud
	d.quetes = quetes
	d.ident = _ident_de(options, script.resource_path.get_file().get_basename(), false)
	for cle in options:
		d.set(cle, options[cle])
	_enregistrer_ennemi(d)
	d.position = position_
	d.rotation.y = lacet
	d.mort.connect(func(id: String) -> void: quetes.signaler("tue:" + id))
	add_child(d)
	return d

## Audit lot D : registre `draugrs` borné. Un ennemi LIBÉRÉ (cadavre retiré, plafond de ragdolls de Butin, dépouille retirée,
## morceau déchargé…) en sort à sa libération. Une simple sortie de l'arbre (reparentage) ne compte pas. Ceux qui retirent eux-mêmes
## leur entrée (faune, grotte, tertre) ne sont pas touchés (l'entrée n'est plus la leur).
## Étape 2 : sa MORT, elle, est notée à part (ennemis_morts), au signal `mort` : libérer un ennemi ne le tue plus dans la sauvegarde.
func _enregistrer_ennemi(d: Node) -> void:
	draugrs[d.ident] = d
	d.tree_exiting.connect(_sur_sortie_ennemi.bind(d))
	d.mort.connect(_sur_mort_ennemi.bind(d))

func _sur_sortie_ennemi(d: Node) -> void:
	if not d.is_queued_for_deletion():
		return
	var id := String(d.get("ident"))
	if draugrs.get(id) == d:
		draugrs.erase(id)
		if d.has_method("vivant") and not bool(d.call("vivant")) and _mort_persistante(d):
			ennemis_morts[id] = true   # mort CONSTATÉE (normalement déjà notée par _sur_mort_ennemi) ; un vivant libéré reste vivant

## Étape 2 : un ennemi enregistré meurt -> ensemble explicite des morts.
func _sur_mort_ennemi(id: String, d: Node) -> void:
	var cle := id if id != "" else String(d.get("ident")) if is_instance_valid(d) else ""
	if cle != "" and _mort_persistante(d):
		ennemis_morts[cle] = true

## Une mort à garder pour toujours ? Pas celle d'une bête sauvage de la faune (méta « faune_territoire » posée par Faune) :
## son territoire se repeuple, Faune la retire du registre à sa mort et sauve ses territoires à part (clé « faune »).
static func _mort_persistante(d: Variant) -> bool:
	return not (is_instance_valid(d) and d is Node and (d as Node).has_meta("faune_territoire"))

func est_mort(id: String) -> bool:
	return ennemis_morts.has(id)

func marquer_mort(id: String) -> void:
	if id != "":
		ennemis_morts[id] = true

## Rend un ennemi à la vie dans l'état du monde (mort du joueur sous terre : un gardien tué depuis la sauvegarde revient).
func oublier_mort(id: String) -> void:
	ennemis_morts.erase(id)

## Identifiants de DONNÉE des ennemis morts, à sauvegarder (« draugrs_morts ») : l'ensemble explicite ; les morts encore au registre
## (filet : mort constatée sur l'instance, pas déduite d'une absence) ; les morts relus que la crypte et la grotte n'ont pas
## (encore) refaits (morts_charges). Aucun identifiant n'est ajouté parce qu'une instance manque.
func liste_morts() -> Array:
	var r: Array = []
	for id in ennemis_morts:
		r.append(id)
	for id in draugrs:
		var d: Variant = draugrs[id]
		if is_instance_valid(d) and d.has_method("vivant") and not d.vivant() and _mort_persistante(d) and not ennemis_morts.has(id):
			r.append(id)
	for id in (tertre.morts_charges if tertre != null else []):        # gardiens du donjon tués dans une partie précédente et pas (encore) réapparus
		if not r.has(id):
			r.append(id)
	for id in (grotte_acces.morts_charges if grotte_acces != null else []):  # idem pour les bandits de la grotte
		if not r.has(id):
			r.append(id)
	return r

## Filet : entrées dont l'instance a été libérée sans passer par _sur_sortie_ennemi (free() direct) : retirées du registre. Étape 2 :
## PAS comptées mortes (on ne sait rien de leur état ; une vraie mort est déjà dans `ennemis_morts` par le signal).
func _purger_registre() -> void:
	for id in draugrs.keys():
		if not is_instance_valid(draugrs[id]):
			draugrs.erase(id)

## Étape 2 (P-2) : identifiant de DONNÉE d'un ennemi = options["ident"] (lieu / données : « bandit_4 », « cr_g4_mage »,
## « guerrier_0 » des DRAUGRS_SURFACE, IdsMonde.ident(lieu, local) pour les nouveaux), sinon le nom du boss (draugrs seulement) ;
## sinon un identifiant d'ORDRE « type_n », réservé aux tests et outils : averti en jeu, car il change avec l'ordre de création
## (avec des morceaux chargés selon le trajet, les morts sauvegardés désigneraient d'autres ennemis).
func _ident_de(options: Dictionary, prefixe: String, boss_permis: bool) -> String:
	if options.has("ident"):
		return String(options["ident"])
	if boss_permis and options.has("boss"):
		return String(options["boss"])
	if not Jeu.mode_outil() and not has_meta("test"):
		push_warning("Ennemi « %s » créé sans identifiant de donnée : identifiant d'ordre (voir IdsMonde)." % prefixe)
	return "%s_%d" % [prefixe, _numero_ident()]

## Numéro d'un identifiant d'ordre (tests et outils) : jusqu'ici `draugrs.size()`, qui redescendait quand une entrée sortait (faune,
## grotte, purge) et redonnait un identifiant déjà pris (l'ancien ennemi perdait son entrée).
func _numero_ident() -> int:
	_n_idents = maxi(_n_idents, draugrs.size())
	_n_idents += 1
	return _n_idents - 1

## Scripts des ennemis à IA propre cités par nom dans les données des lieux (grotte_donnees « ia », crypte_donjon extra « ia »).
const SCRIPTS_IA := {"troll_givre": "res://scripts/troll_givre_ia.gd", "mage_nordique": "res://scripts/mage_nordique_ia.gd",
	"loup": "res://scripts/bete_quat.gd", "araignee": "res://scripts/bete_quat.gd", "cerf": "res://scripts/bete_quat.gd",
	"biche": "res://scripts/bete_quat.gd", "renard": "res://scripts/bete_quat.gd"}

static func script_ia(nom: String) -> Script:
	assert(SCRIPTS_IA.has(nom), "ennemi à IA inconnu : " + nom)
	return load(SCRIPTS_IA[nom])

## Draugrs de la surface (faction « draugr », data/factions.json ; leurs postes sont audités par outils/test_factions.gd) :
## trois gardiens endormis au cercle de pierres, un guerrier debout à l'entrée, un rôdeur dans la forêt entre le feu et le cercle.
## [type, x, z, endormi, lacet, identifiant de donnée]
## Étape 2 : les identifiants sont écrits ICI (données) au lieu d'être tirés du rang de création ; ce sont EXACTEMENT ceux que le
## rang donnait (créés les premiers : 0 à 4), car l'identifiant sert aussi de graine (apparence, arme, bourse) et de clé de
## sauvegarde : le monde et les anciennes sauvegardes restent identiques.
const DRAUGRS_SURFACE := [
	["guerrier", CERCLE.x + 2.6, CERCLE.z + 1.2, true, 2.0, "guerrier_0"],
	["sbire", CERCLE.x - 2.2, CERCLE.z + 2.6, true, -0.6, "sbire_1"],
	["sbire", CERCLE.x + 0.6, CERCLE.z - 3.0, true, 3.4, "sbire_2"],
	["guerrier", CERCLE.x + 9.0, CERCLE.z + 9.0, false, 0.8, "guerrier_3"],
	["sbire", -16.0, -15.0, false, 0.6, "sbire_4"],
]

func _draugrs() -> void:
	add_child(preload("res://scripts/gel_distance.gd").new(self))   # HR-030 : draugrs de dehors gelés loin de tous les joueurs
	for i in DRAUGRS_SURFACE.size():
		var d: Array = DRAUGRS_SURFACE[i]
		var dr := _draugr(String(d[0]), float(d[1]), float(d[2]), bool(d[3]), float(d[4]), String(d[5]))
		if i == DRAUGRS_SURFACE.size() - 1:
			sbire = dr          # le rôdeur de la forêt (repris par les scènes de test et les captures)
			if aides != null:
				aides.guide_cible = dr   # c'est lui, isolé entre le feu et le cercle, le draugr du premier combat guidé (aides.gd)
		else:
			await _souffle()

## Bêtes et faune Quaternius (BeteQuat, persos/quaternius_jeu 2026-11-04) posées à quelques endroits logiques de la surface :
## une meute de loups dans la forêt entre le feu et le cercle de pierres, un cerf et deux biches qui broutent au champ nord (F3,
## lisière du bois, au-dessus de la ferme B), un renard au bord du champ de la ferme A. Les araignées sont dans la grotte (grotte_donnees, « ia »). `--persos-anciens` / `--sans-betes` : aucune.
## Positions fixes pour l'instant ; le futur système d'apparition par biome / jour-nuit tirera dans BeteQuat.ESPECES.
const BETES := [
	# [espèce, ident, x, z, lacet°, meute]
	["loup", "loup_bois_a", -14.0, -27.0, 40.0, "bois"],
	["loup", "loup_bois_b", -11.5, -29.5, 70.0, "bois"],
	["loup", "loup_bois_c", -16.5, -30.0, 20.0, "bois"],
	["cerf", "cerf_pre", 61.0, -9.5, 200.0, ""],
	["biche", "biche_pre_a", 64.0, -6.5, 160.0, ""],
	["biche", "biche_pre_b", 58.5, -5.0, 230.0, ""],
	["renard", "renard_fermes", 82.0, 33.5, 120.0, ""],
]
## Animaux DOMESTIQUES du village (gen/animaux 2026-11-04) : vaches et taureau dans l'enclos d'Ylva (66,5 ; 41,3), chevaux et âne dans le second enclos
## (73,3 ; 41,3, village.gd, plat à l'est du premier), husky devant la maison des chasseurs. Paisibles : broutent, errent dans un petit rayon, ne
## fuient que blessés. `-- --animaux-anciens` (ou `--persos-anciens` / `--sans-betes`) : aucun.
const DOMESTIQUES := [
	# [espèce, ident, x, z, lacet°, rayon d'errance]
	["vache", "vache_enclos_a", 65.7, 40.0, 100.0, 0.9],
	["vache", "vache_enclos_b", 66.0, 43.3, 250.0, 0.9],
	["taureau", "taureau_enclos", 66.9, 41.6, 60.0, 0.8],
	["cheval", "cheval_pre", 72.2, 40.2, 30.0, 1.2],
	["cheval_blanc", "cheval_blanc_pre", 74.6, 42.4, 200.0, 1.0],
	["ane", "ane_pre", 73.4, 43.4, 120.0, 0.8],
	["husky", "husky_chasseurs", 59.0, 32.2, 150.0, 2.0],
]
const BETE := preload("res://scripts/bete_quat.gd")

func _animaux_anciens() -> bool:
	return _arguments().has("animaux-anciens")

## Faune vivante (scripts/faune.gd) : bêtes sauvages par biome et par heure, domestiques qui rentrent le soir et dorment, husky suiveur.
## `-- --faune-fixe` : retour aux positions fixes BETES / DOMESTIQUES ci-dessus (comparaison avant/après).
var faune: Faune = null

func _faune_vivante() -> void:
	faune = Faune.new()
	faune.monde = self
	faune.joueur = joueur
	faune.cycle = cycle
	faune.registre = draugrs
	faune.complet = _paisible()
	faune.hauteur_de = hauteur
	faune.fabrique = func(espece: String, pos: Vector3, lacet: float, options: Dictionary) -> Node:
		return creer_ennemi(BETE, pos, lacet, options)
	faune.accepte = func(x: float, z: float) -> bool:
		return not Vegetation.exclu_decor(x, z) and Vegetation.pente(self, x, z) < 0.45
	add_child(faune)
	faune.demarrer()

func _betes() -> void:
	if PersosQuat.anciens() or _arguments().has("sans-betes"):
		return
	if not _arguments().has("faune-fixe"):
		_faune_vivante()
		await _souffle()
		return
	for b: Array in BETES:
		var x: float = b[2]
		var z: float = b[3]
		var opts := {"espece": b[0], "ident": b[1]}
		if String(b[5]) != "":
			opts["meute"] = b[5]
		var e := creer_ennemi(BETE, Vector3(x, hauteur(x, z) + 0.05, z), deg_to_rad(float(b[4])), opts)
		if _paisible():
			e.process_mode = Node.PROCESS_MODE_DISABLED
	if not _animaux_anciens():
		for b: Array in DOMESTIQUES:
			var x: float = b[2]
			var z: float = b[3]
			var e := creer_ennemi(BETE, Vector3(x, hauteur(x, z) + 0.05, z), deg_to_rad(float(b[4])), {"espece": b[0], "ident": b[1], "rayon_errance": float(b[5])})
			if _paisible():
				e.process_mode = Node.PROCESS_MODE_DISABLED
	await _souffle()

func _neige() -> void:
	var graine := int(_arguments()["graine-neige"]) if _arguments().has("graine-neige") else -1
	if PixelFxLoin.neige():   # --pixelfx : flocons PixelFX (scripts/fx/pixel_fx_neige.gd), sinon la neige du jeu
		neige = PixelFxNeige.creer(graine)
	else:
		neige = preload("res://scripts/neige.gd").creer(graine)   # scripts/neige.gd
	add_child(neige)
	neige.global_position = joueur.global_position + Vector3(0, 10, 0)
	EnvEssais.installer(self)   # essais d'environnement (options --env-*, rien sans elles) : scripts/env/env_essais.gd
	EnvMaison.installer(self)   # environnement v2 (--env-maison : vent visible, nuée de chauves-souris), rien sans l'option : scripts/env/env_maison.gd
	meteo = Meteo.installer(self)   # météo dynamique (option Affichage, --meteo=<état>, --sans-meteo) : scripts/meteo/meteo.gd
	PixelCritters.installer(self)   # petites bêtes d'ambiance en sprites PixelFX (corbeaux, lièvres, rats, phalènes, poissons) : option « Petites bêtes », --sans-critters

var inventaire_ui: InventaireMains
var fenetre_butin: FenetreButin
var marchand: Marchand
var services: ServicesPnj
var objets_vivants: ObjetsVivants
func _interface() -> void:
	calque = CanvasLayer.new()
	add_child(calque)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post = ShaderMaterial.new()
	post.shader = POST
	post.set_shader_parameter("fondu_psx", String(_arguments().get("fondu-psx", "1")) != "0")   # --fondu-psx=0 : ancien fondu multiplicatif
	rect.material = post
	calque.add_child(rect)
	hud = Control.new()   # aide des touches : cartouche du HUD (lot L7, 60 s puis F1 ; hud.demarrer en fin de chargement)
	hud.set_script(HUD)
	hud.joueur = joueur
	hud.monde = self   # boussole : lieux et cible de quête lus dans le registre Lieux (scripts/rpg/lieux.gd), comme l'onglet Carte
	calque.add_child(hud)
	joueur.avis.connect(hud.avis)   # surcharge du sac (joueur.gd)
	aides = Aides.new()   # bulles d'aide contextuelles, une fois chacune (scripts/aides.gd) ; actives en fin de chargement
	aides.hud = hud
	aides.joueur = joueur
	calque.add_child(aides)
	narration = Narration.new()   # prologue de la nouvelle partie et fin du premier chapitre (scripts/narration.gd)
	narration.joueur = joueur
	calque.add_child(narration)
	hud.lieu_nomme(Vector3(VILLAGE.x, h_village, VILLAGE.z), 30.0, "Skarnholt")   # lot L7 : annonces « Lieu découvert »
	hud.lieu_nomme(Vector3(CERCLE.x, hauteur(CERCLE.x, CERCLE.z), CERCLE.z), 12.0, "Cercle des pierres runiques")
	inventaire_ui = InventaireMains.new()   # inventaire des deux mains (I) : scripts/inventaire_mains.gd
	inventaire_ui.joueur = joueur
	inventaire_ui.hud = hud
	add_child(inventaire_ui)
	fenetre_butin = FenetreButin.new()   # lot L3 : fenêtre de butin (coffres, corps) : scripts/fenetre_butin.gd
	fenetre_butin.joueur = joueur
	fenetre_butin.hud = hud
	add_child(fenetre_butin)
	marchand = Marchand.new()   # lot L8 : boutique de Brodd et de Grima (option « Commercer » du dialogue) : scripts/marchand.gd
	marchand.joueur = joueur
	marchand.hud = hud
	marchand.monde = self
	add_child(marchand)
	services = ServicesPnj.new()   # lot E RPG : coffre sûr ↔ sac, forge de Brodd, maison, réinitialisation (scripts/rpg/services_pnj.gd)
	services.joueur = joueur
	services.hud = hud
	services.monde = self
	add_child(services)
	var pause := CanvasLayer.new()   # menu pause (Échap) : scripts/menu_pause.gd
	pause.set_script(preload("res://scripts/menu_pause.gd"))
	pause.monde = self
	add_child(pause)
	if _arguments().has("sans-ps1"):
		_basculer_ps1()
	if not Jeu.mode_outil():
		Graphismes.appliquer_ombres(get_tree())   # portée des ombres choisie dans les options

func _basculer_ps1() -> void:
	var actif: bool = not post.get_shader_parameter("actif")
	post.set_shader_parameter("actif", actif)
	Palette.regler_ps1(actif)

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_P:
		if OS.is_debug_build():   # bascule de l'effet PS1 : outil de développement, absent du jeu exporté
			_basculer_ps1()
	elif e.is_action_pressed("sauvegarde_rapide", false):
		if sauvegarder(Sauvegardes.emplacement_rapide()):
			hud.avis("Partie sauvegardée (%s)" % Sauvegardes.nom(Sauvegardes.actif).to_lower())
		else:
			hud.avis("Sauvegarde impossible" + (" : " + sauvegarde_bloquee if sauvegarde_bloquee != "" else ""))
	elif e.is_action_pressed("chargement_rapide", false):
		# on relance le jeu plutôt que la scène : recréer le monde dans le même
		# processus fait planter Godot (modèles importés rechargés en double)
		if FileAccess.file_exists(fichier_sauvegarde()):
			Jeu.relancer("continuer")   # l'écran titre du processus relancé charge aussitôt la partie

func _exit_tree() -> void:
	_suivre_autosauvegarde(true)   # une autosauvegarde en fil se termine avant la sortie
	for v in _pnj_differes:   # villageois jamais nés (monde quitté avant leur naissance)
		if is_instance_valid(v):
			v.free()
	_pnj_differes.clear()
	CachePersos.ecrire_en_attente()   # corps bâtis pendant le chargement, rangés pour les lancements suivants (différé : cache_persos.gd)
	Palette.vider()
	TexturesBati.vider()
	Humain.vider()
	Sons.vider()
	# rappels réseau (lambdas du monde, du tertre…) gardés en statique ou dans les autoloads : lâchés tant que leurs scripts vivent,
	# sinon le nettoyage du moteur après quit() plante (code de sortie 5 = 0xC0000005, depuis le multijoueur lots 0-2)
	ReseauLieux.vider()
	ConversationsCoop.vider_rappels()
	MarchandCoop.vider_rappels()
	var rejoindre := get_node_or_null("/root/Rejoindre")
	if rejoindre != null:
		rejoindre.call("retirer_contributeur", "monde")

func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_WM_CLOSE_REQUEST and not _arguments().has("capture"):
		sauvegarder()

# --- sauvegarde ------------------------------------------------------------------

## Sauvegarde automatique (emplacement « automatique », jamais celui du joueur) : toutes les 10 minutes de jeu, à l'entrée et à la
## sortie d'un donjon, à la porte d'une maison et à la fin d'une quête. Elle attend la fin d'un combat, un dialogue ou un menu ouvert.
const INTERVALLE_AUTOSAUVEGARDE := 600.0
var _autosauvegarde_demandee := ""
var _attente_autosauvegarde := 0.0
## Dernière sauvegarde automatique réussie (texte du moment, tests et affichage).
var derniere_autosauvegarde := ""
signal autosauvegarde_faite(raison: String)

## Demande une sauvegarde automatique : faite dès que c'est possible (hors combat). `delai` : secondes d'attente avant la première tentative
## (laisse finir la téléportation d'une entrée de donjon).
func demander_autosauvegarde(raison: String, delai := 0.0) -> void:
	if _autosauvegarde_demandee == "":
		_autosauvegarde_demandee = raison
		_attente_autosauvegarde = delai

## Vrai si l'on peut figer la partie sans danger : vivant, monde prêt, aucun ennemi en combat, ni dialogue ni menu ouvert.
func _autosauvegarde_possible() -> bool:
	if joueur == null or joueur.mort or bool(joueur.get("en_dialogue")) or PauseCoop.en_pause(get_tree()) or not pret:
		return false
	if not ecriture_permise():
		return false
	return not en_combat()

## Un ennemi poursuit ou attaque le joueur (même critère que le HUD des raccourcis).
func en_combat() -> bool:
	for n in get_tree().get_nodes_in_group("ennemis"):
		if is_instance_valid(n) and n.has_method("en_combat") and n.en_combat():
			return true
	return false

## `asynchrone` (chemin du jeu, _process) : l'écriture du fichier (fichier temporaire, relecture vérifiée, renommage : 10 à 15 ms mesurés,
## 75-85 % de la sauvegarde) part dans un fil ; le contenu (export + texte JSON, ~3 ms) est figé ici sur le fil principal, comme avant.
## Signal, avis et `derniere_autosauvegarde` quand le fichier est écrit (quelques images plus tard). Appel direct (tests) : synchrone.
## `--sans-opti-sauvegarde` : tout sur le fil principal (avant).
func autosauvegarder(asynchrone := false) -> bool:
	if _sauv_fil >= 0:
		return false        # une écriture est encore en cours : la demande reste posée (nouvel essai dans 2 s)
	var raison := _autosauvegarde_demandee if _autosauvegarde_demandee != "" else "manuelle"
	_autosauvegarde_demandee = ""
	if joueur == null or joueur.mort or not ecriture_permise():
		return false
	if asynchrone and not _arguments().has("sans-opti-sauvegarde") and not _invite_coop() and not _monde_miroir:
		var chemin := Sauvegardes.fichier(Sauvegardes.AUTO)
		var texte := _texte_partie()
		_sauv_resultat = [ERR_BUSY, raison, chemin]
		var res := _sauv_resultat
		_sauv_fil = WorkerThreadPool.add_task(func() -> void: res[0] = Sauvegardes.ecrire(chemin, texte, Migration.VERSION), false, "autosauvegarde")
		return true
	var ok := sauvegarder(Sauvegardes.AUTO)
	if ok:
		_autosauvegarde_finie(raison)
	return ok

var _sauv_fil := -1           # tâche d'écriture de l'autosauvegarde en cours (-1 : aucune)
var _sauv_resultat: Array = []   # [Error, raison, chemin] (le fil n'écrit que l'indice 0)

func _autosauvegarde_finie(raison: String) -> void:
	derniere_autosauvegarde = raison
	autosauvegarde_faite.emit(raison)
	if hud != null:
		hud.avis("Sauvegarde automatique")

## Fin d'une écriture en fil : à appeler du fil principal (chaque image) ; `attendre` : bloque jusqu'à la fin (sortie du monde).
func _suivre_autosauvegarde(attendre := false) -> void:
	if _sauv_fil < 0 or (not attendre and not WorkerThreadPool.is_task_completed(_sauv_fil)):
		return
	WorkerThreadPool.wait_for_task_completion(_sauv_fil)
	_sauv_fil = -1
	var err: int = _sauv_resultat[0]
	if err == OK:
		_autosauvegarde_finie(String(_sauv_resultat[1]))
	else:
		push_warning("Sauvegarde impossible (%s) : %s" % [error_string(err), _sauv_resultat[2]])

## Écrit la partie. `emplacement` : -1 = l'emplacement en cours (Sauvegardes.actif), 0 = automatique, 1 à 3 = manuels.
## Un emplacement manuel devient l'emplacement en cours ; l'automatique, non, et ne fait pas de copie de secours.
## Renvoie vrai si le fichier est écrit (écriture atomique : Sauvegardes.ecrire).
func sauvegarder(emplacement := -1) -> bool:
	if joueur == null or joueur.mort:
		return false
	if not ecriture_permise():
		push_warning("Sauvegarde refusée : " + (sauvegarde_bloquee if sauvegarde_bloquee != "" else "la partie n'est pas encore entièrement chargée"))
		return false
	_suivre_autosauvegarde(true)   # audit E-08 : une autosauvegarde en fil (contenu plus ancien) ne doit pas finir APRÈS celle-ci
	if emplacement < 0:
		emplacement = Sauvegardes.actif
	if _invite_coop() or _monde_miroir:   # coop, invité : le monde n'est pas à lui ; seul SON personnage est sauvegardé (chez lui)
		_monde_miroir = true
		return sauvegarder_personnage()
	var chemin := Sauvegardes.fichier(emplacement)
	var err := Sauvegardes.ecrire(chemin, _texte_partie(), Migration.VERSION)   # E-10 : jamais par-dessus un fichier d'un exe plus récent
	if err != OK:
		push_warning("Sauvegarde impossible (%s) : %s" % [error_string(err), chemin])
		return false
	if emplacement != Sauvegardes.AUTO:
		Sauvegardes.actif = emplacement
		Jeu.copie_secours(chemin)   # copie de secours (dossier choisi dans les options ; échec = simple avertissement)
	return true

## Audit lot S : vrai si l'on peut écrire la partie : chargement allé jusqu'au bout (E-01), aucun refus de chargement (E-06),
## pas de fichier d'une version plus récente (E-10), pas de reconnexion coop en cours (B-06 : le monde est alors celui de l'hôte).
func ecriture_permise() -> bool:
	if not partie_relue or sauvegarde_bloquee != "":
		return false
	var res := Resilience.instance()
	return res == null or not res.reconnexion_en_cours

## Texte JSON de la partie (monde + personnage local). Audit E-13 (mesuré, Godot 4.7.2) : JSON.stringify écrit NaN en `null`
## et INF en `1e99999` ; le fichier se relit, mais un `null` à la place d'un nombre (position, vie, heure…) faisait échouer
## l'import (float(null)) ou refuser la position. Les valeurs non finies sont donc remplacées par 0 avant l'écriture.
func _texte_partie() -> String:
	return JSON.stringify(Sauvegardes.assainir(SauvegardeMulti.fusionner(exporter_monde(), exporter_personnage())), "\t")

## Bloque toute écriture de partie pour la session, avec la raison (affichée au joueur).
func _bloquer_sauvegarde(raison: String) -> void:
	sauvegarde_bloquee = raison
	push_warning("Sauvegarde bloquée : " + raison)
	_avis_joueur(raison)

## Le MONDE : tout ce qui appartient à la partie et non à un joueur (voir SauvegardeMulti.CLES_PERSONNAGE pour le partage des clés).
func exporter_monde() -> Dictionary:
	var liste := liste_morts()   # étape 2 : ensemble explicite des morts (plus « libéré = mort »)
	return {
		"version": Migration.VERSION,   # 2 : RPG (docs/RPG.md §7) ; les v1 sont migrées à la lecture (Migration)
		"heure": cycle.heure,
		"jour": cycle.jour,
		"quetes": quetes.exporter(),
		"herse": tertre._herse_ouverte if tertre != null else false,
		"dragon_vaincu": dragon_vaincu,
		"draugrs_morts": liste,
		"vie": vie.exporter() if vie != null else {},
		"sommeil": sommeil.exporter() if sommeil != null else {},   # bonus « reposé » en cours, lits loués   # lot vie_pnj : l'emploi du temps recalcule tout depuis l'heure ; seul le compteur d'alarmes est gardé
		"faune": faune.exporter() if faune != null else {},   # heures de jeu et territoires dépeuplés (Faune : repeuplement lent)
		"butin": ButinTables.exporter(),   # graine du monde, contenants pillés, uniques pris (docs/BUTIN.md)
		"marchands": Marchand.exporter(),  # lot L8 : heures de jeu écoulées, stock et bourse de chaque marchand (docs/BUTIN.md §9)
		"objets_vivants": ObjetsVivants.exporter(),   # petits objets de décor : pris (heure de jeu) et déplacés (position)
	}

## Le PERSONNAGE du joueur local (lot 5b) : tout ce qui le suit d'une partie à l'autre.
func exporter_personnage() -> Dictionary:
	var parles := []
	for v in _tous_les_villageois():
		if v.get("deja_parle"):
			parles.append(v.donnees.get("id", ""))
	var p := {
		"joueur": {
			"position": [joueur.position.x, joueur.position.y, joueur.position.z],   # position de retour
			"lacet": joueur.rotation.y, "vie": joueur.vie, "vigueur": joueur.vigueur,
			"apparence": joueur.apparence,   # joueur_base : corps choisi en début de partie (homme / femme)
		},
		"progression": joueur.progression.exporter(),   # niveau, points, attributs, perks, compétences (noms canoniques)
		"equipement_corps": joueur.equipement_corps.exporter(),
		"stockage": Stockage.exporter(),   # coffres sûrs (Grima, maison) : lot E
		"aides_vues": aides.exporter(),   # bulles d'aide déjà montrées (absent des anciennes sauvegardes : tout est considéré vu)
		"inventaire": joueur.inventaire.exporter(),
		"test_butin_fait": _test_butin_fait,   # --test-butin : le sac n'est rempli qu'une fois par partie
		"magie": joueur.mains.magie.exporter() if joueur.mains.get("magie") != null else {},   # mains, sorts connus, mana (docs/MAGIE.md)
		"villageois_parles": parles,
		"crime": crime.exporter() if crime != null else {},   # primes, réputation, hostilité de la garde, objets volés, PNJ tués
		"rangs": rangs.exporter() if rangs != null else {},   # réputation et rang par faction jouable (absent des anciennes parties : non membre partout)
		"lieux_vus": hud.lieux_vus.keys(),   # lot L7 : lieux déjà annoncés (« Lieu découvert »)
		"menu": inventaire_ui.exporter_menu() if inventaire_ui != null else {},   # favoris du Sac (menu du personnage)
	}
	var avancees: Array = quetes.exporter_avancees() if quetes != null else []
	if not avancees.is_empty():
		p["quetes_avancees"] = avancees   # lot Q (COOP #5) : récompenses de quête créditées pendant une coupure (clé absente si vide)
	return p

## Coop : pose le gestionnaire d'avatars (état des joueurs à 20 Hz, équipement, nom). Même parent et même nom sur toutes les machines (RPC par chemin).
## Inerte en solo (hors ligne).
func _installer_avatars_coop() -> void:
	var r := get_node_or_null("/root/Reseau")   # résolu à l'exécution : monde.gd est préchargé par des tests en `-s`
	if r == null or not bool(r.call("est_en_ligne")) or get_node_or_null("AvatarsCoop") != null or joueur == null:
		return
	AvatarsCoop.installer(self, joueur, String(r.get("nom_joueur")))

## Le gestionnaire d'avatars n'était posé qu'à la construction du monde, en ligne : un monde bâti hors ligne puis connecté n'avait
## aucun avatar (personne ne se voyait). On le pose aussi dès qu'un joueur se connecte (idempotent).
func _installer_avatars_a_la_connexion() -> void:
	var r := get_node_or_null("/root/Reseau")
	if r == null:
		return
	if r.has_signal("joueur_connecte") and not r.is_connected("joueur_connecte", _sur_joueur_connecte):
		r.connect("joueur_connecte", _sur_joueur_connecte)
	if r.has_signal("connexion_reussie") and not r.is_connected("connexion_reussie", _installer_avatars_coop_differe):
		r.connect("connexion_reussie", _installer_avatars_coop_differe)

func _sur_joueur_connecte(_id: int) -> void:
	_installer_avatars_coop.call_deferred()

func _installer_avatars_coop_differe() -> void:
	_installer_avatars_coop.call_deferred()

## Coop, invité : écrit SON personnage (user://personnages/<nom>.json). Renvoie vrai si le fichier est écrit.
## Audit E-02/B-02 : jamais par-dessus le VRAI personnage tant que l'hôte ne l'a pas accepté (sans réponse, refus) : le
## personnage neuf joué en attendant va dans <nom>.nouveau.json et la fonction renvoie faux.
func sauvegarder_personnage() -> bool:
	if joueur == null or joueur.mort or not pret or not partie_relue:
		return false
	var res := Resilience.instance()
	if res != null and res.reconnexion_en_cours:
		return false
	var r := get_node_or_null("/root/Reseau")
	var nom := String(r.get("nom_joueur")) if r != null else "Joueur"
	var app := get_node_or_null("ApportPersonnage") as ApportPersonnage
	var permis := app.ecriture_permise(nom) if app != null else not SauvegardeMulti.personnage_existe(nom)
	var perso := MarchandCoop.avec_reserves(exporter_personnage())   # audit lot C2 : objets réservés par une vente sans réponse encore au sac
	if not permis:
		var e2 := SauvegardeMulti.ecrire_personnage(nom, perso, true)
		push_warning("Personnage de %s non confirmé par l'hôte : fichier existant gardé, partie écrite dans %s (%s)" % [nom, SauvegardeMulti.chemin_personnage(nom, true), error_string(e2)])
		return false
	var err := SauvegardeMulti.ecrire_personnage(nom, perso)
	if err != OK:
		push_warning("Sauvegarde du personnage impossible (%s)" % error_string(err))
	return err == OK

## Vrai si cette machine est un INVITÉ d'une partie coop en cours (le monde et son fichier appartiennent à l'hôte).
func _invite_coop() -> bool:
	var r := get_node_or_null("/root/Reseau")   # résolu à l'exécution : monde.gd est préchargé par des tests en `-s`
	# audit lot C (B-06) : aussi pendant la reconnexion (hôte perdu : Reseau se croit en solo, le monde reste le miroir de l'hôte)
	return r != null and ((bool(r.call("est_en_ligne")) and not bool(r.call("est_hote"))) or bool(r.get("monde_miroir_orphelin")))

## --test-butin (ou Jeu.PERIODE_TEST_EQUIPEMENT sur une NOUVELLE partie) : remplit le sac (pièces, toutes les armes, armures et bijoux
## du registre, flèches, tous les tomes de sorts). Les sorts, eux, ne sont PAS donnés : même règle pour l'hôte, les invités et la solo
## (sorts de départ de inventaire.json, puis lecture des tomes du sac) ; avant le 2026-12-01 un apprendre_tout() ici donnait tous les sorts au seul hôte
## (un invité les perdait dès que son personnage était importé).
## Une seule fois par partie (drapeau « test_butin_fait » dans la sauvegarde) : pas de doublons au rechargement.
var _test_butin_fait := false
func _test_butin() -> void:
	if not Jeu.test_butin() or _test_butin_fait:
		return
	if not Jeu.test_butin_argument() and not Jeu.nouvelle_partie:   # période de test : seulement une nouvelle partie (pas une sauvegarde chargée)
		return
	_test_butin_fait = true
	var inv: Inventaire = joueur.inventaire
	inv.pieces += 5000
	var armures = JSON.parse_string(FileAccess.get_file_as_string("res://data/objets/armures.json"))
	if armures is Dictionary:
		for id in armures.get("objets", {}):
			inv.ajouter(String(id))
	for id in Inventaire.ids_connus():   # intégration n°3 : toutes les armes (catalogue, uniques, arc), armures et bijoux, une fois chacun
		if Inventaire.categorie_de(id) in ["arme", "armure", "bijou"] and not inv.a(id):
			inv.ajouter(id)
	if Inventaire.connu("fleche"):
		inv.ajouter("fleche", 100)
	for id in Inventaire.OBJETS:   # tomes : fiches dont l'effet apprend un sort
		var effets = Inventaire.OBJETS[id].get("effets", {})
		if effets is Dictionary and effets.has("apprendre"):
			inv.ajouter(String(id))
	inv.capacite_bonus += 10000.0
	if hud != null:
		hud.avis("Mode test : toutes les armes et armures sont dans le sac (I)")

## Audit lot S (E-06/B-07) : chargement transactionnel minimal. Le fichier est lu et VALIDÉ (JSON, version, types des clés
## principales ; .tmp / .bak en secours : Sauvegardes.lire_partie) AVANT tout import. Refusé : rien n'est importé et plus rien
## n'est écrit dans cette session (le fichier reste tel quel). Un import interrompu à mi-chemin (erreur de script) bloque aussi
## l'écriture : une partie à moitié relue n'est jamais réécrite par l'autosauvegarde ou la fermeture. Renvoie vrai si la partie
## est relue (ou s'il n'y avait rien à relire).
func charger() -> bool:
	partie_relue = false
	if _invite_coop():
		_monde_miroir = true
		partie_relue = true
		return true   # invité : pas de fichier de partie ; son personnage vient de son fichier personnage (ApportPersonnage)
	var chemin := fichier_sauvegarde()
	var lu := Sauvegardes.lire_partie(chemin)
	if bool(lu["absent"]):
		partie_relue = true
		return true
	if not bool(lu["ok"]):
		_bloquer_sauvegarde("Sauvegarde illisible (%s) : partie non chargée, rien ne sera écrit dans cette session." % String(lu["raison"]))
		partie_relue = true
		return false
	if String(lu["recuperation"]) != "":   # LOT_S2 : toute récupération (temporaire, .bak, .bak2) est signalée, jamais silencieuse
		_avis_joueur("Sauvegarde abîmée : copie de secours chargée")
	var d: Dictionary = lu["donnees"]   # déjà migré (v1 -> v2)
	var etapes: Array = []
	var releve := _ErreursImport.new()
	OS.add_logger(releve)
	etapes.append(_importer_personnage_corps(d))    # d'abord le personnage (position, sac…), dont dépendent la grotte et le butin
	etapes.append(importer_monde(d))
	etapes.append(_importer_personnage_social(d))   # puis ce qui parle aux PNJ restaurés (prime, rangs, dialogues vus)
	OS.remove_logger(releve)
	erreurs_chargement = releve.erreurs
	var complet := erreurs_chargement.is_empty()   # une erreur À N'IMPORTE QUELLE PROFONDEUR d'un importeur (LOT_S2)
	for e: Variant in etapes:
		complet = complet and e is bool and e == true   # une fonction interrompue par une erreur de script ne renvoie pas vrai
	if not complet:
		push_warning("Chargement incomplet : %s" % str(erreurs_chargement))
		_bloquer_sauvegarde("Chargement incomplet : la partie n'est pas réécrite (fichier d'origine gardé intact).")
	if bool(lu["version_future"]):
		_bloquer_sauvegarde("Sauvegarde d'une version plus récente du jeu : lecture seule, rien ne sera écrit.")
	partie_relue = true
	return sauvegarde_bloquee == ""

## Relit le MONDE d'un dictionnaire de sauvegarde (déjà migré). Idempotent ; ignore les clés du personnage.
func importer_monde(d: Dictionary) -> bool:
	cycle.heure = _nombre(d.get("heure"), cycle.heure)
	cycle.jour = maxi(1, int(_nombre(d.get("jour"), 1)))   # ancienne sauvegarde : jour 1
	ButinTables.importer(_dico(d.get("butin")))
	preload("res://scripts/butin.gd").restaurer(self, joueur, hud)      # corps fouillables d'ennemis tués (objets laissés)
	Marchand.importer(_dico(d.get("marchands")))
	ObjetsVivants.importer(_dico(d.get("objets_vivants")))   # après l'horloge des marchands (réassort des étals)
	if marchand != null:
		marchand.recaler_horloge()
	dragon_vaincu = d.get("dragon_vaincu") == true or (Sauvegardes.nombre_fini(d.get("dragon_vaincu")) and d["dragon_vaincu"] != 0)
	quetes.importer(_dico(d.get("quetes")))
	_actualiser_uniques_village()      # L9 : épée de la forge selon la quête et le butin relus
	if tertre != null: tertre.restaurer(d.get("herse") == true or (Sauvegardes.nombre_fini(d.get("herse")) and d["herse"] != 0))
	var morts_lus: Array = d["draugrs_morts"] if d.get("draugrs_morts") is Array else []
	if grotte_acces != null:
		grotte_acces.morts_charges = morts_lus.duplicate()
		grotte_acces.restaurer()      # sauvegardé dans la grotte : on y revient (position du fichier)
	if tertre != null: tertre.morts_charges = morts_lus.duplicate()      # le donjon de la crypte ne refait pas ceux-là
	for id in morts_lus:
		if id is String or id is StringName:
			ennemis_morts[String(id)] = true   # étape 2 : ensemble explicite (Migration.normaliser_morts a déjà appliqué les alias)
		if draugrs.has(id):
			draugrs[id].queue_free()
			draugrs.erase(id)
	if faune != null:
		faune.importer(_dico(d.get("faune")))
	if vie != null and d.get("vie") is Dictionary:
		vie.restaurer(d["vie"])
	if sommeil != null:
		sommeil.restaurer(d.get("sommeil", {}) if d.get("sommeil") is Dictionary else {})
	return true

## Relit le PERSONNAGE du joueur local (dictionnaire de sauvegarde, ou dictionnaire de personnage seul). `position` : faux pour un
## invité, qui apparaît près de l'hôte au lieu de sa position de retour.
func importer_personnage(d: Dictionary, position := true) -> void:
	_importer_personnage_corps(d, position)
	_importer_personnage_social(d)

## Dictionnaire / tableau d'une clé, ou vide si la clé manque ou n'a pas le bon type (audit E-06 : relecture tolérante).
static func _dico(v: Variant) -> Dictionary:
	return v if v is Dictionary else {}

static func _tableau(v: Variant) -> Array:
	return v if v is Array else []

## Nombre fini lu, sinon `defaut` (null d'un ancien NaN, texte, INF : audit E-13).
static func _nombre(v: Variant, defaut: float) -> float:
	return float(v) if Sauvegardes.nombre_fini(v) else defaut

func _importer_personnage_corps(d: Dictionary, position := true) -> bool:
	var j := _dico(d.get("joueur"))
	var p := _tableau(j.get("position"))
	if position and p.size() == 3 and Sauvegardes.nombre_fini(p[0]) and Sauvegardes.nombre_fini(p[1]) and Sauvegardes.nombre_fini(p[2]):
		joueur.position = Vector3(p[0], p[1] + 0.2, p[2])
		if village != null: joueur.position = village.position_sure(joueur.position)   # C7b : sauvé dans l'ancien village (bâtiment, rivière, sous le sol) → point sûr
	if position:
		joueur.rotation.y = _nombre(j.get("lacet"), joueur.rotation.y)
	joueur.vie = _nombre(j.get("vie"), joueur.vie_max)
	joueur.vigueur = _nombre(j.get("vigueur"), joueur.vigueur_max)
	if Jeu.apparence_arg() == "":   # joueur_base : partie sans choix (anciennes sauvegardes) = homme
		joueur.definir_apparence(String(j.get("apparence", JoueurBase.DEFAUT)))
	joueur.progression.importer(_dico(d.get("progression")))
	joueur.inventaire.importer(_dico(d.get("inventaire")))
	_test_butin_fait = d.get("test_butin_fait") == true or (Sauvegardes.nombre_fini(d.get("test_butin_fait")) and d["test_butin_fait"] != 0)
	joueur.equipement_corps.importer(_dico(d.get("equipement_corps")))   # après le sac (objets portés = objets du sac)
	Stockage.importer(_dico(d.get("stockage")))
	if inventaire_ui != null:
		inventaire_ui.importer_menu(d.get("menu", {}))   # favoris du Sac (absents des anciennes sauvegardes : aucun)
	if joueur.mains.get("magie") != null:
		joueur.mains.magie.importer(_dico(d.get("magie")))
	if d.get("aides_vues") is Array:
		aides.importer(d["aides_vues"])
	else:
		aides.tout_vu()
	for nom in _tableau(d.get("lieux_vus")):
		hud.lieux_vus[String(nom)] = true
	return true

func _importer_personnage_social(d: Dictionary) -> bool:
	if crime != null:
		crime.restaurer(d["crime"] if d.get("crime") is Dictionary else {})
	if rangs != null:
		rangs.restaurer(d["rangs"] if d.get("rangs") is Dictionary else {})
	var parles := _tableau(d.get("villageois_parles"))
	for v in _tous_les_villageois():
		if v.donnees.get("id", "") in parles:
			v.deja_parle = true
	if quetes != null:
		quetes.importer_avancees(d.get("quetes_avancees"))   # lot Q : absente (anciennes sauvegardes, hôte) = vide
	return true

## Lot 2a (réseau) : contributeur d'instantané « monde » (heure, jour, butin/graine, morts). Inerte hors ligne.
func _brancher_rejoindre() -> void:
	var rejoindre := get_node_or_null("/root/Rejoindre")   # résolu à l'exécution : monde.gd est préchargé par des tests en `-s`
	if rejoindre == null:
		return
	rejoindre.call("contributeur", "monde", func() -> Dictionary:
		return {"heure": cycle.heure, "jour": cycle.jour, "butin": ButinTables.exporter(), "morts": liste_morts()},   # étape 2
	func(d: Dictionary) -> void:
		cycle.heure = float(d.get("heure", cycle.heure))
		cycle.jour = maxi(1, int(d.get("jour", 1)))
		ButinTables.importer_instantane_coop(d.get("butin", {}))   # audit lot C (B-03, N3) : restes de coffres = au joueur qui l'a ouvert
		for id in d.get("morts", []):
			if id is String or id is StringName:
				ennemis_morts[String(id)] = true
			if draugrs.has(id):
				draugrs[id].queue_free()
				draugrs.erase(id))

func _process(dt: float) -> void:
	_t += dt
	_brume_locale(dt)
	_naissances_differees(dt)
	preload("res://scripts/butin.gd").entretenir_depouilles(self, joueur, dt, false)   # audit lot D (HR-032) : dépouilles non fouillées
	if _sous_terre_actif:
		_gel_ext_t += dt
		if _gel_ext_t > 1.0:
			_gel_ext_t = 0.0
			if not _gel_attente.is_empty():
				_geler_liste(_gel_attente.duplicate())   # attrape les ennemis de dehors qui se sont calmés depuis l'entrée
	if cycle != null and joueur != null and not _sous_terre_actif:
		cycle.orienter_brume(-joueur.camera.global_transform.basis.z)  # lot 2 : brouillard chaud côté soleil couchant
	neige.global_position = joueur.global_position + Vector3(0, 10, 0)
	if cycle != null:
		if meteo == null:
			PixelFxNeige.meteo(neige, float(cycle.get("tempete")))   # --pixelfx : blizzard = plus de flocons, plus vite, vent couché
		PixelFxMonde.regler_ambiance(float(cycle.get("heure")), _sous_terre_actif)   # sprites sans éclairage : plus sombres la nuit et sous terre
	# le vent des feux (mêmes rafales lentes que le son du vent) ; nul sous terre
	var rafale := 0.45 + 0.55 * absf(sin(_t_audio * 0.23) * sin(_t_audio * 0.071 + 1.3))
	if meteo != null:
		rafale = lerpf(rafale * 0.6, 0.7 + 0.3 * rafale, meteo.vent)   # le vent de la météo : rafales toujours fortes en blizzard, plus calmes par temps clair
	FeuFixe.jour = smoothstep(7.5, 10.0, cycle.heure) * (1.0 - smoothstep(16.5, 18.5, cycle.heure)) if cycle != null else 0.0
	FeuFixe.regler_vent(Vector3.ZERO if _sous_terre_actif else Vector3(0.82, 0.0, 0.36) * rafale)
	_remplir_audio()
	_t_miroir += dt
	if _t_miroir > 1.0:   # audit B-06 : monde reçu d'un hôte -> jamais écrit dans un emplacement solo, même après la déconnexion
		_t_miroir = 0.0
		if not _monde_miroir and _invite_coop():
			_monde_miroir = true
	_minuterie_sauvegarde += dt
	if _minuterie_sauvegarde > INTERVALLE_AUTOSAUVEGARDE and not _arguments().has("capture"):
		_minuterie_sauvegarde = 0.0
		demander_autosauvegarde("temps")
	if _autosauvegarde_demandee != "":
		_attente_autosauvegarde -= dt
		if _attente_autosauvegarde <= 0.0:
			_attente_autosauvegarde = 2.0   # on réessaie toutes les 2 s tant qu'on est en combat
			if _autosauvegarde_possible():
				autosauvegarder(true)
	_suivre_autosauvegarde()

## Lot 7 : distance du brouillard variable. Creux et forêt dense : la brume se resserre (jusqu'à -35 %) ;
## crêtes : elle se dégage (jusqu'à +25 %), récompense d'exploration. Lissé sur ~1,5 s ; `net` = sans lissage (captures).
var _brume_t := 0.0
func _brume_locale(dt: float, net := false) -> void:
	if cycle == null or joueur == null or _sous_terre_actif:
		return  # sous terre, la crypte ou la grotte règlent leur propre brume
	_brume_t -= dt
	if _brume_t > 0.0 and not net:
		cycle.local = lerpf(cycle.local, _brume_cible, minf(dt * 0.8, 1.0))
		if abs(cycle.local - _brume_cible) > 0.002:
			cycle.appliquer_brume()
		return
	_brume_t = 0.4
	var p := joueur.global_position
	var moy := 0.0
	for k in 8:
		var a := k * TAU / 8.0
		moy += hauteur(p.x + cos(a) * 20.0, p.z + sin(a) * 20.0) / 8.0
	var relief := clampf((p.y - moy) * 0.05, -0.2, 0.25)
	var n := arbres_autour(p, 14.0)
	var foret := -0.15 * clampf(n / 24.0, 0.0, 1.0)
	_brume_cible = 1.0 + relief + foret
	if net:
		cycle.local = _brume_cible
		cycle.appliquer_brume()

## Grille spatiale des arbres (cases de CASE_ARBRES m, positions x/z) : « combien d'arbres à moins de r m ? » ne parcourt que les
## cases voisines (≤ 9) au lieu des ~1 300 arbres (avant : boucle sur tous les arbres toutes les 0,4 s ; ×4 de surface = ×4 de coût).
## Bâtie à la demande, refaite si le nombre d'arbres change.
const CASE_ARBRES := 14.0
var _grille_arbres := {}   # Vector2i -> PackedVector2Array
var _grille_arbres_n := -1

func _bati_grille_arbres() -> void:
	_grille_arbres.clear()
	for t: Transform3D in arbres:
		var c := Vector2i(floori(t.origin.x / CASE_ARBRES), floori(t.origin.z / CASE_ARBRES))
		var pts: PackedVector2Array = _grille_arbres.get(c, PackedVector2Array())   # tableau compact = valeur : on le ré-écrit
		pts.append(Vector2(t.origin.x, t.origin.z))
		_grille_arbres[c] = pts
	_grille_arbres_n = arbres.size()

## Nombre d'arbres à moins de `rayon` m (strictement) de `p` en x/z ; `rayon` ≤ CASE_ARBRES.
func arbres_autour(p: Vector3, rayon: float) -> int:
	if _grille_arbres_n != arbres.size():
		_bati_grille_arbres()
	var cx := floori(p.x / CASE_ARBRES)
	var cz := floori(p.z / CASE_ARBRES)
	var r2 := rayon * rayon
	var n := 0
	for i in range(cx - 1, cx + 2):
		for k in range(cz - 1, cz + 2):
			var pts: PackedVector2Array = _grille_arbres.get(Vector2i(i, k), PackedVector2Array())
			for q: Vector2 in pts:
				var dx := q.x - p.x
				var dz := q.y - p.z
				if dx * dx + dz * dz < r2:
					n += 1
	return n

var _brume_cible := 1.0
var _sous_terre_actif := false

func _musique() -> void:
	var m := Node.new()
	m.set_script(preload("res://scripts/musique.gd"))
	m.monde = self
	add_child(m)
	var z := ZoneSon.new()   # reverb de la salle (grotte, crypte, maison) et ducking de la musique
	z.monde = self
	add_child(z)

# --- son : vent et crépitement générés en direct -------------------------------

## Les `AudioStreamGenerator` du vent et du feu ne sont JAMAIS libérés avant la fin du processus (`reference()` : un
## compteur de références volontairement jamais rendu, ~44 Ko chacun). Raison : `AudioStreamGeneratorPlayback` ne tient qu'un
## POINTEUR BRUT vers son générateur, et le fil audio mixe encore le fondu de sortie de la lecture quelques millisecondes
## après la libération du lecteur (fermeture du monde, fin d'un test). Générateur libéré trop tôt = lecture d'une mémoire
## libérée = plantage natif aléatoire (code de sortie 5 sous Windows alors que « TOUT OK » est déjà affiché).
func _audio() -> void:
	var vent := AudioStreamPlayer.new()
	var gv := AudioStreamGenerator.new()
	gv.mix_rate = 22050
	gv.buffer_length = 0.25
	gv.reference()   # jamais rendu : voir le commentaire de _audio()
	vent.stream = gv
	vent.volume_db = -8.0
	add_child(vent)
	vent.play()
	_audio_vent = vent.get_stream_playback()

	var feu := AudioStreamPlayer3D.new()
	var gf := AudioStreamGenerator.new()
	gf.mix_rate = 22050
	gf.buffer_length = 0.25
	gf.reference()
	feu.stream = gf
	feu.unit_size = 2.5
	feu.position = (feu_pixels.position if feu_pixels != null else Vector3.ZERO) + Vector3(0, 0.9, 0)   # lot L : sans feu de camp (monde léger), à l'origine
	add_child(feu)
	feu.play()
	_audio_feu = feu.get_stream_playback()

func _remplir_audio() -> void:
	if _audio_vent == null:
		return
	var n := mini(_audio_vent.get_frames_available(), _audio_feu.get_frames_available())
	if n <= 0:
		return
	# Perf : tampons PackedVector2Array poussés d'un coup (au lieu de 2 push_frame par échantillon) ; la rafale (sinus très lents)
	# n'est recalculée que tous les 64 échantillons (3 ms) : le son est le même.
	var vent := PackedVector2Array()
	var feu := PackedVector2Array()
	vent.resize(n)
	feu.resize(n)
	var rafale := 0.0
	var brun := _brun
	var brun2 := _brun2
	var crepite := _crepite
	var ta := _t_audio
	for i in n:
		if i & 63 == 0:
			rafale = 0.45 + 0.55 * absf(sin(ta * 0.23) * sin(ta * 0.071 + 1.3))
		ta += 1.0 / 22050.0
		var blanc := randf() * 2.0 - 1.0
		# vent : bruit brun filtré, rafales lentes
		brun = clampf(brun * 0.996 + blanc * 0.03, -1.0, 1.0)
		brun2 = brun2 * 0.9 + brun * 0.1
		var v := brun2 * 1.6 * rafale
		vent[i] = Vector2(v, v * 0.92)
		# feu : petits claquements secs sur un souffle grave
		crepite *= 0.93
		if randf() < 0.0012:
			crepite = randf_range(0.3, 1.0)
		var f := blanc * crepite * 0.8 + brun * 0.25
		feu[i] = Vector2(f, f)
	_brun = brun
	_brun2 = brun2
	_crepite = crepite
	_t_audio = ta
	_audio_vent.push_buffer(vent)
	_audio_feu.push_buffer(feu)

# --- capture pour les tests ------------------------------------------------------

func _arguments() -> Dictionary:
	var res := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var parts := a.substr(2).split("=", true, 1)
			res[parts[0]] = parts[1] if parts.size() > 1 else ""
	if res.has("captures") and not res.has("capture"):
		res["capture"] = ""  # --captures=<fichier> : mode capture (temps figé, ni musique ni sauvegarde)
	return res

## --dans=bat,x,z,lacet°,tangage°[,ouvert] : se place dans (ou devant) une maison (hors capture : mesures de performance, essais ;
## repère du bâtiment, lacet 0 = vers -Z).
func _aller_interieur() -> void:
	var a: String = _arguments().get("dans", "")
	if a == "" or _arguments().has("capture"):
		return
	var p := a.split(",")
	var ip: Interieur = village.interieur(p[0])
	if ip == null or p.size() < 5:
		return
	if p.size() > 5 and p[5] == "ouvert":
		ip.basculer(true, false)
	joueur.global_position = ip.to_global(Vector3(float(p[1]), ip.sol_y + 0.12, float(p[2])))
	joueur.rotation.y = ip.global_rotation.y + deg_to_rad(float(p[3]))
	joueur.tete.rotation.x = deg_to_rad(float(p[4]))

## Ouvre des portes du donjon sans animation (captures, essais) : « s1,s2,s3,secret,herse ».
func _ouvrir_donjon(liste: String) -> void:
	for id in liste.split(","):
		if id == "herse":
			tertre.herse.position.y = 2.9
		elif id != "":
			tertre.quetes.vus["crypte:" + id] = true
	tertre._etat_donjon()

## --crypte=x,z,lacet°,tangage° : descend dans la crypte et s'y place (mesures de performance, essais ; repère de la crypte).
func _aller_crypte() -> void:
	var a: String = _arguments().get("crypte", "")
	if a == "" or _arguments().has("capture"):
		return
	tertre._passer(true)
	await get_tree().create_timer(1.3).timeout
	var cp: PackedStringArray = a.split(",")
	joueur.global_position = tertre.crypte.to_global(Vector3(float(cp[0]), float(cp[4]) + 0.1 if cp.size() > 4 else 0.1, float(cp[1])))
	joueur.rotation.y = tertre.crypte.global_rotation.y + deg_to_rad(float(cp[2]))
	joueur.tete.rotation.x = deg_to_rad(float(cp[3]))

## Grotte vitrine (lot grotte, scripts/grotte.gd) : construite à la demande sous le monde (y = -220), sans entrée.
## --grotte=s,décalage,lacet°,tangage° (hors capture) ou --scenario=grotte --gpose=… : s = mètres le long du parcours (0-124),
## décalage latéral (+ = droite), lacet 0 = vers le fond.
var grotte: Node

func _aller_grotte(pose: String) -> void:
	grotte = grotte_acces.obtenir()
	grotte_acces.montrer(true)
	_sous_terre(true)
	grotte.ambiance(_env)
	var p := pose.split_floats(",")
	joueur.global_position = grotte.monde_sol(p[0], p[1]) + Vector3(0, 0.1, 0)
	joueur.rotation.y = grotte.cap_monde(p[0]) + deg_to_rad(p[2])
	joueur.tete.rotation.x = deg_to_rad(p[3])

## --sans-particules : cache neige et flammes (feu, torches) pour comparer des captures au pixel près.
func _cacher_particules() -> void:
	if not _arguments().has("sans-particules"):
		return
	for p in find_children("*", "GPUParticles3D", true, false):
		p.visible = false

func _paisible() -> bool:
	return _arguments().has("paisible")

## --paisible : draugrs figés à leur point d'apparition (modèles visibles), dragon figé,
## pas de dégâts au joueur ; captures avant/après comparables. N'affecte pas les draugrs
## créés ensuite par un scénario (mort, galerie…).
func _rendre_paisible() -> void:
	if not _paisible():
		return
	for id in draugrs:
		draugrs[id].process_mode = Node.PROCESS_MODE_DISABLED

func _capture() -> void:
	var chemin: String = _arguments().get("capture", "")
	while _arguments().has("capture") and not village.prets:   # les intérieurs se construisent en fil : une capture ne part qu'une fois tout posé
		await get_tree().process_frame
	if _arguments().has("essai-props-quat"):        # props/quaternius : scène témoin des props texturés (captures seulement)
		while not village.prets:
			await get_tree().process_frame
		PropsQuat.essai(self)
	if _arguments().has("captures"):
		await _lot_captures(String(_arguments()["captures"]))
		return
	if chemin == "":
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for i in (int(_arguments().get("attente", "90"))):
		await get_tree().process_frame
	_cacher_particules()
	if _arguments().has("sans-mains"):
		joueur.mains.visible = false  # captures de décor (lot 2 : arbres) sans les bras FPS
		for i in 3:
			await get_tree().process_frame
	if _arguments().has("test-combat"):
		await _test_combat()
	if _arguments().has("scenario"):
		await _scenario(_arguments()["scenario"])
	if _arguments().has("camera-debug"):
		# filme le joueur de côté (réglage des bras à la 1re personne)
		var c := Camera3D.new()
		add_child(c)
		var cam: Camera3D = joueur.camera
		c.global_position = cam.to_global(Vector3(1.4, 0.2, -0.9))
		c.look_at(cam.to_global(Vector3(0.0, -0.25, -0.35)))
		c.current = true
		for i in 5:
			await get_tree().process_frame
	if _arguments().has("camera-main"):
		# gros plan sur une main (vérifier la prise) : --camera-main=d|g,dessus|dessous|dehors|dedans|face|joueur
		var c := Camera3D.new()
		add_child(c)
		c.fov = 40.0
		c.near = 0.01
		var reglage: PackedStringArray = String(_arguments()["camera-main"]).split(",")
		var accroche: Node3D = joueur.mains._accroche_g if reglage[0] == "g" else joueur.mains._accroche_d
		var cam: Camera3D = joueur.camera
		var centre := accroche.global_position
		var dirs := {"dessus": Vector3(0, 1, 0.2), "dessous": Vector3(0, -1, 0.2), "dehors": Vector3(1, 0, 0), "dedans": Vector3(-1, 0, 0), "face": Vector3(0, 0, -1), "joueur": Vector3(0, 0.3, 1)}
		var d: Vector3 = cam.global_transform.basis * (dirs.get(reglage[1] if reglage.size() > 1 else "dehors", Vector3.RIGHT) as Vector3).normalized()
		c.global_position = centre + d * (float(reglage[2]) if reglage.size() > 2 else 0.32)
		var haut := cam.global_transform.basis.y if absf(d.dot(cam.global_transform.basis.y)) < 0.9 else -cam.global_transform.basis.z
		c.look_at(centre, haut)
		c.current = true
		for i in 5:
			await get_tree().process_frame
	print("FPS : ", Engine.get_frames_per_second(), " joueur=", joueur.global_position, " lacet=", joueur.rotation.y, " tangage=", joueur.tete.rotation.x, " cam=", joueur.camera.global_position)
	var img := get_viewport().get_texture().get_image()
	img.resize(img.get_width() * 2, img.get_height() * 2, Image.INTERPOLATE_NEAREST)
	img.save_png(chemin)
	get_tree().quit()

## --captures=<fichier> : plusieurs captures en UN lancement (monde construit une fois).
## Une ligne par vue : `nom type coords [option=valeur …]` ; `#` = commentaire. Types :
##   monde x,z,lacet°,tangage°      crypte x,z,lacet°,tangage° (repère de la crypte)
##   grotte s,décalage,lacet°,tangage°      scenario <nom> (village, place, forge, dialogue…)
##   interieur x,z,lacet°,tangage° bat=halle|sigrun|chasseurs|grima|forge [ouvert]  (repère du bâtiment ; lacet 0 = vers -Z)
## Options : heure=12 (sinon l'heure de départ, nuit) · sans-mains · torche-eteinte · attente=N images · mains=<pose> · vue=3|1.
## --attente= vaut pour la 1re vue ; les suivantes attendent --attente-suite= (20) images.
## Les PNG vont dans --sortie=<dossier> (ou à côté du fichier de poses), nommés <nom>.png.
## Ordre imposé : monde, puis scénarios, puis crypte, puis grotte (on ne ressort pas du sous-sol).
## Les options globales (--paisible, --sans-particules, --sans-mains, --sans-hud, --attente=) valent pour toutes les vues.
func _lot_captures(fichier: String) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _arguments().has("sans-hud") and hud != null:
		hud.visible = false     # captures de décor sans boussole ni jauges
	var texte := FileAccess.get_file_as_string(fichier)
	if texte == "":
		push_error("--captures : fichier de poses introuvable ou vide : " + fichier)
		get_tree().quit(1)
		return
	var sortie: String = _arguments().get("sortie", fichier.get_base_dir())
	DirAccess.make_dir_recursive_absolute(sortie)
	var rang := {"monde": 0, "interieur": 0, "pilote": 0, "pnj": 0, "scenario": 1, "crypte": 2, "grotte": 3}
	var vues: Array = []
	for ligne in texte.split("\n"):
		var m := ligne.strip_edges().split(" ", false)
		if m.size() < 3 or m[0].begins_with("#"):
			continue
		var v := {"nom": m[0], "type": m[1], "coords": m[2], "opt": {}}
		for k in range(3, m.size()):
			var kv := m[k].split("=", true, 1)
			v["opt"][kv[0]] = kv[1] if kv.size() > 1 else ""
		vues.append(v)
	vues.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return rang.get(a["type"], 0) < rang.get(b["type"], 0))
	var heure_depart: float = cycle.heure
	var depart := _etat_lumiere()
	var attente_globale := int(_arguments().get("attente", "90"))
	var attente_suite := int(_arguments().get("attente-suite", "20"))
	var mains_globales := _arguments().has("sans-mains")
	var torche_masque: int = joueur.mains.torche_lumiere.light_cull_mask
	if _arguments().has("sans-hud"):   # --sans-hud : ni boussole ni répliques (planches de personnages)
		hud.visible = false
		if dialogue:
			dialogue.visible = false
	var dessous := ""
	var t0 := Time.get_ticks_msec()
	var n := 0
	for v in vues:
		var opt: Dictionary = v["opt"]
		var type: String = v["type"]
		var c := PackedFloat64Array()
		if type != "scenario":
			c = String(v["coords"]).split_floats(",")
		if type == "monde" or type == "scenario" or type == "interieur" or type == "pilote" or type == "pnj":
			if dessous != "":
				push_error("--captures : vue monde/scénario « %s » après le sous-sol, ignorée" % v["nom"])
				continue
			SolV2.regler(self, String(opt.get("sol_v2", "1" if SolV2.actif_defaut else "0")) == "1")
			mat_terrain.set_shader_parameter("sol_debug", int(opt.get("sol_debug", _arguments().get("sol-debug", "0"))))  # diagnostic du sol
			mat_terrain.set_shader_parameter("sol_carte", String(opt.get("sol_avant", "0")) != "1")  # C1 : sol_avant=1 = rendu d'avant la généralisation (hors zone témoin)
			Dallage.regler(self, String(opt.get("dallage", "1")) == "1")  # C1b : dallage=0 = sans les dalles
			if opt.has("heure"):
				cycle.heure = float(opt["heure"])
				cycle._process(0.0)
			else:
				cycle.heure = heure_depart
				cycle._process(0.0)  # lot 2 : le lancement isolé applique aussi cycle._process à l'heure de départ
			# refonte « nuages » : temps_ciel=S fige la dérive des nuages à S secondes (planches reproductibles, bandes de mouvement)
			_ciel.set_shader_parameter("temps_force", float(opt.get("temps_ciel", "-1")))
			if type == "monde":
				joueur.global_position = Vector3(c[0], (float(opt["y"]) if opt.has("y") else hauteur(c[0], c[1])) + 0.1, c[1])  # y=m : pieds posés sur un ouvrage (pont, quai)
				joueur.rotation.y = deg_to_rad(c[2])
				joueur.tete.rotation.x = deg_to_rad(c[3]) if c.size() > 3 else 0.0
				joueur.velocity = Vector3.ZERO
				_brume_locale(0.0, true)
				if faune != null:
					faune.actualiser()   # la faune de la nouvelle heure et du nouveau lieu (captures)
			elif type == "pilote":
				# guerrier pilote : caméra à c[0] m, azimut c[1]° (0 = de face), visant c[2] m au-dessus de ses pieds (1,0 par défaut)
				if pilote == null:
					push_error("--captures : vue « pilote » sans --guerrier-pilote")
					continue
				var an := String(opt.get("anim", String(_arguments().get("guerrier-anim", "Sword_Idle")))).split(":")
				_pilote_animer(an[0], float(an[1]) if an.size() > 1 else 0.25)
				var pp := pilote.global_position
				var dir := pilote.global_basis.z.rotated(Vector3.UP, deg_to_rad(c[1]))
				dir.y = 0.0
				var pos := pp + dir.normalized() * c[0]
				if opt.has("decal"):     # décalage latéral de la caméra (m) : contrôle de scintillement
					pos += dir.cross(Vector3.UP).normalized() * float(opt["decal"])
				pos.y = (pp.y if opt.has("plat") else hauteur(pos.x, pos.z)) + 0.1 - float(opt.get("bas", "0"))     # plat : caméra à la hauteur des pieds (pente) ; bas=m : œil abaissé de m mètres (gros plans des jambes)
				joueur.global_position = pos
				var vers := pp - pos
				joueur.rotation.y = atan2(-vers.x, -vers.z)
				var oeil_y := pos.y + 1.62
				var cible_y := pp.y + (c[2] if c.size() > 2 else 1.0)
				joueur.tete.rotation.x = atan2(cible_y - oeil_y, Vector2(vers.x, vers.z).length())
				joueur.velocity = Vector3.ZERO
				_brume_locale(0.0, true)
			elif type == "pnj":
				# villageois du jeu : `nom pnj d,az°[,cible_y] id=volva [anim=Clip:t]` (caméra à d m de lui, az 0 = de face) ; il est figé à
				# son poste (physique coupée), son animation d'activité continue (ou anim=Clip:t pour une pose figée)
				var cible_v: Node3D = null
				for pv in get_tree().get_nodes_in_group("villageois"):
					if pv.get("donnees") is Dictionary and pv.donnees.get("id") == String(opt.get("id", "volva")):
						cible_v = pv
				for pb in get_tree().get_nodes_in_group("bete_quat"):     # bêtes et faune (BeteQuat) : même vue, par ident
					if pb.ident == String(opt.get("id", "")):
						cible_v = pb
				if cible_v == null:
					push_error("--captures : vue « pnj » : villageois introuvable " + String(opt.get("id", "")))
					continue
				cible_v.set_physics_process(false)
				cible_v.velocity = Vector3.ZERO
				if opt.has("anim"):
					var an2 := String(opt["anim"]).split(":")
					var ap2: AnimationPlayer = cible_v.anim
					if ap2 != null and ap2.has_animation(an2[0]):
						ap2.play(an2[0])
						ap2.seek(ap2.get_animation(an2[0]).length * (float(an2[1]) if an2.size() > 1 else 0.25), true)
						ap2.pause()
				var pv2 := cible_v.global_position
				var dir2 := cible_v.global_basis.z.rotated(Vector3.UP, deg_to_rad(c[1]))
				dir2.y = 0.0
				var pos2 := pv2 + dir2.normalized() * c[0]
				pos2.y = hauteur(pos2.x, pos2.z) + 0.1 - float(opt.get("bas", "0"))
				if String(opt.get("sol", "")) == "pnj":      # intérieurs : la caméra au niveau du plancher du PNJ (pas du terrain dehors)
					pos2.y = pv2.y + 0.05 - float(opt.get("bas", "0"))
				joueur.global_position = pos2
				var vers2 := pv2 - pos2
				joueur.rotation.y = atan2(-vers2.x, -vers2.z)
				joueur.tete.rotation.x = atan2(pv2.y + (c[2] if c.size() > 2 else 1.0) - (pos2.y + 1.62), Vector2(vers2.x, vers2.z).length())
				joueur.velocity = Vector3.ZERO
				_brume_locale(0.0, true)
			elif type == "interieur":
				# lot « kit intérieur » : `nom interieur x,z,lacet°,tangage° bat=halle|sigrun|chasseurs|grima|forge [ouvert]` (repère du bâtiment)
				var ip: Interieur = village.interieur(String(opt.get("bat", "halle")))
				ip.basculer(opt.has("ouvert"), false)
				joueur.global_position = ip.to_global(Vector3(c[0], ip.sol_y + 0.12, c[1]))
				joueur.rotation.y = ip.global_rotation.y + deg_to_rad(c[2])
				joueur.tete.rotation.x = deg_to_rad(c[3]) if c.size() > 3 else 0.0
				joueur.velocity = Vector3.ZERO
				_brume_locale(0.0, true)
		elif type == "crypte":
			if dessous == "":
				tertre._passer(true)
				await get_tree().create_timer(1.3).timeout
				dessous = "crypte"
			if opt.has("ouvre"):     # ouvre=s1,s2,s3,secret,herse : portes ouvertes (captures du donjon) ; y optionnel en 5e coordonnée
				_ouvrir_donjon(String(opt["ouvre"]))
			joueur.global_position = tertre.crypte.to_global(Vector3(c[0], c[4] + 0.1 if c.size() > 4 else 0.1, c[1]))
			joueur.rotation.y = tertre.crypte.global_rotation.y + deg_to_rad(c[2])
			joueur.tete.rotation.x = deg_to_rad(c[3])
			joueur.velocity = Vector3.ZERO
		elif type == "grotte":
			if dessous != "grotte":
				if dessous == "crypte":
					tertre.crypte.visible = false  # on quitte la crypte pour la grotte (autre lieu sous terre)
				grotte = grotte_acces.obtenir()
				grotte_acces.montrer(true)
				_sous_terre(true)
				grotte.ambiance(_env)
				dessous = "grotte"
			joueur.global_position = grotte.monde_sol(c[0], c[1]) + Vector3(0, 0.1, 0)
			joueur.rotation.y = grotte.cap_monde(c[0]) + deg_to_rad(c[2])
			joueur.tete.rotation.x = deg_to_rad(c[3])
			joueur.velocity = Vector3.ZERO
			if opt.has("troll") and pilote:
				_troll_grotte(float(opt["troll"]), String(opt.get("anim", "Idle")))
		else:
			push_error("--captures : type inconnu « %s » (vue %s)" % [type, v["nom"]])
			continue
		if type == "crypte" or type == "grotte":
			_capture_coffres(opt, type)      # lot L1 : coffres=id:etat,… et face=id[:distance[:azimut°[:hauteur]]]
		joueur.mains.torche_lumiere.light_cull_mask = 0 if opt.has("torche-eteinte") else torche_masque
		joueur.mains.visible = not (mains_globales or opt.has("sans-mains"))
		if opt.has("mains"):     # mains=repos|armer|frappe|garde|… : pose figée de l'épée à la 1re personne (comme --mains=)
			joueur.mains._pose_figee = String(opt["mains"])
		# fondu=0..1 : fondu au noir figé (planches du fondu de la mort) ; fondu_psx=0 : l'ancien fondu multiplicatif
		post.set_shader_parameter("fondu", float(opt.get("fondu", "0")))
		post.set_shader_parameter("fondu_psx", String(opt.get("fondu_psx", _arguments().get("fondu-psx", "1"))) != "0")
		if opt.has("vue"):       # vue=3 : troisième personne, vue=1 : première
			joueur.basculer_vue(String(opt["vue"]) == "3")
		# 1re vue : attente complète (compilation des shaders, stabilisation) ; les suivantes : --attente-suite (20 images)
		var att: int = int(opt["attente"]) if opt.has("attente") else (attente_globale if n == 0 else mini(attente_globale, attente_suite))
		for i in att:
			await get_tree().process_frame
		_cacher_particules()
		if type == "scenario":
			await _scenario(String(v["coords"]))
		for i in 3:
			await get_tree().process_frame
		if _arguments().has("mesure-rendu"):
			# --mesure-rendu : coût de rendu moyen (60 images) de la vue, ligne « RENDU nom gpu cpu appels primitives » (perf avant/après)
			var vp := get_viewport().get_viewport_rid()
			RenderingServer.viewport_set_measure_render_time(vp, true)
			for i in 20:
				await RenderingServer.frame_post_draw
			var g_ms := 0.0
			var c_ms := 0.0
			for i in 60:
				await RenderingServer.frame_post_draw
				g_ms += RenderingServer.viewport_get_measured_render_time_gpu(vp)
				c_ms += RenderingServer.viewport_get_measured_render_time_cpu(vp)
			var appels := RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
			var prims := RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
			print("RENDU %s gpu=%.3f ms cpu=%.3f ms appels=%d primitives=%d" % [v["nom"], g_ms / 60.0, c_ms / 60.0, appels, prims])
		var img := get_viewport().get_texture().get_image()
		img.resize(img.get_width() * 2, img.get_height() * 2, Image.INTERPOLATE_NEAREST)
		img.save_png(sortie.path_join(String(v["nom"]) + ".png"))
		n += 1
		print("CAPTURE ", v["nom"], " (", type, ") joueur=", joueur.global_position)
	print("LOT : %d captures en %.1f s" % [n, (Time.get_ticks_msec() - t0) / 1000.0])
	get_tree().quit()

## Lot L1 (captures) : `coffres=cof_prep:0.25,cof_g2:ouvert,camp_a:ferme` fige chaque couvercle (ferme | ouvert | temps en s de
## l'ouverture, lueur et halo compris) ; `face=cof_prep[:1.7[:20[:0]]]` place le joueur devant ce coffre (distance, azimut depuis la
## face avant, œil abaissé de m) et le fait regarder l'intérieur de la cuve.
func _capture_coffres(opt: Dictionary, type: String) -> void:
	var cv: Dictionary = tertre._couvercles if type == "crypte" else (grotte_acces.jeu.couvercles if grotte_acces.jeu != null else {})
	if opt.has("coffres"):
		for e: String in String(opt["coffres"]).split(","):
			var kv := e.split(":")
			var c: CoffreCouvercle = cv.get(kv[0])
			if c == null:
				push_error("--captures : coffre inconnu " + kv[0])
				continue
			if kv.size() < 2 or kv[1] == "ouvert":
				c.ouvrir(true)
			elif kv[1] == "ferme":
				c.fermer()
			else:
				c.figer(float(kv[1]))
	if opt.has("face"):
		var f := String(opt["face"]).split(":")
		var c: CoffreCouvercle = cv.get(f[0])
		if c == null:
			push_error("--captures : coffre inconnu " + f[0])
			return
		var centre: Vector3 = (c.get_parent() as Node3D).to_global(c.lueur_pos)
		var avant := c.global_basis.z
		avant.y = 0.0
		avant = avant.normalized().rotated(Vector3.UP, deg_to_rad(float(f[2]) if f.size() > 2 else 0.0))
		var pos := centre + avant * (float(f[1]) if f.size() > 1 else 1.7)
		pos.y = centre.y - 0.45 + 0.1 - (float(f[3]) if f.size() > 3 else 0.0)      # pieds au sol du coffre (lueur à ~0,45 m)
		joueur.global_position = pos
		var v := centre - pos
		joueur.rotation.y = atan2(-v.x, -v.z)
		joueur.tete.rotation.x = atan2(centre.y - (pos.y + 1.62), Vector2(v.x, v.z).length())
		joueur.velocity = Vector3.ZERO

func _etat_lumiere() -> Dictionary:
	return {
		"basis": cycle.lumiere.basis, "couleur": cycle.lumiere.light_color, "energie": cycle.lumiere.light_energy,
		"amb": _env.ambient_light_color, "amb_e": _env.ambient_light_energy,
		"brume": _env.fog_light_color, "dens": _env.fog_density, "local": cycle.local,
		"horizon": cycle._horizon, "fin_base": cycle._fin_base, "expo": _env.tonemap_exposure, "seuil_glow": _env.glow_hdr_threshold,
		"ciel_horizon": _ciel.get_shader_parameter("horizon_courant"), "ciel_haut": _ciel.get_shader_parameter("haut_courant"),
		"jour": _ciel.get_shader_parameter("jour"), "soleil": _ciel.get_shader_parameter("soleil"),
	}

func _restaurer_lumiere(e: Dictionary) -> void:
	cycle.lumiere.basis = e["basis"]
	cycle.lumiere.light_color = e["couleur"]
	cycle.lumiere.light_energy = e["energie"]
	_env.ambient_light_color = e["amb"]
	_env.ambient_light_energy = e["amb_e"]
	_env.fog_light_color = e["brume"]
	_env.fog_density = e["dens"]
	cycle.local = e["local"]
	cycle._horizon = e["horizon"]
	cycle._fin_base = e["fin_base"]
	_env.tonemap_exposure = e["expo"]
	_env.glow_hdr_threshold = e["seuil_glow"]
	_ciel.set_shader_parameter("horizon_courant", e["ciel_horizon"])
	_ciel.set_shader_parameter("haut_courant", e["ciel_haut"])
	cycle.appliquer_brume()
	_ciel.set_shader_parameter("jour", e["jour"])
	_ciel.set_shader_parameter("soleil", e["soleil"])

## Test automatique : le joueur se place face au rôdeur et enchaîne des coups.
func _test_combat() -> void:
	var cible := sbire.global_position + Vector3(0, 0, 2.2).rotated(Vector3.UP, sbire.rotation.y)
	joueur.global_position = cible
	joueur.look_at(Vector3(sbire.global_position.x, joueur.global_position.y, sbire.global_position.z))
	joueur.tete.rotation.x = -0.1
	for i in 30:
		await get_tree().physics_frame
	print("draugr : etat=", sbire.etat, " vie=", sbire.vie)
	var coups: Array = _arguments().get("test-combat", "lpll").split("")
	for c in coups:
		joueur.mains.attaquer(c == "p")
		await get_tree().create_timer(0.75).timeout
		print("coup ", c, " -> draugr etat=", sbire.etat, " vie=", sbire.vie, " | joueur vie=", snappedf(joueur.vie, 0.1), " vigueur=", snappedf(joueur.vigueur, 0.1))
	joueur.mains.attaquer(false)
	await get_tree().create_timer(0.16).timeout

func _viser(cible: Vector3) -> void:
	var cam: Vector3 = joueur.camera.global_position
	joueur.look_at(Vector3(cible.x, joueur.global_position.y, cible.z))
	var d: Vector3 = cible - cam
	joueur.tete.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())

func _placer(pos: Vector3, cible: Vector3) -> void:
	joueur.global_position = Vector3(pos.x, hauteur(pos.x, pos.z) + 0.1, pos.z) if pos.y > -50.0 else pos
	_viser(cible)

## Mises en scène pour les captures : --scenario=village|place|forge|dialogue|crypte|tombe|dragon
func _scenario(nom: String) -> void:
	var v := village
	match nom:
		"village":
			_placer(v.to_global(Vector3(0, 0, 30)), v.to_global(Vector3(0, 2.5, 0)))
		"place":
			_placer(v.to_global(Vector3(4, 0, 7)), v.to_global(Vector3(0, 2.2, -12)))
		"interieur":
			# --bat=halle|sigrun|chasseurs|grima|forge --ipose=x,z,lacet°,tangage° (repère du bâtiment ; lacet 0 = vers -Z)
			# [--ouvert] porte ouverte ; [--ext] pose exprimée hors du bâtiment (même repère)
			var ip: Interieur = v.interieur(String(_arguments().get("bat", "halle")))
			var a: PackedStringArray = String(_arguments().get("ipose", "0,0,0,0")).split(",")
			if _arguments().has("ouvert"):
				ip.basculer(true, false)
			joueur.global_position = ip.to_global(Vector3(float(a[0]), ip.sol_y + 0.12, float(a[1])))
			joueur.rotation.y = ip.global_rotation.y + deg_to_rad(float(a[2]))
			joueur.tete.rotation.x = deg_to_rad(float(a[3]) if a.size() > 3 else 0.0)
			for i in 40:
				await get_tree().process_frame
		"forge":
			_placer(v.to_global(Vector3(-6, 0, 9)), v.to_global(Vector3(-12.5, 1.2, 6)))
		"dialogue":
			var chef: Node3D
			for p in get_tree().get_nodes_in_group("villageois"):
				if p.donnees.get("id") == "chef":
					chef = p
			chef.set_physics_process(false)
			var devant := chef.global_position + Vector3(0, 0, 2.0)
			_placer(devant, chef.global_position + Vector3(0, 1.5, 0))
			await get_tree().create_timer(0.3).timeout
			dialogue._ouvrir(chef)
			await get_tree().create_timer(2.5).timeout
		"mort":
			# un draugr tué d'un coup puissant venu de la gauche de l'image : il doit tomber à plat sur la pente
			var x0 := 5.0
			var z0 := -7.0
			var dm := creer_draugr("guerrier", Vector3(x0, hauteur(x0, z0) + 0.05, z0), 0.0, false)
			dm.set_physics_process(false)
			joueur.global_position = Vector3(40, hauteur(40, 40) + 0.1, 40)
			var c := Camera3D.new()
			add_child(c)
			c.global_position = Vector3(x0 + 2.0, hauteur(x0, z0) + 1.1, z0 + 3.3)
			c.look_at(Vector3(x0 + 2.0, hauteur(x0, z0) + 0.1, z0))
			c.current = true
			await get_tree().create_timer(0.5).timeout
			dm.etat = dm.GARDE
			dm.vie = 1.0
			dm.recevoir_coup(40.0, dm.global_position + Vector3(-1.8, 0, 0), true)
			await get_tree().create_timer(3.5).timeout
		"galerie":
			# habitants côte à côte devant le feu (lot 4 : les vraies tenues du jeu, dont un draugr) ; --galerie=chef,garde,... pour choisir
			var ids: PackedStringArray = String(_arguments().get("galerie", "forgeron,chef,volva,garde,draugr")).split(",")
			var tenues: Array = []
			for id in ids:
				if id == "draugr":
					tenues.append({"corps": "homme", "draugr": true, "casque": "casque_draugr", "etoffes": {"tunique": "mailles_rouille", "brassards": "draugr"},
						"tenue": {"tunique": Color.WHITE, "ceinture": Color.WHITE, "brassards": Color.WHITE, "mante": Color.WHITE, "bottes": Color.WHITE, "epaulieres": Color.WHITE, "pteruges": Color.WHITE, "cape_courte": Color.WHITE}})
				elif id.begins_with("pq_") or id.begins_with("pnj:"):
					tenues.append(id)     # persos/quaternius_jeu : habitant Quaternius (pq_hab_…) ou PNJ nommé du jeu (pnj:forgeron) côte à côte
				elif VILLAGEOIS.APPARENCES.has(id):
					tenues.append(VILLAGEOIS.APPARENCES[id])
			for i in tenues.size():
				var h: Node3D
				if tenues[i] is String and String(tenues[i]).begins_with("pq_"):
					h = PersosQuat.creer(tenues[i])
				elif tenues[i] is String:
					h = PnjNordique.creer(String(tenues[i]).trim_prefix("pnj:"))
				else:
					h = Humain.creer(tenues[i])
				add_child(h)
				var pas_g := 1.6 if tenues.size() <= 6 else 1.1
				var x := -pas_g * (tenues.size() - 1) * 0.5 + i * pas_g
				h.global_position = Vector3(x, hauteur(x, -4.6), -4.6)
				h.rotation.y = 0.0
				(h.get_node("Animations") as AnimationPlayer).play(["Idle", "Idle_Talking", "Idle", "Idle_Talking", "Sword_Idle"][i % 5])
			joueur.mains.visible = false
			_placer(Vector3(0, 0, -4.6 + maxf(3.3, 0.62 * 1.1 * tenues.size())), Vector3(0, 1.1, -4.6))   # recule pour cadrer toute la rangée
			await get_tree().create_timer(1.0).timeout
		"crypte", "tombe":
			tertre._passer(true)
			await get_tree().create_timer(1.3).timeout
			if _arguments().has("cpose"):
				# --cpose=x,z,lacet,tangage (repère de la crypte ; lacet 0 = vers -Z) ; --sans-torche
				var cp: PackedStringArray = String(_arguments()["cpose"]).split(",")
				if _arguments().has("couvre"):      # --couvre=s1,s2,s3,secret,herse : portes ouvertes (captures du donjon)
					_ouvrir_donjon(String(_arguments()["couvre"]))
				joueur.global_position = tertre.crypte.to_global(Vector3(float(cp[0]), float(cp[4]) + 0.1 if cp.size() > 4 else 0.1, float(cp[1])))
				joueur.rotation.y = tertre.crypte.global_rotation.y + deg_to_rad(float(cp[2]))
				joueur.tete.rotation.x = deg_to_rad(float(cp[3]))
				if _arguments().has("torche-eteinte"):
					joueur.mains.torche_lumiere.light_cull_mask = 0
				await get_tree().create_timer(0.8).timeout
			elif nom == "crypte":
				_placer(tertre.crypte.to_global(Vector3(2, 0.1, -19.5)), tertre.crypte.to_global(Vector3(-3, 1.4, -28)))
			else:
				joueur.inventaire.ajouter("anneau_givre")
				_placer(tertre.crypte.to_global(Vector3(0, 0.1, -65.0)), tertre.crypte.to_global(Vector3(0, 1.8, -72.0)))
				await get_tree().create_timer(2.5).timeout
		"grotte":
			_aller_grotte(_arguments().get("gpose", "4,0,0,-5"))
			await get_tree().create_timer(0.8).timeout
		"dragon", "dragon_sol", "dragon_loin":
			_dragon()
			_placer(v.to_global(Vector3(0, 0, 4)), dragon.global_position)
			for i in (3000 if nom == "dragon_sol" else 30):
				await get_tree().process_frame
				_viser(dragon.global_position + Vector3(0, 1.5, 0))
				if nom != "dragon" and dragon.nom_etat() == "AU_SOL":
					break
			if nom == "dragon_loin":
				# recul pour voir toute la silhouette ; le dragon est figé pour la photo
				var dir := (joueur.global_position - dragon.global_position)
				dir.y = 0.0
				var loin := dragon.global_position + dir.normalized().rotated(Vector3.UP, 0.6) * 22.0
				joueur.set_physics_process(false)
				joueur.global_position = Vector3(loin.x, hauteur(loin.x, loin.z) + 5.0, loin.z)
				_viser(dragon.global_position + Vector3(0, 2.0, 0))
				await get_tree().create_timer(0.5).timeout
				dragon.process_mode = Node.PROCESS_MODE_DISABLED
	for i in 20:
		await get_tree().process_frame
		if nom.begins_with("dragon"):
			_viser(dragon.global_position + Vector3(0, 2.0 if nom == "dragon_loin" else 1.5, 0))

# ------------------------------------------------------------------ L9 : objets uniques du village
## Épée de Skarnholt sur le râtelier de la forge (ObjetUnique) : visible quand Brodd l'a forgée (quête lames_brodd à l'étape « epee »)
## et tant qu'elle n'est pas prise ; E = la prendre (ButinTables « unique:epee_skarnholt », quetes signale « ramasse:epee_skarnholt »).
var unique_forge: ObjetUnique

func _uniques_village() -> void:
	var ip: Interieur = village.interieur("forge") if village.has_method("interieur") else null
	if ip == null:
		return
	unique_forge = ObjetUnique.creer("epee_skarnholt", InterieurForge.xf_epee_unique())
	if unique_forge == null:
		return
	unique_forge.presence = _epee_forgee
	ip.racine.add_child(unique_forge)
	var it := Node3D.new()
	it.set_script(preload("res://scripts/interactif.gd"))
	it.joueur = joueur
	it.dialogue = dialogue
	it.nom = ObjetUnique.nom_de("epee_skarnholt")
	it.verbe = ObjetUnique.verbe_de("epee_skarnholt")
	it.rayon = 1.8
	it.condition = func() -> bool: return unique_forge.visible
	it.action = func() -> Array: return ObjetUnique.prendre("epee_skarnholt", joueur.inventaire, hud, unique_forge)
	it.position = unique_forge.position + RATELIER_VERS_SALLE
	ip.add_child(it)
	quetes.change.connect(_actualiser_uniques_village)
	_actualiser_uniques_village()

const RATELIER_VERS_SALLE := Vector3(-0.25, -0.05, 0.42)   # point d'interaction : devant la lame, côté pièce (repère de l'intérieur)

func _epee_forgee() -> bool:
	var n: int = quetes.etat.get("lames_brodd", -1)
	return n >= 3

## Ancienne partie (quête terminée en 3 étapes, épée déjà reçue) : l'épée n'est plus sur le râtelier, l'étape « epee » est faite.
func _actualiser_uniques_village() -> void:
	if unique_forge == null or not is_instance_valid(unique_forge):
		return
	if quetes.etat.get("lames_brodd", -1) == 3 and joueur.inventaire.a("epee_skarnholt") and not ObjetUnique.pris("epee_skarnholt"):
		ButinTables.piller(ObjetUnique.cle("epee_skarnholt"))
		quetes.signaler.call_deferred("ramasse:epee_skarnholt")
	unique_forge.actualiser()
