shader_type spatial;
render_mode unshaded;
varying vec3 w;
void vertex(){ w=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){
	float wave=sin(w.x*4.4+w.z*0.57+TIME*.25)*sin(w.x*0.7-w.z*2.0+cos(w.x*.25)*.35);
	float crest=pow(max(0.0,wave),5.0);
	float sunset=exp(-abs(w.z+34.0)*0.013);
	float copper=pow(0.5+0.5*sin(w.x*0.8+w.z*0.155+TIME*.35),3.0);
	ALBEDO=vec3(.046,.095,.15)+vec3(.10,.15,.23)*crest*.56+vec3(.30,.14,.12)*sunset*copper*.12;
}
