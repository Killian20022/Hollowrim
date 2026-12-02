// Gouttes qui TOMBENT des toits et FILETS qui coulent sur les rochers (scripts/fx/pixel_fx_ruisseau.gd) : un trait de pixels net, dessiné entre deux points
// d'écran arrondis à la grille de « pixels de sprite » (aucune texture). Tout le mouvement est ici (aucun travail par image côté script) :
// INSTANCE_CUSTOM = (naissance, hauteur de chute | angle de départ, genre 0 goutte / 1 filet de rocher / 2 jet / 3 rigole au sol, graine).
// Goutte, jet : origine = point de départ, chute verticale. Filet de rocher : origine = centre du rocher, colonne 0 de la base = rayon horizontal (direction x R),
// colonne 1 = demi-hauteur ; le filet SUIT la surface de l'ellipsoïde depuis l'angle de départ (rad depuis le haut) jusqu'au sol. Rigole : origine = départ au sol,
// colonne 0 = tout le trajet (pente vers le bas, 3D).
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform vec3 clair : source_color = vec3(0.86, 0.93, 1.0);
uniform vec3 ombre : source_color = vec3(0.45, 0.58, 0.80);
uniform float maintenant = 0.0;
uniform float gravite = 13.0;
uniform float vitesse_filet = 1.5;
uniform float distance_max = 34.0;
uniform vec3 mouille : source_color = vec3(0.30, 0.40, 0.58);

varying flat vec2 v_a;
varying flat vec2 v_b;
varying flat float v_sc;
varying flat float v_genre;
varying flat float v_graine;
varying flat float v_lg;

vec3 roche(vec3 c3, vec3 rad, float hy, float phi) {
	return c3 + rad * (sin(phi) * 1.06) + vec3(0.0, hy * cos(phi) + 0.03, 0.0);
}

