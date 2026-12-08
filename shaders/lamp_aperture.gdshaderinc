#ifndef SHIOKAZE_LAMP_APERTURE
#define SHIOKAZE_LAMP_APERTURE
float road_erf(float x) {
	float a = min(3.9,abs(x));
	float t = 1.0/(1.0+0.47047*a);
	return sign(x)*(1.0-t*(0.3480242+t*(-0.0958798+0.7478556*t))*exp(-a*a));
}
float aperture_coverage(float centre,float width,float sigma) {
	float inv = 0.707107/sigma;
	return 0.5*(road_erf((centre+width*0.5)*inv)-road_erf((centre-width*0.5)*inv));
}
// Express the finite luminous rectangle in half-vector slope space. An
// equal-area box along its longer projected edge conserves its far-field
// energy; it also converges to the reflected lens on still water.
float wet_lamp(vec2 slope,vec2 du,vec2 dv,float sigma) {
	vec2 long_edge = dot(du,du)>dot(dv,dv) ? du : dv;
	vec2 axis = long_edge/max(length(long_edge),0.000001);
	float w = abs(dot(du,axis))+abs(dot(dv,axis));
	float h = abs(du.x*dv.y-du.y*dv.x)/max(0.000001,w);
	return aperture_coverage(dot(slope,axis),w,sigma)*aperture_coverage(dot(slope,vec2(-axis.y,axis.x)),h,sigma);
}
#endif
