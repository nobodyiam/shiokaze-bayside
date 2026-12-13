shader_type spatial;
render_mode unshaded,blend_add,depth_draw_never,cull_disabled,shadows_disabled,fog_disabled;
#include "res://shaders/s30_dipped.gdshaderinc"
#include "res://shaders/paint_light.gdshaderinc"
uniform vec4 finish_color : source_color;
uniform float beads;
void vertex() {
	s30_lamp_space = (s30_world_to_beam*MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	ALBEDO = s30_surface(mat3(INV_VIEW_MATRIX),NORMAL,VIEW,finish_color.rgb,beads);
	if (beads==0.0) {
		ALBEDO += paint_fill(normalize(mat3(INV_VIEW_MATRIX)*NORMAL),finish_color.rgb);
	}
	ALPHA = 1.0;
}