void vertex() {
	vec3 c3 = MODEL_MATRIX[3].xyz;
	float h = INSTANCE_CUSTOM.y;
	float genre = INSTANCE_CUSTOM.z;
	float age = maintenant - INSTANCE_CUSTOM.x;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	float dist = length(c3 - cam);
	bool vivant = age >= 0.0 && dist < distance_max;
	vec3 tete = c3;
	vec3 queue = c3;
	if (genre > 0.5 && genre < 1.5) {
		// filet sur le rocher : avance le long du profil, 1 m/s environ, s'accélère sur le flanc
		vec3 rad = MODEL_MATRIX[0].xyz;
		float hy = length(MODEL_MATRIX[1].xyz);
		float ray = max(length(rad), 0.1);
		float vit = vitesse_filet * (0.7 + 0.5 * INSTANCE_CUSTOM.w);
		float phi = h + vit * age / max(0.5 * (ray + hy), 0.15) * (1.0 + 0.6 * age);
		vivant = vivant && phi < 1.95;
		tete = roche(c3, rad, hy, phi);
		queue = roche(c3, rad, hy, max(phi - 0.42 / max(0.5 * (ray + hy), 0.15), h));
	} else if (genre > 3.5) {
		// perle qui PEND sous le bord de l'avant-toit et grossit jusqu'à la goutte suivante (h = durée de vie)
		vivant = vivant && age < h;
	} else if (genre > 2.5) {
		// rigole au sol : glisse le long de la pente
		vec3 tr = MODEL_MATRIX[0].xyz;
		float L = max(length(tr), 0.1);
		float t = vitesse_filet * 0.8 * (0.7 + 0.6 * INSTANCE_CUSTOM.w) * age / L;
		vivant = vivant && t < 1.0;
		tete = c3 + tr * t;
		queue = c3 + tr * max(t - 0.5 / L, 0.0);
	} else {
		float vit = gravite * age;
		float d = 0.5 * gravite * age * age;
		vivant = vivant && d < h;
		float lg = genre > 1.5 ? 0.42 : clamp(vit * 0.03, 0.07, 0.4);
		lg = min(lg, d + 0.04);
		tete = c3 + vec3(0.0, -d, 0.0);
		queue = tete + vec3(0.0, lg, 0.0);
	}
	vec4 ct = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(tete, 1.0));
	vec4 cq = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(queue, 1.0));
	if (!vivant || ct.w < 0.2 || cq.w < 0.2) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		vec2 vp = VIEWPORT_SIZE;
		float ppm = abs(PROJECTION_MATRIX[1][1]) / ct.w * vp.y * 0.5;
		float sc = clamp(floor(ppm * 0.042 + 0.5), 1.0, 3.0);
		vec2 a = (ct.xy / ct.w * 0.5 + 0.5) * vp;
		vec2 b = (cq.xy / cq.w * 0.5 + 0.5) * vp;
		if (genre < 0.5 || genre > 3.5) {
			// passe 2 : goutte de toit = perle CHUNKY de 2-3 px de large, 2 blocs de haut (tête claire + traîne), lisible à 5-8 m
			sc = clamp(floor(ppm * 0.06 + 0.5), 2.0, 3.0);
			vec2 haut = (cq.xy / cq.w - ct.xy / ct.w);
			haut = length(haut) > 0.00001 ? normalize(haut) : vec2(0.0, 1.0);
			float blocs = age < 0.12 ? 0.0 : 1.0;   // perle carrée puis tête + un bloc de traîne : une GOUTTE, pas un tiret
			b = a + haut * sc * blocs;
			if (genre > 3.5) {
				b = a - haut * sc * (age > 0.55 * h ? 1.0 : 0.0);   // perle : 1 bloc, puis 2 (elle s'allonge avant de tomber)
			}
		}
		a = floor(a / sc) * sc + sc * 0.5;
		b = floor(b / sc) * sc + sc * 0.5;
		v_a = a;
		v_b = b;
		v_sc = sc;
		v_genre = genre;
		v_graine = INSTANCE_CUSTOM.w;
		v_lg = length(b - a) / sc;
		vec2 mid = (a + b) * 0.5;
		vec2 demi = abs(a - b) * 0.5 + vec2(sc * 1.5);
		vec2 p = mid + sign(VERTEX.xy) * demi;
		// filets et rigoles : profondeur avancée de 12 cm vers l'œil (ils sont posés sur la surface, pas dedans)
		vec4 cz = ct;
		if (genre > 0.5 && genre < 1.5 || genre > 2.5) {
			cz = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(tete + normalize(cam - tete) * 0.12, 1.0));
		}
		POSITION = vec4((p / vp * 2.0 - 1.0) * ct.w, cz.z / max(cz.w, 0.0001) * ct.w, ct.w);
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
	bool filet = v_genre > 0.5 && v_genre < 1.5 || (v_genre > 2.5 && v_genre < 3.5);
	if (filet && t > 0.3 && mod(floor(t * v_lg) + floor(v_graine * 5.0), 3.0) > 1.5) {
		discard;   // filets et rigoles : queue pointillée, tête pleine
	}
	vec3 c = t < 0.35 ? clair : ombre;
	if (v_genre < 0.5 || v_genre > 3.5) {
		c = t < 0.5 ? mix(clair, vec3(1.0), 0.8) : mix(clair, ombre, 0.35);   // gouttes de toit : tête blanche, traîne bleu clair
	} else if (v_genre > 1.5 && v_genre < 2.5) {
		c = t < 0.7 ? clair : ombre;   // gouttes et jets : presque blancs (lisibles sur un mur sombre comme sur le ciel), queue bleutée
	}
	if (v_genre > 2.5 && v_genre < 3.5) {
		c = t < 0.2 ? clair : mouille;   // rigole : trace sombre de sol mouillé, tête claire
	}
	c = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
	ALBEDO = c;
	ALPHA = 1.0;
}
