shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
void fragment(){
	vec2 p=abs(UV*2.-1.);
	float fall=1.-smoothstep(.50,1.,pow(pow(p.x,3.)+pow(p.y,3.),.333333));
	ALBEDO=vec3(.008,.010,.014);
	ALPHA=fall*.50;
}
