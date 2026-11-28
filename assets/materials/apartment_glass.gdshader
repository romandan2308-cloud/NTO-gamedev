shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;

uniform float night = 1.0;
varying vec4 room;

void vertex() {
	room = INSTANCE_CUSTOM;
}

void fragment() {
	float across = UV.x * mix(1.0, 3.0, room.g);
	float pane = smoothstep(0.025, 0.12, fract(across)) * (1.0 - smoothstep(0.88, 0.975, fract(across)));
	float curtains = 0.70 + 0.30 * smoothstep(0.06, 0.55, fract(across + room.b)) * (0.4 + 0.6 * UV.y);
	float frame = smoothstep(0.015, 0.07, UV.y) * (1.0 - smoothstep(0.93, 0.99, UV.y));
	ALBEDO = mix(vec3(1.0, 0.47, 0.17), vec3(1.0, 0.85, 0.63), room.r);
	ALPHA = night * frame * pane * curtains * (0.48 + 0.45 * room.b);
}
