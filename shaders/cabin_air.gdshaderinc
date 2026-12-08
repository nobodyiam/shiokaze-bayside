// Store the twelve-bit axial distance in three four-bit digits. Keeping
// the digits out of the darkest output codes survives the GL color curve.
uniform sampler2D glazing_depth : filter_nearest,repeat_disable;
uniform bool seated_eye;
float glass_distance(vec2 uv) {
	vec4 opening = textureLod(glazing_depth,uv,0.0);
	vec3 digits = round(clamp((opening.rgb-0.18)*(15.0/0.70),vec3(0),vec3(15)));
	return opening.a>0.5 ? dot(digits,vec3(256,16,1))*(4.0/4095.0) : 10000.0;
}
