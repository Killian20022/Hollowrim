class_name Jeu
## Identité du jeu, options du joueur, migration des sauvegardes et relance du processus.
##
## NOM : le nom officiel est lu dans project.godot (application/config/name) — c'est LE réglage à changer pour renommer
## le jeu (penser aussi à application/config/custom_user_dir_name, qui fixe le dossier des sauvegardes, et à relancer
## outils/exporter_windows.sh qui recopie nom et version dans export_presets.cfg).
## Dossier des sauvegardes (Windows) : %APPDATA%\Hollowrim\ (use_custom_user_dir).
##
## Options : user://options.cfg (sections « affichage », « son », « commandes »), lues par l'autoload Lancement.

const NOM_PAR_DEFAUT := "Hollowrim"
const FICHIER_OPTIONS := "user://options.cfg"
## Fichier d'options réellement lu/écrit. Un test qui règle des options le redirige (`utiliser_options_de_test`) vers un fichier
## propre à son processus : le vrai options.cfg du joueur n'est alors jamais touché, même si le test plante.
static var fichier_options := FICHIER_OPTIONS
const SCENE_JEU := "res://scenes/foret_test.tscn"
const SCENE_TITRE := "res://scenes/ecran_titre.tscn"
## Dossier des sauvegardes avant le renommage (application/config/name = « Nordique (nom provisoire) », sans dossier perso).
const ANCIEN_DOSSIER := "Godot/app_userdata/Nordique (nom provisoire)"
## Fichiers repris de l'ancien dossier au premier lancement (copiés, jamais déplacés ni effacés).
const FICHIERS_MIGRES := ["sauvegarde.json", "fenetre.cfg"]

static func nom() -> String:
	return str(ProjectSettings.get_setting("application/config/name", NOM_PAR_DEFAUT))

static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0.0.0"))

## Lancement d'outil ou de test : arguments utilisateur (après « -- ») autres que ceux qui ne changent pas le jeu
## (--hors-ecran des agents, --test-titre=… du test des menus), --script, ou sans fenêtre.
## En mode outil, l'écran titre passe directement au monde (les captures et scripts d'agents restent inchangés)
## et les options du joueur ne sont pas appliquées (images et sons comparables d'un lancement à l'autre).
static func mode_outil() -> bool:
	var args := OS.get_cmdline_args()
	if "--script" in args or "-s" in args:
		return true
	for a in OS.get_cmdline_user_args():
		if a != "--hors-ecran" and a != "--test-butin" and not a.begins_with("--test-titre") and not a.begins_with("--pilote-relance") and not a.begins_with("--pilote-niveau") and a != "--pilote-fixe" and a != "--sans-fils":
			return true
	return false

## PÉRIODE DE TEST DE L'ÉQUIPEMENT (demande de l'utilisateur, 2026-11-12 : « mets-moi toutes les armes et armures à disposition
## pour que je puisse les tester »). true = l'exe se comporte comme avec --test-butin, sans argument : toute NOUVELLE partie (écran
## titre, « Nouvelle partie ») démarre avec TOUTES les armes (catalogue + armes uniques, arc et flèches), TOUTES les armures (toutes
## familles, enchantées et uniques), tous les bijoux, tous les tomes, tous les sorts et 5000 pièces ; le sac n'a plus de limite de
## poids (même en chargeant une partie). Jamais en mode outil (tests, captures : Jeu.mode_outil()).
## FIN DE LA PÉRIODE DE TEST : repasser à false (seul réglage ; --test-butin / outils/Hollowrim_test.bat restent disponibles).
const PERIODE_TEST_EQUIPEMENT := false   # désactivée le 2026-12-03 (demande utilisateur : « on part sur un vrai truc ») ; --test-butin garde le sac complet pour les tests

## Argument --test-butin (Hollowrim.exe -- --test-butin, outils/Hollowrim_test.bat) : sac plein d'armures, tomes et pièces au départ.
## Vrai aussi pendant la PÉRIODE_TEST_EQUIPEMENT hors mode outil (voir plus haut).
static func test_butin() -> bool:
	return test_butin_argument() or (PERIODE_TEST_EQUIPEMENT and not mode_outil())

