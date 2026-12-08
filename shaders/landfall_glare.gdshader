shader_type spatial;
render_mode unshaded,blend_add,depth_draw_never,shadows_disabled,cull_disabled,fog_disabled;
#include "res://shaders/landfall_optics.gdshaderinc"
#include "res://shaders/sea_extinction.gdshaderinc"
global uniform bool port_night;
varying vec2 disc;
varying flat float gain;
void vertex() {
	vec3 source = MODELVIEW_MATRIX[3].xyz;
	vec3 d = CAMERA_POSITION_WORLD-west_light.xyz;
	float r = length(d);
	float beam = optic_gain(optic_frame(d));
	gain = (0.008+beam)*exp(-port_front.z*path_depth(west_light.xyz,CAMERA_POSITION_WORLD))*(port_night ? 1.0 : 0.55);
	disc = UV*2.0-1.0;
	float diameter = 1.15+r*0.013;
	POSITION = PROJECTION_MATRIX*vec4(source+vec3(disc*diameter*vec2(1.0,-1.0),0.82),1.0);
}
void fragment() {
	float r = dot(disc,disc);
	float blur = 0.005+0.06*dot(fwidth(disc),fwidth(disc));
	float flux = gain*(0.20*exp(-r/blur)/blur+1.2*exp(-10.0*r)+0.14*exp(-3.5*r))*(1.0-smoothstep(0.65,1.0,r));
	ALBEDO = SIGNAL_GREEN*max(flux,1.0);
	ALPHA = min(flux,1.0);
}
