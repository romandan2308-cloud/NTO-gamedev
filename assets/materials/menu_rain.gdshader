shader_type canvas_item;
render_mode unshaded;

uniform sampler2D artwork : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 framing = vec2(1.0);
uniform vec2 parallax = vec2(0.0);
uniform float animation_time = 0.0;

float random_value(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

float rain(vec2 view, float columns, float speed, float width, float length) {
	vec2 stretched = vec2((view.x + view.y * 0.075) * columns, view.y * 5.0);
	float column = floor(stretched.x);
	vec2 column_id = vec2(column, columns);
	stretched.y -= animation_time * speed * mix(0.72, 1.35, random_value(column_id));
	stretched.y += random_value(column_id + 41.0);
	vec2 cell = floor(stretched);
	vec2 local = fract(stretched);
	float seed = random_value(cell);
	float lane = mix(0.13, 0.87, random_value(cell + 17.0));
	float tip = mix(0.18, 0.82, random_value(cell + 53.0));
	float core = 1.0 - smoothstep(width * 0.3, width, abs(local.x - lane));
	float tail = smoothstep(tip - length, tip, local.y) * (1.0 - smoothstep(tip, tip + 0.03, local.y));
	return core * tail * smoothstep(0.48, 0.91, seed);
}

void fragment() {
	vec2 position = (UV - 0.5) * framing * 0.96 + 0.5;
	// Depth follows the awning, the customer and the wet pavement in the illustration.
	float left_edge = mix(0.49, 0.43, smoothstep(0.18, 0.30, position.y));
	left_edge = mix(left_edge, 0.49, smoothstep(0.35, 0.47, position.y));
	float roof = 0.20 - (position.x - 0.49) * 0.39;
	float kiosk = smoothstep(left_edge - 0.035, left_edge + 0.035, position.x)
		* smoothstep(roof - 0.025, roof + 0.035, position.y);
	float pavement = smoothstep(0.68, 1.0, position.y);
	vec2 sample_uv = position + parallax * mix(0.0027, 0.013, max(kiosk, pavement * 0.64));
	vec3 color = texture(artwork, sample_uv).rgb;

	vec2 rain_view = UV * framing;
	float far_rain = rain(rain_view + parallax * 0.003, 180.0, 2.2, 0.15, 0.16);
	float near_rain = rain(rain_view + parallax * 0.014, 96.0, 4.4, 0.12, 0.29);
	color += far_rain * vec3(0.050, 0.087, 0.105);
	color += near_rain * mix(vec3(0.13, 0.21, 0.27), vec3(0.30, 0.22, 0.13), kiosk * 0.70);
	float shade = 1.0 - smoothstep(0.03, 0.55, UV.x);
	color *= 1.0 - shade * 0.29;
	COLOR = vec4(color, 1.0);
}
