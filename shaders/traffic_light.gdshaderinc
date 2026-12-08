#include "res://shaders/s30_dipped.gdshaderinc"

// The near field on a vertical panel is many stops above that on the
// road. Compress the incident light before applying the reflectance.
// This preserves black rubber, registration lettering and saturated lenses.
vec3 fleet_return(mat3 frame, vec3 n, vec3 eye, vec3 pigment, float beads) {
	vec3 white = s30_surface(frame,n,eye,vec3(1.0),beads);
	return pigment*white*(0.93/(1.0+white.r));
}
