// Éclair lointain de l'orage (scripts/fx/pixel_fx_eclair.gd) : bande de quads face caméra, tracé net, noyau blanc bleuté, aucune lumière.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform vec3 coeur : source_color = vec3(0.92, 0.96, 1.0);
uniform vec3 bord : source_color = vec3(0.55, 0.68, 0.95);
varying float v_bord;
void vertex() {
	v_bord = COLOR.r;
}
void fragment() {
	vec3 c = v_bord > 0.5 ? bord : coeur;
	c = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
	ALBEDO = c;
	ALPHA = 1.0;
}
