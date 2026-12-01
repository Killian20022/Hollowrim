class_name DiagCharge
extends RefCounted
## Journal de diagnostic du chargement : une ligne par étape lourde, écrite et VIDÉE aussitôt dans user://logs/diagnostic_chargement.log.
## Si le jeu plante (pilote graphique), la dernière ligne du fichier est la dernière étape atteinte. Au lancement suivant, le journal
## du lancement précédent est conservé sous diagnostic_chargement_precedent.log (celui qu'il faut envoyer en cas de plantage).
## Appelable depuis n'importe quel fil. Un appel coûte une écriture de ~100 octets : à réserver aux étapes (pas aux boucles).

const CHEMIN := "user://logs/diagnostic_chargement.log"
const PRECEDENT := "user://logs/diagnostic_chargement_precedent.log"

static var _m := Mutex.new()
static var _f: FileAccess = null
static var _t0 := 0

static func _ouvrir() -> void:
	if _f != null:
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://logs"))
	if FileAccess.file_exists(CHEMIN):
		DirAccess.rename_absolute(ProjectSettings.globalize_path(CHEMIN), ProjectSettings.globalize_path(PRECEDENT))
	_f = FileAccess.open(CHEMIN, FileAccess.WRITE)
	_t0 = Time.get_ticks_msec()

## Écrit « [+temps ms] [fil] message » et vide le tampon (survit à un plantage du processus).
static func etape(message: String) -> void:
	if DisplayServer.get_name() == "headless":
		return   # tests sans fenêtre : pas de fichier (les tests ne chargent pas de pilote graphique)
	_m.lock()
	_ouvrir()
	if _f != null:
		var fil := "principal" if OS.get_thread_caller_id() == OS.get_main_thread_id() else "fil%d" % OS.get_thread_caller_id()
		_f.store_line("[+%6d ms] [%s] %s" % [Time.get_ticks_msec() - _t0, fil, message])
		_f.flush()
	_m.unlock()
