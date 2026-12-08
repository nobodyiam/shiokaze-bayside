shader_type spatial;
#include "res://shaders/tire_deflection.gdshaderinc"
#include "res://shaders/tire_mold.gdshaderinc"
uniform vec4 compound : source_color;
uniform float rough;
void vertex() {
	tire_point = VERTEX;
	shape_tire(VERTEX,NORMAL,vec3(MODEL_MATRIX[0].y,MODEL_MATRIX[1].y,MODEL_MATRIX[2].y));
}
void fragment() {
	ALBEDO = compound.rgb;
	ROUGHNESS = rough;
	finish_tire(VERTEX,NORMAL,ALBEDO,ROUGHNESS);
}
