uniform sampler2D twill : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 dye : source_color;
uniform bool webbing;
void suit_finish(vec2 uv,vec3 normal,vec3 view,out vec3 albedo,out vec3 normal_map,out float roughness,out float specular) {
	vec4 cloth = texture(twill,uv*(webbing ? vec2(5.5,9.0) : vec2(4.5)));
	vec2 slope = (cloth.rg*2.0-1.0)*(webbing ? 0.53 : 0.72);
	normal_map = vec3(slope,sqrt(max(0.01,1.0-dot(slope,slope))))*0.5+0.5;
	float nap = 1.0-clamp(dot(normal,view),0.0,1.0);
	albedo = dye.rgb*(0.66+0.78*cloth.a)+vec3(0.013)*nap*nap;
	roughness = (webbing ? 0.36 : 0.56)+cloth.b*0.28;
	specular = webbing ? 0.42 : 0.24;
}
