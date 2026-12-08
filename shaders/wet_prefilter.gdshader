shader_type canvas_item;
render_mode unshaded,blend_disabled;
uniform sampler2D captured : hint_screen_texture,filter_nearest,repeat_disable;
uniform vec4 input_rect; // source origin and extent, in pixels
uniform int stride_px = 4;
vec3 to_energy(vec3 rgb) {
	return mix(rgb/12.92,pow((rgb+0.055)/1.055,vec3(2.4)),step(vec3(0.04045),rgb));
}
void fragment() {
	// Even a single bright pixel on a crane lamp contributes its energy.
	// Each reduction reads the previous complete footprint, including glass.
	ivec2 lo = ivec2(input_rect.xy);
	ivec2 hi = lo+ivec2(input_rect.zw)-1;
	ivec2 block = lo+ivec2(floor(UV*ceil(input_rect.zw/float(stride_px))))*stride_px;
	vec3 sum = vec3(0);
	for (int y=0;y<stride_px;y++) {
		for (int x=0;x<stride_px;x++) {
			vec3 light = texelFetch(captured,min(hi,block+ivec2(x,y)),0).rgb;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
			light = to_energy(light);
#endif
			sum += light;
		}
	}
	sum /= float(stride_px*stride_px);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	COLOR = vec4(mix(12.92*sum,1.055*pow(sum,vec3(1.0/2.4))-0.055,step(vec3(0.0031308),sum)),1.0);
#else
	COLOR = vec4(sum,1);
#endif
}
