shader_type spatial;
varying vec3 world_p;
void vertex(){world_p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){
	vec2 p=vec2(world_p.z+world_p.x*0.25,world_p.y);
	vec2 fv=fract(p*vec2(1.71,2.50));
	float seam=max(step(0.972,fv.x),step(0.956,fv.y));
	float wear=sin(p.x*11.7+p.y*7.0)*sin(p.x*.62-p.y*1.78)*.075+.93;
	vec3 c=mix(vec3(.29,.34,.40),vec3(.11,.14,.19),seam*.62)*wear;
	float plinth=smoothstep(.15,.55,world_p.y)*(1.-smoothstep(3.9,5.1,world_p.y));
	ALBEDO=c*(.55+plinth*.45);
	EMISSION=c*vec3(.48,.78,1.0)*(.23+.16*plinth);
	ROUGHNESS=.42;
}
