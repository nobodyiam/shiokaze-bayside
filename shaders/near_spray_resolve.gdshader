shader_type spatial;
render_mode unshaded,blend_mix,cull_disabled,depth_test_disabled,depth_draw_never,shadows_disabled,fog_disabled;
#include "res://shaders/near_spray.gdshaderinc"
#include "res://shaders/cabin_air.gdshaderinc"
uniform sampler2D air_slabs : filter_linear,repeat_disable;
uniform sampler2D scene_depth : hint_depth_texture,filter_nearest,repeat_disable;

void vertex() {
	POSITION = vec4(VERTEX.xy,1.0,1.0);
}

vec4 integrated_spray(vec2 uv, int slice) {
	ivec2 cell = ivec2(slice%SPRAY_TILES,slice/SPRAY_TILES);
	vec2 half_texel = (0.5*float(SPRAY_TILES))/vec2(textureSize(air_slabs,0));
	return textureLod(air_slabs,(vec2(cell)+clamp(uv,half_texel,1.0-half_texel))/float(SPRAY_TILES),0.0);
}

void fragment() {
	float raw = textureLod(scene_depth,SCREEN_UV,0.0).r;
	vec4 point = INV_PROJECTION_MATRIX*vec4(0.0,0.0,mix(CLIP_SPACE_FAR,1.0,raw),1.0);
	float metres = -point.z/max(0.00001,point.w);
	if (seated_eye && metres<=glass_distance(SCREEN_UV)) { discard; }
	float count = float(SPRAY_TILES*SPRAY_TILES);
	float index = count*pow(clamp(metres/SPRAY_DEPTH,0.0,1.0),SPRAY_EXPONENT);
	int lo = int(floor(index));
	vec4 front = lo==0 ? vec4(0) : integrated_spray(SCREEN_UV,lo-1);
	vec4 back = lo>=int(count) ? front : integrated_spray(SCREEN_UV,lo);
	vec4 fog = mix(front,back,fract(index));
	if (fog.a<0.001) { discard; }
	// The range image is premultiplied. The main viewport blends this
	// color over the native-depth surface exactly once.
	ALBEDO = fog.rgb/(SPRAY_ENCODING*fog.a);
	ALPHA = fog.a;
}
