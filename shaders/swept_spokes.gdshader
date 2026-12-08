shader_type spatial;
render_mode cull_disabled;
uniform int spokes;
uniform float sweep;
uniform float rim;
uniform vec4 alloy : source_color;
varying vec2 rotor;
void vertex() {
	rotor = VERTEX.yz;
}
#include "res://shaders/spoke_exposure.gdshaderinc"
void fragment() {
	float r = length(rotor);
	float t = r/rim;
	float phase = (atan(rotor.x,-rotor.y+1e-7)-0.19)*float(spokes)/TAU;
	float width = mix(0.058,0.035,smoothstep(0.40,0.94,t));
	float span = TAU*max(r,0.035)/float(spokes);
	float shutter = max(sweep,fwidth(r)*float(spokes)/(TAU*max(r,0.035)));
	float fill;
	if (spokes==12) {
		float split = 0.64*(t-0.20)*12.0/TAU;
		float strip = min(0.95,width*0.40/span);
		float a = coverage(phase-split,shutter,strip);
		float b = coverage(phase+split,shutter,strip);
		float gap = abs(fract(2.0*split+0.5)-0.5);
		fill = min(1.0,max(a,b)+min(a,b)*min(1.0,gap/strip));
	} else {
		fill = coverage(phase,shutter,min(1.0,width*(spokes==5 ? 1.5 : 1.0)/span));
	}
	ALBEDO = alloy.rgb;
	METALLIC = 0.74;
	ROUGHNESS = 0.32;
	ALPHA = fill;
}
