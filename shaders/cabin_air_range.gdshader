shader_type spatial;
render_mode unshaded,cull_disabled,fog_disabled,shadows_disabled;
void fragment() {
	float code = round(clamp(-VERTEX.z/4.0,0.0,1.0)*4095.0);
	vec3 digits = vec3(floor(code/256.0),mod(floor(code/16.0),16.0),mod(code,16.0));
	ALBEDO = 0.18+digits*(0.70/15.0);
}
