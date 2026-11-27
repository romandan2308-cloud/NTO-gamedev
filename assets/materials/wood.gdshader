shader_type spatial;
render_mode cull_disabled;

uniform sampler2D beech : source_color, repeat_enable, filter_linear_mipmap;

varying vec3 local_position;

void vertex() {
	local_position = VERTEX;
}

void fragment() {
	vec2 p = local_position.xz;
	float plank = floor((p.y + 0.51) / 0.142);
	float offset = fract(sin(plank * 13.74) * 479.23);
	vec3 wood = texture(beech, p * vec2(0.84, 1.38) + vec2(offset, offset * 0.4)).rgb;
	float fibers = wood.r;
	float outline = max(abs(p.x) - 0.606, abs(p.y) - 0.385);
	float channel = (1.0 - smoothstep(0.004, 0.013, abs(outline))) * step(0.026, local_position.y);
	float scratch = pow(abs(sin(p.x * 51.0 + p.y * 147.0)), 24.0) * smoothstep(0.45, 0.93, fibers);
	ALBEDO = wood * (1.0 - 0.24 * channel) + vec3(0.045, 0.034, 0.020) * scratch;
	ROUGHNESS = clamp(0.72 + fibers * 0.1 + channel * 0.12, 0.5, 0.95);
}
