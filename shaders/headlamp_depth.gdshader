shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
global uniform float s30_depth_far;
void fragment() {
	// Black clears to unobstructed. RG carries forward depth to sub-centimetre precision.
	float packed = floor(clamp(1.0+VERTEX.z/s30_depth_far,0.0,1.0)*65535.0+0.5);
	ALBEDO = vec3(floor(packed/256.0),mod(packed,256.0),0.0)/255.0;
}
