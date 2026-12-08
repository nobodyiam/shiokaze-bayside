shader_type spatial;
render_mode unshaded,blend_add,depth_draw_never,fog_disabled,shadows_disabled;
uniform float filament;
varying vec2 lens;

void vertex() {
	lens = VERTEX.xy;
}
void fragment() {
	// A broad, low-energy fringe follows the luminous aperture. The
	// foreground still occludes it. It fades when looking along the wing.
	float facing = max(0.0,dot(NORMAL,VIEW));
	vec2 spread = vec2(max(0.0,abs(lens.x)-0.104),lens.y);
	float r = dot(spread,spread);
	float veil = 0.33*exp(-r/0.009)+0.085*exp(-r/0.027);
	ALBEDO = vec3(1.0,0.037,0.045);
	ALPHA = facing*veil*mix(0.22,1.0,filament);
}