## L'argument --test-butin lui-même (remplit aussi le sac d'une partie chargée qui ne l'a jamais été).
static func test_butin_argument() -> bool:
	return "--test-butin" in OS.get_cmdline_user_args()

## Argument --apparence=homme|femme (tests, captures : corps du joueur forcé, même sur une partie chargée) ; "" sinon.
static func apparence_arg() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--apparence="):
			return a.substr(12)
	return ""

## Argument --test-titre=<étape> (test automatique des menus, outils/test_menus.sh) ; "" sinon.
static func test_titre() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--test-titre="):
			return a.substr(13)
	return ""

# --- options ------------------------------------------------------------------------

const OPTIONS_DEFAUT := {
	"affichage": {"plein_ecran": false, "champ_vision": 72.0, "reduire_mouvements": false, "detail_sorts": 2, "style_sorts": 1, "env_vivant": true, "meteo_dynamique": true,
		"balancement_arme": 1.0, "mouvement_tete": 1.0, "secousses": 1.0, "camera_coups": 1.0,
		"resolution": 0, "vsync": true, "limite_ips": 0, "ombres": 2, "afficher_ips": false, "pixelfx": true, "pixelfx_combat": true, "critters": true},   # réduire : tout plafonné au minimum (mal des transports, CameraCorps.facteurs) ; curseurs 0..1 : bras/arme (MouvementsPassifs), tête (balancement, saut, attaques), secousses (impacts, coups reçus), caméra des coups (la vue suit la lame : AccompagnementCoup, 0 = coupée) ; détail des sorts : 2 élevé (défaut), 1 moyen, 0 rétro (scripts/magie/couche_magie.gd)
	"son": {"general": 1.0, "musique": 0.8, "effets": 1.0},
	"commandes": {"sensibilite": 1.0, "inverser_y": false},
	"sauvegarde": {"dossier_secours": "", "emplacement": 1},   # "" = copie de secours désactivée ; emplacement : dernier emplacement manuel (1 à 3) utilisé par F5 et « Sauvegarder »
	"personnage": {"apparence": "homme"},   # joueur_base : dernier corps choisi (écran de choix) ; repris par un invité en multijoueur
	"jeu": {"aides": true, "reperes_allies": true},   # bulles d'aide contextuelles, une fois chacune (scripts/aides.gd) ; repères des alliés en multijoueur (losange + distance, flèche au bord : scripts/reseau/reperes_allies.gd) ; le cartouche des touches (F1) reste
	"manette": {},   # rempli par Manette.options_defaut() (charger_options) : "<action>" = bouton (scripts/manette.gd), sensibilite, inverser_y, zone_morte, courbe
	"touches": {},   # rempli par Touches.options_defaut() (charger_options) : "<action>" et "<action>_2" = touches physiques
	"combat": {"gore": 2, "arret_image": 1, "chiffres_degats": false},   # sang et gore : 2 complet (défaut), 1 réduit, 0 désactivé (scripts/combat/sang.gd) ; arrêt sur image des coups : 0 désactivé, 1 bref (défaut), 2 appuyé (scripts/effets.gd) ; chiffres de dégâts flottants : désactivés par défaut (scripts/combat/chiffres_degats.gd)
}
static var options := {}
## Choisi à l'écran titre : vrai = « Nouvelle partie » (le monde ne lit pas la sauvegarde, comme --nouvelle).
static var nouvelle_partie := false
## Corps choisi à l'écran de choix d'une NOUVELLE partie (« homme » | « femme », JoueurBase) ; une partie chargée relit le sien
## (sauvegarde : joueur.apparence ; absent des anciennes parties = homme). --apparence=femme : forcé (tests, captures).
static var apparence_choisie := "homme"
## Lus à chaque mouvement de souris (joueur.gd) : multiplicateur de SENSIBILITE et signe de l'axe vertical.
static var sensibilite := 1.0
static var inverser_y := false
static var champ_vision := 72.0

## Redirige les options vers `user://options_test_<pid>.cfg` (ISO-2) ; renvoie son chemin. Les options en mémoire repartent des défauts.
static func utiliser_options_de_test() -> String:
	fichier_options = "user://options_test_%d.cfg" % OS.get_process_id()
	options = {}
	return fichier_options

