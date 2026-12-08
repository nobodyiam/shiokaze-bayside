shader_type spatial;
global uniform bool port_night;
uniform sampler2D masonry : repeat_enable,filter_linear_mipmap;
uniform bool lamplit;
varying vec3 p;
void vertex() { p = VERTEX; }
void fragment() {
	vec2 uv = vec2(atan(p.z,p.x)*1.5,p.y*0.29);
	vec2 dx = dFdx(uv), dy = dFdy(uv);
	dx.x -= round(dx.x/9.42478)*9.42478;
	dy.x -= round(dy.x/9.42478)*9.42478;
	float grit = textureGrad(masonry,uv,dx,dy).r;
	float tidal = 1.0-smoothstep(-3.9,-1.6,p.y+0.32*grit);
	ALBEDO = COLOR.rgb*(0.78+0.28*grit)*(1.0-0.48*tidal);
	ROUGHNESS = mix(0.76-0.18*grit,0.41,tidal);
	float door = exp(-1.9*abs(p.z)-0.93*abs(p.y-3.85))*step(1.9,p.x);
	EMISSION = port_night ? ALBEDO*vec3(0.85,0.52,0.28)*door : vec3(0.0);
	if (lamplit) { EMISSION += COLOR.rgb*(port_night ? 1.5 : 0.2); }
}
