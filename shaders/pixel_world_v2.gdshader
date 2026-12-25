shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

// 《欧世兰德传奇 2.0》 Unified 16-Bit HD-2D Terrain Shader (Nano Banana 3 Decomposed Textures)
// Follows 《无日港》 hard-edge pixel-interlocking surface discipline + dynamic 4-season weather:
//  - Bound to 4 crisp seamless 256x256 pixel textures decomposed directly from approved 2.0 concept art:
//      * south_meadow = v2_meadow_turf.png   (lush sunlit emerald-olive pixel meadow + wildflowers)
//      * plaza_stone  = v2_cobble_plaza.png  (weathered warm-buff/slate cobblestones + mossy crevices)
//      * granite      = v2_cliff_stone.png   (bold stratified slate-granite cliff blocks + moss)
//      * south_earth  = v2_dirt_trail.png    (warm golden-ochre packed earth + smooth river pebbles)
//  - Works seamlessly across modular Godot terrain slabs AND stepped grass-topped cliff terraces!
uniform sampler2D south_meadow : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D south_earth  : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D granite      : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D plaza_stone  : source_color, filter_nearest_mipmap, repeat_enable;
global uniform float weather_rain;
global uniform float weather_snow;

varying vec3 point;
varying vec3 norm;

float sd_seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a, ba = b - a;
	float h = clamp(dot(pa, ba) / max(1e-5, dot(ba, ba)), 0.0, 1.0);
	return length(pa - ba * h);
}

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float river_center_z(float gx) {
	return 43.0 - 0.30 * (gx - 3.0) - 2.6 * cos((gx - 3.0) * 0.11);
}

