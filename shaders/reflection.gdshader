shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
uniform vec4 tint : source_color=vec4(0.25,0.59,1.0,0.45);
uniform float ragged=0.25;
void fragment(){
	vec2 p=UV*2.0-1.0;
	float w=0.92+sin(p.y*83.0)*0.065+sin(p.y*29.0)*ragged;
	float f=max(0.0,1.0-length(vec2(p.x*w,p.y)));
	float str=0.86+0.14*sin(p.y*164.0+p.x*8.0)*sin(p.y*37.0+p.x*4.0);
	ALBEDO=tint.rgb;
	ALPHA=pow(f,2.5)*tint.a*str;
}
