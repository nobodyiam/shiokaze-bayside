// Integrate the repeating silhouettes at this radius over a 1/120 s
// exposure. Once the shutter covers a whole pitch, use its mean to
// suppress the reverse motion of aliased spokes.
float integral(float x, float metal) {
	return floor(x)*metal+min(fract(x),metal);
}
float coverage(float phase, float pitch, float fraction) {
	float start = phase+fraction*0.5-pitch*0.5;
	float exposed = (integral(start+pitch,fraction)-integral(start,fraction))/max(0.001,pitch);
	return mix(exposed,fraction,smoothstep(0.54,1.0,pitch));
}
