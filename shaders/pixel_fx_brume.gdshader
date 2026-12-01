// Bancs de brume basse (scripts/fx/pixel_fx_pluie.gd, « weather/fog » de PixelFX) : de grandes cartes face caméra dessinées comme des BANDES DE PIXELS
// plats (deux tons, bords en damier de 2x2 pixels) : aucun dégradé lisse (la bible l'interdit) ni poussière de points. Le champ est un bruit de valeurs
// qui dérive lentement ; les bancs s'effacent au contact du sol (profondeur), près de l'œil et au loin (le brouillard prend le relais).
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform sampler2D profondeur_ecran : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 teinte : source_color = vec3(0.62, 0.72, 0.86);
uniform float densite = 1.0;
uniform float temps = 0.0;

varying float v_graine;
varying float v_dist;

void vertex() {
	vec3 c3 = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	v_graine = fract(sin(float(INSTANCE_ID) * 78.233) * 43758.5453);
	v_dist = length(c3 - INV_VIEW_MATRIX[3].xyz);
	// carte face caméra (axes de la caméra, centre du banc), plus large que haute
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(s, 0.0, 0.0, 0.0), vec4(0.0, s * 0.32, 0.0, 0.0), vec4(0.0, 0.0, s, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

float h21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 u = UV * 2.0 - 1.0;
	// forme : ellipse + bruit qui dérive (des lambeaux, jamais un disque)
	float e = 1.0 - (u.x * u.x + u.y * u.y * 1.8);
	vec2 q = UV * vec2(5.0, 2.2) + vec2(v_graine * 37.0 + temps * 0.05, v_graine * 11.0);
	float n = vnoise(q) * 0.6 + vnoise(q * 2.3 + 7.0) * 0.4;
	float a = (e * 1.25 + (n - 0.5) * 0.9) * densite;
	// fondus : proche de l'œil, au loin, contact avec le décor
	a *= smoothstep(4.0, 11.0, v_dist) * (1.0 - smoothstep(26.0, 34.0, v_dist));
	float prof = texture(profondeur_ecran, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, prof, 1.0);
	float z_scene = -v.z / v.w;
	a *= clamp((z_scene - (-VERTEX.z)) / 1.5, 0.0, 1.0);
	vec2 bloc = floor(FRAGCOORD.xy * 0.5);
	bool damier = mod(bloc.x + bloc.y, 2.0) < 0.5;
	if (a < 0.30 || (a < 0.42 && damier)) {
		discard;
	}
	vec3 c = teinte * (a > 0.62 ? 1.0 : 0.88);   // deux tons : cœur clair, lisière un peu plus sombre
	c = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
	ALBEDO = c;
	ALPHA = 1.0;
}
