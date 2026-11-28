shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
uniform float night = 1.0;
uniform float lamp_spacing = 0.7;
varying vec2 ground;

void vertex() {
	ground = VERTEX.xz;
}

void fragment() {
	// Two overlapping low beams, stretching from the tyres towards the vanishing point.
	float distance_ahead = ground.y + 4.5;
	float width = 0.23 + 0.22 * distance_ahead;
	float axis = abs(abs(ground.x) - lamp_spacing);
	float spread = exp(-2.2 * axis * axis / (width * width));
	float falloff = smoothstep(0.04, 1.1, distance_ahead) * (1.0 - smoothstep(1.25, 8.95, distance_ahead));
	ALBEDO = vec3(1.0, 0.87, 0.61);
	ALPHA = night * spread * falloff * 0.22;
}
