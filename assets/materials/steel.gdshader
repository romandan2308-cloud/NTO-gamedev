shader_type spatial;

uniform sampler2D wear_roughness : filter_linear_mipmap, repeat_enable;
varying vec3 local_position;

void vertex() {
	local_position = VERTEX;
}

void fragment() {
	vec3 p = local_position;
	float cross_grain = p.z + p.y;
	float phase = cross_grain * 468.0;
	float brush = sin(phase) * clamp(1.0 - fwidth(phase) * 0.48, 0.0, 1.0);
	float line = floor(cross_grain * 127.0);
	float offset = fract(sin(line * 29.31 + 6.84) * 43758.54);
	float scuffs = 1.0 - smoothstep(0.025, 0.15, abs(fract(cross_grain * 127.0) - 0.5));
	scuffs *= smoothstep(0.87, 0.99, sin(p.x * 5.3 + offset * 21.0)) * step(0.58, offset);
	float haze = sin(cross_grain * 15.0 + p.x * 3.0) * sin(p.x * 6.7 + p.z * 11.0);
	ALBEDO = vec3(0.44, 0.48, 0.51) + brush * 0.008 + scuffs * 0.024 + haze * 0.006;
	METALLIC = 0.67;
	float wear = texture(wear_roughness, UV * 3.0).r;
	ROUGHNESS = mix(0.31, 0.55, wear) + brush * 0.018 - scuffs * 0.07;
}