float river_half_width(float gx) {
	float bp = -0.55 * exp(-pow((gx - 3.0) / 4.2, 2.0));
	float cv =  1.85 * exp(-pow((gx + 11.5) / 5.5, 2.0));
	float cn = -0.60 * exp(-pow((gx - 16.5) / 5.0, 2.0));
	return 4.15 + bp + cv + cn;
}

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	norm  = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 n = normalize(norm);

	// 1. Crisp 16-bit HD-2D Nano Banana 3 Decomposed Textures (~55-65 px/m matching hero_yj!)
	vec3 grass_raw = texture(south_meadow, point.xz / 4.80, -0.35).rgb;
	vec3 dirt_raw  = texture(south_earth,  point.xz / 4.40, -0.35).rgb;
	vec3 paver_raw = texture(plaza_stone,  point.xz / 3.40, -0.35).rgb;

	// Gentle natural sunlit meadow variation preserving true Nano Banana 3 vibrancy!
	float macro_m = 0.5 + 0.28 * sin(point.x * 0.19 + point.z * 0.16) + 0.22 * cos(point.x * 0.37 - point.z * 0.29);
	float dapple  = 0.5 + 0.5 * sin(point.x * 0.31 - point.z * 0.26 + 1.1) * cos(point.x * 0.21 + point.z * 0.34);
	float sun_var = clamp(macro_m * 0.68 + dapple * 0.32, 0.0, 1.0);
	vec3 turf_col = grass_raw * mix(vec3(0.90, 0.95, 0.88), vec3(1.10, 1.12, 1.00), sun_var);
	vec3 dirt_col = dirt_raw  * mix(vec3(0.92, 0.90, 0.86), vec3(1.08, 1.06, 1.00), macro_m);

	// Pixel-quantized coordinates for crisp hard-edge interlocking borders (ZERO blurry feathering!)
	vec2 p_px = floor(point.xz * 28.0) / 28.0;
	float px_rnd = hash21(floor(point.xz * 28.0));
	float clump_rnd = hash21(floor(point.xz * 14.0));
	float dither_thr = mix(clump_rnd, px_rnd, 0.52);
	float wob = 0.32 * sin(p_px.x * 1.15 + p_px.y * 0.95)
	          + 0.18 * cos(p_px.x * 2.35 - p_px.y * 1.90)
	          + 0.10 * sin(p_px.x * 4.40 + p_px.y * 3.80);

	// Restrict town cobblestones & country dirt trails strictly to lower town/valley elevation (Y < -5.85)!
	// Upper modular stepped grassy cliff terraces (Y > -5.5) stay 100% lush untouched alpine meadow!
	float town_valley_band = (1.0 - smoothstep(-6.05, -5.65, point.y)) * smoothstep(-8.20, -7.94, point.y);
	float flat_ok = smoothstep(0.76, 0.92, n.y) * town_valley_band;

	// 2. Curved Qinglan Town Old Street & Off-Center Camphor Plaza Cobblestones (hard-edge interlocked!)
	float d_plaza_core = length(p_px - vec2(-2.0, 25.4)) - 6.85;
	float d_west_st    = sd_seg(p_px, vec2(-15.2, 23.6), vec2(-2.0, 25.4)) - 3.35;
	float d_east_st    = sd_seg(p_px, vec2(-2.0, 25.4),  vec2(17.5, 26.6)) - 3.15;
	float d_inn_apron  = sd_seg(p_px, vec2(8.8, 22.0),   vec2(9.2, 25.8))  - 2.45;
	float d_gate_apron = sd_seg(p_px, vec2(-6.8, 23.2),  vec2(-4.6, 25.2)) - 2.35;
	float d_south_exit = sd_seg(p_px, vec2(-0.5, 29.8),  vec2(0.3, 32.2))  - 2.35;
	// Angled bridgehead cobble aprons on north & south shore (matching 17-deg bridge & world_v2_valley_concept.jpg!)
	float d_br_n = sd_seg(p_px, vec2(1.38, 34.8), vec2(2.15, 37.2)) - 2.25;
	float d_br_s = sd_seg(p_px, vec2(4.40, 44.8), vec2(7.80, 52.8)) - 2.05;
	float d_pav_apron = sd_seg(p_px, vec2(7.6, 48.6), vec2(11.4, 48.8)) - 1.65;

	float d_paving = min(
		min(min(d_plaza_core, d_west_st), min(d_east_st, d_inn_apron)),
		min(min(d_gate_apron, d_south_exit), min(min(d_br_n, d_br_s), d_pav_apron))
	);
	float pav_edge = d_paving + wob * 0.40;
	float pav_prob = (1.0 - smoothstep(-0.15, 0.26, pav_edge)) * flat_ok;
	float is_paving = step(dither_thr, pav_prob);
	float pav_rim = (abs(pav_edge) < 0.18 && flat_ok > 0.5) ? 0.90 : 1.0;

	// 3. Organic Curved Country Dirt Trails (West Pier shore, East Mill, SW Bamboo, NE Mountain Trail, West Exit!)
	float d_pier_path = min(
		sd_seg(p_px, vec2(0.4, 35.8),   vec2(-5.2, 37.2)),
		sd_seg(p_px, vec2(-5.2, 37.2),  vec2(-10.2, 38.6))
	) - 1.25;
	float d_west_out  = sd_seg(p_px, vec2(-15.0, 23.6), vec2(-29.0, 26.8)) - 1.50;
	float d_ne_trail  = min(
		sd_seg(p_px, vec2(17.5, 26.6),  vec2(26.2, 21.0)),
		sd_seg(p_px, vec2(26.2, 21.0),  vec2(24.5, 2.0))
	) - 1.45;
	float d_mill_path = sd_seg(p_px, vec2(4.2, 35.4),   vec2(12.2, 34.4)) - 1.15;
	float d_sw_trail  = min(
		sd_seg(p_px, vec2(4.4, 46.2),   vec2(-2.8, 49.4)),
		sd_seg(p_px, vec2(-2.8, 49.4),  vec2(-11.5, 54.0))
	) - 1.25;
	float d_se_trail  = sd_seg(p_px, vec2(6.6, 51.4),   vec2(10.5, 58.6)) - 1.25;

	float d_dirt = min(
		min(min(d_pier_path, d_west_out), min(d_ne_trail, d_mill_path)),
		min(d_sw_trail, d_se_trail)
	);
	float dirt_edge = d_dirt + wob * 0.78;
	float dirt_prob = (1.0 - smoothstep(-0.16, 0.32, dirt_edge)) * flat_ok;
	// Keep immediate riverbank lip lush green turf (away from bridge/pier)
	float rz = river_center_z(point.x);
	float r_hw = river_half_width(point.x);
	float bank_dist = abs(point.z - rz) - r_hw;
	if (bank_dist > -0.35 && bank_dist < 0.72 && abs(point.x - 3.0) > 2.8 && abs(point.x + 10.2) > 3.2) {
		dirt_prob = 0.0;
	}
	float is_dirt = step(dither_thr, dirt_prob) * (1.0 - is_paving);
	float dirt_rim = (abs(dirt_edge) < 0.20 && is_paving < 0.5 && flat_ok > 0.5) ? 0.92 : 1.0;

	// Combine Turf -> Dirt -> Weathered Cobblestones with hard-edge interlocking!
	vec3 col = mix(turf_col, dirt_col, is_dirt) * dirt_rim;
	vec3 stone_pav = paver_raw * vec3(0.96, 0.95, 0.92);
	col = mix(col, stone_pav, is_paving) * pav_rim;

	float surface_dirt  = is_dirt;
	float surface_stone = is_paving;

	// 4. Crisp Overhanging Grass Lip Edge Darkening on Modular Cliff Caps (n.y < 0.55)
	if (n.y < 0.55 && point.y > -7.95) {
		// Thin grass-lip bevel on top of modular cliff plateaus: rich dark moss rim!
		col *= 0.68;
	}

	// 5. Crisp Mossy Cut-Stone Riverbank Walls & Wet Pebbly Streambed (below Y = -8.02)
	if (point.y < -8.015) {
		float cut = smoothstep(-8.015, -8.10, point.y);
		float wet_bed = smoothstep(-8.55, -9.08, point.y);
		vec2 bank_uv = vec2((point.x + point.y * 0.35) / 2.6, (point.z - point.y * 0.85) / 2.6);
		vec3 cut_tex = texture(south_earth, bank_uv, -0.30).rgb;
		vec3 rock_cut = texture(granite, vec2((point.x + point.z * 0.4) / 3.4, point.y * 0.42), -0.30).rgb;
		float is_stone_cut = step(dither_thr, smoothstep(-8.14, -8.46, point.y) * 0.82);
		vec3 bank_col = mix(cut_tex * vec3(0.72, 0.68, 0.56), rock_cut * vec3(0.76, 0.80, 0.76), is_stone_cut);
		vec3 bed_col  = mix(cut_tex * vec3(0.46, 0.52, 0.46), rock_cut * vec3(0.42, 0.52, 0.48), 0.56);
		col = mix(col, mix(bank_col, bed_col, wet_bed), cut);
		surface_stone = max(surface_stone, cut * 0.5);
	}

	// 6. Dynamic 4-Season Weather Adaptation (slope & surface-aware Rain + Snow!)
	float flat_up = smoothstep(0.62, 0.90, n.y);
	if (weather_rain > 0.001) {
		float wet_dark = mix(0.76, 0.62, max(surface_dirt, surface_stone));
		col *= mix(1.0, wet_dark, weather_rain);
		// Organic multi-octave dark rain-damp puddles (ZERO milky polka-dots!)
		float pn = 0.50 * sin(p_px.x * 0.42 + p_px.y * 0.31) * cos(p_px.x * 0.27 - p_px.y * 0.49)
		         + 0.32 * sin(p_px.x * 1.15 - p_px.y * 0.92 + 1.4)
		         + 0.18 * cos(p_px.x * 2.10 + p_px.y * 1.85);
		float puddle_mask = step(dither_thr * 0.45 + 0.18, smoothstep(0.10, 0.56, pn)) * flat_up * max(surface_stone, surface_dirt * 0.65) * weather_rain;
		col = mix(col, col * 0.70 + vec3(0.05, 0.08, 0.10), puddle_mask * 0.58);
		ROUGHNESS = mix(0.95, mix(0.54, 0.12, puddle_mask), weather_rain);
	} else {
		ROUGHNESS = 0.95;
	}

	if (weather_snow > 0.001) {
		float s_slope = smoothstep(0.52, 0.86, n.y);
		float s_bias = mix(0.12, -0.06, surface_stone);
		float s_prob = clamp(weather_snow * 1.12 * s_slope + s_bias - (1.0 - weather_snow) * 0.25, 0.0, 1.0);
		float is_snow = step(dither_thr * 0.92 + 0.04, s_prob);
		vec3 snow_col = mix(vec3(0.84, 0.89, 0.95), vec3(0.96, 0.98, 1.00), clamp(0.45 + 0.55 * n.y, 0.0, 1.0));
		col = mix(col, snow_col, is_snow * 0.94);
	}

	ALBEDO = col;
}