## Efface le fichier d'options de test et revient au vrai chemin (sans toucher au vrai fichier).
static func fin_options_de_test() -> void:
	if fichier_options != FICHIER_OPTIONS:
		for ext in ["", ".tmp"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(fichier_options + ext))
	fichier_options = FICHIER_OPTIONS
	options = {}

static func charger_options() -> void:
	options = OPTIONS_DEFAUT.duplicate(true)
	options["touches"] = Touches.options_defaut()
	options["manette"] = Manette.options_defaut()
	var cfg := ConfigFile.new()
	if cfg.load(fichier_options) == OK:
		for section: String in options:
			for cle: String in options[section]:
				var v: Variant = cfg.get_value(section, cle, options[section][cle])
				if typeof(v) == typeof(options[section][cle]) or (v is int and options[section][cle] is float):
					options[section][cle] = v
	elif FileAccess.file_exists("user://fenetre.cfg"):   # réglage de F11 d'avant options.cfg
		cfg.load("user://fenetre.cfg")
		options["affichage"]["plein_ecran"] = bool(cfg.get_value("fenetre", "plein_ecran", false))
	_copier_dans_statiques()

static func option(section: String, cle: String) -> Variant:
	if options.is_empty():
		charger_options()
	return options[section][cle]

static func regler(section: String, cle: String, valeur: Variant, ecrire := true) -> void:
	if options.is_empty():
		charger_options()
	options[section][cle] = valeur
	_copier_dans_statiques()
	appliquer_son()
	if ecrire:
		ecrire_options()

## Écrit options.cfg (fichier temporaire puis renommage : jamais d'options à moitié écrites).
static func ecrire_options() -> void:
	var cfg := ConfigFile.new()
	cfg.load(fichier_options)   # garde les clés inconnues (versions futures)
	for s: String in options:
		for c: String in options[s]:
			cfg.set_value(s, c, options[s][c])
	var tmp := fichier_options + ".tmp"
	if cfg.save(tmp) == OK:
		if DirAccess.rename_absolute(tmp, fichier_options) != OK:
			DirAccess.remove_absolute(fichier_options)
			DirAccess.rename_absolute(tmp, fichier_options)
	else:
		cfg.save(fichier_options)

static func _copier_dans_statiques() -> void:
	sensibilite = clampf(float(options["commandes"]["sensibilite"]), 0.2, 3.0)
	inverser_y = bool(options["commandes"]["inverser_y"])
	champ_vision = clampf(float(options["affichage"]["champ_vision"]), 60.0, 90.0)

## Bus audio (Musique, Ambiance, Effets, Interface, SousTerre) et effets du master : voir Mixage ; créés par l'autoload Lancement.
static func creer_bus() -> void:
	Mixage.creer()

## Volumes du joueur (Options) : Général → Master, Musique → Musique, Effets → Effets ; l'Ambiance et l'Interface suivent « Effets ».
static func appliquer_son() -> void:
	if options.is_empty():
		return
	for p in [["Master", "general"], ["Musique", "musique"], ["Effets", "effets"], ["Ambiance", "effets"], ["Interface", "effets"]]:
		var i := AudioServer.get_bus_index(p[0])
		if i == -1:
			continue
		var v := clampf(float(options["son"][p[1]]), 0.0, 1.0)
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
		AudioServer.set_bus_mute(i, v <= 0.001)

## Champ de vision des caméras du joueur (1re et 3e personne).
static func appliquer_camera(joueur: Node) -> void:
	if joueur == null:
		return
	if joueur.get("camera") is Camera3D:
		joueur.camera.fov = champ_vision
	var tp: Node = joueur.get("camera_tp")
	if tp != null and tp.get("camera") is Camera3D:
		tp.camera.fov = champ_vision

# --- sauvegarde ----------------------------------------------------------------------

## Vrai si la partie que « Continuer » chargerait existe (même fichier que Monde.fichier_sauvegarde()).
static func sauvegarde_existe() -> bool:
	return FileAccess.file_exists(load("res://scripts/monde.gd").fichier_sauvegarde())

