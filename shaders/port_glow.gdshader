shader_type spatial;
render_mode blend_add,unshaded,depth_draw_never,fog_disabled,shadows_disabled,cull_disabled;
global uniform bool port_night;
varying vec3 hue;
varying vec2 spread;
varying float energy;

void vertex() {
	vec3 centre = MODELVIEW_MATRIX[3].xyz;
	float reach = length(centre);
	hue = INSTANCE_CUSTOM.rgb;
	float power = INSTANCE_CUSTOM.a;
	float radius = (5.0*power+reach*0.012*sqrt(power));
	spread = 2.0*UV-1.0;
	energy = (1.0-smoothstep(450.0,640.0,reach))*(port_night ? 1.0 : 0.49);
	POSITION = PROJECTION_MATRIX*vec4(centre+vec3(spread*radius*vec2(1,-1),0.04),1.0);
}
void fragment() {
	// Integrate a small source over the pixel footprint before adding the
	// larger, low-energy fringe. Thin fixtures stay visible between pixels.
	float r = dot(spread,spread);
	float area = 0.0064+dot(fwidth(spread),fwidth(spread))*0.10;
	float source = 0.014*exp(-r/area)/area;
	float veil = 0.32*exp(-36.0*r)+0.092*exp(-4.6*r);
	// Keep empty parts of the quad transparent in the waterline atlas.
	float radiance = energy*(source+veil);
	ALBEDO = hue*max(1.0,radiance);
	ALPHA = min(1.0,radiance);
}
