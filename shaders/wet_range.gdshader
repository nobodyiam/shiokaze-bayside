shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,depth_test_disabled,fog_disabled,shadows_disabled;
uniform sampler2D depth_map : hint_depth_texture,filter_nearest,repeat_disable;
uniform vec2 shelf; // start of the distance strip, width of that strip
void vertex() {
	POSITION = CAMERA_VISIBLE_LAYERS==2049u ? vec4(VERTEX.xy,1.0,1.0) : vec4(3.0,3.0,0.0,1.0);
}
void fragment() {
	if (SCREEN_UV.y<shelf.x || SCREEN_UV.x>=shelf.y) { discard; }
	vec2 uv = vec2(SCREEN_UV.x/shelf.y,(SCREEN_UV.y-shelf.x)*shelf.x/(1.0-shelf.x));
	float depth = textureLod(depth_map,uv,0.0).r;
	vec4 point = INV_PROJECTION_MATRIX*vec4(0.0,0.0,mix(CLIP_SPACE_FAR,1.0,depth),1.0);
	float metres = clamp(-point.z/point.w,0.25,512.0);
	float code = depth>0.0 ? 1.0+round(log2(metres*4.0)*(4094.0/11.0)) : 0.0;
	vec3 digits = vec3(floor(code/256.0),mod(floor(code/16.0),16.0),mod(code,16.0));
	ALBEDO = vec3(0.18)+digits*(0.70/15.0);
	ALPHA = 1.0;
}