## Migration au premier lancement sous le nom Hollowrim : si le dossier des sauvegardes neuf n'a pas de partie et que
## l'ancien (app_userdata/Nordique (nom provisoire)) en a une, on COPIE les fichiers (l'ancien dossier n'est ni modifié ni effacé).
## Renvoie la liste des fichiers copiés. `ancien` / `neuf` : chemins absolus (paramètres pour le test, sur des copies).
static func migrer(ancien: String, neuf: String) -> PackedStringArray:
	var copies := PackedStringArray()
	if ancien == "" or neuf == "" or ancien.simplify_path() == neuf.simplify_path():
		return copies
	if FileAccess.file_exists(neuf.path_join("sauvegarde.json")) or not FileAccess.file_exists(ancien.path_join("sauvegarde.json")):
		return copies
	DirAccess.make_dir_recursive_absolute(neuf)
	for f: String in FICHIERS_MIGRES:
		var src := ancien.path_join(f)
		var dst := neuf.path_join(f)
		if FileAccess.file_exists(src) and not FileAccess.file_exists(dst):
			if DirAccess.copy_absolute(src, dst) == OK:
				copies.append(f)
	return copies

static func dossier_ancien() -> String:
	return OS.get_config_dir().path_join(ANCIEN_DOSSIER)   # Windows : %APPDATA%

# --- copie de secours (dossier choisi par le joueur : Google Drive, OneDrive, clé USB…) ----------------------------

const SECOURS_GARDEES := 10
## Message du dernier échec de copie ("" si la dernière a réussi) : affiché discrètement par le menu pause.
static var avertissement_secours := ""

## Dossier de la copie de secours ("" = désactivée). Test : --test-titre-secours=<dossier> (jamais enregistré).
## En mode outil (tests, captures) : désactivée, pour ne jamais mêler une sauvegarde de test aux copies du joueur.
static func dossier_secours() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--test-titre-secours="):
			return a.substr(21)
	if mode_outil():
		return ""
	return str(option("sauvegarde", "dossier_secours"))

static func _prefixe_secours() -> String:
	return nom() + "_sauvegarde_"

## Après chaque sauvegarde réussie (Monde.sauvegarder) : copie horodatée de la partie (+ options.cfg) dans le dossier de
## secours, écrite en .tmp puis renommée (jamais de fichier à moitié écrit), en gardant les SECOURS_GARDEES dernières.
## Un échec ne lève rien : avertissement dans la console + avertissement_secours ; la sauvegarde locale n'en dépend pas.
static func copie_secours(fichier: String, dossier := "") -> bool:
	if dossier == "":
		dossier = dossier_secours()
	if dossier == "":
		return true
	avertissement_secours = ""
	if not DirAccess.dir_exists_absolute(dossier) and DirAccess.make_dir_recursive_absolute(dossier) != OK:
		return _echec_secours("dossier inaccessible : " + dossier)
	var horodatage := Time.get_datetime_string_from_system(false, true).replace(":", "-").replace(" ", "_")
	var err := _copier_atomique(ProjectSettings.globalize_path(fichier), dossier.path_join("%s%s.json" % [_prefixe_secours(), horodatage]))
	if err != OK:
		return _echec_secours("copie impossible (%s) vers %s" % [error_string(err), dossier])
	if FileAccess.file_exists(fichier_options):
		_copier_atomique(ProjectSettings.globalize_path(fichier_options), dossier.path_join("%soptions_%s.cfg" % [nom() + "_", horodatage]))
	_elaguer(dossier, _prefixe_secours(), ".json")
	_elaguer(dossier, nom() + "_options_", ".cfg")
	return true

static func _echec_secours(message: String) -> bool:
	avertissement_secours = message
	push_warning("Copie de secours : " + message)
	return false

static func _copier_atomique(src: String, dst: String) -> Error:
	if not FileAccess.file_exists(src):
		return ERR_FILE_NOT_FOUND
	var donnees := FileAccess.get_file_as_bytes(src)
	if donnees.is_empty():
		return FileAccess.get_open_error() if FileAccess.get_open_error() != OK else ERR_FILE_CORRUPT
	var tmp := dst + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_buffer(donnees)
	f.close()
	if FileAccess.file_exists(dst):
		DirAccess.remove_absolute(dst)
	return DirAccess.rename_absolute(tmp, dst)

