shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;
uniform float race_clock;
varying vec4 abrasion;
void vertex() {
	abrasion = vec4(INSTANCE_CUSTOM.r + INSTANCE_CUSTOM.b, INSTANCE_CUSTOM.g,
		INSTANCE_CUSTOM.a, length(MODEL_MATRIX[0].xyz));
}
float rough_grain(vec2 p) {
	vec2 cell = floor(p);
	return fract(sin(dot(mod(cell, 8192.0), vec2(41.73, 127.1))) * 4375.871);
}
void fragment() {
	float along = mod(abrasion.z + UV.x * abrasion.w, 32.0);
	float ridge = rough_grain(vec2(floor(along * 2.0), floor(UV.y * 11.0)));
	float grit = rough_grain(vec2(along * 85.0, UV.y * 17.0));
	float edge = smoothstep(0.0, 0.18, min(UV.y,1.0-UV.y));
	float transfer = smoothstep(0.18,0.67,ridge * 0.75 + grit * 0.42);
	ALBEDO = vec3(0.028,0.031,0.030);
	ROUGHNESS = 0.91;
	ALPHA = step(abrasion.x,race_clock+0.001) * abrasion.y * edge * transfer;
}
