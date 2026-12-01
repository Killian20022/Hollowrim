// Anneaux d'éclaboussure PIXEL posés à plat sur la surface (fx/eau_v2) : jusqu'à 12 sources (impact principal, gouttes qui replongent), chacune
// avec deux anneaux concentriques qui s'élargissent et une plaque d'écume qui s'effrite. Tout est calé sur les TEXELS D'EAU de 1/16 m (agrandis avec la
// distance : jamais sous un pixel d'écran, comme eau.gdshader) ; l'extinction se fait en perdant des texels (dissolution par hachage), jamais en alpha.
// em[i] = (x, z) par rapport au nœud, t (0 = naissance, 1 = fin ; < 0 inactif), rayon max (m).
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform vec4 em[12];
uniform float lum = 1.0;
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
	vec2 fw = max(abs(dFdx(pos_monde)), abs(dFdy(pos_monde)));
	float pix = max(fw.x, fw.y);
	float lod = clamp(ceil(log2(max(pix * 16.0, 1.0))), 0.0, 3.0);
	float cell = exp2(lod) / 16.0;
	vec2 tc = floor(pos_monde / cell);
	vec2 q = (tc + 0.5) * cell;
	vec2 origine = MODEL_MATRIX[3].xz;
	float meilleur = -1.0;     // 0 liseré, 1 anneau moyen, 2 clair, 3 blanc
	for (int i = 0; i < 12; i++) {
		vec4 e = em[i];
		if (e.z < 0.0) {
			continue;
		}
		float t = e.z;
		float R = e.w;
		vec2 d = q - (origine + e.xy);
		float r = length(d);
		if (r > R + 3.0 * cell) {
			continue;
		}
		float vie = smoothstep(0.50, 1.0, t);
		float h = hash21(tc + float(i) * 3.7);
		// deux anneaux : l'élan décroît (sortie rapide, fin lente)
		for (int k = 0; k < 2; k++) {
			if (k == 1 && R < 0.45) {
				continue;
			}
			float tk = clamp(t * 1.2 - 0.17 * float(k), 0.0, 1.0);
			if (tk <= 0.0) {
				continue;
			}
			float rk = R * (1.0 - (1.0 - tk) * (1.0 - tk)) * (k == 0 ? 1.0 : 0.62);
			if (rk < 3.0 * cell) {
				continue;   // pas de disque plein à la naissance : l'anneau n'apparaît qu'une fois ouvert
			}
			float epais = cell * (1.0 + (R > 1.2 ? 1.0 : 0.0));
			float dr = r - rk;
			float ext = vie + 0.25 * float(k);
			if (h < ext) {
				continue;   // texel dissous
			}
			float ton = -1.0;
			if (dr > -epais && dr <= 0.0) {
				ton = tk < 0.45 ? 3.0 : (tk < 0.8 ? 2.0 : 1.0);
			} else if (dr > 0.0 && dr <= cell * 1.05 && tk < 0.6) {
				ton = 1.0;   // liseré extérieur : un texel d'eau plus soutenue
			}
			meilleur = max(meilleur, ton);
		}
		// plaque d'écume : nuage de texels blancs au point d'impact, qui s'effrite
		float Rf = R * 0.34;
		if (R > 1.1 && r < Rf) {   // seulement les grosses chutes ; sinon : anneaux + gouttes séparées, sans aplat central
			float dens = (1.0 - r / Rf) * (1.0 - t) * 1.25;
			if (hash21(tc * 1.9 + float(i)) < dens) {
				float c = hash21(tc + 5.1);
				meilleur = max(meilleur, c < 0.55 ? 3.0 : 2.0);
			}
		}
	}
	if (meilleur < -0.5) {
		discard;
	}
	vec3 col = meilleur > 2.5 ? c_blanc : (meilleur > 1.5 ? c_clair : c_moyen);
	ALBEDO = col * lum;
	ALPHA = 1.0;
}
