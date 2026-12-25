shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert, specular_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform sampler2D water_ripples : source_color, filter_nearest, repeat_enable;

// Crisp clear cool jade-turquoise mountain stream matched 1:1 to ref_crop_bridge.png (ZERO yellow swamp haze!)
uniform vec3 shallow_col : source_color = vec3(0.24, 0.52, 0.51);
uniform vec3 deep_col    : source_color = vec3(0.09, 0.25, 0.29);
uniform vec3 foam_col    : source_color = vec3(0.94, 0.97, 0.96);
uniform vec2 wheel_center = vec2(16.65, 48.65);
uniform float wheel_foam_active = 1.0;
global uniform float weather_rain;
global uniform float weather_snow;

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
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * 1.10;
	VERTEX.y += sin(wp.x * 1.35 + t) * cos(wp.z * 1.65 - t * 0.6) * 0.008;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 px = floor(world_pos.xz * 28.0) / 28.0;

	float raw_depth = texture(depth_tex, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw_depth);
	vec4 view_bg = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view_bg.xyz /= max(view_bg.w, 1e-5);
	vec3 world_bg = (INV_VIEW_MATRIX * vec4(view_bg.xyz, 1.0)).xyz;
	float water_depth = max(0.0, world_pos.y - world_bg.y);
	float view_gap = max(0.0, (-view_bg.z) - (-VERTEX.z));
	float eff_depth = mix(water_depth, view_gap * 0.38, 0.16);

	float t = TIME * 0.065;
	vec3 rip_a = texture(water_ripples, world_pos.xz / 5.2 + vec2(-t * 1.10,  t * 0.18)).rgb;
	vec3 rip_b = texture(water_ripples, world_pos.xz / 3.6 + vec2(-t * 0.65, -t * 0.24) + vec2(0.37, 0.61)).rgb;
	vec3 rip_tex = mix(rip_a, rip_b, 0.45);
	float rip_lum = dot(rip_tex, vec3(0.299, 0.587, 0.114));

	vec2 refr_off = vec2(rip_a.g - 0.5, rip_b.b - 0.5) * 0.005 * clamp(eff_depth * 2.2, 0.0, 1.0);
	vec3 bg_col = texture(screen_tex, SCREEN_UV + refr_off).rgb;

	float depth_t = clamp(eff_depth / 0.96, 0.0, 1.0);
	vec3 water_tint = mix(shallow_col, deep_col, smoothstep(0.0, 1.0, depth_t));
	water_tint = mix(water_tint, rip_tex * mix(vec3(0.88, 1.02, 1.00), vec3(0.38, 0.73, 0.68), depth_t), 0.54);

	float bank_shade = (1.0 - smoothstep(0.08, 0.54, eff_depth)) * smoothstep(0.02, 0.14, eff_depth);
	water_tint = mix(water_tint, vec3(0.08, 0.20, 0.20), bank_shade * 0.40);

	float opacity = clamp(0.31 + depth_t * 0.45, 0.0, 0.82);
	vec3 bed_tinted = bg_col * mix(vec3(0.72, 0.90, 0.89), vec3(0.26, 0.48, 0.52), depth_t);
	float current = vnoise(px * vec2(.46,1.08) - vec2(TIME * .13,0.));
	vec3 col = mix(bed_tinted, water_tint, opacity) * (.47 + current * .61);
	col += vec3(.003,.016,.009) * smoothstep(.36,.77,current);

	// Delicate sparse sunlit water surface sparkle dashes (matches ref_crop_bridge.png!)
	float caustic = smoothstep(0.52, 0.74, rip_lum);
	float dash = vnoise(vec2(px.x * 1.2 - TIME * 0.30, px.y * 6.5)) * vnoise(vec2(px.x * 3.8 + 2.1, px.y * 10.5));
	float glint = step(0.58, dash) * smoothstep(0.14, 0.44, eff_depth) * 0.34;
	col = mix(col, vec3(0.53, 0.78, 0.78), caustic * 0.22 * smoothstep(0.06, 0.32, eff_depth));
	col = mix(col, vec3(0.86, 0.94, 0.93), glint);

	// Delicate broken shoreline foam wisps hugging cliff toes, emergent rocks, pier pilings & boat!
	float fb = vnoise(px * 6.8 + vec2(-TIME * 0.28, TIME * 0.16));
	float fb2 = vnoise(px * 13.0 + vec2(TIME * 0.22, -TIME * 0.18));
	float shore_band = 1.0 - smoothstep(0.015, 0.095 + (fb - 0.5) * 0.06, eff_depth);
	float foam = step(0.56, shore_band * 0.88 + fb * 0.28 + fb2 * 0.18) * smoothstep(0.0, 0.012, eff_depth) * 0.56;

	// Crisp fine churning spray + delicate concentric ripple arcs around waterwheel & east weir drop!
	if (wheel_foam_active > 0.5) {
		vec2 dw = px - wheel_center;
		// Align the wash with the wheel's axle and paddle span.
		vec2 axis = vec2(.913545,-.406737);
		float rw = length(dw);
		float rs = length(vec2(dot(dw,axis)*.58, dot(dw,vec2(-axis.y,axis.x))*1.28));
		float churn_a = vnoise(px * 4.5 + vec2(TIME * 1.6, -TIME * 1.4));
		float churn_b = vnoise(px * 12.5 + vec2(-TIME * 2.5, TIME * 2.1));
		float froth_soft = (1.0 - smoothstep(.28, 1.54, rs + (churn_a - .5) * .68)) * (.36 + .64 * churn_b);
		float spray_peaks = step(0.63, froth_soft + churn_b * 0.30) * 0.82;

		// Fine delicate concentric whitewater ripple rings radiating west & south from waterwheel!
		float ring_wave = sin(rw * 5.2 - TIME * 4.2) * 0.5 + 0.5;
		float rings = smoothstep(0.84, 0.96, ring_wave) * smoothstep(4.1, 1.5, rw) * smoothstep(0.95, 1.70, rw) * smoothstep(0.28, 0.72, churn_a) * 0.32;

		col = mix(col, vec3(0.76, 0.89, 0.88), froth_soft * 0.54);
		foam = clamp(max(foam, max(spray_peaks, rings)), 0.0, 1.0);
	}

	// Raindrop pixel ripple rings & seasonal water tinting!
	if (weather_rain > 0.001) {
		col *= mix(1.0, 0.82, weather_rain);
		col = mix(col, col * vec3(0.90, 0.98, 1.08), weather_rain * 0.45);
		// Two staggered pixel-quantized rain-ring grids across the stream surface
		float rain_rings = 0.0;
		for (int layer_i = 0; layer_i < 2; layer_i++) {
			float f_idx = float(layer_i);
			vec2 cell_id = floor(px * (1.25 + f_idx * 0.45) + vec2(f_idx * 7.3, f_idx * 13.1));
			vec2 cell_uv = fract(px * (1.25 + f_idx * 0.45) + vec2(f_idx * 7.3, f_idx * 13.1));
			float seed = hash21(cell_id + vec2(f_idx * 19.7, 3.1));
			float cycle = fract(TIME * (1.15 + seed * 0.55) + seed * 6.28);
			vec2 drop_pos = vec2(0.22 + 0.56 * hash21(cell_id + vec2(1.7, 9.2)), 0.22 + 0.56 * hash21(cell_id + vec2(5.3, 2.8)));
			float dist_r = length(cell_uv - drop_pos);
			float target_r = cycle * 0.42;
			float fade = (1.0 - cycle) * smoothstep(0.0, 0.08, cycle);
			float ring_hit = step(abs(dist_r - target_r), 0.022) * step(0.58, seed);
			rain_rings = max(rain_rings, ring_hit * fade);
		}
		foam = clamp(max(foam, rain_rings * weather_rain * 0.28 * smoothstep(0.04, 0.18, eff_depth)), 0.0, 1.0);
	}
	if (weather_snow > 0.001) {
		col = mix(col, col * vec3(0.88, 0.96, 1.06) + vec3(0.03, 0.06, 0.08), weather_snow * 0.42);
	}

	col = mix(col, foam_col, foam);
	float edge_alpha = smoothstep(0.0, 0.018, eff_depth);
	ALBEDO = col;
	ALPHA = max(edge_alpha, foam * 0.88);
	ROUGHNESS = 0.86;
}
