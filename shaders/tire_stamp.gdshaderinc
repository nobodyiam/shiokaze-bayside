// RG carry a height sample and the high integral byte; B is the low byte.
// The mean in A supplies the constant term across the angular seam.
float shutter_stamp(sampler2D atlas, vec2 uv, vec2 dx, vec2 dy, float turns) {
	vec4 mold = textureGrad(atlas,uv,dx,dy);
	if (turns<0.0007) { return mold.r; }
	vec2 half_shutter = vec2(0.5*turns,0.0);
	vec2 hi = textureGrad(atlas,uv+half_shutter,dx,dy).gb;
	vec2 lo = textureGrad(atlas,uv-half_shutter,dx,dy).gb;
	float area = dot(hi-lo,vec2(65280.0,255.0)/65535.0)*0.25;
	return clamp((mold.a*255.0-1.0)/254.0+area/turns,0.0,1.0);
}
