shader_type spatial;
varying vec3 plate;
varying vec3 face;
void vertex() {
	plate = VERTEX;
	face = NORMAL;
}
void fragment() {
	vec2 p = plate.xz;
	vec2 tread = vec2(p.x + p.y, p.x - p.y) * 26.0;
	vec2 cell = abs(fract(tread) - 0.5);
	float ridge = 1.0 - smoothstep(0.34, 0.48, cell.x * 2.8 + cell.y);
	float resolvable = 1.0 - smoothstep(0.28, 1.15, max(fwidth(tread.x), fwidth(tread.y)));
	float wear = ridge * resolvable * max(face.y, 0.0);
	bool stripe = abs(p.y) > 2.20 && abs(p.y) < 2.27;
	ALBEDO = mix(stripe ? vec3(0.43, 0.22, 0.031) : vec3(0.078, 0.086, 0.084), vec3(0.22), wear * 0.65);
	METALLIC = stripe ? 0.15 : 0.74;
	ROUGHNESS = mix(0.60, 0.34, wear);
}
