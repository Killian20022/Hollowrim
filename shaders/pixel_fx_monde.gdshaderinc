// VARIANTE « MONDE » (fx/pixelfx_combat) de pixel_fx.gdshaderinc : dessinée par la caméra du monde (calque 1, test de profondeur normal, sprite avancé de 0,3 m
// vers la caméra pour ne pas être mangé par le corps touché), SANS la couche fine de la magie (qui coûte 25 à 40 % d'IPS quand elle se réveille).
// Billboard PixelFX (scripts/fx/pixel_fx.gd) : un carré de pixels entiers face à la caméra qui montre UNE case d'une planche
// de sprites (effets PixelFX, MIT, voir docs/PIXELFX.md). Même convention que les particules de magie (magie_part.gdshaderinc) :
// le carré est dessiné en pixels de l'écran, la taille d'un pixel de sprite est arrondie à un entier (au moins 1/4 de pixel
// de l'écran, 1 quand on est près) pour que le motif reste net ; l'occlusion par le monde passe par magie_occ.gdshaderinc ;
// la couleur est posée par le passage en sRVB de la couche fine (magie_compose) puis par ps1_post, comme le reste du jeu.
// Deux variantes : pixel_fx_mix (mélange alpha, fumée / sang / poussière) et pixel_fx_add (lumière prémultipliée, ALPHA = 0,
// convention du projet : une couche magie additive avec ALPHA non nul donne une masse noire).
#include "res://shaders/magie_occ.gdshaderinc"
global uniform float magie_echelle;   // pixels de la couche fine par pixel du monde (1 en rétro)

uniform sampler2D planche : source_color, filter_nearest, repeat_disable;
uniform float eclat = 1.0;            // multiplicateur de couleur (HDR : dehors, le glow de la scène prend les cœurs)
uniform float taille_max_ecran = 0.7; // plafond : fraction de la hauteur de l'écran (pas de pavé géant près de l'œil)
uniform float avance = 0.3;          // m : profondeur du sprite avancée vers la caméra (combat : pas mangé par le corps touché) ; feux 0,05 : les bûches, la vasque, la tête de torche devant le pied de la flamme le cachent (la flamme sort DU bois au lieu d'être collée devant)
uniform float taille_fixe = 0.0;      // 1 = taille MONDE constante (flammes, fx/feux_v2) : pixel de sprite NON arrondi et plafond d'écran large ; 0 = pixels entiers (net)

instance uniform vec4 cadre = vec4(0.0, 0.0, 1.0, 1.0);      // case courante : x, y, largeur, hauteur (UV de la planche)
instance uniform vec4 geom = vec4(100.0, 100.0, 50.0, 50.0); // largeur, hauteur du cadre (px de sprite), pivot x, y (px, depuis le haut gauche)
instance uniform float m_par_px = 0.012;                      // mètres par pixel de sprite
instance uniform vec4 teinte = vec4(1.0);                     // rgb multiplie la couleur, a = opacité
instance uniform vec2 oeil = vec2(0.6, 1.6);                  // fondu de proximité (m) : invisible en dessous de x, plein au-delà de y (rien de parasite à moins de 1,5 m de la caméra)
instance uniform vec3 axe = vec3(0.0);                        // direction monde de l'axe +x du sprite ; nul = pas d'orientation
instance uniform vec4 penche = vec4(0.0);                     // feux (fx/feux_v2 passe 2) : xyz = point monde (centre du foyer), w = cisaillement (px d'écran par px de hauteur) : la langue se couche VERS ce point à l'écran (lèche la bûche)
uniform float haut_max = 0.0;         // feux : m au-dessus du pied au-delà desquels la planche s'efface (braises qui montaient à 2,5 m) ; 0 = pas de plafond

varying float v_haut;

varying float v_fondu;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec4 cc = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(centre, 1.0));
	vec2 vp = VIEWPORT_SIZE;
	float w = max(cc.w, 0.0001);
	vec2 pc = (cc.xy / w * 0.5 + 0.5) * vp;
	float foc = abs(PROJECTION_MATRIX[1][1]) * vp.y * 0.5;   // abs : axe Y retourné sous Vulkan
	float k = max(length(MODEL_MATRIX[0].xyz), 0.0001);       // échelle du nœud (1 = taille normale)
	float s = m_par_px * k * foc / w;                         // pixels de l'écran par pixel de sprite
	float sm = (taille_fixe > 0.5 ? 2.5 : taille_max_ecran) * vp.y / max(max(geom.x, geom.y), 1.0);
	s = min(s, sm);
	// pixel de sprite = nombre entier de pixels de l'écran (net) ; plus petit : par quarts de pixel
	// (taille_fixe : aucun arrondi, la flamme garde la MÊME hauteur en mètres à 2, 5 ou 15 m ; l'arrondi à l'entier la faisait varier de ±33 % par paliers)
	if (taille_fixe < 0.5) {
		s = s >= 1.0 ? floor(s + 0.5) : max(floor(s * 4.0 + 0.5) / 4.0, 0.25);
	}
	// orientation : l'axe +x du sprite suit la direction projetée à l'écran
	vec2 ax = vec2(1.0, 0.0);
	bool oriente = dot(axe, axe) > 0.0001;
	if (oriente) {
		vec4 ca = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(centre + normalize(axe) * 0.05, 1.0));
		vec2 pa = (ca.xy / max(ca.w, 0.0001) * 0.5 + 0.5) * vp;
		vec2 d = pa - (cc.xy / w * 0.5 + 0.5) * vp;
		if (dot(d, d) > 0.0004) {
			ax = normalize(d);
		}
	}
	// coin du cadre depuis le pivot (px de sprite, y vers le haut) ; sprite orienté vers la gauche : miroir vertical (la tête reste en haut)
	vec2 off = (VERTEX.xy + 0.5) * geom.xy - vec2(geom.z, geom.y - geom.w);
	v_haut = off.y * m_par_px * k;
	if (penche.w > 0.0) {
		vec4 cf = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(penche.xyz, 1.0));
		float dx = (cf.x / max(cf.w, 0.0001) * 0.5 + 0.5) * vp.x - pc.x;
		float u = clamp(dx / max(0.12 * foc / w, 1.0), -1.0, 1.0);   // ±1 dès 12 cm d'écart à l'écran ; de face / de dos (centre derrière la langue) : droite
		off.x += max(off.y, 0.0) * penche.w * u;
	}
	if (oriente && ax.x < 0.0) {
		off.y = -off.y;
	}
	off.y *= (PROJECTION_MATRIX[1][1] < 0.0 ? -1.0 : 1.0);   // caméra du monde (Vulkan) : y d'écran inversé -> sans cela le sprite pend sous son pivot
	vec2 p = pc;
	if (!oriente) {
		p = floor(p + 0.5);
	}
	p += mat2(ax, vec2(-ax.y, ax.x)) * off * s;
	vec3 vers_cam = normalize(INV_VIEW_MATRIX[3].xyz - centre);
	vec4 cz = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(centre + vers_cam * avance, 1.0));
	POSITION = vec4((p / vp * 2.0 - 1.0) * cc.w, cz.z / max(cz.w, 0.0001) * cc.w, cc.w);
	float dist = length(centre - INV_VIEW_MATRIX[3].xyz);
	v_fondu = (oeil.y > oeil.x ? smoothstep(oeil.x, oeil.y, dist) : 1.0);
}
