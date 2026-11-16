shader_type spatial;
render_mode cull_disabled;
varying vec3 local_position;
void vertex() { local_position = VERTEX; }
void fragment() {
	float grain = sin(local_position.z * 170.0 + sin(local_position.x * 6.0) * 2.0);
	float bands = sin(local_position.z * 23.0 + local_position.x * 0.7);
	ALBEDO = mix(vec3(0.16,0.07,0.025), vec3(0.38,0.20,0.075), 0.55 + grain*0.06 + bands*0.13);
	ROUGHNESS = 0.83;
}
