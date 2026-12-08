shader_type spatial;
uniform float rim;
uniform vec4 iron : source_color;
varying vec2 rotor;
#include "res://shaders/brake_surface.gdshaderinc"
void vertex() { rotor = VERTEX.yz; }
void fragment() { rotor_surface(length(rotor),rim,iron.rgb,ALBEDO,METALLIC,ROUGHNESS); }
