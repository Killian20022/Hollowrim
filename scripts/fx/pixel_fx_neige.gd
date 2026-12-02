class_name PixelFxNeige
extends RefCounted
## Chute de neige PixelFX (fx/pixelfx_monde passe 2, variante de scripts/neige.gd) : même zone, même vent que la neige du jeu, mais chaque flocon est un
## CARRÉ NET de 1 à 2 pixels (une petite croix de 3 pixels près de l'œil), accroché à la grille des pixels (shaders/pixel_fx_flocon.gdshader) :
## plus de grésillement de demi-pixels, deux tons (blanc bleuté / bleu-gris) pour se lire sur la neige comme sur les sapins, de jour comme de nuit.
## v1 (planche « weather/snow » en billboards) abandonnée : une étoile de 9 px réduite à 4 px donnait de la bouillie.
## Blizzard : `PixelFxNeige.meteo(neige, tempete)` (monde.gd, cycle.tempete 0..1) : plus de flocons, plus rapides, vent horizontal.
## Option : `--pixelfx` active la variante dans monde.gd (--pixelfx=neige l'impose seule) ; réglage Options > Effets lointains PixelFX.

const SH := preload("res://shaders/pixel_fx_flocon.gdshader")
const TOTAL := 8000          # flocons alloués (une fois) ; la densité calme/tempête passe par amount_ratio, sans réallocation
const CALME := 0.6           # part visible par temps calme (4800 : des flocons de 2-3 px sont plus lisibles que les points de 2 px de la neige du jeu)

static func creer(graine := -1) -> GPUParticles3D:
	var neige := GPUParticles3D.new()
	neige.amount = TOTAL
	neige.amount_ratio = CALME
	neige.lifetime = 9.0
	neige.preprocess = 9.0
	neige.local_coords = false
	neige.visibility_aabb = AABB(Vector3(-40, -30, -40), Vector3(80, 50, 80))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(28, 1, 28)
	pm.direction = Vector3(0.35, -1, 0.15)
	pm.spread = 15.0
	pm.initial_velocity_min = 0.9
	pm.initial_velocity_max = 1.5
	pm.gravity = Vector3(0.1, -0.25, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.0
	pm.turbulence_noise_scale = 6.0
	pm.turbulence_influence_min = 0.02
	pm.turbulence_influence_max = 0.06
	pm.scale_min = 0.075   # le carré fait 1 m ; l'échelle de la particule = taille du flocon en mètres
	pm.scale_max = 0.16
	neige.process_material = pm
	if graine >= 0:
		neige.use_fixed_seed = true
		neige.seed = graine
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var mat := ShaderMaterial.new()
	mat.shader = SH
	q.material = mat
	neige.draw_pass_1 = q
	neige.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	neige.set_meta("pixelfx_neige", true)
	neige.set_meta("tempete", -1.0)
	return neige

## Densité et vent selon la tempête (0 calme .. 1 blizzard) ; ne fait rien si la valeur n'a pas bougé (appel à chaque image possible).
static func meteo(neige: GPUParticles3D, tempete: float) -> void:
	if neige == null or not neige.has_meta("pixelfx_neige") or absf(float(neige.get_meta("tempete")) - tempete) < 0.01:
		return
	neige.set_meta("tempete", tempete)
	var t := clampf(tempete, 0.0, 1.0)
	neige.amount_ratio = lerpf(CALME, 1.0, t)
	var pm := neige.process_material as ParticleProcessMaterial
	pm.gravity = Vector3(lerpf(0.1, 3.2, t), lerpf(-0.25, -0.9, t), lerpf(0.0, 0.8, t))
	pm.initial_velocity_min = lerpf(0.9, 1.8, t)
	pm.initial_velocity_max = lerpf(1.5, 2.8, t)
	pm.turbulence_influence_max = lerpf(0.06, 0.16, t)

## Météo (scripts/meteo/meteo.gd) : densité 0..1 (part des flocons visibles ; 0 = rien dans l'air) et vent/tempête 0..1 (vitesse, inclinaison).
## Même écriture que `meteo`, sans le palier « calme » : la neige légère est une vraie neige rare, le clair n'a aucun flocon.
static func regler(neige: GPUParticles3D, densite: float, t_vent: float) -> void:
	if neige == null or not neige.has_meta("pixelfx_neige"):
		return
	var actif := densite > 0.01
	if neige.emitting != actif:
		neige.emitting = actif
	if not actif:
		return
	var cle := Vector2(snappedf(densite, 0.01), snappedf(t_vent, 0.01))
	if neige.has_meta("regle") and neige.get_meta("regle") == cle:
		return
	neige.set_meta("regle", cle)
	neige.amount_ratio = clampf(densite, 0.02, 1.0)
	var t := clampf(t_vent, 0.0, 1.0)
	var pm := neige.process_material as ParticleProcessMaterial
	pm.gravity = Vector3(lerpf(0.1, 3.2, t), lerpf(-0.25, -0.9, t), lerpf(0.0, 0.8, t))
	pm.initial_velocity_min = lerpf(0.9, 1.8, t)
	pm.initial_velocity_max = lerpf(1.5, 2.8, t)
	pm.turbulence_influence_max = lerpf(0.06, 0.16, t)
