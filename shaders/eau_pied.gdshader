// Pied de cascade PIXEL (fx/eau_v2) : un plan posé sur l'eau du bassin, calé sur les TEXELS d'eau de 1/16 m (agrandis avec la distance comme
// eau_anneaux.gdshader : jamais sous un pixel d'écran). Trois couches, jamais d'alpha (discard) :
//  1. une barre d'écume blanche au pied du rideau, ailes plus larges que la nappe (comme le pied évasé du pack PixelFX water/waterfall) ;
//  2. des plaques d'écume qui s'éloignent du pied et s'effritent ;
//  3. deux anneaux qui s'élargissent depuis le pied (même palette que les anneaux de PixelFxEclaboussure).
// pied = (x, z) du centre du pied dans le monde + (ax, az) direction de sortie (unitaire) ; demi = demi-largeur de la nappe.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform vec4 pied = vec4(0.0, 0.0, 1.0, 0.0);
uniform float demi = 2.0;
uniform float ext = 0.0;              // m : décalage du pied vers l'extérieur (rochers au pied de la chute : l'écume se pose devant eux)
uniform float portee = 2.6;           // m : distance maximale des anneaux
uniform float lum = 1.0;
uniform float temps_force = -1.0;
uniform vec3 c_blanc : source_color = vec3(0.93, 0.97, 1.0);
uniform vec3 c_clair : source_color = vec3(0.60, 0.80, 0.96);
uniform vec3 c_moyen : source_color = vec3(0.24, 0.50, 0.80);

varying vec2 pos_monde;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	pos_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float T0 = temps_force >= 0.0 ? temps_force : TIME;
	vec2 fw = max(abs(dFdx(pos_monde)), abs(dFdy(pos_monde)));
	float pix = max(fw.x, fw.y);
	float lod = clamp(ceil(log2(max(pix * 16.0, 1.0))), 0.0, 3.0);
	float cell = exp2(lod) / 16.0;
	vec2 tc = floor(pos_monde / cell);
	vec2 q = (tc + 0.5) * cell;
	vec2 d = q - pied.xy;
	vec2 ax = pied.zw;
	vec2 pz = vec2(-ax.y, ax.x);
	float w = dot(d, ax) - ext;
	float u = dot(d, pz);
	if (w < -0.05) {
		discard;
	}
	float du = max(abs(u) - demi, 0.0);
	float r = length(vec2(max(w, 0.0), du));
	float Tq = floor(T0 * 10.0) / 10.0;
	float jit = floor(T0 * 5.0);
	float ton = -1.0;     // 0 moyen, 1 clair, 2 blanc
	// 1. barre d'écume au pied : dense, ailes un peu plus larges que la nappe
	float aile = 1.0 - smoothstep(demi + 0.15, demi + 0.65, abs(u));
	float prof_barre = (0.28 + 0.16 * hash21(vec2(floor(u / cell), 3.0))) * aile;
	if (w < prof_barre && aile > 0.0) {
		ton = hash21(tc + jit * 1.7) > 0.22 ? 2.0 : 1.0;
	}
	// 2. plaques qui dérivent vers l'extérieur et s'effritent
	if (ton < 0.0) {
		float ws = w - Tq * 0.50;
		vec2 tp = floor(vec2(ws, u) / cell);
		float h1 = hash21(tp + 9.1);
		float dens = (1.0 - smoothstep(0.1, 1.7, r)) * (1.0 - smoothstep(demi, demi + 0.9, abs(u)) * 0.9);
		// grosses plaques : le motif est lissé sur 3 texels, comme les amas du pack
		float h2 = hash21(floor(tp / 3.0) + 4.4);
		if (h1 * 0.55 + h2 * 0.45 < dens * 0.82) {
			ton = (h1 < dens * 0.24) ? 2.0 : 1.0;
		}
	}
	// 3. deux anneaux qui partent du pied
	if (ton < 0.0) {
		for (int k = 0; k < 2; k++) {
			float ph = fract(T0 * 0.42 + float(k) * 0.5);
			float R = 0.22 + (portee - 0.22) * (1.0 - (1.0 - ph) * (1.0 - ph));
			float dr = r - R;
			if (abs(dr) < cell * 1.05 && hash21(tc * 1.3 + float(k) * 7.0) > ph * 0.95) {
				ton = ph < 0.35 ? 2.0 : (dr < 0.0 ? 1.0 : 0.0);
			}
		}
	}
	if (ton < -0.5) {
		discard;
	}
	vec3 col = ton > 1.5 ? c_blanc : (ton > 0.5 ? c_clair : c_moyen);
	ALBEDO = col * lum;
	ALPHA = 1.0;
}
