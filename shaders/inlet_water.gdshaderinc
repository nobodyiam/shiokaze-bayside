// Orthographic colour and coverage of the built inlet, captured from both
// ends and both banks. Select the face nearest the reflected wave ray.
uniform mat4 world_to_inlet;
uniform sampler2D inlet_atlas : source_color,filter_linear,repeat_disable;

vec4 inlet_reflection(vec3 origin,vec3 ray,bool night,out float depth) {
	depth=0.0;
	vec3 dir=mat3(world_to_inlet)*ray;
	vec3 inv=mix(vec3(1),vec3(-1),lessThan(dir,vec3(0)))/max(abs(dir),vec3(0.00001));
	vec2 interval=span_interval(origin,inv,vec3(-8,-8,-312),vec3(280,56,232));
	if (interval.y<=interval.x || ray.y<=0.0) { return vec4(0.0); }
	bool across=abs(dir.x)>abs(dir.z);
	float velocity=across ? dir.x : dir.z;
	bool forward=velocity>0.0;
	int count=across ? 12 : 20;
	float bottom=across ? -8.0 : -312.0;
	float step_m=across ? 24.0 : 27.2;
	float start=across ? origin.x : origin.z;
	int first=clamp(int(floor((start+interval.x*velocity-bottom)/step_m)),0,count-1);
	vec4 result=vec4(0);
	for (int k=0;k<20;k++) {
		int i=first+(forward ? k : -k);
		if (i<0 || i>=count) { break; }
		float t=(bottom+(float(i)+0.5)*step_m-start)/velocity;
		if (t-0.5*step_m/abs(velocity)>interval.y) { break; }
		t=clamp(t,interval.x,interval.y);
		vec3 hit=origin+dir*t;
		float u=across ? hit.z+312.0 : hit.x+8.0;
		float width=across ? 544.0 : 288.0;
		if (forward!=across) { u=width-u; }
		vec2 corner=vec2((forward ? 0.0 : 580.0)+(across ? 0.0 : 290.0*float(i%2)),
			66.0*float(across ? i : 12+i/2))+vec2(1.0);
		vec4 texel=textureLod(inlet_atlas,(corner+vec2(clamp(u,0.0,width),clamp(56.0-hit.y,0.0,64.0)))/vec2(1160,1452),0.0);
		float coverage=(1.0-result.a)*texel.a;
		result+=vec4(texel.rgb,1.0)*coverage;
		depth+=t*coverage;
		if (result.a>0.99) { break; }
	}
	depth/=max(0.00001,result.a);
	vec3 haze=port_swatch(night ? vec3(0.157,0.20,0.294) : vec3(0.271,0.341,0.435))*0.64;
	result.rgb=mix(haze*result.a,result.rgb,exp(-0.00188*depth));
	return result;
}
