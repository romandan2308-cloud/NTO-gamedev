shader_type spatial;

uniform bool brickwork = false;
uniform vec2 block_size = vec2(0.46);
uniform float joint_width = 0.009;
uniform float corner_radius = 0.005;
uniform float bevel_width = 0.005;
uniform float relief_depth = 0.002;
uniform float face_roughness = 0.49;
uniform vec4 face_light : source_color = vec4(0.42, 0.45, 0.46, 1.0);
uniform vec4 face_dark : source_color = vec4(0.34, 0.38, 0.40, 1.0);
uniform vec4 grout_color : source_color = vec4(0.255, 0.265, 0.26, 1.0);

varying vec3 world_position;
varying vec3 world_normal;

float hash_cell(vec2 point) {
	vec3 p = fract(vec3(point.xyx) * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float value_noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 blend = fract(point);
	blend = blend * blend * (3.0 - 2.0 * blend);
	return mix(
		mix(hash_cell(cell), hash_cell(cell + vec2(1, 0)), blend.x),
		mix(hash_cell(cell + vec2(0, 1)), hash_cell(cell + vec2(1, 1)), blend.x), blend.y);
}

vec2 surface_position(vec3 point, vec3 facing) {
	if (abs(facing.y) > 0.5) {
		return point.xz;
	}
	return vec2(abs(facing.x) > 0.5 ? point.z : point.x, point.y);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec2 point = surface_position(world_position, world_normal);
	vec2 grid = point / block_size;
	if (brickwork) {
		grid.x += 0.5 * mod(floor(grid.y), 2.0);
	}
	vec2 cell = floor(grid);
	vec2 offset = (fract(grid) - vec2(0.5)) * block_size;
	vec2 edge = abs(offset) - (0.5 * block_size - vec2(0.5 * joint_width + corner_radius));
	float inside = corner_radius - (length(max(edge, vec2(0.0))) + min(max(edge.x, edge.y), 0.0));
	if (brickwork) {
		inside += (value_noise(point * 46.0) - 0.5) * 0.005;
	}
	vec2 footprint = fwidth(point);
	float aa = max(0.0005, max(footprint.x, footprint.y) * 0.65);
	float face = smoothstep(-aa, aa, inside);
	float bevel = smoothstep(0.0, bevel_width + aa, inside);

	float variation = hash_cell(cell + vec2(52, 19));
	float checker = mod(cell.x + cell.y, 2.0);
	float tint = brickwork ? variation : mix(0.58 * variation, 0.42 + 0.58 * variation, checker);
	float cloud = value_noise(point * vec2(13, 21)) - 0.5;
	float fine_detail = 1.0 - smoothstep(0.003, 0.014, aa);
	float grain = (value_noise(point * 116.0) - 0.5) * fine_detail;
	vec3 face_color = mix(face_dark.rgb, face_light.rgb, tint);
	float surface_variation = brickwork ? (cloud * 0.32 + grain * 0.16) : (cloud * 0.14 + grain * 0.075);
	face_color *= mix(0.83, 1.0, bevel) * (1.0 + surface_variation);
	ALBEDO = mix(grout_color.rgb * (1.0 + 0.12 * cloud + 0.20 * grain), face_color, face);
	ROUGHNESS = mix(0.94, face_roughness + 0.08 * cloud, face);

	// Perturb the lighting normal in view space using the height of the bevel and grout.
	float height = face * relief_depth * (0.26 + 0.74 * bevel + 0.08 * grain);
	vec3 perpendicular_x = cross(dFdy(VERTEX), NORMAL);
	vec3 perpendicular_y = cross(NORMAL, dFdx(VERTEX));
	float determinant = dot(dFdx(VERTEX), perpendicular_x);
	vec3 gradient = sign(determinant) * (dFdx(height) * perpendicular_x + dFdy(height) * perpendicular_y);
	NORMAL = normalize(max(abs(determinant), 0.00000001) * NORMAL - gradient);
}
