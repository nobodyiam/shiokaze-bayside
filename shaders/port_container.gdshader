shader_type spatial;

uniform sampler2D enamel : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D pressing : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
varying flat float paint_row;
varying flat float roof;
varying flat float sheltered;
varying flat float covered;
varying flat float fading;
varying float panel_height;

#include "res://shaders/sun_surface.gdshaderinc"
void vertex() {
	sun_path_uv = cloud_coordinates((MODEL_MATRIX*vec4(VERTEX,1.0)).xyz,port_key_fraction.y>0.5);
	paint_row = floor(INSTANCE_CUSTOM.r * 8.0);
	roof = abs(NORMAL.y);
	panel_height = VERTEX.y / 2.896 + 0.5;
	int shade = int(round(INSTANCE_CUSTOM.g * 31.0));
	int face = abs(NORMAL.x) > 0.5 ? (NORMAL.x > 0.0 ? 1 : 2) : (NORMAL.z > 0.0 ? 4 : 8);
	sheltered = float((shade & face) != 0) * (1.0-roof);
	covered = float((shade & 16) != 0);
	fading = INSTANCE_CUSTOM.b;
}

void fragment() {
	vec2 uv = UV + vec2(0.0, paint_row / 8.0);
	ALBEDO = texture(enamel, uv).rgb * mix(0.90, 1.03, fading);
	float lip = 1.0 - smoothstep(0.0, 0.11, 1.0 - panel_height);
	AO = 1.0 - 0.58*sheltered - (1.0-sheltered)*covered*lip*0.35;
	AO_LIGHT_AFFECT = 0.24;
	NORMAL_MAP = texture(pressing, uv).rgb;
	NORMAL_MAP_DEPTH = mix(0.59, 0.36, roof);
	ROUGHNESS = mix(0.71, 0.60, roof);
	METALLIC = 0.12;
	cloud_surface_specular = 0.5;
}
