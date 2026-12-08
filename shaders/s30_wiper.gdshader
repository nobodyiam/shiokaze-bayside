shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/s30_screen.gdshaderinc"

uniform sampler2D measured_crown : filter_linear,repeat_disable;
uniform vec4 crown_chart;

// The crown fits the triangulated GLB to within 0.7 mm over the stroke.
float crown(vec2 pos) {
	if (club_screen) {
		vec2 uv = (pos-crown_chart.xy)*crown_chart.zw;
		vec2 pixel = 1.0/vec2(textureSize(measured_crown,0));
		return textureLod(measured_crown,uv*(1.0-pixel)+0.5*pixel,0.0).r;
	}
	float y = pos.y;
	float x2 = pos.x*pos.x;
	float path = 0.00227+y*(0.05048+y*(0.61252+y*(-3.23794+y*(6.01757-y*4.11519))));
	float bow = -0.13121+y*(-0.01479+y*(-0.14571+y*(0.39528-y*0.07999)));
	return path+x2*(bow+0.00042*x2);
}

void vertex() {
	float theta = stroke(wipe.x);
	vec2 blade = vec2(-cos(theta),sin(theta));
	vec2 lead = vec2(blade.y,-blade.x);
	vec2 pos = vec2(UV.x,COWL_Y) + blade*VERTEX.x + lead*VERTEX.y;
	float height = crown(pos);
	vec2 slope = (vec2(crown(pos+vec2(0.002,0)),crown(pos+vec2(0,0.002)))-height)*500.0;
	vec3 horizontal = vec3(screen_hand,0,0);
	VERTEX = screen_origin + horizontal*pos.x + screen_rise*pos.y + screen_out()*(height+VERTEX.z);
	vec2 planar = blade*NORMAL.x+lead*NORMAL.y-slope*NORMAL.z;
	NORMAL = normalize(horizontal*planar.x+screen_rise*planar.y+screen_out()*NORMAL.z);
}

void fragment() {
	float steel = step(0.5,UV.y);
	float clip = step(1.5,UV.y);
	ALBEDO = vec3(0.049,0.054,0.059)*(1.0+1.52*steel+3.4*clip);
	METALLIC = steel*0.57+clip*0.24;
	ROUGHNESS = 0.87-0.49*steel-0.11*clip;
}
