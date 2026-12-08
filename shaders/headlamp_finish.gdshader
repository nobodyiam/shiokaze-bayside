shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/s30_dipped.gdshaderinc"
uniform vec4 finish_color : source_color = vec4(1);
uniform float rough = 0.50;
uniform float metal = 0.0;
uniform float specular = 0.5;
uniform vec4 lamp_color : source_color = vec4(0);
uniform float lamp_energy = 0.0;
uniform float beads = 0.0;
void vertex() {
	s30_lamp_space = (s30_world_to_beam*MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	ALBEDO = finish_color.rgb;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = specular;
	EMISSION = lamp_color.rgb*lamp_energy + s30_surface(mat3(INV_VIEW_MATRIX),NORMAL,VIEW,ALBEDO,beads);
}
