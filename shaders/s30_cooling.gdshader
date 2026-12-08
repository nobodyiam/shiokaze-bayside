shader_type spatial;
uniform bool charge_air;
uniform vec4 metal_color : source_color;
varying vec3 local;
varying vec3 eye;
varying flat vec3 across;
void vertex() {
	local = VERTEX;
	across = MODELVIEW_MATRIX[0].xyz;
	eye = transpose(mat3(MODEL_MATRIX))*(CAMERA_POSITION_WORLD-MODEL_MATRIX[3].xyz);
}
void fragment() {
	vec3 sight = normalize(eye-local);
	vec2 pitch = charge_air ? vec2(0.0044,0.0140) : vec2(0.0032,0.0092);
	vec2 cell = local.xy/pitch;
	vec2 footprint = fwidth(cell);
	// Flat coolant tubes separate rows of folded foil. Filter the foil and
	// the tube pitch independently as either drops below the pixel footprint.
	float row = fract(cell.y);
	float tube = 1.0-smoothstep(0.045,0.095,min(row,1.0-row));
	tube = mix(tube,0.14,smoothstep(0.23,0.90,footprint.y));
	float shift = 0.5*mod(floor(cell.y),2.0);
	float wave = TAU*(cell.x+shift+0.42*abs(row-0.5));
	float resolved = 1.0-smoothstep(0.12,0.72,max(footprint.x,0.6*footprint.y));
	float face = cos(wave)*resolved;
	float crest = mix(0.23,pow(0.5+0.5*cos(wave),4.0),resolved);
	float depth = clamp(-sight.z,0.0,1.0);
	float value = mix(0.21+0.41*crest+0.07*face,0.91,tube);
	ALBEDO = metal_color.rgb*value*(0.52+0.48*depth);
	METALLIC = mix(0.58,0.75,tube);
	ROUGHNESS = mix(0.46,0.34,tube);
	NORMAL = normalize(NORMAL+across*0.56*face*(1.0-tube));
}
