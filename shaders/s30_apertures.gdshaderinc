float cabin_opening(vec2 p, vec2 half_size) {
	vec2 edge = smoothstep(half_size,half_size+vec2(0.055),abs(p));
	return (1.0-edge.x)*(1.0-edge.y);
}

float glazing_light(vec3 body_p, vec3 dir) {
	// Intersect the light ray with the rear hatch and windscreen in shell metres.
	float travel = (1.65-0.49*body_p.z-body_p.y)/max(0.02,dir.y+0.49*dir.z);
	vec3 hit = body_p+travel*dir;
	float rear = cabin_opening(hit.xz-vec2(0.0,1.33),vec2(0.49,0.43))*step(0.0,travel);
	travel = (1.15+0.94*body_p.z-body_p.y)/max(0.02,dir.y-0.94*dir.z);
	hit = body_p+travel*dir;
	float front = cabin_opening(hit.xz-vec2(0.0,-0.16),vec2(0.53,0.23))*step(0.0,travel);
	// The side glass rakes inwards roughly 0.4 m for every metre of height.
	float side = dir.x>=0.0 ? 1.0 : -1.0;
	travel = (0.75-side*body_p.x-0.40*(body_p.y-0.80))/max(0.02,side*dir.x+0.40*dir.y);
	hit = body_p+travel*dir;
	float roof = 1.23-0.47*max(hit.z-0.84,0.0)-0.89*max(0.10-hit.z,0.0);
	float side_pane = smoothstep(0.80,0.85,hit.y)*(1.0-smoothstep(roof-0.04,roof,hit.y))
		*(1.0-smoothstep(0.70,0.75,abs(hit.z-0.41)));
	return max(max(rear,front),side_pane);
}
