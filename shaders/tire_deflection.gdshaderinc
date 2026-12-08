// Nominal rolling radius, inflated section radius and hub height in metres.
uniform float nominal_radius = 0.305;
uniform float ride_height = 0.305;
void shape_tire(inout vec3 p, inout vec3 normal, vec3 up) {
	float radius = length(p.yz);
	float tread = smoothstep(0.70*nominal_radius,nominal_radius,radius);
	float free_radius = 1.042*nominal_radius;
	p.yz *= 1.0+0.042*tread;
	float height = dot(p,up);
	float low = smoothstep(0.65,0.98,-height/free_radius);
	// The sidewall carries the displaced section beside the footprint.
	p.x += sign(p.x)*0.43*max(0.0,free_radius-ride_height)*low*tread*smoothstep(0.04,0.095,abs(p.x));
	float penetration = -ride_height-height;
	p += max(0.0,penetration)*up;
	float flattened = smoothstep(-0.002,0.002,penetration)*abs(dot(normal,up));
	normal = normalize(mix(normal,-up,flattened));
}
