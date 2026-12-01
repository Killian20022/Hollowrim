// Brouillard en bandes de profondeur, plein écran (un quad qui suit la caméra, lecture de la profondeur).
// Technique : « Banded Depth Fog » de KnightNine, https://godotshaders.com/shader/banded-depth-fog/
//   Licence : CC0 (« The shader code and all code snippets in this post are under CC0 license »), vérifiée le 2026-12-01.
// Réécriture simplifiée pour Hollowrim (essai env/essais_environnement, option --env-brouillard=bandes) : bandes planes seulement
// (le polygone / la courbure FOV de l'original sont retirés), même rampe début/fin/courbe que le brouillard du moteur, ciel exclu.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D tex_profondeur : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 couleur : source_color = vec4(0.05, 0.075, 0.13, 1.0);
uniform float debut = 15.0;     // m
uniform float fin = 60.0;       // m (la bande pleine commence ici)
uniform float courbe = 1.0;
uniform float bandes : hint_range(2.0, 32.0) = 7.0;
uniform float force : hint_range(0.0, 1.0) = 1.0;
uniform float coupe = 1.0e9;    // m : au-delà (arrière-plan lointain à profondeur truquée près du plan lointain), on ne brouille pas

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float d = texture(tex_profondeur, SCREEN_UV).x;
	if (d <= 0.000001) { discard; }   // ciel (profondeur inversée : 0 = infini) : le moteur ne le brouille pas non plus
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float lin = -v.z / v.w;
	if (lin > coupe) { discard; }
	float m = clamp((lin - debut) / max(fin - debut, 0.01), 0.0, 1.0);
	m = pow(m, courbe);
	float b = floor(m * bandes + 0.5) / bandes;
	ALBEDO = couleur.rgb;
	ALPHA = b * force;
}
