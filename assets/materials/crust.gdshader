shader_type spatial;
uniform vec4 base_color : source_color = vec4(0.70,0.55,0.32,1.0);
uniform float heat = 0.0;
uniform float overheat = 0.0;
varying vec3 local_position;
void vertex() { local_position = VERTEX; }
void fragment() {
	float marks = smoothstep(0.35,0.65,sin(local_position.y*56.0));
	float flecks = sin(local_position.x*97.0)*sin(local_position.y*83.0)*0.035;
	vec3 browned = mix(base_color.rgb, vec3(0.36,0.16,0.045), clamp(heat*0.7+marks*heat*0.5,0.0,1.0));
	ALBEDO = mix(browned + flecks, vec3(0.025,0.018,0.012), clamp(overheat,0.0,1.0));
	ROUGHNESS = 0.88;
}
