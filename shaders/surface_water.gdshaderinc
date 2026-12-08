float hash(vec2 p) { return fract(sin(dot(p,vec2(17.15,91.7)))*4518.72); }
float noise2(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.0),f.x),f.y);
}

// The side of a tire in a depression throws more water than its neighbour.
// Sample the same ground in both shaders, in lateral and longitudinal metres.
float road_pocket(vec2 road_m, float aggregate) {
	float basin = noise2(road_m*vec2(0.50,0.23)+2.4);
	float ripples = noise2(road_m*vec2(1.47,0.82)-5.8);
	float cavities = 1.0-smoothstep(0.82,0.98,aggregate);
	return 0.53*basin+0.32*ripples+0.15*cavities;
}

// Slopes of shallow capillary-gravity waves. Integrate each travelling
// phase across the road pixel and the shutter; unresolved energy remains
// in the reflection's roughness rather than sparkling at motorway speed.
vec3 pool_wave(vec2 metres,vec2 direction,vec3 band,float time_s,float phase,
		vec2 pixel_x,vec2 pixel_y,vec2 travel) {
	float k = TAU/band.x;
	vec2 wave = k*direction;
	vec3 span = vec3(dot(wave,pixel_x),dot(wave,pixel_y),dot(wave,travel)-band.y/120.0);
	float resolved = exp(-dot(span,span)/24.0);
	float arg = dot(wave,metres)-band.y*time_s+phase;
	return vec3(direction*(band.z*cos(arg)*resolved),0.5*band.z*band.z*(1.0-resolved*resolved));
}
vec3 pool_slopes(vec2 metres,float clock,vec2 pixel_x,vec2 pixel_y,vec2 travel) {
	// Wavelength (m), angular frequency (rad/s), peak slope. The finite
	// depth dispersion relation is evaluated for 3 mm of standing water.
	vec3 result = pool_wave(metres,vec2(0.907,0.421),vec3(0.190,5.69,0.0105),clock,0.62,pixel_x,pixel_y,travel);
	result += pool_wave(metres,vec2(0.682,0.731),vec3(0.104,10.45,0.0080),clock,2.77,pixel_x,pixel_y,travel);
	result += pool_wave(metres,vec2(0.990,-0.141),vec3(0.058,19.05,0.0058),clock,4.23,pixel_x,pixel_y,travel);
	return result;
}
