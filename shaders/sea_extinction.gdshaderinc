#include "res://shaders/sunbreak.gdshaderinc"
uniform sampler2D turbulence : repeat_enable,filter_linear;

// PortWeather.local_rain in wind-relative metres. Suspended mist lingers
// along the quays even after the heavier drops have stopped.
float medium(vec3 at) {
	vec2 p = at.xz-port_front.xy;
	vec2 concentrations = opening_cells(p);
	float shower = opening_rate(concentrations,port_front.w)*exp(-max(0.0,at.y)/96.0);
	if (shower_clock.y>0.0) {
		shower = mix(shower,falling_rain(at,0.0)*0.61,shower_clock.y);
	}
	vec2 eddy = textureLod(turbulence,p*vec2(0.00022,0.00015)+0.39,0.0).rg;
	float height = max(0.0,at.y);
	float sea = (0.22+0.98*concentrations.y)*exp(-height/(6.0+11.0*eddy.x));
	return 0.00185*shower+0.00146*sea*(0.37+1.21*eddy.y);
}

// Two-point Gaussian quadrature samples both ends of a long light path
// without letting a single dense wisp extinguish the entire beam.
float path_depth(vec3 start,vec3 end) {
	vec3 step_m = end-start;
	return 0.5*length(step_m)*(medium(start+0.211325*step_m)+medium(start+0.788675*step_m));
}