## Copies de secours (chemins absolus), de la plus ancienne à la plus récente (l'horodatage se trie comme du texte).
static func copies_secours(dossier := "") -> PackedStringArray:
	if dossier == "":
		dossier = dossier_secours()
	var res := PackedStringArray()
	if dossier == "" or not DirAccess.dir_exists_absolute(dossier):
		return res
	for f in DirAccess.get_files_at(dossier):
		if f.begins_with(_prefixe_secours()) and f.ends_with(".json"):
			res.append(dossier.path_join(f))
	res.sort()
	return res

## Ne supprime que nos propres copies (préfixe Hollowrim_…), les plus anciennes au-delà de SECOURS_GARDEES.
static func _elaguer(dossier: String, prefixe: String, suffixe: String) -> void:
	var liste := PackedStringArray()
	for f in DirAccess.get_files_at(dossier):
		if f.begins_with(prefixe) and f.ends_with(suffixe):
			liste.append(f)
	liste.sort()
	for i in maxi(0, liste.size() - SECOURS_GARDEES):
		DirAccess.remove_absolute(dossier.path_join(liste[i]))

static func sauvegarde_valide(fichier := "") -> bool:
	if fichier == "":
		fichier = load("res://scripts/monde.gd").fichier_sauvegarde()
	return Sauvegardes.partie_valide(fichier)   # audit lot S : JSON + version + types (.tmp / .bak en secours) ; LOT_S2 : sans rien réparer

## Restaure la copie de secours valide la plus récente à la place de la sauvegarde locale ; une sauvegarde locale
## illisible est gardée à côté (« .corrompue »), jamais effacée. Renvoie true si une copie a été restaurée.
static func restaurer_secours(dossier := "") -> bool:
	var copies := copies_secours(dossier)
	for i in range(copies.size() - 1, -1, -1):
		if restaurer_copie(copies[i]):
			return true
	return false

## Restaure UNE copie de secours (panneau « Charger » de l'écran titre) à la place de la sauvegarde locale. La sauvegarde locale
## n'est jamais effacée : gardée à côté en « .corrompue » si elle est illisible, en « .avant_restauration » sinon.
static func restaurer_copie(copie: String) -> bool:
	var lu := Sauvegardes.lire_partie(copie, false, false)   # LOT_S2 : la copie de l'utilisateur n'est jamais modifiée par une lecture
	if not bool(lu["ok"]):
		return false
	copie = String(lu["source"])   # le fichier réellement lisible (la copie elle-même, sauf temporaire / .bak à côté)
	var abs_locale := ProjectSettings.globalize_path(load("res://scripts/monde.gd").fichier_sauvegarde())
	if FileAccess.file_exists(abs_locale):
		_copier_atomique(abs_locale, abs_locale + (".avant_restauration" if sauvegarde_valide(abs_locale) else ".corrompue"))
	if _copier_atomique(copie, abs_locale) == OK:
		print("Copie de secours restaurée : ", copie)
		return true
	return false

static func _niveau(prog: Variant) -> float:
	return float((prog as Dictionary).get("niveau", 0)) if prog is Dictionary and Sauvegardes.nombre_fini((prog as Dictionary).get("niveau", 0)) else 0.0

## Résumé d'une sauvegarde pour le panneau « Charger » : {date (texte), heure (heure du jeu, -1 si absente), pieces, vie} ;
## {} si le fichier est absent ou illisible.
static func resume_sauvegarde(fichier := "") -> Dictionary:
	if fichier == "":
		fichier = load("res://scripts/monde.gd").fichier_sauvegarde()
	var lu := Sauvegardes.lire_partie(fichier, false, false)   # LOT_S2 : simple consultation, rien de réparé (la partie qui serait chargée)
	if not bool(lu["ok"]):
		return {}
	var d: Dictionary = lu["donnees"]
	var t := Time.get_datetime_dict_from_unix_time(FileAccess.get_modified_time(String(lu["source"])) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60)
	var inv: Variant = d.get("inventaire", {})
	var j: Variant = d.get("joueur", {})
	var prog: Variant = d.get("progression", {})
	return {
		"niveau": int(_niveau(prog)),
		"date": "%02d/%02d/%04d à %02dh%02d" % [t.day, t.month, t.year, t.hour, t.minute],
		"heure": float(d.get("heure", -1.0)),
		"pieces": int(inv.get("pieces", 0)) if inv is Dictionary else 0,
		"vie": float(j.get("vie", 0.0)) if j is Dictionary else 0.0,
	}

