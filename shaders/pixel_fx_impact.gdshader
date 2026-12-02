// Impacts de pluie au sol (scripts/fx/pixel_fx_pluie.gd) : une COURONNE de quelques pixels, dessinée dans le fragment (aucune texture) sur une grille
// de « pixels de sprite » de `sc` pixels d'écran (1 près, 1 loin ; 2 jamais plus : ce sont des gouttes, pas des gerbes). Âge dans INSTANCE_CUSTOM.x
// (date de naissance, secondes, `maintenant` uniforme) ; une instance morte (âge > duree) n'est pas dessinée. Les impacts de loin sont des points.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform vec3 clair : source_color = vec3(0.86, 0.93, 1.0);
uniform vec3 ombre : source_color = vec3(0.45, 0.58, 0.80);
uniform float maintenant = 0.0;
uniform float duree = 0.32;
uniform float distance_max = 22.0;
uniform float gros = 0.0;              // fx/meteo_v2 passe 2 (pluie sur les rochers) : pixel de sprite de 2 px dès 3,5 px d'impact (couronne lisible de près)

varying float v_age;
varying vec2 v_centre;
varying float v_sc;
varying float v_ton;
varying float v_dist;

void vertex() {
	vec3 c3 = MODEL_MATRIX[3].xyz;
	vec4 centre = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(c3, 1.0));
	vec2 vp = VIEWPORT_SIZE;
	float w = max(centre.w, 0.0001);
	v_age = (maintenant - INSTANCE_CUSTOM.x) / duree;
	v_ton = fract(INSTANCE_CUSTOM.x * 37.7);
	v_dist = length(c3 - INV_VIEW_MATRIX[3].xyz);
	float reel = 0.34 * abs(PROJECTION_MATRIX[1][1]) / w * vp.y * 0.5;   // pixels d'écran d'un impact de 0,34 m de large
	v_sc = reel > (gros > 0.5 ? 3.5 : 7.0) ? 2.0 : 1.0;
	if (v_age < 0.0 || v_age > 1.0 || centre.w < 0.2 || v_dist > distance_max) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		vec2 p = (centre.xy / w * 0.5 + 0.5) * vp;
		p = floor(p + 0.5);
		v_centre = p;
		p += VERTEX.xy * 14.0 * v_sc;
		POSITION = vec4((p / vp * 2.0 - 1.0) * centre.w, centre.z, centre.w);
	}
}

void fragment() {
	vec2 d = floor((floor(FRAGCOORD.xy) - v_centre + 0.5) / v_sc);   // pixel de sprite, y vers le haut de l'écran inchangé
	float k = clamp(v_age, 0.0, 1.0);
	float r = floor(1.0 + 3.2 * sqrt(k));
	float h = floor(2.2 * sin(3.14159 * k));
	bool pt = false;
	// couronne : deux gouttelettes qui s'écartent et montent, un point central bref, une ride au sol
	if (abs(d.x) == r && d.y == h) { pt = true; }
	if (abs(d.x) == max(r - 1.0, 0.0) && d.y == max(h - 1.0, 0.0) && k > 0.25 && (v_sc < 1.5 || gros > 0.5)) { pt = true; }
	if (d.x == 0.0 && d.y == 0.0 && k < 0.4) { pt = true; }
	if (!pt) {
		discard;
	}
	if (k > 0.7 && fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5453) < (k - 0.7) * 3.3) {
		discard;
	}
	vec3 c = (v_ton < 0.35 || k > 0.55) ? ombre : clair;
	c = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
	ALBEDO = c;
	ALPHA = 1.0;
}
