shader_type spatial;
#include "res://shaders/s30_twill.gdshaderinc"
void fragment() {
	suit_finish(UV,NORMAL,VIEW,ALBEDO,NORMAL_MAP,ROUGHNESS,SPECULAR);
}
