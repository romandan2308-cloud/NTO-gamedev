shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, shadows_disabled;

uniform float remaining : hint_range(0.0, 1.0) = 1.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 edge = abs(UV - vec2(0.5)) - vec2(0.445, 0.29);
	float inside = length(max(edge * vec2(5.0, 1.0), vec2(0.0)));
	float fill = step(UV.x, 0.027 + remaining * 0.946) * step(0.027, UV.x) * step(0.19, UV.y) * step(UV.y, 0.81);
	vec3 color = mix(vec3(0.91, 0.38, 0.23), vec3(0.68, 0.86, 0.37), smoothstep(0.20, 0.56, remaining));
	ALBEDO = mix(vec3(0.10, 0.12, 0.14), color, fill);
	ALPHA = 1.0 - smoothstep(0.17, 0.22, inside);
}
