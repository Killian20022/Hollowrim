// Flaques de pluie (scripts/fx/pixel_fx_ruisseau.gd) : taches irrégulières POSÉES SUR LE SOL, en pixels de 7 cm, qui grandissent avec `mouille` (0..1),
// reflet de ciel par points, bord clair, petits anneaux d'impacts qui se renouvellent. Tout est dessiné dans le fragment ; INSTANCE_CUSTOM = (_, diamètre m, graine, taille 0..1).
shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never, fog_disabled, shadows_disabled;

uniform vec3 fond : source_color = vec3(0.16, 0.22, 0.34);
uniform vec3 reflet : source_color = vec3(0.50, 0.62, 0.80);
uniform vec3 bord : source_color = vec3(0.34, 0.44, 0.62);
uniform vec3 anneau : source_color = vec3(0.86, 0.93, 1.0);
uniform float mouille = 0.0;
uniform float maintenant = 0.0;
uniform float pluie = 1.0;
uniform float cell = 0.07;

varying flat float v_diam;
varying flat float v_graine;
varying flat float v_taille;
varying vec2 v_loc;

float h11(float x) {
	return fract(sin(x * 127.1 + 31.7) * 43758.5453);
}

void vertex() {
	v_diam = INSTANCE_CUSTOM.y;
	v_graine = INSTANCE_CUSTOM.z;
	v_taille = INSTANCE_CUSTOM.w;
	v_loc = VERTEX.xz * v_diam;
}

void fragment() {
	float R = 0.5 * v_diam;
	vec2 g = floor(v_loc / cell) * cell + cell * 0.5;
	float r = length(g);
	float ang = atan(g.y, g.x);
	float ondul = 0.80 + 0.2 * sin(ang * 3.0 + v_graine * 6.0) + 0.1 * sin(ang * 5.0 + v_graine * 14.0) + 0.06 * (h11(floor(g.x / cell) * 3.1 + floor(g.y / cell) * 7.7 + v_graine) - 0.5);
	float grandi = mouille * (0.45 + 0.55 * v_taille);
	float lim = R * ondul * grandi;
	if (grandi < 0.12 || r > lim) {
		discard;
	}
	vec3 c = fond;
	float hc = h11(floor(g.x / cell) * 1.7 + floor(g.y / cell) * 5.3 + v_graine * 11.0);
	if (r > lim - cell * 1.1) {
		c = bord;
	} else if (hc < 0.05 || (abs(g.y - 0.2 * R) < cell * 0.6 && g.x < 0.15 * R && g.x > -0.5 * R)) {   // reflet : quelques points + une bande de ciel
		c = reflet;
	}
	// anneaux d'impacts : trois centres qui changent à chaque cycle
	float act = clamp(pluie * 1.4, 0.0, 1.0);
	for (int j = 0; j < 3; j++) {
		float fj = float(j);
		float t = maintenant * 1.1 + v_graine * 3.1 + fj * 0.37;
		float cyc = floor(t);
		float ph = fract(t);
		vec2 c0 = (vec2(h11(cyc * 1.3 + fj * 7.0 + v_graine), h11(cyc * 2.9 + fj * 3.0 + v_graine * 2.0)) - 0.5) * lim * 1.1;
		float rad = ph * 0.26;
		if (ph < 0.8 && h11(cyc + fj * 13.0 + v_graine * 5.0) < act && abs(length(g - c0) - rad) < cell * 0.55 && length(c0) < lim * 0.85) {
			c = ph < 0.4 ? anneau : reflet;
		}
	}
	c = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
	ALBEDO = c;
	ALPHA = 0.9;
}
