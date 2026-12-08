shader_type canvas_item;
render_mode unshaded,blend_premul_alpha;
uniform float fraction = 1.0;
varying vec2 point;
varying vec2 direction;
void vertex() {
	point = VERTEX*2.0/max(COLOR.rg,vec2(0.004));
	direction = INSTANCE_CUSTOM.zw;
	VERTEX += INSTANCE_CUSTOM.xy*(1.0-fraction);
}
void fragment() {
	float stretch = max(1.0,length(direction));
	bool trail = stretch>5.0;
	float taper = trail ? 0.06 : 0.60*(1.0-1.0/stretch);
	float width = max(0.10,1.0-taper*(1.0-point.y));
	vec2 q = vec2(point.x/width,point.y);
	float radius = q.x*q.x+(trail ? pow(min(2.0,abs(q.y)),8.0) : q.y*q.y);
	float feather = clamp(fwidth(radius),0.015,0.94);
	float coverage = 1.0-smoothstep(1.0-feather,1.0+feather,radius);
	// A shallow spherical cap. Include the derivative of the tapered tail;
	// dropping it bends the light in the wrong direction behind a fast bead.
	vec2 grad = vec2(q.x/width,(q.y-q.x*q.x*taper/width)/stretch);
	vec2 along = direction/stretch;
	vec2 slope = (trail ? 0.19 : 0.89)*(grad.x*vec2(along.y,-along.x)+grad.y*along);
	COLOR = vec4((0.5+clamp(slope,-1.34,1.34)/2.70)*coverage,1.0,coverage);
}
