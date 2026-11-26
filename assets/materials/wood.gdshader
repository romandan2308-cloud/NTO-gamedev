shader_type spatial;
render_mode cull_disabled;

varying vec3 local_position;

void vertex() {
	local_position = VERTEX;
}

void fragment() {
	vec2 p = local_position.xz;
	float plank = floor((p.y + 0.51) / 0.142);
	float rand_plank = fract(sin((plank + 2.3) * 12.873) * 4375.23);
	float wave = sin(p.x * 9.5 + rand_plank * 6.0) * 0.006 + sin(p.x * 24.0) * 0.002;
	float grain_phase = (p.y + wave) * 340.0;
	float grain = sin(grain_phase) * clamp(1.0 - fwidth(grain_phase), 0.0, 1.0);
	float fibers = sin((p.y + wave) * 71.0 + sin(p.x * 15.0));
	float knots = sin((p.y + wave * 3.0) * 33.0 + p.x * 3.2);
	float tone = 0.54 + rand_plank * 0.16 + grain * 0.07 + fibers * 0.08 + knots * 0.058;
	vec3 wood = mix(vec3(0.16, 0.068, 0.028), vec3(0.50, 0.269, 0.118), tone);
	float outline = max(abs(p.x) - 0.606, abs(p.y) - 0.385);
	float channel = (1.0 - smoothstep(0.004, 0.013, abs(outline))) * step(0.026, local_position.y);
	float scratch = pow(abs(sin(p.x * 51.0 + p.y * 147.0)), 24.0) * smoothstep(0.45, 0.93, fibers);
	ALBEDO = wood * (1.0 - 0.51 * channel) + vec3(0.045, 0.034, 0.020) * scratch;
	ROUGHNESS = clamp(0.72 + fibers * 0.1 + channel * 0.12, 0.5, 0.95);
}
