// Marque des créatures figées par « Arrêt du temps » (scripts/magie/arret_temps.gd), posée en material_overlay pendant l'arrêt :
// un liseré de givre NET (seuil dur sur le bord de la silhouette, aucun flou) et quelques paillettes de givre par cellule d'UV
// (stables : la créature est immobile). Bleu-gris pâle : il ressort sur le monde passé au gris-bleu par ps1_post.
// Même accroche des sommets que le corps (grille ps1), léger décalage vers la caméra (comme carbonise.gdshader).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

uniform float grille = 135.0;
uniform vec3 givre : source_color = vec3(0.66, 0.78, 0.92);
uniform float seuil_bord = 0.76;     // 1 - |N.V| au-delà duquel on est sur le liseré
uniform float paillettes = 0.012;    // part des cellules d'UV givrées

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (grille > 0.0 && PROJECTION_MATRIX[3][3] < 0.5) {
		vec2 g = vec2(grille * VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, grille);
		clip.xy = round(clip.xy / clip.w * g) / g * clip.w;
	}
	clip.z += 0.0004 * clip.w;
	POSITION = clip;
}

void fragment() {
	float bord = step(seuil_bord, 1.0 - abs(dot(NORMAL, VIEW)));
	float p = step(1.0 - paillettes, hash(vec3(floor(UV * 56.0), 5.0)));
	ALBEDO = givre * mix(0.62, 1.0, p);
	ALPHA = max(bord * 0.5, p * 0.4);
}
