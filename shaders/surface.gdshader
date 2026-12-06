shader_type spatial;
render_mode cull_disabled;
uniform vec3 tint : source_color=vec3(0.16,0.20,0.26);
uniform bool asphalt=true;
varying vec3 world_p;
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
void vertex(){world_p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){
	vec2 p=world_p.xz;
	float grit=hash(floor(p*144.0))*0.55+hash(floor(p*23.0))*0.45;
	float macro=sin(p.x*.28+sin(p.y*.41))*sin(p.y*.13+p.x*.15)*.5+.5;
	float wash=pow(macro,3.8)*.5+.25;
	float streak=sin(p.x*7.0+p.y*0.45)*sin(p.y*.58)*.5+.5;
	vec3 c=tint*(0.88+grit*.14+wash*.19);
	ALBEDO=c;
	METALLIC=asphalt?0.24:0.02;
	ROUGHNESS=asphalt?0.19+wash*.43+grit*.20:0.97;
	SPECULAR=asphalt?0.59:0.13;
	EMISSION=asphalt?c*(0.17+wash*.16+streak*.018):c*.12;
}
