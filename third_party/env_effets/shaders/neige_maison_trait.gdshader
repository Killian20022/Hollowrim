// Dessin des particules de neige « maison » : carré face caméra ÉTIRÉ le long de son déplacement à l'écran (flocon incliné, traînée,
// bouffée qui tombe), opaque, sans lumière, en gros pixels (la scène est rendue en basse résolution). Fondu tramé près de l'objectif.
shader_type spatial;
render_mode unshaded, cull_disabled, skip_vertex_transform;

uniform vec3 teinte_clair : source_color = vec3(0.93, 0.96, 1.0);
uniform vec3 teinte_ombre : source_color = vec3(0.5, 0.6, 0.82);
uniform float part_ombre : hint_range(0.0, 1.0) = 0.5;   // part des carrés dans la teinte d'ombre (contraste sur la neige blanche)
uniform float taille = 0.05;      // m, largeur
uniform float obturateur = 0.07;  // s : longueur de la traînée = vitesse x obturateur
uniform float long_max = 2.5;
uniform float larg_rel_min = 0.0045;   // largeur et longueur bornées en fraction de la distance : ~1 px minimum au loin, jamais de barre énorme de près
uniform float larg_rel_max = 0.014;
uniform float lon_rel_max = 0.32;
uniform float fondu_min = 0.6;
uniform float fondu_max = 1.8;

varying float v_ton;
varying float v_prox;
varying float v_op;

void vertex() {
	vec3 cw = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 c = (VIEW_MATRIX * vec4(cw, 1.0)).xyz;
	vec3 vv = (VIEW_MATRIX * vec4(INSTANCE_CUSTOM.xyz, 0.0)).xyz;
	float sp = length(INSTANCE_CUSTOM.xyz);
	float lxy = length(vv.xy);
	vec2 d = lxy > 0.0001 ? vv.xy / lxy : vec2(0.0, -1.0);
	// raccourci perspectif : un mouvement qui fonce vers la caméra donne une traînée courte
	float plan = lxy / max(sp, 0.0001);
	float dist = max(-c.z, 0.1);
	float larg = clamp(taille * s, larg_rel_min * dist, larg_rel_max * dist);
	float lon = clamp(sp * obturateur * plan, 0.0, min(long_max, lon_rel_max * dist)) * step(0.0001, s);
	lon = max(lon, larg);
	vec2 perp = vec2(-d.y, d.x);
	vec2 off = perp * VERTEX.x * larg + d * VERTEX.y * lon;
	vec3 pv = c + vec3(off, 0.0);
	v_ton = COLOR.r;
	v_op = COLOR.g * COLOR.a;
	lon *= mix(0.55, 1.35, COLOR.b);   // longueurs variées
	off = perp * VERTEX.x * larg + d * VERTEX.y * lon;
	pv = c + vec3(off, 0.0);
	v_prox = -c.z;
	if (s < 0.02) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);   // carré éteint (hors des rideaux, hors rafale)
	} else {
		POSITION = PROJECTION_MATRIX * vec4(pv, 1.0);
	}
}

const mat4 BAYER = mat4(vec4(0.0, 8.0, 2.0, 10.0), vec4(12.0, 4.0, 14.0, 6.0), vec4(3.0, 11.0, 1.0, 9.0), vec4(15.0, 7.0, 13.0, 5.0));

void fragment() {
	// opacité tramée (Bayer 4x4, gros pixels) : fondu près de l'objectif, fondu aux deux bouts du trait, opacité propre à chaque carré
	float f = smoothstep(fondu_min, fondu_max, v_prox);
	float bout = abs(UV.y * 2.0 - 1.0);
	float alpha = v_op * f * (1.0 - smoothstep(0.5, 1.0, bout));
	ivec2 q = ivec2(FRAGCOORD.xy) & ivec2(3);
	float b = (BAYER[q.x][q.y] + 0.5) / 16.0;
	if (alpha < b) {
		discard;
	}
	vec3 col = v_ton < part_ombre ? teinte_ombre : teinte_clair;
	ALBEDO = col;
}
