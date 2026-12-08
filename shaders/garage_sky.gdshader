shader_type sky;
#include "res://shaders/hangar_projection.gdshaderinc"
void sky() {
	COLOR = hangar_light(EYEDIR, 2.);
}
