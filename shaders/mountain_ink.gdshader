shader_type spatial;
render_mode diffuse_toon, specular_toon;

uniform vec3 top_color : source_color = vec3(0.15, 0.36, 0.31);
uniform vec3 mid_color : source_color = vec3(0.11, 0.24, 0.28);
uniform vec3 cliff_color : source_color = vec3(0.08, 0.13, 0.18);
uniform vec3 gold_edge_color : source_color = vec3(0.72, 0.60, 0.35);
uniform vec3 mist_color : source_color = vec3(0.55, 0.70, 0.69);
uniform float mist_bottom = -9.0;
uniform float mist_top = -1.5;
uniform float ink_scale = 0.08;

varying vec3 world_pos;
varying vec3 world_normal;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float n1 = noise2d(world_pos.xz * ink_scale + world_pos.y * 0.04);
	float n2 = noise2d(world_pos.xy * ink_scale * 2.1);
	float ink_grain = (n1 * 0.65 + n2 * 0.35);

	// Slope-based Qinglv (blue-green landscape painting) layering
	float up = clamp(world_normal.y, 0.0, 1.0);
	float grass_mask = smoothstep(0.42, 0.74, up + (ink_grain - 0.5) * 0.22);
	float ridge_mask = smoothstep(0.28, 0.52, up) * (1.0 - grass_mask);

	// Subtle horizontal sedimentary ink strokes on cliffs
	float strata = sin(world_pos.y * 1.4 + n1 * 4.0) * 0.5 + 0.5;
	vec3 rock = mix(cliff_color * 0.78, cliff_color * 1.15, strata * 0.6 + ink_grain * 0.4);

	vec3 base_col = mix(rock, mid_color, ridge_mask);
	base_col = mix(base_col, top_color * (0.85 + ink_grain * 0.35), grass_mask);

	// Subtle warm mineral gold wash near sunlit peaks (Wang Ximeng style)
	float peak_warmth = smoothstep(10.0, 28.0, world_pos.y) * grass_mask * 0.22;
	base_col = mix(base_col, gold_edge_color, peak_warmth);

	// Soft valley mist blend to dissolve ground seams
	float mist_factor = 1.0 - smoothstep(mist_bottom, mist_top, world_pos.y + (n1 - 0.5) * 2.2);
	ALBEDO = mix(base_col, mist_color, clamp(mist_factor * 0.92, 0.0, 0.95));

	// Subtle rim lighting for silhouette separation
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.5);
	EMISSION = mist_color * rim * 0.08;
	ROUGHNESS = 0.95;
	SPECULAR = 0.05;
}
