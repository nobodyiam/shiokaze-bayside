// Dark bell, two unwiped margins and the machined friction band.
void rotor_surface(float r, float rim_radius, vec3 steel, out vec3 base, out float metal, out float rough) {
	float t = r/rim_radius;
	float width = max(fwidth(t),0.002);
	float wipe = smoothstep(0.478-width,0.488+width,t)*(1.0-smoothstep(0.754-width,0.774+width,t));
	float fine = sin(3010.0*r+1.6*sin(660.0*r))*(1.0-smoothstep(0.00055,0.0020,fwidth(r)));
	float band = 0.045*sin(611.0*r)+0.029*sin(1210.0*r)+0.054*fine;
	base = steel*mix(vec3(0.34,0.31,0.27),vec3(0.81+band),wipe);
	metal = mix(0.58,0.86,wipe);
	rough = mix(0.63,0.37+0.07*fine,wipe);
}
