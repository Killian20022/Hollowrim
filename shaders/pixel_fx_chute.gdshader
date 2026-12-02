// Gouttes qui TOMBENT des toits et FILETS qui coulent sur les rochers (scripts/fx/pixel_fx_ruisseau.gd) : un trait de pixels net, dessiné entre deux points
// d'écran arrondis à la grille de « pixels de sprite » (aucune texture). Tout le mouvement est ici (aucun travail par image côté script) :
// INSTANCE_CUSTOM = (naissance, hauteur de chute, genre 0 goutte / 1 filet / 2 jet, graine) ; l'origine de l'instance est le point de départ.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform vec3 clair : source_color = vec3(0.86, 0.93, 1.0);
uniform vec3 ombre : source_color = vec3(0.45, 0.58, 0.80);
uniform float maintenant = 0.0;
uniform float gravite = 13.0;
uniform float vitesse_filet = 1.5;
uniform float distance_max = 34.0;

varying flat vec2 v_a;
varying flat vec2 v_b;
varying flat float v_sc;
varying flat float v_genre;
varying flat float v_graine;

void vertex() {
	vec3 c3 = MODEL_MATRIX[3].xyz;
	float h = INSTANCE_CUSTOM.y;
	float genre = INSTANCE_CUSTOM.z;
	float age = maintenant - INSTANCE_CUSTOM.x;
	float d;
	float vit;
	if (genre > 0.5 && genre < 1.5) {
		vit = vitesse_filet * (0.8 + 0.4 * INSTANCE_CUSTOM.w);
		d = vit * age;
	} else {
		vit = gravite * age;
		d = 0.5 * gravite * age * age;
	}
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	float dist = length(c3 - cam);
	if (age < 0.0 || d >= h || dist > distance_max) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		float lg = genre > 1.5 ? 0.42 : (genre > 0.5 ? 0.3 : clamp(vit * 0.03, 0.07, 0.4));
		lg = min(lg, d + 0.04);
		vec3 tete = c3 + vec3(0.0, -d, 0.0);
		vec4 ct = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(tete, 1.0));
		vec4 cq = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(tete + vec3(0.0, lg, 0.0), 1.0));
		if (ct.w < 0.2 || cq.w < 0.2) {
			POSITION = vec4(2.0, 2.0, 2.0, 1.0);
		} else {
			vec2 vp = VIEWPORT_SIZE;
			float ppm = abs(PROJECTION_MATRIX[1][1]) / ct.w * vp.y * 0.5;
			float sc = clamp(floor(ppm * 0.035 + 0.5), 1.0, 3.0);
			vec2 a = (ct.xy / ct.w * 0.5 + 0.5) * vp;
			vec2 b = (cq.xy / cq.w * 0.5 + 0.5) * vp;
			a = floor(a / sc) * sc + sc * 0.5;
			b = floor(b / sc) * sc + sc * 0.5;
			v_a = a;
			v_b = b;
			v_sc = sc;
			v_genre = genre;
			v_graine = INSTANCE_CUSTOM.w;
			vec2 mid = (a + b) * 0.5;
			vec2 demi = abs(a - b) * 0.5 + vec2(sc * 1.5);
			vec2 p = mid + sign(VERTEX.xy) * demi;
			POSITION = vec4((p / vp * 2.0 - 1.0) * ct.w, ct.z, ct.w);
		}
	}
}

void fragment() {
	vec2 q = floor(FRAGCOORD.xy / v_sc) * v_sc + v_sc * 0.5;
	vec2 ab = v_b - v_a;
	float l2 = max(dot(ab, ab), 0.0001);
	float t = clamp(dot(q - v_a, ab) / l2, 0.0, 1.0);
	vec2 proche = v_a + ab * t;
	vec2 e = abs(q - proche);
	if (max(e.x, e.y) > v_sc * 0.5 + 0.01) {
		discard;
	}
	if (v_genre > 0.5 && v_genre < 1.5 && mod(floor((q.y - v_a.y) / v_sc) + floor(v_graine * 5.0), 4.0) > 2.5) {
		discard;   // les filets sont pointillés
	}
	vec3 c = t < 0.35 ? clair : ombre;
	c = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
	ALBEDO = c;
	ALPHA = 1.0;
}
