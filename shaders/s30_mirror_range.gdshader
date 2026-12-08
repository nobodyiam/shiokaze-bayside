shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;
uniform sampler2D distance_buffer : hint_depth_texture, repeat_disable, filter_nearest;
uniform float color_rows;
void vertex() {
	POSITION = vec4(VERTEX.xy,1.0,1.0);
}
void fragment() {
	if (SCREEN_UV.y<color_rows) { discard; }
	vec2 uv = vec2(SCREEN_UV.x,(SCREEN_UV.y-color_rows)/(1.0-color_rows)*color_rows);
	float depth = textureLod(distance_buffer,uv,0.0).r;
	vec4 sample_view = INV_PROJECTION_MATRIX*vec4(0.0,0.0,mix(CLIP_SPACE_FAR,1.0,depth),1.0);
	float metres = clamp(-sample_view.z/sample_view.w,2.24,318.0);
	float v = depth>0.0 ? 1.0+round(log2(metres/2.24)/log2(318.0/2.24)*4094.0) : 0.0;
	// Widely separated digits survive the compatibility framebuffer's
	// intermediate color conversion, even at the long end of the frustum.
	ALBEDO = vec3(0.18)+0.70*vec3(floor(v/256.0),mod(floor(v/16.0),16.0),mod(v,16.0))/15.0;
	ALPHA = 1.0;
}
