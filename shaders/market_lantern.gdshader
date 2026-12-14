shader_type spatial;
render_mode unshaded, cull_back;

// Paper shades with a warm core, shadowed end rings and split bamboo ribs.
void fragment() {
	float height = sin(UV.y * PI);
	float ribs = smoothstep(0.82, 1.0, cos(UV.x * TAU * 12.0));
	float folds = 0.93 + 0.07 * cos(UV.y * TAU * 9.0);
	vec3 paper = mix(vec3(0.55, 0.124, 0.035), vec3(2.55, 1.12, 0.33), height * height);
	ALBEDO = paper * folds * (1.0 - ribs * 0.26);
}
