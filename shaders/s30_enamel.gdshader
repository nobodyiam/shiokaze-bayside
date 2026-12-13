shader_type spatial;
#include "res://shaders/sun_surface.gdshaderinc"
#include "res://shaders/paint_light.gdshaderinc"
uniform vec4 pigment : source_color;
uniform vec3 finish; // metallic, perceptual roughness and dielectric specular

void vertex() {
	sun_path_uv = cloud_coordinates((MODEL_MATRIX*vec4(VERTEX,1.0)).xyz,port_key_fraction.y>0.5);
}

void fragment() {
	ALBEDO = pigment.rgb;
	METALLIC = finish.x;
	SPECULAR = finish.z;
	cloud_surface_specular = finish.z;
	// Average the specular lobe over the panel normals inside this pixel.
	// The underside can be viewed almost edge-on in the wet-road mirror.
	vec3 n = normalize(NORMAL);
	EMISSION = paint_fill(mat3(INV_VIEW_MATRIX)*n,pigment.rgb);
	vec3 dx = dFdx(n), dy = dFdy(n);
	float variance = min(0.035,0.25*(dot(dx,dx)+dot(dy,dy)));
	float alpha = finish.y*finish.y;
	ROUGHNESS = sqrt(sqrt(alpha*alpha+variance));
}
