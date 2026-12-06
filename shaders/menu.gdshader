shader_type canvas_item;
void fragment(){
	float shade=1.0-smoothstep(0.14,0.66,UV.x);
	float horizon=1.0-smoothstep(0.63,1.0,UV.y);
	COLOR=vec4(0.022,0.043,0.075,shade*(0.66+0.27*horizon));
}
