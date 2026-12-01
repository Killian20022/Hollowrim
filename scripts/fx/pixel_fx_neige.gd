class_name PixelFxNeige
extends RefCounted
## Chute de neige PixelFX (fx/pixelfx_v2, variante de scripts/neige.gd) : mêmes particules, même zone, même vent que la neige du jeu,
## mais chaque flocon est un des petits sprites de PixelFX « weather/snow » (étoile à 8 branches, croix, points) au lieu d'un carré uni.
## Atlas assets/fx/pixelfx/flocons.png (10 cases 9x9 extraites de la planche par outils/pixelfx/glyphes_neige.mjs, MIT, voir THIRD_PARTY.md).
## Cohérence plutôt que surcharge : moins de flocons que la neige du jeu (3200 contre 5000) et seulement ~1 sur 5 est une étoile.
## Option : `--pixelfx` active la variante dans monde.gd (--pixelfx=neige l'impose seule) ; réglage Options > Effets lointains PixelFX.

const ATLAS := preload("res://assets/fx/pixelfx/flocons.png")
const CASES := 10   # 2 étoiles + 4 petits points x2

static func creer(graine := -1) -> GPUParticles3D:
	var neige := GPUParticles3D.new()
	neige.amount = 3200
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
	pm.scale_min = 0.7
	pm.scale_max = 1.5
	pm.anim_offset_min = 0.0   # une case de l'atlas au hasard par flocon (vitesse d'animation nulle)
	pm.anim_offset_max = 0.999
	neige.process_material = pm
	if graine >= 0:
		neige.use_fixed_seed = true
		neige.seed = graine
	var q := QuadMesh.new()
	q.size = Vector2(0.11, 0.11)
	var mq := StandardMaterial3D.new()
	mq.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mq.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mq.particles_anim_h_frames = CASES
	mq.particles_anim_v_frames = 1
	mq.particles_anim_loop = false
	mq.albedo_texture = ATLAS
	mq.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mq.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mq.alpha_scissor_threshold = 0.5
	mq.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	mq.distance_fade_min_distance = 0.4
	mq.distance_fade_max_distance = 1.5
	q.material = mq
	neige.draw_pass_1 = q
	neige.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return neige
