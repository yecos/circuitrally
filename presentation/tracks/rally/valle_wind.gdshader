shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
uniform float amplitude = 0.12;
uniform float cutoff = 115.0;
uniform bool fabric = false;

void vertex() {
	// UV.x encodes flexion. Roots, woody branches and cable stitches stay fixed.
	float weight = UV.x * (1.0 - smoothstep(cutoff*0.62,cutoff,distance(CAMERA_POSITION_WORLD,VERTEX)));
	vec2 along = vec2(0.82,0.57);
	float phase = dot(VERTEX.xz,along);
	float gust = sin(phase*0.31 - TIME*2.12) + 0.44*sin(phase*0.74 - TIME*3.76);
	float flutter = sin(phase*3.3 + VERTEX.y*1.5 - TIME*8.2);
	float bend = amplitude*weight*(0.38+0.44*gust+0.18*flutter);
	VERTEX.xz += along*bend;
	VERTEX.y += (fabric ? 1.0 : -1.0)*bend*bend;
}
void fragment() {
	vec3 linear_color = mix(COLOR.rgb/12.92,pow((COLOR.rgb+0.055)/1.055,vec3(2.4)),step(vec3(0.04045),COLOR.rgb));
	ALBEDO = linear_color;
	BACKLIGHT = linear_color*(fabric ? 0.48 : 0.28);
	ROUGHNESS = fabric ? 0.76 : 0.91;
}
