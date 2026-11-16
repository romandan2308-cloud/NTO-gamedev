shader_type spatial;
render_mode unshaded;
float hash(float value) { return fract(sin(value * 127.1) * 43758.5453); }
void fragment() {
	vec2 uv = UV;
	vec3 color = mix(vec3(0.065,0.11,0.22), vec3(0.20,0.16,0.32), 1.0-uv.y);
	float column = floor(uv.x * 18.0);
	float height = 0.45 + hash(column)*0.40;
	if (uv.y > 1.0-height) {
		color = vec3(0.035,0.055,0.105);
		vec2 grid = fract(uv * vec2(90.0,28.0));
		float lit = step(0.65,hash(floor(uv.x*90.0)+floor(uv.y*28.0)*41.0));
		float window = step(0.22,grid.x)*step(grid.x,0.65)*step(0.2,grid.y)*step(grid.y,0.65)*lit;
		color += window * vec3(0.45,0.25,0.12);
	}
	float lane = floor(uv.x * 210.0);
	float rain = fract(uv.y * 7.0 - TIME * (0.3+hash(lane)*0.4) + hash(lane));
	float drop = step(0.93,rain)*step(0.82,fract(uv.x*210.0));
	color += drop * vec3(0.13,0.18,0.23);
	ALBEDO = color;
}
