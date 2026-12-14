shader_type spatial;
render_mode blend_add, cull_disabled, unshaded, depth_draw_never;

uniform vec3 rune_color : source_color = vec3(1.0, 0.78, 0.36);
uniform float emission_strength = 1.45;
uniform float pulse_speed = 1.2;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = atan(p.y, p.x);

	// 1. Authentic Taiji (Yin-Yang) core medallion (r < 0.36)
	float taiji_r = 0.34;
	float taiji_ring = smoothstep(0.022, 0.0, abs(r - taiji_r));
	float in_taiji = step(r, taiji_r);
	// S-curve dividing Yin & Yang
	float d_top = length(p - vec2(0.0, taiji_r * 0.5));
	float d_bot = length(p - vec2(0.0, -taiji_r * 0.5));
	float yang = step(0.0, p.x);
	yang = mix(yang, 1.0, step(d_top, taiji_r * 0.5));
	yang = mix(yang, 0.0, step(d_bot, taiji_r * 0.5));
	// Yin-Yang eyes
	float eye_top = smoothstep(0.055, 0.035, d_top);
	float eye_bot = smoothstep(0.055, 0.035, d_bot);
	yang = clamp(yang - eye_top + eye_bot, 0.0, 1.0);
	float taiji_fill = in_taiji * yang * 0.52 + in_taiji * eye_top * 0.15;

	// 2. Concentric carved stone rings
	float ring_mid = smoothstep(0.018, 0.0, abs(r - 0.50));
	float ring_out1 = smoothstep(0.018, 0.0, abs(r - 0.86));
	float ring_out2 = smoothstep(0.015, 0.0, abs(r - 0.94));

	// 3. Eight Bagua Trigrams (八卦 8 sectors x 3 stacked bars each between r=0.56..0.80)
	float sector = floor(mod(a + PI + PI / 8.0, TAU) / (TAU / 8.0));
	float local_a = mod(a + PI + PI / 8.0, TAU / 8.0) - (TAU / 16.0);
	float ang_mask = step(abs(local_a), 0.24);
	// Three concentric trigram bars
	float bar1 = smoothstep(0.022, 0.012, abs(r - 0.60));
	float bar2 = smoothstep(0.022, 0.012, abs(r - 0.69));
	float bar3 = smoothstep(0.022, 0.012, abs(r - 0.78));
	// Break selected bars (Yin broken lines) per Bagua sector index
	float sec_i = mod(sector, 8.0);
	float gap = 1.0 - step(abs(local_a), 0.045);
	float b1 = bar1 * mix(1.0, gap, step(0.5, mod(sec_i, 2.0)));
	float b2 = bar2 * mix(1.0, gap, step(0.5, mod(floor(sec_i / 2.0), 2.0)));
	float b3 = bar3 * mix(1.0, gap, step(0.5, mod(floor(sec_i / 4.0), 2.0)));
	float trigrams = (b1 + b2 + b3) * ang_mask * 0.92;

	// 8 subtle radial stone sector divider lines
	float oct_div = smoothstep(0.012, 0.0, abs(abs(local_a) - TAU / 16.0)) * step(0.50, r) * step(r, 0.86) * 0.45;

	float pattern = clamp(taiji_fill + taiji_ring + ring_mid + ring_out1 + ring_out2 + trigrams + oct_div, 0.0, 1.0);
	float pulse = 0.88 + 0.12 * sin(TIME * pulse_speed);
	float outer_fade = 1.0 - smoothstep(0.95, 1.0, r);

	ALBEDO = rune_color * emission_strength * pulse;
	ALPHA = pattern * outer_fade * 0.78;
}
