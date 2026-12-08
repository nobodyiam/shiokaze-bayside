// The left-hand traffic beam rises toward the near shoulder. Slopes are
// measured from the car's forward axis, in metres per metre of throw.
float dipped_cut(float lateral) {
	return -0.012+clamp((-lateral-0.009)*0.268,0.0,0.045);
}
// Fit of the exposed beam to the median ECE-J measurements in Sivak et
// al., Transportation Research Record 1456, Table 6, mirrored back to
// left-hand traffic. One scene intensity unit represents 5.5 kcd. The tails beyond
// the measured 5 degrees down and 20 degrees sideways are extrapolated.
float dipped_distribution(vec2 slope) {
	vec2 direction = degrees(vec2(slope.x,-slope.y));
	vec2 focus = direction-vec2(-1.90,1.33);
	focus.y += 0.052*focus.x;
	focus /= vec2(6.89,1.92);
	vec2 spread = direction-vec2(1.10,3.71);
	spread.y += 0.029*spread.x;
	spread /= vec2(19.32,3.14);
	float filament = 1.0/(1.0+dot(focus,focus));
	float skirt = 1.0/(1.0+dot(spread,spread));
	float housing = (1.0-smoothstep(0.56,0.83,abs(slope.x)))*smoothstep(-0.43,-0.19,slope.y);
	return (1.92*filament*filament+0.753*skirt*skirt)*housing;
}

float dipped_aperture(vec3 sight) {
	vec2 slope = sight.xy/max(0.001,-sight.z);
	float cutoff = 1.0-smoothstep(-0.006,0.006,slope.y-dipped_cut(slope.x));
	return step(0.0,-sight.z)*cutoff*dipped_distribution(slope);
}

// The main filament puts its hot spot on the optical axis. Keep the wide
// skirt separate from the centre so nearby lane edges retain their shape.
float main_distribution(vec2 slope) {
	vec2 core = (slope-vec2(0.0,-0.010))*vec2(9.0,19.5);
	vec2 skirt = slope*vec2(3.9,8.0);
	float focus = 1.0/(1.0+dot(core,core));
	return (3.0*focus*focus+0.48/(1.0+dot(skirt,skirt)))*(1.0-smoothstep(0.46,0.73,abs(slope.x)));
}
