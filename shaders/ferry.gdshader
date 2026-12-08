shader_type spatial;
global uniform bool port_night;
uniform int finish = 0;
varying vec3 metres;
void vertex() { metres = VERTEX; }
void fragment() {
	ALBEDO = COLOR.rgb;
	METALLIC = finish == 1 ? 0.55 : 0.14;
	ROUGHNESS = finish == 1 ? 0.18 : 0.53;
	if (finish == 2) {
		// Interior ceiling fixtures light the glazing from above. The seat
		// backs and mullions are opaque geometry in front of this surface.
		float shade = 0.45 + 0.52*smoothstep(0.58,2.24,mod(metres.y-4.75,3.12));
		EMISSION = COLOR.rgb*shade*(port_night ? 1.85 : 0.54);
	} else if (finish == 0) {
		float pools = 0.32+0.68*pow(0.5+0.5*cos(metres.x*1.06),3.0);
		float fall = exp(-0.28*abs(metres.y-6.2));
		EMISSION = COLOR.rgb*vec3(0.54,0.35,0.21)*pools*fall;
	}
}
