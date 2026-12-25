shader_type canvas_item;

// 液态玻璃胶囊底板着色器：实时屏幕磨砂折射 + 曲面边缘微色散 + 顶部水光高光 + 底部焦散 + 双侧菲涅尔亮边 + 柔和底影
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec2 pill_size = vec2(180.0, 38.0);
uniform float shadow_pad = 8.0;
uniform float corner_radius = 19.0;
uniform float blur_radius = 3.4;
uniform float refraction_px = 8.5;
uniform vec4 glass_tint : source_color = vec4(0.94, 0.98, 1.0, 0.14);
uniform vec4 dark_scrim : source_color = vec4(0.05, 0.08, 0.11, 0.28);
uniform float anim_time = 0.0;

float sd_round_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + vec2(r);
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

vec3 sample_frosted(vec2 suv, vec2 px) {
	vec3 c = textureLod(screen_tex, suv, 1.7).rgb * 0.24;
	float r1 = blur_radius;
	float r2 = blur_radius * 0.56;
	c += textureLod(screen_tex, suv + vec2( r1, 0.0) * px, 1.8).rgb * 0.10;
	c += textureLod(screen_tex, suv + vec2(-r1, 0.0) * px, 1.8).rgb * 0.10;
	c += textureLod(screen_tex, suv + vec2(0.0,  r1) * px, 1.8).rgb * 0.10;
	c += textureLod(screen_tex, suv + vec2(0.0, -r1) * px, 1.8).rgb * 0.10;
	c += textureLod(screen_tex, suv + vec2( r2,  r2) * px, 1.5).rgb * 0.09;
	c += textureLod(screen_tex, suv + vec2(-r2,  r2) * px, 1.5).rgb * 0.09;
	c += textureLod(screen_tex, suv + vec2( r2, -r2) * px, 1.5).rgb * 0.09;
	c += textureLod(screen_tex, suv + vec2(-r2, -r2) * px, 1.5).rgb * 0.09;
	return c;
}

void fragment() {
	vec2 full_sz = pill_size + vec2(shadow_pad * 2.0);
	vec2 p = (UV - vec2(0.5)) * full_sz;
	vec2 half_b = pill_size * 0.5;
	float r = min(corner_radius, min(half_b.x, half_b.y));

	float d = sd_round_box(p, half_b, r);
	float d_shadow = sd_round_box(p - vec2(0.0, 2.5), half_b, r);

	float shadow_a = (1.0 - smoothstep(-1.0, shadow_pad, d_shadow)) * 0.30;
	vec4 out_col = vec4(0.02, 0.04, 0.06, shadow_a);

	float body_mask = 1.0 - smoothstep(-0.75, 0.75, d);
	if (body_mask > 0.001) {
		vec2 eps = vec2(1.0, 0.0);
		vec2 grad = vec2(
			sd_round_box(p + eps.xy, half_b, r) - sd_round_box(p - eps.xy, half_b, r),
			sd_round_box(p + eps.yx, half_b, r) - sd_round_box(p - eps.yx, half_b, r)
		);
		float glen = max(length(grad), 1e-4);
		vec2 n_edge = grad / glen;

		float bevel_w = min(14.0, min(half_b.x, half_b.y) * 0.76);
		float edge_t = 1.0 - smoothstep(0.0, bevel_w, -d);
		float curve = edge_t * edge_t;

		vec2 refr_uv = SCREEN_UV - n_edge * (refraction_px * curve) * SCREEN_PIXEL_SIZE;
		vec2 disp = n_edge * (1.55 * curve) * SCREEN_PIXEL_SIZE;
		vec3 bg_r = sample_frosted(refr_uv + disp, SCREEN_PIXEL_SIZE);
		vec3 bg_g = sample_frosted(refr_uv, SCREEN_PIXEL_SIZE);
		vec3 bg_b = sample_frosted(refr_uv - disp, SCREEN_PIXEL_SIZE);
		vec3 bg = vec3(bg_r.r, bg_g.g, bg_b.b);

		float luma = dot(bg, vec3(0.299, 0.587, 0.114));
		bg = clamp(mix(vec3(luma), bg, 1.18), vec3(0.0), vec3(1.0));
		// 亮石板/晴空背景自适应压暗少量通透墨底，确保白字始终清晰
		float adaptive_scrim = mix(dark_scrim.a * 0.85, min(dark_scrim.a + 0.16, 0.52), smoothstep(0.32, 0.78, luma));
		bg = mix(bg, dark_scrim.rgb, adaptive_scrim);
		bg = mix(bg, glass_tint.rgb, glass_tint.a);

		float ny = p.y / max(half_b.y, 1.0);
		float nx = p.x / max(half_b.x, 1.0);
		float top_gloss = smoothstep(0.16, -0.88, ny);
		float gloss_band = top_gloss * (1.0 - smoothstep(0.0, half_b.y * 0.92, -d - 2.0)) * 0.22;
		float sx = (nx - sin(anim_time * 0.7) * 0.45) * 1.8;
		float shimmer = exp(-sx * sx) * top_gloss * 0.08;

		// 液态玻璃底部内弧焦散微光
		float bottom_caustic = smoothstep(0.25, 0.92, ny) * curve * 0.15;

		// 双侧对角菲涅尔玻璃亮边（左上主光 + 右下反光）
		float rd = (d + 1.0) * 1.3;
		float rim_line = exp(-rd * rd);
		float top_left = clamp(dot(n_edge, normalize(vec2(-0.45, -0.89))) * 0.5 + 0.5, 0.0, 1.0);
		float bot_right = clamp(dot(n_edge, normalize(vec2(0.45, 0.89))), 0.0, 1.0);
		vec3 rim_col = mix(vec3(0.72, 0.93, 0.98), vec3(1.0, 0.99, 0.94), top_left);
		float rim_amt = rim_line * (mix(0.28, 0.82, top_left) + bot_right * bot_right * 0.26);

		vec3 glass_rgb = clamp(
			bg
			+ vec3(1.0, 0.99, 0.96) * (gloss_band + shimmer)
			+ vec3(0.78, 0.95, 1.0) * bottom_caustic
			+ rim_col * rim_amt,
			vec3(0.0),
			vec3(1.0)
		);
		out_col = mix(out_col, vec4(glass_rgb, 1.0), body_mask);
	}

	COLOR = out_col;
}
