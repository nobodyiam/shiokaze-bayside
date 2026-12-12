uniform float dash_pitch = 12.0;
uniform float travel_m;

float dash_integral(float cycles, float duty) {
	return floor(cycles)*duty+min(fract(cycles),duty);
}

float painted_span(float station, float exposure, float pitch, float duty) {
	float span = exposure/pitch;
	float start = mod(station,pitch)/pitch-0.5*span;
	return (dash_integral(start+span,duty)-dash_integral(start,duty))/span;
}

vec2 lane_paint(vec2 road) {
	float shoulder = step(4.0,abs(road.x));
	float centre = mix(1.85,5.675,shoulder);
	float width = mix(0.050,0.055,shoulder);
	float offset = abs(abs(road.x)-centre);
	vec2 pixel = max(fwidth(road),vec2(0.001));
	// Box-filter across the stripe, including the whole line when it is
	// narrower than a pixel. Integrate longitudinal motion only at the ends.
	float crosswise = max(0.0,min(min(2.0*width,pixel.x),width-offset+0.5*pixel.x))/pixel.x;
	float exposure = length(vec2(pixel.y,travel_m));
	float painted = crosswise*mix(painted_span(road.y,exposure,dash_pitch,2.0/3.0),1.0,shoulder);
	// Short diagonal marks sweep past at the outer edges of the screen.
	// The 16 m rhythm repeats exactly across the 9136 m lap seam.
	float verge = abs(road.x)-5.62;
	float bar = clamp((min(verge+0.58,-verge)+0.5*pixel.x)/pixel.x,0.0,1.0);
	if (bar>0.0) {
		float slant = road.y+1.6*verge;
		painted = max(painted,bar*painted_span(slant,exposure+1.6*pixel.x,16.0,0.095));
	}
	return vec2(painted,smoothstep(0.033,0.055,offset));
}
