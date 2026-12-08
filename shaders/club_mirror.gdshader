shader_type spatial;
render_mode unshaded,fog_disabled;
uniform sampler2D rear_scene : repeat_disable,filter_linear;
void fragment() {
	vec3 rear = texture(rear_scene,vec2(1.0-UV.x,UV.y)).rgb;
	ALBEDO = rear*vec3(0.82,0.87,0.89);
}
