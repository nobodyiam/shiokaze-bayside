#include "res://shaders/dipped_distribution.gdshaderinc"
global uniform mat4 s30_world_to_beam;
global uniform float s30_dipped_power;
global uniform float s30_main_beam;
global uniform float s30_lamp_span;
global uniform float s30_clear_distance;
global uniform float s30_depth_far;
global uniform sampler2D s30_left_depth : filter_nearest,repeat_disable;
global uniform sampler2D s30_right_depth : filter_nearest,repeat_disable;

float s30_pass(vec2 packed, float receiver) {
	vec2 bytes = round(packed*255.0);
	return step(receiver,s30_depth_far*(1.0-dot(bytes,vec2(256.0,1.0))/65535.0)+0.20);
}

float s30_visibility(sampler2D depths, vec2 slope, float receiver) {
	if (receiver<s30_clear_distance) { return 1.0; }
	// The depth cameras have a horizontal half extent of 0.88 at one metre.
	vec2 pixel = (vec2(0.5)+slope*vec2(0.5/0.88,-0.5/0.44))*vec2(384,192)-0.5;
	vec2 base = (floor(pixel)+0.5)/vec2(384,192);
	vec2 blend = fract(pixel);
	vec2 step_uv = vec2(1.0/384.0,1.0/192.0);
	float a = s30_pass(texture(depths,base).rg,receiver);
	float b = s30_pass(texture(depths,base+vec2(step_uv.x,0)).rg,receiver);
	float c = s30_pass(texture(depths,base+vec2(0,step_uv.y)).rg,receiver);
	float d = s30_pass(texture(depths,base+step_uv).rg,receiver);
	return mix(mix(a,b,blend.x),mix(c,d,blend.x),blend.y);
}

float s30_optic(vec3 from_lamp, sampler2D depths) {
	float ahead = -from_lamp.z;
	vec2 slope = from_lamp.xy/ahead;
	float cutoff = dipped_cut(slope.x);
	float glass = 1.0-smoothstep(cutoff-0.0045,cutoff+0.0045,slope.y);
	float dipped = dipped_distribution(slope)*mix(0.009,1.0,glass);
	float lamp_flux = dipped;
	if (s30_main_beam>0.0) {
		lamp_flux = mix(dipped,0.38*dipped+main_distribution(slope),s30_main_beam);
	}
	return lamp_flux*s30_visibility(depths,slope,ahead);
}
