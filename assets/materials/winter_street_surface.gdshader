shader_type spatial;

uniform vec4 surface_color : source_color = vec4(0.69, 0.77, 0.84, 1.0);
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

void fragment() {
	vec2 ground = world_position.xz;
	float variation = value_noise(ground * 0.66) * 0.11 + grain(floor(ground * 62.0)) * 0.085;
	vec3 base = surface_color.rgb * (0.91 + variation);
	ROUGHNESS = 0.92;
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
