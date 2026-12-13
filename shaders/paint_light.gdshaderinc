// Cosine-weighted port irradiance for the six signed world axes.
// Squared normal components sum to one. The binder supplies linear samples.
uniform vec3 port_bounce[6];
vec3 paint_fill(vec3 n, vec3 pigment_color) {
	vec3 w = n*n;
	vec3 ambient = w.x*(n.x>0.0 ? port_bounce[0] : port_bounce[1])
		+ w.y*(n.y>0.0 ? port_bounce[2] : port_bounce[3])
		+ w.z*(n.z>0.0 ? port_bounce[4] : port_bounce[5]);
	return ambient*(0.062+1.6*pow(max(pigment_color,vec3(0.0)),vec3(0.76)))*0.86;
}
