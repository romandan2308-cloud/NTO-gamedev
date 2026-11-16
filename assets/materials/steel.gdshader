shader_type spatial;
varying vec3 local_position;
void vertex() { local_position = VERTEX; }
void fragment() {
	float phase = local_position.z * 1300.0 + sin(local_position.x * 50.0);
	float brush = sin(phase) * clamp(1.0-fwidth(phase),0.0,1.0);
	ALBEDO = vec3(0.48,0.54,0.56) + brush * 0.015;
	METALLIC = 0.65;
	ROUGHNESS = 0.38 + brush * 0.02;
}
