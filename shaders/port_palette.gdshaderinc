// Display-referred swatches enter the scene in the renderer's working space.
// Normals, packed range, transmission and already-linear light bypass this.
vec3 port_swatch(vec3 rgb) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return rgb;
#else
	return mix(rgb/12.92,pow((rgb+0.055)/1.055,vec3(2.4)),step(vec3(0.04045),rgb));
#endif
}
