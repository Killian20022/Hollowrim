// Billboard PixelFX, mélange alpha : fumée, poussière, sang, ombre. Voir pixel_fx.gdshaderinc.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
#include "res://shaders/pixel_fx.gdshaderinc"

void fragment() {
	if (magie_cachee(SCREEN_UV, FRAGCOORD.z, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX, PROJECTION_MATRIX)) {
		discard;
	}
	vec4 t = texture(planche, UV * cadre.zw + cadre.xy);
	float a = t.a * teinte.a * v_fondu;
	if (a <= 0.004) {
		discard;
	}
	ALBEDO = t.rgb * teinte.rgb * eclat;
	ALPHA = clamp(a, 0.0, 1.0);
}
