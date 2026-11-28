shader_type spatial;

uniform vec4 surface_color : source_color = vec4(0.69, 0.77, 0.84, 1.0);
uniform bool snowy_walkway = false;
uniform bool plowed_road = false;
uniform float road_center = -10.384;
uniform float road_half_width = 4.315;
varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float grain(vec2 point) {
	return fract(sin(dot(point, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 fraction = smoothstep(vec2(0.0), vec2(1.0), fract(point));
	return mix(
		mix(grain(cell), grain(cell + vec2(1.0, 0.0)), fraction.x),
		mix(grain(cell + vec2(0.0, 1.0)), grain(cell + vec2(1.0)), fraction.x),
		fraction.y
	);
}

// Alternating boot prints leading from the kiosk to the shelter.
float boot_print(vec2 ground) {
	float step_index = floor((ground.x + 9.0) / 0.58);
	float side = mod(step_index, 2.0) * 2.0 - 1.0;
	float path_z = -5.56 + sin(ground.x * 0.52) * 0.13;
	vec2 p = vec2(mod(ground.x + 9.0, 0.58) - 0.29, ground.y - path_z - side * 0.09);
	p.y += p.x * side * 0.17;
	float toe = length((p - vec2(0.05, 0.0)) / vec2(0.109, 0.052));
	float heel = length((p + vec2(0.089, 0.0)) / vec2(0.052, 0.045));
	float print_shape = 1.0 - smoothstep(0.78, 1.15, min(toe, heel));
	float extent = smoothstep(-8.0, -5.0, ground.x) * (1.0 - smoothstep(5.5, 6.8, ground.x));
	return print_shape * extent;
}

void fragment() {
	vec2 ground = world_position.xz;
	float variation = value_noise(ground * 0.66) * 0.11 + grain(floor(ground * 62.0)) * 0.085;
	vec3 base = surface_color.rgb * (0.91 + variation);
	ROUGHNESS = 0.92;
	if (snowy_walkway) {
		float coverage = smoothstep(0.24, 0.79, value_noise(ground * vec2(0.92, 2.7)));
		float prints = boot_print(ground);
		base = mix(base, vec3(0.63, 0.72, 0.78), coverage * (0.85 - 0.57 * prints));
		base *= 1.0 - 0.22 * prints;
	}
	if (plowed_road) {
		float edge = road_half_width - abs(ground.y - road_center);
		float snow = 1.0 - smoothstep(0.10, 0.45, edge + variation * 0.7);
		float tracks = smoothstep(0.61, 0.94, abs(sin((ground.y + 0.3) * 2.58)));
		base *= 1.0 - tracks * (0.12 + 0.4 * variation);
		base = mix(base, vec3(0.32, 0.39, 0.48), snow * 0.78);
		ROUGHNESS = mix(0.78 - tracks * 0.26, 0.94, snow);
	}
	ALBEDO = base;
}
