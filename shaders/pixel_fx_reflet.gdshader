// Reflets humides (fx/meteo_v2, passe 2) : un pixel clair qui s'allume sur le dessus d'un rocher mouillé, s'ouvre en petite croix de 5 pixels puis s'éteint.
// Aucune texture ; INSTANCE_CUSTOM.x = naissance (s). Pixel d'écran entier (le monde est en 640x360) : rien de flou.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform vec3 clair : source_color = vec3(0.92, 0.96, 1.0);
uniform vec3 moyen : source_color = vec3(0.62, 0.72, 0.86);
uniform float maintenant = 0.0;
uniform float duree = 0.55;
uniform float distance_max = 14.0;

varying flat vec2 v_centre;
varying flat float v_k;

void vertex() {
	vec3 c3 = MODEL_MATRIX[3].xyz;
	vec4 cc = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(c3, 1.0));
	float k = (maintenant - INSTANCE_CUSTOM.x) / duree;
	float dist = length(c3 - INV_VIEW_MATRIX[3].xyz);
	if (k < 0.0 || k > 1.0 || cc.w < 0.2 || dist > distance_max) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		vec2 vp = VIEWPORT_SIZE;
		vec2 p = floor((cc.xy / cc.w * 0.5 + 0.5) * vp) + 0.5;
		v_centre = p;
		v_k = k;
		p += VERTEX.xy * 6.0;
		POSITION = vec4((p / vp * 2.0 - 1.0) * cc.w, cc.z, cc.w);
	}
}

void fragment() {
	vec2 d = floor(FRAGCOORD.xy) + 0.5 - v_centre;
	float b = sin(3.14159 * v_k);            // 0 -> 1 -> 0
	float r = b > 0.7 ? 1.0 : 0.0;           // croix seulement au plus fort
	bool centre = d.x == 0.0 && d.y == 0.0;
	bool bras = r > 0.5 && ((abs(d.x) == 1.0 && d.y == 0.0) || (abs(d.y) == 1.0 && d.x == 0.0));
	if (!(centre || bras) || b < 0.2) {
		discard;
	}
	vec3 c = centre && b > 0.45 ? clair : moyen;
	c = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
	ALBEDO = c;
	ALPHA = 1.0;
}
