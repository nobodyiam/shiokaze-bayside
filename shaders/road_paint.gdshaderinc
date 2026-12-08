uniform float dash_pitch = 12.0;
uniform float travel_m;

float dash_integral(float cycles) {
	return floor(cycles)*(2.0/3.0)+min(fract(cycles),2.0/3.0);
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
	float span = length(vec2(pixel.y,travel_m))/dash_pitch;
	float start = mod(road.y,dash_pitch)/dash_pitch-0.5*span;
	float painted = (dash_integral(start+span)-dash_integral(start))/span;
	return vec2(crosswise*mix(painted,1.0,shoulder),smoothstep(0.033,0.055,offset));
}
