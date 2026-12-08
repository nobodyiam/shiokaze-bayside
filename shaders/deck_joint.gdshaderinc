// Finger plate dimensions in metres. The two banks enter from opposite sides
// of the expansion gap and alternate across the carriageway.
uniform vec3 joint_half_widths = vec3(0.220,0.181,0.098);
float joint_step(float offset,float spatial,float shutter) {
	float big = max(max(spatial,shutter),0.00001);
	float small = min(spatial,shutter);
	float q = abs(offset);
	float plateau = 0.5*(big-small);
	if (small<0.00001 || q<=plateau) { return clamp(0.5+offset/big,0.0,1.0); }
	float tail = max(0.0,0.5*(big+small)-q);
	float area = 0.5*tail*tail/(small*big);
	return offset<0.0 ? area : 1.0-area;
}

float joint_pulse(float phase,float duty) {
	return floor(phase)*duty+min(fract(phase),duty);
}

float joint_repeats(float x,float pitch,float width,float footprint) {
	float u = (x+0.5*width)/pitch;
	float f = max(footprint/pitch,0.0001);
	return clamp((joint_pulse(u+f*0.5,width/pitch)-joint_pulse(u-f*0.5,width/pitch))/f,0.0,1.0);
}

// A hexagonal head has full width over the middle half of its lateral span.
// At minification use an equal-area rectangle, preserving the bolt row's energy.
float joint_socket(vec2 p,vec2 pixel,float shutter,float r) {
	float pitch = 0.328;
	float x = abs(mod(p.x+0.5*pitch,pitch)-0.5*pitch);
	float h = 0.8660254*min(r,2.0*max(0.0,r-x));
	float y = p.y;
	float sharp = joint_step(y+h,pixel.y,shutter)-joint_step(y-h,pixel.y,shutter);
	float area_h = 0.649519*r;
	float broad = joint_repeats(p.x,pitch,2.0*r,pixel.x)*
		(joint_step(y+area_h,pixel.y,shutter)-joint_step(y-area_h,pixel.y,shutter));
	return mix(sharp,broad,smoothstep(0.12*r,1.2*r,pixel.x));
}

// Steel, open gap, resin header and socket well are disjoint area fractions.
vec4 deck_joint_areas(vec2 p,vec2 pixel,float shutter,out float heads) {
	float a = joint_step(p.y+joint_half_widths.x,pixel.y,shutter);
	float b = joint_step(p.y+joint_half_widths.y,pixel.y,shutter);
	float c = joint_step(p.y+joint_half_widths.z,pixel.y,shutter);
	float d = joint_step(p.y+0.063,pixel.y,shutter);
	float e = joint_step(p.y-0.063,pixel.y,shutter);
	float f = joint_step(p.y-joint_half_widths.z,pixel.y,shutter);
	float g = joint_step(p.y-joint_half_widths.y,pixel.y,shutter);
	float h = joint_step(p.y-joint_half_widths.x,pixel.y,shutter);
	float left = joint_repeats(p.x,0.164,0.071,pixel.x);
	float right = joint_repeats(p.x-0.082,0.164,0.071,pixel.x);
	float fingers = (c-e)*left+(d-f)*right;
	float rails = (b-c)+(f-g);
	// Add both rows separately so a long exposure crossing the joint sees both.
	float sockets = 0.0;
	heads = 0.0;
	for (int side=0;side<2;side++) {
		float centre = side==0 ? -0.143 : 0.143;
		vec2 local = vec2(p.x+(side==0 ? 0.082 : -0.082),p.y-centre);
		sockets += joint_socket(local,pixel,shutter,0.007);
		heads += joint_socket(local,pixel,shutter,0.018);
	}
	heads = max(0.0,heads-sockets);
	return max(vec4(rails+fingers-sockets,c-f-fingers,a-b+g-h,sockets),vec4(0));
}
