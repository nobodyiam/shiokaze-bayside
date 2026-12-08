// The same two opposed bull's-eye panels illuminate the sea haze, the
// moving water facets and a viewer looking back into the lantern room.
global uniform vec2 west_optic;
uniform vec4 west_light = vec4(0.0);
const vec3 SIGNAL_GREEN = vec3(0.32,1.0,0.63);
const vec2 SIGNAL_SLOPE = vec2(0.041,0.032);
vec3 optic_frame(vec3 d) {
	return vec3(dot(d.xz,vec2(-west_optic.y,west_optic.x)),d.y,dot(d.xz,west_optic));
}
float optic_gain(vec3 q) {
	float run = abs(q.z);
	vec2 aperture = vec2(0.42,0.56)+SIGNAL_SLOPE*run;
	vec2 angle = vec2(q.x,q.y+0.020*run)/aperture;
	return exp(-0.5*dot(angle,angle));
}
