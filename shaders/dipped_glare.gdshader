shader_type spatial;
render_mode blend_add,unshaded,depth_draw_never,fog_disabled,shadows_disabled,cull_disabled;
#include "res://shaders/dipped_distribution.gdshaderinc"
global uniform bool port_night;
#include "res://shaders/harbor_showers.gdshaderinc"
global uniform vec4 port_front;
uniform sampler2D occluders : hint_depth_texture,filter_nearest,repeat_disable;
instance uniform float main_beam;
instance uniform float main_inset;
varying flat vec3 source;
varying flat vec3 lamp;
varying flat vec3 spread;
varying vec2 offset_m;
varying flat float power;
varying flat float resolved;
void vertex() {
	source = MODELVIEW_MATRIX[3].xyz;
	source += mat3(MODELVIEW_MATRIX)*vec3((INSTANCE_ID%2==0 ? 1.0 : -1.0)*main_beam*main_inset,0,0);
	float distance_m = length(source);
	vec3 toward_eye = PROJECTION_MATRIX[3][3]>0.5 ? vec3(0,0,1) : normalize(-source);
	vec3 sight = transpose(mat3(MODELVIEW_MATRIX))*toward_eye;
	lamp = INSTANCE_CUSTOM.rgb;
	float aperture = INSTANCE_CUSTOM.a;
	// Finite emitting area convolved with a narrow optical core and a
	// broad scatter lobe. Preserve integrated flux as a lamp goes subpixel.
	float depth_scale = (PROJECTION_MATRIX*vec4(source,1.0)).w;
	float pixel_m = max(0.0,depth_scale)*2.0/(PROJECTION_MATRIX[1][1]*VIEWPORT_SIZE.y);
	resolved = smoothstep(2.0,9.0,aperture/max(0.00001,pixel_m));
	float air = port_night ? 1.0 : 0.51;
	power = air*(0.09*pow(max(0.0,-sight.z),4.0)+dipped_aperture(sight)*1.95);
	power += air*main_beam*step(0.0,-sight.z)*main_distribution(sight.xy/max(0.001,-sight.z))*1.95;
	spread = vec3(aperture,max(aperture*0.73,max(0.85*pixel_m,0.0014*distance_m)),max(aperture*2.7,0.0038*distance_m));
	offset_m = (2.0*UV-1.0)*spread.z*2.8;
	POSITION = PROJECTION_MATRIX*vec4(source+vec3(offset_m*vec2(1,-1),0.015),1.0);
}
float clear_at(vec2 uv, mat4 inv_proj) {
	float z = textureLod(occluders,clamp(uv,vec2(0),vec2(1)),0.0).r;
	vec4 sample_view = inv_proj*vec4(0.0,0.0,mix(CLIP_SPACE_FAR,1.0,z),1.0);
	return step(-source.z,-sample_view.z/sample_view.w+0.055);
}
void fragment() {
	if (power<0.0004) { discard; }
	// Screen depth is addressed in renderer screen coordinates. Offset
	// from the actual fragment by the projected billboard displacement.
	vec2 du = dFdx(offset_m);
	vec2 dv = dFdy(offset_m);
	vec2 pixel_offset = vec2(offset_m.x/du.x,offset_m.y/dv.y);
	vec2 centre = SCREEN_UV-dFdx(SCREEN_UV)*pixel_offset.x-dFdy(SCREEN_UV)*pixel_offset.y;
	float depth_scale = (PROJECTION_MATRIX*vec4(source,1.0)).w;
	vec2 radius = 0.5*spread.x*abs(vec2(PROJECTION_MATRIX[0][0],PROJECTION_MATRIX[1][1]))/max(0.12,depth_scale);
	float vis = 0.25*(clear_at(centre+radius*vec2(0.46,0.24),INV_PROJECTION_MATRIX)
		+clear_at(centre-radius*vec2(0.46,0.24),INV_PROJECTION_MATRIX)
		+clear_at(centre+radius*vec2(-0.24,0.46),INV_PROJECTION_MATRIX)
		+clear_at(centre-radius*vec2(-0.24,0.46),INV_PROJECTION_MATRIX));
	float d = dot(offset_m,offset_m);
	vec2 variance = spread.yz*spread.yz;
	vec2 lobe = spread.x*spread.x/variance*exp(-0.5*d/variance);
	// A resolved cover already draws its own sharp filament image. The
	// broad scatter remains visible around it and around a distant point.
	float core = mix(0.61,0.041,resolved);
	float rain = port_front.w;
	if (shower_clock.y>0.0) {
		rain = mix(rain,falling_rain(CAMERA_POSITION_WORLD,0.0),shower_clock.y);
	}
	float value = vis*power*(core*lobe.x+(0.075+0.091*rain)*lobe.y);
	ALBEDO = lamp*max(value,1.0);
	ALPHA = min(value,1.0);
}
