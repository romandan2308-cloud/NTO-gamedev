shader_type spatial;

uniform sampler2D flatbread : source_color, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec2 half_size = vec2(0.62, 0.37);
uniform mat4 panel_to_sheet;
uniform vec2 bend = vec2(0.0);

void vertex() {
	float strength = length(bend);
	if (strength > 0.001) {
		vec3 point = (panel_to_sheet * vec4(VERTEX, 1.0)).xyz;
		vec2 direction = bend / strength;
		vec2 gradient = direction / (half_size * (abs(direction.x) + abs(direction.y)));
		float edge = max(dot(point.xz, gradient), 0.0);
		float height = 0.23 * strength * edge * edge * edge;
		mat3 sheet_to_panel = transpose(mat3(panel_to_sheet));
		VERTEX += sheet_to_panel * vec3(0.0, height, 0.0);
		vec3 normal = mat3(panel_to_sheet) * NORMAL;
		vec2 slope = 0.69 * strength * edge * edge * gradient;
		normal.xz -= slope * normal.y;
		NORMAL = normalize(sheet_to_panel * normal);
	}
}

void fragment() {
	ALBEDO = texture(flatbread, UV).rgb * tint.rgb;
	ROUGHNESS = 1.0;
}
