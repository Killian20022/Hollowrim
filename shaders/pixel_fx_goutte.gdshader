// Gouttes de pluie de la météo (scripts/fx/pixel_fx_pluie.gd, catégorie « weather/rain » de PixelFX) : chaque goutte est un TRAIT de 1 pixel de large,
// de 2 à ~14 pixels de long, tracé entre la tête et la queue PROJETÉES (la longueur vient de la vitesse de chute et de la distance : une goutte lointaine
// est un point, une goutte proche un trait), accroché à la grille des pixels. Deux tons (queue sombre qui se tramage, tête claire), comme la pluie du pack.
// Pas de texture, pas de lecture d'écran. Le brouillard s'applique (la pluie se noie au loin avec le reste). Passe ensuite par ps1_post.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 tete : source_color = vec3(0.80, 0.90, 1.0);
uniform vec3 queue : source_color = vec3(0.36, 0.50, 0.72);
uniform vec3 chute = vec3(1.2, -15.0, 0.5);   // vitesse de chute dans le monde (m/s) : donne l'inclinaison
uniform float long_s = 0.08;                  // durée de la traînée (s) : longueur = |chute| * long_s
uniform float px_min = 2.0;                    // longueur minimale à l'écran (pixels)
uniform float px_max = 18.0;

varying float v_t;
varying float v_dist;
varying float v_h;

void vertex() {
	vec3 c3 = MODEL_MATRIX[3].xyz;
	vec3 q3 = c3 - chute * long_s;
	vec4 a = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(c3, 1.0));
	vec4 b = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(q3, 1.0));
	vec2 vp = VIEWPORT_SIZE;
	v_h = fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453);
	v_dist = length(c3 - INV_VIEW_MATRIX[3].xyz);
	if (a.w < 0.2 || b.w < 0.2 || length(MODEL_MATRIX[0].xyz) < 0.00001) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		vec2 pa = (a.xy / a.w * 0.5 + 0.5) * vp;
		vec2 pb = (b.xy / b.w * 0.5 + 0.5) * vp;
		pa = floor(pa) + 0.5;
		pb = floor(pb) + 0.5;
		vec2 d = pb - pa;
		float l = length(d);
		vec2 u = l > 0.001 ? d / l : vec2(0.0, 1.0);
		l = clamp(l, px_min, px_max);
		pb = pa + u * l;
		float t = VERTEX.y > 0.0 ? 0.0 : 1.0;
		v_t = t;
		vec2 p = mix(pa, pb, t) + vec2(-u.y, u.x) * VERTEX.x;
		POSITION = vec4((p / vp * 2.0 - 1.0) * a.w, a.z, a.w);
	}
}

float bayer(vec2 p) {
	p = floor(mod(p, 4.0));
	float i = p.x + p.y * 4.0;
	return fract(dot(vec2(i, floor(i / 4.0)), vec2(0.7548776662, 0.5698402910)) + 0.5 * mod(i, 2.0)) ;
}

void fragment() {
	// près de l'œil : tramage (jamais un trait collé à l'objectif)
	float k = smoothstep(0.5, 2.0, v_dist);
	float bruit = fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5453);
	if (bruit > k) {
		discard;
	}
	// la queue se tramage vers son extrémité
	if (v_t > 0.45 && bayer(FRAGCOORD.xy) < (v_t - 0.3) * 1.25) {
		discard;
	}
	// quelques gouttes plus ternes (profondeur)
	vec3 c = mix(tete, queue, clamp(v_t * 1.4 + (v_h < 0.4 ? 0.35 : 0.0), 0.0, 1.0));
	c = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
	ALBEDO = c;
	ALPHA = 1.0;
}
