shader_type spatial;
#include "res://shaders/s30_hide.gdshaderinc"
#include "res://shaders/s30_apertures.gdshaderinc"
uniform bool moulded;
global uniform float port_detail;
uniform vec4 trim_color : source_color;
varying vec3 body_p;
varying vec3 shell_normal;
varying mat3 eye_to_body;

void vertex() {
	body_p = VERTEX;
	shell_normal = NORMAL;
	eye_to_body = transpose(mat3(MODELVIEW_MATRIX));
}

void fragment() {
	ALBEDO = trim_color.rgb;
	ROUGHNESS = 0.90;
	SPECULAR = 0.12;
	AO = mix(0.60,0.86,smoothstep(0.72,1.16,body_p.y))*(1.0-0.46*UV2.x*port_detail);
	if (moulded) {
		vec3 n = normalize(shell_normal);
		vec4 grain = leather_detail(body_p,n,6.0);
		NORMAL = normalize(transpose(eye_to_body)*normalize(n+0.91*grain.xyz));
		ALBEDO *= 0.77+0.42*grain.w;
		ROUGHNESS = 0.46+0.24*grain.w;
	}
}

void light() {
	float transmission = 0.25+0.65*glazing_light(body_p,normalize(eye_to_body*LIGHT));
	float nl = max(dot(NORMAL,LIGHT),0.0);
	DIFFUSE_LIGHT += nl*LIGHT_COLOR*ATTENUATION*transmission;
	if (moulded) {
		vec3 h = normalize(LIGHT+VIEW);
		float sheen = pow(max(dot(NORMAL,h),0.0),mix(56.0,19.0,ROUGHNESS));
		SPECULAR_LIGHT += LIGHT_COLOR*ATTENUATION*(nl*sheen*transmission*0.15);
	}
}
