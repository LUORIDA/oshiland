shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

// Lit 16-bit Wandering-Sword carved stone-inlay Taiji & 8-Bagua plaza mosaic.
// Receives real 3D directional sunlight + hero/pillar cast shadows, with subtle breathing antique-gold Bagua shimmer.
uniform sampler2D mosaic : source_color, filter_nearest_mipmap, repeat_disable;
uniform float gold_glow = 0.34;
uniform float pulse_speed = 1.35;

void fragment() {
	vec4 tex = texture(mosaic, UV, -0.35);
	if (tex.a < 0.5) {
		discard;
	}
	vec3 col = tex.rgb;
	// Detect carved antique-gold Bagua trigram & ring inlay pixels
	float is_gold = smoothstep(0.12, 0.26, col.r - col.b) * smoothstep(0.28, 0.50, col.g);
	float pulse = 0.78 + 0.22 * sin(TIME * pulse_speed);
	ALBEDO = col;
	EMISSION = col * is_gold * gold_glow * pulse;
	METALLIC = is_gold * 0.44;
	ROUGHNESS = mix(0.88, 0.42, is_gold);
	SPECULAR = mix(0.08, 0.28, is_gold);
}
