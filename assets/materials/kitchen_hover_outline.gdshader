shader_type canvas_item;
render_mode unshaded;

uniform sampler2D silhouette : filter_linear, repeat_disable;
uniform vec4 outline_color : source_color = vec4(1.0, 0.68, 0.12, 1.0);
const float WIDTH_PIXELS = 3.0;
const int DIRECTIONS = 12;

void fragment() {
	vec2 pixel = 1.0 / vec2(textureSize(silhouette, 0));
	float inside = texture(silhouette, UV).a;
	float nearby = inside;
	if (inside < 0.99) {
		for (int i = 0; i < DIRECTIONS; i++) {
			float angle = float(i) * TAU / float(DIRECTIONS);
			vec2 offset = vec2(cos(angle), sin(angle)) * pixel * WIDTH_PIXELS;
			nearby = max(nearby, texture(silhouette, UV + offset).a);
		}
	}
	COLOR = vec4(outline_color.rgb, outline_color.a * max(nearby - inside, 0.0));
}
