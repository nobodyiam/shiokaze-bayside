// Distance along the straight from the mouth of the dock tunnel (metres).
// The same photometric footprint drives the lining, asphalt and clear coat.
float dock_lamp_distance(float s) {
	return abs(mod(s - 8.0 + 16.0, 32.0) - 16.0);
}

float dock_enclosure(float s, float length_m) {
	return smoothstep(-3.0, 8.0, s) * (1.0 - smoothstep(length_m - 8.0, length_m + 3.0, s));
}

vec3 dock_lamp_color(float s) {
	// The service bay in each bank of four has a warm inspection lamp.
	float bay = mod(floor((s + 8.0) / 32.0), 4.0);
	return mix(vec3(0.72, 0.87, 1.0), vec3(1.0, 0.56, 0.25), step(2.5, bay));
}

// Two longitudinal rows at the shoulders. The last bank is amber
// where drivers start braking for the bend beyond the exit.
vec3 shoulder_color(float s) {
	float amber = smoothstep(258.0,286.0,s)*(1.0-smoothstep(376.0,408.0,s));
	return mix(vec3(0.91,0.93,1.0),vec3(1.0,0.61,0.28),amber);
}

// Exact coverage of a train of rectangular lenses (including the gaps).
// The footprint includes distance travelled during the open shutter.
float dock_aperture(float s, float pitch, float lit, float footprint) {
	float w = max(0.001,footprint);
	float a = mod(s-0.5*w,pitch);
	float b = a+w;
	return clamp((floor(b/pitch)*lit+min(lit,mod(b,pitch))-min(lit,a))/w,0.0,1.0);
}

float shoulder_lens(float s, float footprint) {
	return dock_aperture(s,8.0,5.92,footprint)*dock_aperture(s,2.0,1.92,footprint);
}

// Green emergency beacons, measured in the same frame as TunnelService.
float refuge_distance(float x, float s) {
	return x>0.0 ? abs(s-237.0) : min(abs(s-118.0),abs(s-377.0));
}

vec3 refuge_wash(float x, float s) {
	float d = refuge_distance(x,s);
	return vec3(0.02,0.58,0.32)*exp(-d*d/11.0)*smoothstep(1.9,6.9,abs(x));
}
