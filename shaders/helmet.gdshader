shader_type spatial;
varying vec3 shell;
void vertex() { shell = VERTEX; }
void fragment() {
	float visor = (1.0-smoothstep(0.13,0.16,abs(shell.y-0.032)))*(1.0-smoothstep(-0.14,-0.03,shell.z));
	float seal = (1.0-smoothstep(0.012,0.025,abs(abs(shell.y-0.032)-0.15)))*(1.0-smoothstep(-0.14,-0.03,shell.z));
	float trim = (1.0-smoothstep(0.007,0.020,abs(shell.y+0.23-shell.z*0.16)));
	ALBEDO = mix(mix(vec3(0.69,0.66,0.56),vec3(0.31,0.25,0.20),trim),vec3(0.035,0.057,0.069),max(visor,seal));
	ROUGHNESS = mix(0.35,0.14,visor);
	METALLIC = 0.13+0.21*visor;
}
