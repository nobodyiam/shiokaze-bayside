uniform float main_beam;

// Blue telltale behind the gauge cover. Integrate the edge of the small
// lens over the pixel, including when a mirror sees the instruments.
vec3 beam_telltale(vec2 dial) {
	vec2 p = (dial-vec2(-0.41,-0.43))*8.5;
	float half_bowl = max(length(p*vec2(1.47,1.9))-1.0,-p.x);
	float lip = abs(half_bowl)-0.115;
	vec2 bars = p-vec2(-0.41,clamp(round(p.y/0.30),-1.0,1.0)*0.30);
	float lines = max(abs(bars.x)-0.27,abs(bars.y)-0.068);
	float width = max(0.06,0.5*length(fwidth(p)));
	float mark = 1.0-smoothstep(-width,width,min(lip,lines));
	return vec3(0.032,0.37,1.0)*mark*main_beam;
}
