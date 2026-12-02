// Flash bref de la silhouette d'un ennemi frappé par la foudre (PixelFxV4.flash_corps) : couche ADDITIVE posée en material_overlay.
// Convention du projet : additif = blend_premul_alpha avec ALPHA = 0 (jamais blend_add + ALPHA : masse noire). Liseré plus fort que le centre.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_back, depth_draw_never, fog_disabled, shadows_disabled;

uniform vec3 couleur = vec3(0.42, 0.55, 1.0);
uniform float force = 1.0;

void fragment() {
	float bord = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 1.5);
	ALBEDO = couleur * force * (0.35 + 0.65 * bord);
	ALPHA = 0.0;
}
