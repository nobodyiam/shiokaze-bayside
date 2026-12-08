// Orthographic depth and coverage for the two fixed harbour lights.
uniform sampler2D casters : repeat_disable,filter_linear_mipmap;
uniform mat4 to_light;
uniform vec3 extent_m;

vec3 light_coord(vec3 world) {
	return (to_light*vec4(world,1.0)).xyz*vec3(1.0,-1.0,1.0)/extent_m+0.5;
}

float blocked_light(vec3 at, float lod, bool night) {
	vec4 moments = textureLod(casters,at.xy,lod);
	vec2 d = night ? moments.ba : moments.rg;
	float ahead = d.x-at.z*d.y;
	vec2 edge = abs(at.xy-0.5);
	float bounds = 1.0-smoothstep(0.45,0.50,max(edge.x,edge.y));
	return d.y*smoothstep(0.001,0.007,ahead)*bounds;
}
