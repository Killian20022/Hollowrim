// Pose de la couche fine de la magie (scripts/magie/couche_magie.gd) sur le monde : texture du SubViewport en HDR
// LINÉAIRE prémultiplié (fond transparent ; les couches additives n'écrivent pas d'opacité, voir magie_part_add).
// Puis passage en sRVB (coupé à 1, comme le monde). Pixels nets : filtre au plus proche, une case de texture par pixel de l'écran (ou 2x2 en Moyen).
//
// STYLE « PIXEL » (uniform pixel, CoucheMagie.PIXEL) : la couche est rendue à la résolution du monde (640x360) et posée avec
// la même grille que lui ; ici elle prend en plus son grain : couleurs réduites à quelques paliers par canal (espacés en
// racine : plus de paliers dans les ombres, le rayon noir y reste lisible), couverture réduite à 4 paliers, le tout tramé
// PAR BRUIT sur le pixel du monde avec la même fonction que ps1_post (bruit_ign, jamais Bayer). Les paliers tombent sur des
// multiples de 1/31 : la passe ps1_post (32 niveaux) ne les retrame pas. Convention additive inchangée (premultiplié, ALPHA = 0).
shader_type canvas_item;
render_mode blend_premul_alpha;

uniform float opacite = 1.0;   // 0 : amorçage au chargement (pipeline compilé, rien d'affiché)
uniform bool pixel = false;    // style Pixel : paliers + tramage par bruit
uniform float paliers = 7.0;   // paliers de couleur par canal (0 compris)
uniform float paliers_couv = 4.0; // paliers de couverture (opacité) : 4 = 0, 1/3, 2/3, 1
uniform float tramage = 0.85;  // force du bruit de tramage (1 = un palier entier)
uniform float bloc = 1.0;      // taille du bloc en pixels de la couche (2 = un cran plus grossier que le monde)

global uniform float magie_pas;   // taille du pixel du monde en pixels de l'écran (ps1_post)

// bruit de gradient entrelacé (Jimenez), identique à ps1_post.gdshader
float bruit_ign(vec2 p) {
	return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

vec3 vers_srvb(vec3 c) {
	c = max(c, vec3(0.0));
	return mix(1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, c * 12.92, step(c, vec3(0.0031308)));
}

void fragment() {
	vec2 uv = UV;
	if (pixel && bloc > 1.0) {
		vec2 sz = vec2(textureSize(TEXTURE, 0));
		uv = (floor(UV * sz / bloc) * bloc + 0.5 * bloc) / sz;
	}
	vec4 m = texture(TEXTURE, uv);
	float a = clamp(m.a, 0.0, 1.0);
	// dé-prémultiplier avant le passage en sRVB (sinon les paliers 1/3 et 2/3 des particules opaques pâlissent) ;
	// là où il n'y a que de l'additif (opacité nulle), la lumière est ajoutée telle quelle
	// pixel MIXTE (flux des jets : lumière + couverture partielle, rgb > a) : la part couvrante (rgb <= a) est
	// dé-prémultipliée, l'excédent est de la lumière ajoutée ; sans ce partage, la division saturait chaque canal
	// séparément (cœur blanc délavé et franges de couleurs fausses)
	vec3 couvre = min(m.rgb, vec3(a));
	vec3 lum = m.rgb - couvre;
	vec3 cc = a > 0.004 ? vers_srvb(couvre / a) : vec3(0.0);        // couleur de la part couvrante (non prémultipliée)
	vec3 cl = vers_srvb(min(a > 0.004 ? lum : m.rgb, vec3(1.0)));   // lumière ajoutée
	if (pixel) {
		// pixel du MONDE sous ce fragment (même cellule et même bruit que le tramage de ps1_post)
		vec2 cell = floor(FRAGCOORD.xy / max(magie_pas, 1.0));
		float b = bruit_ign(cell + 0.5);
		float n = paliers - 1.0;
		// couleurs : paliers espacés en racine (x^0.6), tramés ; arrondis sur la grille 1/31 de ps1_post
		cc = pow(clamp(cc, 0.0, 1.0), vec3(0.6));
		cc = floor(cc * n + 0.5 + (b - 0.5) * tramage) / n;
		cc = floor(pow(clamp(cc, 0.0, 1.0), vec3(1.0 / 0.6)) * 31.0 + 0.5) / 31.0;
		cl = pow(clamp(cl, 0.0, 1.0), vec3(0.6));
		cl = floor(cl * n + 0.5 + (b - 0.5) * tramage) / n;
		cl = floor(pow(clamp(cl, 0.0, 1.0), vec3(1.0 / 0.6)) * 31.0 + 0.5) / 31.0;
		// couverture : paliers tramés par un second bruit (« transparence en grille » de la PS1) ; additif pur : reste nul
		if (a > 0.004) {
			float b2 = bruit_ign(cell + vec2(37.5, 11.5));
			float nc = paliers_couv - 1.0;
			a = clamp(floor(a * nc + 0.5 + (b2 - 0.5) * tramage) / nc, 0.0, 1.0);
		}
	}
	COLOR = vec4(cc * a + cl, a) * opacite;
}
