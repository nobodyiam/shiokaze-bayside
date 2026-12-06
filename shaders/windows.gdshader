shader_type spatial;
render_mode unshaded;
uniform vec3 wall : source_color=vec3(0.039,0.066,0.111);
uniform float seed_shift=0.0;
varying vec3 local_p;
varying vec3 local_normal;
float hash(vec2 p) {return fract(sin(dot(p,vec2(17.37,81.79)))*43758.54);}
void vertex(){local_p=VERTEX;local_normal=NORMAL;}
void fragment(){
	vec2 p=vec2(abs(local_normal.x)>0.5?local_p.z:local_p.x,local_p.y);
	vec2 r=(p+vec2(1.0,2.0))/vec2(2.2,2.45);
	vec2 f=fract(r);
	float a=step(0.16,f.x)*step(f.x,0.67)*step(0.16,f.y)*step(f.y,0.52)*step(abs(local_normal.y),0.3);
	float lit=hash(floor(r)+seed_shift+(local_normal.x+local_normal.z)*14.0);
	vec3 c=mix(vec3(.33,.65,.90),vec3(.98,.62,.27),step(.61,lit));
	ALBEDO=wall*(0.76+abs(local_normal.z)*.30)+c*a*step(.69,lit)*(.30+.50*lit);
}
