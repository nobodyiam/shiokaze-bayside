shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform vec4 glow : source_color;
void vertex() {
	// The halo belongs to the luminous face and still depth-tests against steelwork.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	float r = length(UV-0.5)*2.0;
	float core = exp(-11.0*r);
	ALBEDO = glow.rgb;
	ALPHA = (0.32*exp(-4.8*r*r) + 0.70*core)*(1.0-smoothstep(0.72,1.0,r));
}
