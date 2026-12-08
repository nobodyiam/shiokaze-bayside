// The photograph was taken 1.65 m above the slab. Both the room and
// the clearcoat use this bearing and the same scene-linear radiance.
uniform sampler2D hangar : filter_linear_mipmap, repeat_enable;
vec3 hangar_light(vec3 direction, float lod) {
	vec3 d = normalize(direction);
	vec2 uv = vec2(0.699 + atan(d.x, -d.z) / TAU, acos(clamp(d.y, -1.0, 1.0)) / PI);
	return (exp2(textureLod(hangar, uv, lod).rgb * 9.0) - 1.0) * 0.125;
}
