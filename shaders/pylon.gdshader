shader_type spatial;
global uniform bool port_night;
uniform sampler2D patina : repeat_enable, filter_linear_mipmap;
varying vec3 p;
varying vec3 n;

#include "res://shaders/sun_surface.gdshaderinc"
void vertex() {
	sun_path_uv = cloud_coordinates((MODEL_MATRIX*vec4(VERTEX,1.0)).xyz,port_key_fraction.y>0.5);
	p = VERTEX;
	n = NORMAL;
}
void fragment() {
	vec2 projected = vec2(p.x+p.z,p.y);
	vec3 wear = texture(patina,projected*vec2(0.24,0.087)).rgb;
	float station = abs(p.x)>8.6 ? p.y : p.x+0.8;
	float joint = abs(mod(station-3.0,4.1)-2.05);
	float width = max(fwidth(station),0.034);
	float seam = (1.0-smoothstep(0.01,0.01+0.6*width,joint))*0.034/width;
	float wash = 0.88+0.15*wear.r-0.13*wear.g-0.32*seam;
	vec3 white = vec3(0.72,0.77,0.79)*wash;
	ALBEDO = mix(white*vec3(0.30,0.32,0.36),white,smoothstep(2.13,2.38,p.y));
	ROUGHNESS = 0.42+0.21*wear.r;
	METALLIC = 0.26;
	// Oblique uplights fall off along the shafts. Bevels and the
	// curved undersides pick up their spill, the outer flanks stay dark.
	float height = max(0.0,p.y-2.6);
	float centre = mix(11.4,8.85,clamp((p.y-6.2)/32.8,0.0,1.0));
	float offset = (abs(p.x)-centre)/(0.55+0.155*height);
	float fan = exp(-0.78*offset*offset)*smoothstep(0.0,1.75,height);
	float face = max(0.0,abs(n.z)-0.67*n.y-0.27*n.x*sign(p.x));
	float direct = fan*(0.055+face*1.46)/(1.0+0.056*height);
	vec3 key = mix(vec3(0.69,0.9,1.0),vec3(0.38,0.64,1.0),smoothstep(12.0,55.0,height));
	EMISSION = ALBEDO*key*sqrt(direct)*(port_night ? 1.06 : 0.33);
	cloud_surface_specular = 0.5;
}
