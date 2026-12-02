// Impacts de pluie SUR L'EAU (scripts/fx/pixel_fx_ruisseau.gd) : anneaux plats concentriques (ellipses de pixels nettes) + couronne de gouttelettes qui
// jaillissent en parabole + petite tige centrale. Dessiné dans le fragment, sur une grille de « pixels de sprite » (aucune texture) ; la taille suit la
// distance (un impact reste lisible de 3 à 40 m) et l'aplatissement de l'anneau suit l'angle de vue. INSTANCE_CUSTOM = (naissance, taille, graine, _).
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform vec3 clair : source_color = vec3(0.90, 0.96, 1.0);
uniform vec3 moyen : source_color = vec3(0.62, 0.76, 0.94);
uniform vec3 ombre : source_color = vec3(0.34, 0.48, 0.72);
uniform float maintenant = 0.0;
uniform float duree = 0.8;
uniform float distance_max = 46.0;

varying flat vec2 v_c;
varying flat float v_k;
varying flat float v_sc;
varying flat float v_sq;
varying flat float v_rpx;
varying flat float v_graine;
varying flat float v_hc;

float h11(float x) {
	return fract(sin(x * 127.1 + 31.7) * 43758.5453);
}

void vertex() {
	vec3 c3 = MODEL_MATRIX[3].xyz;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	float dist = length(c3 - cam);
	float k = (maintenant - INSTANCE_CUSTOM.x) / duree;
	vec4 ct = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(c3, 1.0));
	if (k < 0.0 || k > 1.0 || ct.w < 0.3 || dist > distance_max) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		vec2 vp = VIEWPORT_SIZE;
		float ppm = abs(PROJECTION_MATRIX[1][1]) / ct.w * vp.y * 0.5;
		float sc = clamp(floor(ppm * 0.045 + 0.5), 1.0, 3.0);
		float rmax = (0.30 + 0.012 * dist) * INSTANCE_CUSTOM.y;
		float rpx = ppm * rmax;
		float sq = clamp(abs(normalize(cam - c3).y), 0.16, 0.95);
		float hc = (0.2 + 0.1 * INSTANCE_CUSTOM.y + 0.004 * dist) * ppm / sc;   // hauteur des gouttelettes, en pixels de sprite
		vec2 p0 = (ct.xy / ct.w * 0.5 + 0.5) * vp;
		p0 = floor(p0 / sc) * sc + sc * 0.5;
		v_c = p0;
		v_k = k;
		v_sc = sc;
		v_sq = sq;
		v_rpx = rpx / sc;
		v_graine = INSTANCE_CUSTOM.z;
		v_hc = hc;
		float hx = min(rpx * 1.1 + sc * 4.0, 170.0);
		float hy = min(rpx * sq * 1.1 + hc * sc * 1.15 + sc * 4.0, 170.0);
		vec2 p = p0 + sign(VERTEX.xy) * vec2(hx, hy) + vec2(0.0, hy * 0.0);
		// profondeur ramenée vers l'œil de la portée de l'anneau : la moitié proche de la couronne (plus près de la caméra que le centre) ne passe plus sous la surface
		vec4 cz = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(c3 + normalize(cam - c3) * (rmax + 0.25), 1.0));
		POSITION = vec4((p / vp * 2.0 - 1.0) * ct.w, cz.z / cz.w * ct.w, ct.w);
	}
}

float anneau(vec2 D, float r, float sq) {
	if (r < 0.7) {
		return 0.0;
	}
	float e = length(vec2(D.x, D.y / sq));
	float grad = length(vec2(D.x, D.y / (sq * sq))) / max(e, 0.001);
	return abs(e - r) < 0.5 * grad + 0.02 ? 1.0 : 0.0;
}

void fragment() {
	vec2 D = floor((FRAGCOORD.xy - v_c) / v_sc + 0.5);
	D.y = -D.y;   // FRAGCOORD a son origine en haut : y vers le haut de l'écran
	float k = v_k;
	float sq = v_sq;
	float R = v_rpx;
	vec3 c = vec3(0.0);
	bool pt = false;
	// anneau principal : s'élargit en ralentissant ; ride intérieure en retard
	float e1 = 1.0 - (1.0 - k) * (1.0 - k);
	if (anneau(D, max(R * e1, 0.0), sq) > 0.5) {
		pt = true;
		// deux tons comme l'anneau de la planche eau_pas du pack : moitié lointaine claire, moitié proche sombre (lisible sur l'eau claire de jour ET sombre de nuit)
		c = D.y > 0.0 ? (k < 0.5 ? clair : moyen) : (k < 0.45 ? ombre : moyen);
		if (D.y <= 0.0 && k > 0.45 && mod(D.x, 2.0) != 0.0) {
			pt = false;   // anneau proche en pointillé en fin de vie (le dessin du pack)
		}
	}
	float k2 = k - 0.16;
	if (k2 > 0.0) {
		float e2 = 1.0 - (1.0 - k2) * (1.0 - k2);
		if (anneau(D, R * 0.5 * e2, sq) > 0.5) {
			pt = true;
			c = moyen;
		}
	}
	// point d'impact
	if (k < 0.14 && D == vec2(0.0)) {
		pt = true;
		c = clair;
	}
	// tige centrale
	if (k < 0.36 && D.x == 0.0 && D.y > 0.0 && D.y <= floor(v_hc * 0.55 * sin(3.14159 * k / 0.36)) + 1.0) {
		pt = true;
		c = clair;
	}
	// couronne : 6 gouttelettes en parabole, chacune sa direction, sa hauteur, sa portée
	for (int i = 0; i < 6; i++) {
		float fi = float(i);
		float a = v_graine * 6.2831 + fi * 1.0472 + (h11(v_graine * 9.0 + fi) - 0.5) * 0.7;
		float ku = clamp((k - 0.02 * fi) / 0.62, 0.0, 1.0);
		if (ku > 0.0 && ku < 1.0) {
			float port = R * (0.28 + 0.42 * h11(v_graine * 3.0 + fi * 5.0)) * ku;
			float haut = v_hc * (0.55 + 0.5 * h11(v_graine * 7.0 + fi * 2.0));
			vec2 g = vec2(cos(a) * port, sin(a) * port * sq + haut * 4.0 * ku * (1.0 - ku));
			if (D == floor(g + 0.5)) {
				pt = true;
				c = ku < 0.55 ? clair : moyen;
			}
		}
	}
	if (!pt) {
		discard;
	}
	if (k > 0.7 && mod(D.x + D.y, 2.0) != 0.0) {
		discard;   // fin de vie : tramage en damier, net (pas de bruit)
	}
	if (k > 0.86) {
		discard;
	}
	c = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
	ALBEDO = c;
	ALPHA = 1.0;
}
