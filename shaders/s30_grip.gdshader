shader_type spatial;
#include "res://shaders/port_palette.gdshaderinc"
#include "res://shaders/s30_hide.gdshaderinc"
uniform int finish : hint_enum("Rim","Suede","Backstay");
varying vec3 p;
varying vec3 part_normal;

void vertex() {
	p = VERTEX;
	part_normal = NORMAL;
}

void fragment() {
	vec3 n = normalize(part_normal);
	vec4 grain = leather_detail(p,n,finish==0 ? 6.5 : 10.0);
	vec3 base = finish==0 ? vec3(0.162,0.151,0.145)
		: (finish==1 ? vec3(0.210,0.226,0.246) : vec3(0.292,0.305,0.315));
	float nap = 1.0-clamp(dot(NORMAL,VIEW),0.0,1.0);
	ALBEDO = port_swatch(base*(0.78+0.38*grain.w)+(finish==1 ? 0.027*nap*nap : 0.0));
	ROUGHNESS = (finish==0 ? 0.30 : (finish==1 ? 0.69 : 0.43))+0.24*grain.w;
	SPECULAR = finish==1 ? 0.22 : 0.43;
	vec3 normal = normalize(n+grain.xyz*(finish==1 ? 0.64 : 1.10));
	NORMAL = normalize(mat3(VIEW_MATRIX)*mat3(MODEL_MATRIX)*normal);
}
