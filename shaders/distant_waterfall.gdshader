shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

// Soft animated cascading waterfall mist ribbon plunging from floating cloud islets into the cloud sea!
uniform vec3 water_color : source_color = vec3(0.88, 0.94, 0.98);
uniform float fall_speed = 1.6;
uniform float opacity = 0.62;

varying vec2 v_uv;

void vertex() {
	v_uv = UV;
}

void fragment() {
	// Vertical flowing mist streaks + soft edge & bottom cloud-dissolve fade
	float edge_x = sin(clamp(v_uv.x, 0.0, 1.0) * 3.14159);
	float top_fade = smoothstep(0.0, 0.14, v_uv.y);
	float bot_fade = 1.0 - smoothstep(0.58, 1.0, v_uv.y);
	float streak = 0.62 + 0.38 * sin(v_uv.x * 18.0 + sin(v_uv.y * 8.0 - TIME * fall_speed * 2.5))
	             * (0.72 + 0.28 * sin(v_uv.y * 22.0 - TIME * fall_speed * 6.0));
	ALBEDO = water_color;
	ALPHA = clamp(edge_x * top_fade * bot_fade * streak * opacity, 0.0, 0.85);
}