# --- chargement étalé (écran titre → écran de chargement) ------------------------------

## Vrai pendant que l'écran de chargement de l'écran titre fait entrer le monde : Monde._ready rend alors une image entre ses étapes
## (l'écran de chargement reste animé). Faux partout ailleurs (tests, outils, captures) : chargement d'un bloc, comme avant.
static var chargement_etale := false
## Étapes de Monde._ready franchies (Monde._chrono) et nom de la dernière : avancement de l'écran de chargement.
static var etapes_chargement := 0
static var etape_chargement := ""

# --- relance du processus -------------------------------------------------------------

## Recréer le monde dans le même processus fait planter Godot (modèles importés rechargés en double, voir F9 dans monde.gd) :
## « Retour au titre », F9 (charger) et toute nouvelle partie après une partie passent par une relance du processus.
## `action` est lue par l'écran titre au démarrage suivant : "" (titre), "continuer" (charge la partie aussitôt).
static func relancer(action := "") -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("relance", "action", action)
	cfg.save(_fichier_relance())
	# get_cmdline_args() n'inclut pas les arguments utilisateur (après « -- ») : on les remet (--hors-ecran, tests…)
	var args := OS.get_cmdline_args()
	if not OS.get_cmdline_user_args().is_empty():
		args.append("--")
		args.append_array(OS.get_cmdline_user_args())
	if sortie_directe():
		OS.create_process(OS.get_executable_path(), args)   # nouveau processus détaché, puis fin directe de celui-ci
		quitter()
		return
	OS.set_restart_on_exit(true, args)
	var arbre := Engine.get_main_loop() as SceneTree
	arbre.paused = false
	arbre.quit()

## Jeu exporté (modèle « release ») : le nettoyage du moteur à la sortie PLANTE une fois le monde chargé (Windows 0xC0000374
## corruption du tas, ou 0xC0000005 ; mesuré le 2026-10-26 sur Hollowrim 0.1.0, que l'on quitte 6 s ou 45 s après le chargement ;
## l'éditeur et le modèle « debug » sortent proprement). Le plantage empêchait aussi la relance (« Retour au titre »).
## Tout étant déjà écrit (sauvegarde, options : fichiers fermés), le processus se termine donc directement (code 0).
## En développement (éditeur, build debug) : sortie normale, pour garder les avertissements de fuites.
static func sortie_directe() -> bool:
	return not OS.is_debug_build()

## Quitter le jeu (menus, fermeture de la fenêtre) : voir sortie_directe().
static func quitter(code := 0) -> void:
	if sortie_directe():
		# corps bâtis pendant le chargement : rangés AVANT la sortie directe (Monde._exit_tree, qui le fait d'habitude, n'est pas
		# appelé ici : en jouant puis en quittant par le menu, le jeu exporté ne rangeait jamais ses corps et les rebâtissait au lancement suivant)
		CachePersos.ecrire_en_attente()
		if ReseauTransportEOS.sortie_propre():   # EOS initialisé : quitte le salon (1 s max) puis tue le processus lui-même
			return
		OS.kill(OS.get_process_id())
		return
	if ReseauTransportEOS.sortie_propre():
		return
	(Engine.get_main_loop() as SceneTree).quit(code)

## Lit l'action laissée par relancer() et la consomme (une seule fois).
static func lire_relance() -> String:
	var f := _fichier_relance()
	if not FileAccess.file_exists(f):
		return ""
	var cfg := ConfigFile.new()
	cfg.load(f)
	var action := str(cfg.get_value("relance", "action", ""))
	if action != "":
		cfg.set_value("relance", "action", "")
		cfg.save(f)
	return action

## Un fichier par copie du projet (comme la sauvegarde de test) : deux worktrees lancés en même temps ne se mélangent pas.
static func _fichier_relance() -> String:
	return "user://relance_%08x.cfg" % (hash(ProjectSettings.globalize_path("res://")) & 0xffffffff)
