shader_type spatial;
uniform sampler2D vinyl : source_color,repeat_disable,filter_linear_mipmap_anisotropic;
instance uniform int fleet_plate = 0;
instance uniform float braking;
varying vec3 body_p;
varying vec3 body_n;
varying vec3 body_up;
#include "res://shaders/traffic_light.gdshaderinc"
void vertex() {
	s30_lamp_space = (s30_world_to_beam*MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	body_p = VERTEX;
	body_n = NORMAL;
	body_up = normalize(MODELVIEW_MATRIX[1].xyz);
}
void fragment() {
	float side = smoothstep(0.80,0.96,abs(body_n.x));
	float panel_v = (3.005-body_p.y)/2.15;
	vec2 decal_px = vec2(16,820);
	bool plate = abs(body_p.z)>3.92 && abs(body_p.x)<0.20;
	if (plate && abs(body_n.z)>0.96) {
		vec2 face = vec2(body_p.x*body_n.z/0.354,(0.602-body_p.y)/0.177)+0.5;
		decal_px = vec2(256.0*float(fleet_plate),592)+face*vec2(256,128);
	} else if (side>0.5 && !plate) {
		decal_px = vec2(0.5-body_n.x*(body_p.z-0.9)/5.82,panel_v)*vec2(1490,550);
	} else if (body_n.z>0.96 && !plate) {
		decal_px = vec2(1510,0)+vec2(0.5+body_p.x/2.07,panel_v)*vec2(530,550);
	}
	vec4 print = texture(vinyl,decal_px/vec2(2048,1024));
	// The amber/red safety boards and the registration return light to
	// the following driver. The fleet lettering is ordinary opaque ink.
	float tape = print.a*(plate ? 1.0 : smoothstep(0.06,0.20,print.r-print.b));
	float phase = body_p.y/0.048;
	float resolved = 1.0-smoothstep(0.18,0.55,fwidth(phase));
	float rib = sin(TAU*phase)*side*resolved;
	float grime = 1.0-smoothstep(0.84,1.30,body_p.y);
	float vertical = 0.5+0.5*sin(body_p.z*16.1+sin(body_p.z*29.0));
	ALBEDO = mix(vec3(0.54,0.58,0.60),print.rgb,print.a);
	ALBEDO *= 1.0-0.19*grime-0.054*vertical*grime+0.026*rib;
	NORMAL = normalize(NORMAL+body_up*(rib*0.25));
	METALLIC = mix(0.48,0.10,print.a);
	ROUGHNESS = 0.43+0.20*grime;
	EMISSION = (plate ? 0.65 : 0.10)*tape*ALBEDO;
	float x = abs(body_p.x);
	if (!plate && (body_p.z>3.814 || x>1.040)) {
		bool clearance = body_p.y>2.60 || x>1.040;
		bool amber = x>0.842 && body_p.y<2.0;
		vec3 lens = amber ? vec3(0.95,0.40,0.033) : vec3(1.0,0.045,0.020);
		float dx = abs(x-0.72)-0.06;
		float hot = 1.0-smoothstep(0.007,0.053,length(vec2(dx,body_p.y-0.603)));
		float output = clearance ? 0.98 : (amber ? 0.04 : (0.28+0.88*hot)*(1.0+braking));
		if (x<0.598) {
			lens = vec3(0.58,0.64,0.65);
			output = 0.03;
		}
		float flute = cos(body_p.y*1350.0)*(1.0-smoothstep(0.001,0.004,fwidth(body_p.y)));
		ALBEDO = lens*(0.23+flute*0.034);
		EMISSION = lens*output*(0.96+flute*0.07);
		METALLIC = 0.05;
		ROUGHNESS = 0.24;
		tape = 0.30;
	}
	if (UV.x>0.5) {
		bool bright = UV.x<1.5;
		ALBEDO = bright ? vec3(0.43,0.46,0.49) : vec3(0.063,0.070,0.076);
		METALLIC = bright ? 0.65 : 0.06;
		ROUGHNESS = bright ? 0.42 : 0.76;
		NORMAL = normalize(mat3(VIEW_MATRIX*MODEL_MATRIX)*body_n);
		EMISSION = vec3(0);
		tape = 0.0;
	}
	EMISSION += fleet_return(mat3(INV_VIEW_MATRIX),NORMAL,VIEW,ALBEDO,0.62*tape);
}
