shader_type sky;
float hash(vec2 p) {return fract(sin(dot(p,vec2(23.37,81.79)))*43758.54);}
void sky(){
	vec3 d=EYEDIR;
	float y=max(0.0,d.y);
	vec3 mid=vec3(0.13,0.205,0.34);
	vec3 top=vec3(0.011,0.020,0.058);
	vec3 sunset=vec3(0.77,0.20,0.125);
	float facing=pow(clamp(dot(normalize(vec3(d.x,0.0,d.z)),normalize(vec3(-0.9,0.0,-0.5))),0.0,1.0),2.7);
	vec3 c=mix(mid,top,smoothstep(0.0,0.32,y));
	c+=sunset*exp(-y*9.0)*facing*0.71;
	float gauze=sin(d.z*21.0+d.y*133.0+sin(d.x*14.0)*2.0)*0.45+0.55;
	c+=vec3(0.30,0.16,0.23)*gauze*exp(-pow((y-0.085)/0.07,2.0))*facing*0.33;
	vec2 s=SKY_COORDS*vec2(770.0,420.0);
	float star=step(0.9988,hash(floor(s)))*(1.0-smoothstep(0.03,0.27,length(fract(s)-0.5)));
	c+=star*smoothstep(0.12,0.48,y)*vec3(0.49,0.60,0.72);
	vec3 moon=normalize(vec3(-0.85,0.22,0.48));
	float m=distance(d,moon);
	c+=vec3(0.38,0.54,0.73)*exp(-m*31.0)*0.45;
	c+=vec3(0.58,0.69,0.79)*(1.0-smoothstep(0.008,0.009,m));
	COLOR=c;
}
