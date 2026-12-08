shader_type spatial;
global uniform bool port_night;
uniform sampler2D patina : repeat_enable,filter_linear_mipmap;
varying vec3 metres;
void vertex() {
	metres = VERTEX;
}
void fragment() {
	// The two channels hold square-root irradiance from the work lamps
	// after testing the light path against the actual pipes and decks.
	float oxide = texture(patina,vec2(metres.x+metres.z,metres.y)*0.18).r;
	ALBEDO = COLOR.rgb*(0.90+0.17*oxide);
	METALLIC = 0.34;
	ROUGHNESS = 0.56;
	vec3 flux = UV.x*vec3(1.0,0.56,0.205)+UV.y*vec3(0.61,0.96,1.0);
	EMISSION = ALBEDO*flux*(port_night ? 0.84 : 0.36);
}
