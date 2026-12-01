// Gouttes d'eau PIXEL (fx/eau_v2) : un MultiMesh de carrés face caméra, calés sur la grille des pixels de l'écran (comme pixel_fx_monde.gdshaderinc).
// Une goutte = un cœur de `coeur` pixels entiers + UN pixel de liseré sombre tout autour (coins coupés : une petite perle), reflet blanc en haut à gauche,
// ombre en bas à droite. Pas de mélange : tout ou rien (discard), puis ps1_post comme le reste.
// INSTANCE_CUSTOM : x = taille (m), y = ton (0 eau, 1 écume), z = opacité par damier (1 = pleine ; < 1 = la goutte s'éteint en perdant des pixels).
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform float lum = 1.0;
uniform vec3 c_blanc : source_color = vec3(0.93, 0.97, 1.0);
uniform vec3 c_clair : source_color = vec3(0.60, 0.80, 0.96);
uniform vec3 c_moyen : source_color = vec3(0.24, 0.50, 0.80);
uniform vec3 c_liser : source_color = vec3(0.06, 0.14, 0.32);
uniform vec2 oeil = vec2(0.5, 1.2);       // fondu de proximité (m) : rien de parasite contre la caméra

varying flat float v_quad;
varying flat float v_ton;
varying flat float v_op;
varying float v_fondu;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec4 cc = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(centre, 1.0));
	vec2 vp = VIEWPORT_SIZE;
	float w = max(cc.w, 0.0001);
	vec2 pc = (cc.xy / w * 0.5 + 0.5) * vp;
	float foc = abs(PROJECTION_MATRIX[1][1]) * vp.y * 0.5;
	float coeur = max(1.0, floor(INSTANCE_CUSTOM.x * foc / w + 0.5));
	coeur = min(coeur, 6.0);
	float quad = coeur + 2.0;
	// centre calé : bords du carré sur des frontières de pixels
	vec2 c = (mod(quad, 2.0) > 0.5) ? floor(pc) + 0.5 : floor(pc + 0.5);
	vec2 p = c + VERTEX.xy * quad;
	vec3 vers_cam = normalize(INV_VIEW_MATRIX[3].xyz - centre);
	vec4 cz = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(centre + vers_cam * 0.25, 1.0));
	POSITION = vec4((p / vp * 2.0 - 1.0) * cc.w, cz.z / max(cz.w, 0.0001) * cc.w, cc.w);
	v_quad = quad;
	v_ton = INSTANCE_CUSTOM.y;
	v_op = INSTANCE_CUSTOM.z;
	v_fondu = smoothstep(oeil.x, oeil.y, length(centre - INV_VIEW_MATRIX[3].xyz));
}

void fragment() {
	if (v_fondu < 0.5) {
		discard;
	}
	float q = v_quad;
	vec2 ij = floor(UV * q);
	ij = clamp(ij, vec2(0.0), vec2(q - 1.0));
	bool bx = ij.x < 0.5 || ij.x > q - 1.5;
	bool by = ij.y < 0.5 || ij.y > q - 1.5;
	if (bx && by) {
		discard;   // coins coupés
	}
	// extinction : des pixels en moins, jamais de transparence
	if (v_op < 0.999) {
		float h = fract(sin(dot(ij + q, vec2(12.9898, 78.233))) * 43758.5453);
		if (h > v_op) {
			discard;
		}
	}
	vec3 col;
	if (bx || by) {
		col = v_ton > 0.5 ? c_moyen : c_liser;
	} else {
		bool haut_g = ij.x < 1.5 && ij.y < 1.5;
		bool bas_d = ij.x > q - 2.5 || ij.y > q - 2.5;
		if (v_ton > 0.5) {
			col = haut_g ? c_blanc : (bas_d && q > 3.5 ? c_clair : c_blanc);
		} else {
			col = haut_g ? c_blanc : (bas_d && q > 3.5 ? c_moyen : c_clair);
		}
	}
	ALBEDO = col * lum;
	ALPHA = 1.0;
}
