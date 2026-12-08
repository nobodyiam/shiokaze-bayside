shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
uniform vec2 front;
uniform vec2 rear;
uniform vec2 middle = vec2(0.0,20.0);
// Half-length of each patch in front-left, front-right, rear-left, rear-right order.
// Traffic meshes use the original fixed penumbra through the default value.
uniform vec4 footprint = vec4(0.090);
varying vec2 ground;
void vertex() {
	ground = VERTEX.xz;
}
float patch_distance(vec2 p, vec2 axle, float half_length) {
	vec2 offset = (p-axle)/vec2(0.185,0.175+half_length);
	return dot(offset,offset);
}
void fragment(){
	vec2 p = abs(UV*2.0-1.0);
	float floorpan = 1.0-smoothstep(0.11,0.98,dot(p*p,p*p));
	vec2 metres = vec2(abs(ground.x),ground.y);
	vec2 lengths = ground.x<0.0 ? footprint.xz : footprint.yw;
	float d = min(patch_distance(metres,front,lengths.x),patch_distance(metres,rear,lengths.y));
	d = min(d,patch_distance(metres,middle,0.090));
	// Tight tire occlusion survives grazing angles on top of the broader
	// underbody shadow. A single transparent plane carries every axle.
	float tire = 0.93/(1.0+d*d);
	ALBEDO = vec3(0.006,0.008,0.011);
	ALPHA = 1.0-(1.0-floorpan*0.58)*(1.0-tire);
}
