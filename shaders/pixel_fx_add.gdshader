// Billboard PixelFX, lumière additive : étincelles, éclairs, flammes d'esprit, soin. Voir pixel_fx.gdshaderinc.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
#include "res://shaders/pixel_fx.gdshaderinc"

void fragment() {
	if (magie_cachee(SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX, PROJECTION_MATRIX)) {
		discard;
	}
	vec4 t = texture(planche, UV * cadre.zw + cadre.xy);
	float a = clamp(t.a * teinte.a * v_fondu, 0.0, 1.0);
	if (a <= 0.004) {
		discard;
	}
	// additif écrit en « prémultiplié » sans opacité : identique à blend_add sur le monde (voir magie_part.gdshaderinc)
	ALBEDO = t.rgb * teinte.rgb * eclat * a;
	ALPHA = 0.0;
}
