// The disc, bearing cap and rim barrel are surfaces of revolution in the
// mesh. The back of each punched opening faces the enclosed brake drum.
// Integrate the visible angular interval over the camera shutter.
float truck_axle(float z) {
	return z<0.0 ? -2.64 : (z<1.7 ? 0.76 : 2.56);
}

float circle_chord(float radius, float centre, float hole, float count) {
	// Exact intersection of the viewing circle with a circular punch.
	float d = radius-centre;
	return count/PI*asin(clamp(sqrt(max(0.0,(hole-d)*(hole+d)/max(1e-6,4.0*radius*centre))),0.0,1.0));
}

float turn_offset(vec2 a, vec2 b) {
	return atan(a.x*b.y-a.y*b.x,dot(a,b))/TAU;
}

float angular_mean(float radians) {
	return abs(radians)<0.001 ? 1.0 : sin(radians)/radians;
}

vec2 pressing_gradient(vec2 at, float turns, float shutter) {
	// Eight embossed ribs stiffen the web between the ventilation holes.
	// Integrate both Fourier harmonics of their rounded die profile.
	float r = length(at);
	float offset = (r-0.186)/0.026;
	float depth = 0.008*exp(-offset*offset);
	float phase = turns*8.0*TAU;
	float first = angular_mean(8.0*PI*shutter);
	float second = angular_mean(16.0*PI*shutter);
	float radial = -2.0*offset/0.026*(0.375-0.5*first*cos(phase)+0.125*second*cos(2.0*phase));
	float around = 8.0/r*(0.5*first*sin(phase)-0.25*second*sin(2.0*phase));
	return depth/r*(radial*at+around*vec2(-at.y,at.x));
}

float cutout(float phase, float shutter, vec2 interval) {
	float fraction = clamp(interval.y-interval.x,0.0,1.0);
	float start = phase-interval.x-0.5*shutter;
	return (integral(start+shutter,fraction)-integral(start,fraction))/shutter;
}

vec3 freight_disc(vec2 at, vec2 eye_slope, float turns, float shutter, float pixel, out float steel) {
	float r = length(at);
	float phase = 8.0*turns;
	float pitch = max(0.002,8.0*shutter);
	vec3 enamel = vec3(0.50,0.525,0.53);
	steel = 1.0;
	if (r>0.156) {
		// Near and far throats of a rolled 6 mm opening. At an oblique
		// angle some of the rear throat is hidden by the near cut edge.
		float front = circle_chord(r,0.195,0.032,8.0);
		vec2 back = at-0.006*eye_slope;
		float rear = circle_chord(length(back),0.195,0.030,8.0);
		float delta = -8.0*turn_offset(at,back);
		vec2 through = vec2(max(-front,delta-rear),min(front,delta+rear));
		float rim = cutout(phase,pitch,vec2(-1,1)*circle_chord(r,0.195,0.035,8.0));
		float mouth = cutout(phase,pitch,vec2(-front,front));
		float open = cutout(phase,pitch,through);
		// Beyond both throats the same wheel's dark brake drum blocks the sky.
		vec3 drum = vec3(0.046,0.041,0.038);
		steel = 1.0-open;
		enamel = enamel*(1.0-mouth)+vec3(0.29,0.30,0.295)*(mouth-open)+drum*open
			+vec3(0.12)*(rim-mouth);
	}
	if (abs(r-0.128)>0.022+0.021*length(eye_slope)) { return enamel; }
	// The bolt-circle washer, hexagonal nut and its cap are at different
	// depths. Trace towards the eye to find the point at the top face.
	vec2 top = at+0.021*eye_slope;
	vec2 mid = at+0.011*eye_slope;
	float outer = circle_chord(r,0.128,0.020,8.0);
	float base = cutout(phase,pitch,vec2(-outer,outer));
	float nut = 0.0;
	float cap = 0.0;
	for (int i=0;i<2;i++) {
		vec2 q = i==0 ? mid : top;
		float radius = max(0.050,length(q));
		float rad = abs(radius-0.128);
		float half_hex = max(0.0,0.0185-0.57735*rad);
		float width = (4.0/PI)*asin(clamp(half_hex/radius,0.0,1.0));
		float angle = phase+8.0*turn_offset(at,q);
		float hit = cutout(angle,pitch,vec2(-width,width))*(1.0-smoothstep(0.016-pixel,0.016+pixel,rad));
		nut = max(nut,hit);
		if (i==1) { cap = hit; }
	}
	return mix(mix(enamel,vec3(0.20,0.212,0.209),base),vec3(0.15,0.16,0.16),nut)
		+vec3(0.53,0.533,0.52)*cap;
}

float freight_tyre(vec2 at, float turns, float shutter) {
	float r = length(at);
	// Mould beads straddle the load-index band. Narrow shoulder sipes
	// alternate around the circumference and disappear into their mean at speed.
	float rings = stripe(r-0.284,0.0015)+stripe(r-0.342,0.0012)+stripe(r-0.348,0.0013);
	float small = coverage(64.0*turns+12.0*r,max(0.004,64.0*shutter),0.30);
	float shoulder = smoothstep(0.354,0.367,r);
	return 1.0+0.18*rings-0.21*shoulder*small;
}
