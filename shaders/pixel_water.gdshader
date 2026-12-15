shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert, specular_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;

// Rich translucent 《逸剑风云决》 emerald-jade mountain stream palette matching south_suburb_concept.png!
uniform vec3 shallow_col : source_color = vec3(0.24, 0.56, 0.53);
uniform vec3 deep_col    : source_color = vec3(0.09, 0.31, 0.36);
uniform vec3 foam_col    : source_color = vec3(0.90, 0.96, 0.95);
uniform vec2 wheel_center = vec2(16.15, 53.35);
uniform float pixel_density = 22.0;

varying vec3 world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * 1.35;
	VERTEX.y += sin(wp.x * 1.45 + t) * cos(wp.z * 1.85 - t * 0.65) * 0.015;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Crisp 16-bit pixel-quantized world coordinates (22 px/m matches town paving & foliage!)
	vec2 px = floor(world_pos.xz * pixel_density) / pixel_density;

	// Reconstruct exact vertical water depth beneath this pixel from depth buffer
	float raw_depth = texture(depth_tex, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw_depth);
	vec4 view_bg = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view_bg.xyz /= max(view_bg.w, 1e-5);
	vec3 world_bg = (INV_VIEW_MATRIX * vec4(view_bg.xyz, 1.0)).xyz;
	float water_depth = max(0.0, world_pos.y - world_bg.y);
	float view_gap = max(0.0, (-view_bg.z) - (-VERTEX.z));
	float eff_depth = mix(water_depth, view_gap * 0.50, 0.30);

	// Delicate horizontal 16-bit sunlit current dashes (ZERO coarse camouflage blobs!)
	float flow_t = TIME * 0.48;
	float n1 = vnoise(vec2(px.x * 0.85 + flow_t * 0.85, px.y * 3.8));
	float n2 = vnoise(vec2(px.x * 1.45 - flow_t * 0.35, px.y * 5.6) + 7.3);
	float streak = vnoise(vec2(px.x * 0.55 + flow_t * 1.10, px.y * 6.8));
	float fine_dash = step(0.81, streak * 0.65 + n2 * 0.42);
	float mid_glint = smoothstep(0.62, 0.88, n1 * 0.6 + n2 * 0.4) * 0.14;

	// Subtle quantized underwater riverbed refraction so mossy pebbles glow beneath the jade stream!
	vec2 refr_uv = SCREEN_UV + vec2((n1 - 0.5), (n2 - 0.5)) * 0.0032 * clamp(eff_depth * 2.2, 0.0, 1.0);
	vec3 bg_col = texture(screen_tex, refr_uv).rgb;

	// Quantized emerald-jade depth gradient
	float depth_t = clamp(eff_depth / 0.95, 0.0, 1.0);
	float depth_step = floor(depth_t * 6.0) / 6.0;
	vec3 water_tint = mix(shallow_col, deep_col, depth_step);

	// Keep shallow & mid water delightfully translucent so sunlit river pebbles read naturally
	float opacity = clamp(0.24 + depth_t * 0.50, 0.0, 0.76);
	vec3 col = mix(bg_col * mix(vec3(0.92, 1.05, 1.02), vec3(0.54, 0.82, 0.84), depth_t), water_tint, opacity);

	// Delicate sunlit 16-bit horizontal current glints
	col = mix(col, vec3(0.62, 0.86, 0.85), (fine_dash * 0.22 + mid_glint) * smoothstep(0.08, 0.32, eff_depth));

	// Tight crisp pixelated shoreline & boulder/piling white water foam
	float shore_wobble = (n1 - 0.5) * 0.09 + sin(TIME * 2.1 + px.x * 3.2) * 0.022;
	float shore_foam = 1.0 - smoothstep(0.015, 0.13 + shore_wobble, eff_depth);
	float inner_foam = smoothstep(0.13, 0.18, eff_depth) * (1.0 - smoothstep(0.20, 0.27, eff_depth)) * step(0.62, n2);
	float foam = clamp(shore_foam * 0.86 + inner_foam * 0.42, 0.0, 1.0);

	// Lively Waterwheel churning white-water froth + expanding concentric pixel ripple rings!
	vec2 dw = px - wheel_center;
	float rw = length(vec2(dw.x * 0.80, dw.y * 1.12));
	float splash_core = 1.0 - smoothstep(0.85, 2.55 + n2 * 0.70, rw);
	float ring_phase = fract(rw * 0.62 - TIME * 0.78);
	float rings = smoothstep(0.76, 0.90, ring_phase) * (1.0 - smoothstep(1.2, 5.6, rw)) * step(0.28, n1 + 0.18);
	float trail_x = smoothstep(1.8, -0.4, dw.x) * smoothstep(-5.2, -0.4, dw.x);
	float trail_z = 1.0 - smoothstep(0.45, 2.4, abs(dw.y - 0.60));
	float wheel_trail = trail_x * trail_z * step(0.46, n1 * 0.72 + n2 * 0.48) * 0.72;
	foam = clamp(max(foam, max(splash_core * 0.96, max(rings * 0.76, wheel_trail))), 0.0, 1.0);

	col = mix(col, foam_col, foam);
	float edge_alpha = smoothstep(0.0, 0.04, eff_depth);
	ALBEDO = col;
	ALPHA = max(edge_alpha, foam * 0.86);
	ROUGHNESS = 0.88;
}
