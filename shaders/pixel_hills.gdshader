shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform sampler2D meadow : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D earth : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D granite : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D south_meadow : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D south_earth : source_color, filter_nearest_mipmap, repeat_enable;
varying vec3 point;
varying vec3 norm;
uniform sampler2D clearing_mask : filter_linear, repeat_disable;
uniform sampler2D market_paving : source_color, filter_nearest_mipmap, repeat_disable;
uniform sampler2D south_paving : source_color, filter_nearest_mipmap, repeat_disable;
global uniform float weather_rain;
global uniform float weather_snow;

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

void vertex(){
	point=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	norm=MODEL_NORMAL_MATRIX*NORMAL;
}

void fragment(){
	vec3 n=normalize(norm);
	vec2 map_uv=vec2(
		((point.x+48.0)*(111.0/110.0)+0.5)/112.0,
		((point.z+38.0)*(147.0/146.0)+0.5)/148.0
	);
	vec3 splat=texture(clearing_mask,map_uv).rgb;
	vec2 grid=floor(point.xz*32.0)/32.0;
	float hill = sin(grid.x*0.33+grid.y*0.49)+sin(grid.x*0.86-grid.y*0.26)+0.44*sin(grid.y*2.51+grid.x*1.83);

	// ---- North Mountain, Taiji Summit & Qinglan Town (Z <= 39.2) ----
	// Upgraded to crisp 16-bit pixel-cluster hard-edge interlocking (zero blurry alpha-feathering seams!)
	vec3 grass_raw=texture(meadow,point.xz/5.2,-0.45).rgb;
	vec3 grass = grass_raw * vec3(0.92, 0.88, 0.68);
	vec3 dirt=texture(earth,point.xz/3.2,-0.35).rgb * vec3(0.94, 0.86, 0.72);
	float fleck=grass_raw.g-0.22;
	float n_px_rnd = hash21(floor(point.xz * 24.0));
	float n_clump_rnd = hash21(floor(point.xz * 12.0));
	float n_dither = mix(n_clump_rnd, n_px_rnd, 0.52);

	float steep_prob=1.0-smoothstep(0.56,0.82,n.y+hill*0.045);
	float stone_prob=max(splat.b*(0.46+0.12*hill),steep_prob);
	float path_prob=smoothstep(0.16,0.82,splat.r+hill*0.085-fleck*0.85);
	float apron=length((grid-vec2(5.0,32.0))/vec2(23.5,11.8));
	float village=(1.0-smoothstep(0.56,1.00,apron+hill*0.08+fleck*0.44))*(1.0-smoothstep(38.85,39.35,point.z));
	path_prob=max(path_prob,village*0.86);

	// Hard-edge pixel-cluster interlocking between meadow turf and earth paths (with subtle 1px contact darkening!)
	float is_n_dirt = step(n_dither, path_prob);
	float n_path_rim = (path_prob > 0.14 && path_prob < 0.72) ? 0.94 : 1.0;
	vec3 shade=mix(vec3(0.68,0.80,0.68),vec3(1.10,1.06,0.84),clamp(0.48+floor(hill*2.4)*0.12,0.0,1.0));
	vec3 base=mix(grass*shade,dirt,is_n_dirt) * n_path_rim;
	// Track ground surface tag: 0 = turf, 1 = dirt/earth, 2 = stone/paving
	float surface_dirt = is_n_dirt;
	float surface_stone = 0.0;
	float stone = stone_prob;

	// ---- Qinglan South Suburb (Z > 39.0): Google Flow Crisp 16-Bit Pixel Turf & Warm Ochre Earth ----
	float in_south = smoothstep(39.00, 39.38, point.z);
	if (in_south > 0.001) {
		// Exact ~26.7 px/m crisp HD-2D texel grid matching south_suburb_concept.png 1:1 crops!
		vec3 sm_raw = texture(south_meadow, point.xz / 6.40, -0.55).rgb;
		vec3 se_raw = texture(south_earth,  point.xz / 6.40, -0.55).rgb;

		// Clean natural sunlit moss-green & earthy ochre (ZERO yellow sepia filter! Matched to ref_crop_bridge.png!)
		float macro_m = 0.5 + 0.30 * sin(point.x * 0.26 + point.z * 0.21) + 0.20 * cos(point.x * 0.52 - point.z * 0.38);
		float dapple = 0.5 + 0.5 * sin(point.x * 0.42 - point.z * 0.34 + 1.2) * cos(point.x * 0.28 + point.z * 0.46);
		vec3 s_grass = sm_raw * mix(vec3(0.86, 1.04, 0.84), vec3(1.12, 1.24, 0.94), clamp(macro_m * 0.72 + dapple * 0.28, 0.0, 1.0));
		vec3 s_dirt  = se_raw * mix(vec3(0.96, 0.92, 0.84), vec3(1.16, 1.10, 0.98), clamp(macro_m, 0.0, 1.0));

		// Crisp pixel-quantized organic country dirt footpath SDF matching south_suburb_concept.png!
		vec2 p_px = floor(point.xz * 26.67) / 26.67;
		// North avenue shoulder (stairs down to north bridgehead)
		float d_n_road = sd_seg(p_px, vec2(3.50, 42.90), vec2(3.50, 48.20)) - 1.92;
		// Sweeping NW dirt footpath to West Pier & under NW Willow (narrower, curved, keeps the retaining wall lawn lush!)
		float d_nw_trk = min(sd_seg(p_px, vec2(2.60, 44.30), vec2(-2.00, 45.15)),
		                     sd_seg(p_px, vec2(-2.00, 45.15), vec2(-6.80, 46.00))) - 0.95;
		float d_pier_p = sd_seg(p_px, vec2(-6.60, 45.60), vec2(-8.40, 46.40)) - 1.15;
		float d_nw_far = min(sd_seg(p_px, vec2(-8.20, 45.80), vec2(-11.80, 45.10)),
		                     sd_seg(p_px, vec2(-11.80, 45.10), vec2(-15.50, 44.30))) - 0.86;
		// Sweeping NE footpath to East Waterwheel Mill porch
		float d_ne_trk = min(sd_seg(p_px, vec2(4.60, 44.30), vec2(8.20, 45.00)),
		                     sd_seg(p_px, vec2(8.20, 45.00), vec2(11.60, 46.20))) - 0.92;
		// South avenue shoulder (south bridgehead into foreground)
		float d_s_road = sd_seg(p_px, vec2(3.50, 59.80), vec2(3.35, 78.50)) - 1.92;
		// South-west trail between shore rocks & foreground SW boulder toward bamboo grove
		float d_sw_trk = sd_seg(p_px, vec2(2.20, 64.20), vec2(-7.80, 62.90)) - 0.88;
		// South-east open dirt approach to Roadside Rest Pavilion west steps (Z=63.40)
		float d_se_trk = sd_seg(p_px, vec2(4.80, 63.40), vec2(9.60, 63.40)) - 1.04;

		float d_dirt = min(min(min(d_n_road, d_nw_trk), min(d_pier_p, d_nw_far)),
		                   min(min(d_ne_trk, d_s_road), min(d_sw_trk, d_se_trk)));

		// Organic ragged grass edge wobble + CRISP PIXEL-CLUSTER DITHER (ZERO blurry 1m brown fade haze!)
		float wob = 0.36 * sin(p_px.x * 1.15 + p_px.y * 0.95)
		          + 0.22 * cos(p_px.x * 2.35 - p_px.y * 1.90)
		          + 0.14 * sin(p_px.x * 4.40 + p_px.y * 3.80);
		float edge_d = d_dirt + wob;
		// Crisp ragged pixel-dither border (~0.42m ragged tuft interlocking exactly like crop_sw_foreground_grass.png!)
		float px_rnd = hash21(floor(point.xz * 26.67));
		float clump_rnd = hash21(floor(point.xz * 13.33));
		float dither_thr = mix(clump_rnd, px_rnd, 0.55);
		float dirt_prob = 1.0 - smoothstep(-0.18, 0.32, edge_d);
		float is_dirt = step(dither_thr, dirt_prob);
		// Keep a tiny subtle moss-dust contact darkening on edge pixels so turf sits naturally into dirt!
		float rim_dark = (abs(edge_d) < 0.22) ? 0.93 : 1.0;

		// Keep grassy cape & immediate riverbank lips rich lush turf (never dirt!)
		float zn_cape = 48.60 + 0.55 * sin((point.x + 4.0) * 0.14)
		              + exp(-pow((point.x + 1.85) / 2.25, 2.0)) * 3.55
		              - exp(-pow((point.x + 9.20) / 4.20, 2.0)) * 0.85;
		float zs_bank = 59.35 + 0.65 * cos((point.x - 3.50) * 0.13)
		              + exp(-pow((point.x - 13.80) / 4.60, 2.0)) * 1.15;
		bool near_water_lip = (point.z > zn_cape - 0.55 && point.z < zn_cape + 0.60 && abs(point.x - 3.50) > 2.25)
		                   || (point.z > zs_bank - 0.60 && point.z < zs_bank + 0.65 && abs(point.x - 3.50) > 2.35);
		if (near_water_lip) {
			is_dirt *= 0.0;
		}

		vec3 s_base = mix(s_grass, s_dirt, is_dirt) * rim_dark;
		base = mix(base, s_base, in_south);
		surface_dirt = mix(surface_dirt, is_dirt, in_south);
		// Suppress mountain cliff rock splat on gentle South Suburb meadow slopes!
		stone *= (1.0 - in_south * 0.92);
	}

	// Crisp 16-bit stratified granite crags on steep mountain slopes (hard-edge pixel interlock instead of hazy fade!)
	vec3 w=n*n; w*=w; w/=max(dot(w,vec3(1.0)),0.001);
	vec3 p=point/5.4;
	vec3 rock=texture(granite,p.zy,-0.30).rgb*w.x+texture(granite,p.xz,-0.30).rgb*w.y+texture(granite,p.xy,-0.30).rgb*w.z;
	float is_rock = step(n_dither * 0.88 + 0.06, stone);
	float rock_rim = (stone > 0.16 && stone < 0.72) ? 0.92 : 1.0;
	vec3 painted=mix(base,rock*vec3(0.86,0.91,0.94),is_rock) * rock_rim;
	surface_stone = max(surface_stone, is_rock);

	// Crisp mossy cut-earth riverbank cliffs & rich dark-olive pebbly streambed (Z > 43, Y < -8.015).
	if (point.z > 43.0 && point.y < -8.015) {
		float cut = smoothstep(-8.015, -8.095, point.y);
		float wet_bed = smoothstep(-8.52, -9.05, point.y);
		// Vertical cut-earth + stratified stone face (dark, mossy, never a bright grassy slope!)
		vec2 bank_uv = vec2((point.x + point.y * 0.35) / 2.6, (point.z - point.y * 0.85) / 2.6);
		vec3 cut_tex = texture(south_earth, bank_uv, -0.35).rgb;
		vec3 rock_cut = texture(granite, vec2((point.x + point.z * 0.4) / 3.0, point.y * 1.15), -0.30).rgb;
		// Source-colour textures decode to linear; pow(0.45) gives usable sRGB-like thresholds for the masks.
		float earth_s = pow(texture(south_earth, bank_uv * 2.1, -0.30).r, 0.45);
		float grass_s = pow(texture(south_meadow, vec2(point.x / 4.2, point.z / 4.2 - point.y * 0.3), -0.45).g, 0.45);
		float rockiness = smoothstep(0.40, 0.58, earth_s);
		vec3 cut_col = mix(cut_tex * vec3(0.13, 0.12, 0.10), rock_cut * vec3(0.23, 0.22, 0.19),
		                   0.22 + 0.50 * rockiness);
		float bank_moss = smoothstep(0.27, 0.50, grass_s);
		cut_col = mix(cut_col, vec3(0.045, 0.085, 0.028), bank_moss * 0.62);
		// Hanging grass/root strands bleeding down the cut face
		float strand = step(0.52, pow(texture(south_meadow, vec2(point.x * 1.6, point.y * 1.2), -0.5).g, 0.45));
		cut_col = mix(cut_col, vec3(0.09, 0.14, 0.045), strand * 0.45 * (1.0 - smoothstep(-8.45, -8.62, point.y)));
		// Subtle vertical strata bands
		float strata = 0.86 + 0.14 * step(0.5, fract(point.y * -2.1 + sin(point.x * 0.9) * 0.18));
		cut_col *= strata;
		painted = mix(painted, cut_col, cut * 0.94 * (1.0 - smoothstep(-8.80, -9.20, point.y)));
		float cob = sin(grid.x * 4.8 + sin(grid.y * 4.5)) * cos(grid.y * 5.2 - grid.x * 3.1);
		vec3 pebble_bed = mix(vec3(0.18, 0.27, 0.26), vec3(0.36, 0.42, 0.36), smoothstep(-0.28, 0.45, cob));
		painted = mix(painted, pebble_bed, wet_bed * 0.88);
	}

	// The town street & square live on one continuous ground surface (X in [-20, 30], Z in [16, 48] at 48 px/m).
	vec2 street_uv=(point.xz-vec2(-20.0,16.0))/vec2(50.0,32.0);
	vec4 paving=texture(market_paving,street_uv,-0.25);
	float pav_w = paving.a * smoothstep(0.72, 0.96, n.y);
	painted=mix(painted,paving.rgb,pav_w);
	surface_stone = max(surface_stone, step(0.5, pav_w));

	// Qinglan South Suburb weathered limestone flagstones (stones-only overlay, Google Flow earth shows cleanly around!)
	vec2 south_uv=(point.xz-vec2(-20.0,41.5))/vec2(48.0,44.0);
	if (south_uv.x >= 0.0 && south_uv.x <= 1.0 && south_uv.y >= 0.0 && south_uv.y <= 1.0 && point.y > -8.24) {
		vec4 spav=texture(south_paving,south_uv,-0.30);
		float spav_w = spav.a * smoothstep(0.68, 0.95, n.y);
		painted=mix(painted,spav.rgb,spav_w);
		surface_stone = max(surface_stone, step(0.5, spav_w));
	}

	// ---- Slope & Material-Aware Automatic Weather Adaptation (Rain Wetness + Hard-Edge Pixel Snow) ----
	float rough_out = 0.95;
	if (weather_rain > 0.001) {
		// Stone & paving darken cleanly with subtle cool rain puddle sheen; earth darkens richly; grass deepens without plastic gloss!
		float flat_up = smoothstep(0.65, 0.94, n.y);
		float puddle_wave = sin(grid.x * 1.45 + sin(grid.y * 1.15) * 1.3) * cos(grid.y * 1.35 - grid.x * 0.65);
		float is_puddle = step(0.32, puddle_wave) * flat_up * max(surface_stone, surface_dirt * 0.65);
		float wet_dark = mix(0.84, 0.68, max(surface_stone, surface_dirt));
		painted *= mix(1.0, wet_dark, weather_rain);
		painted = mix(painted, painted * vec3(0.86, 0.94, 1.08) + vec3(0.03, 0.05, 0.07), is_puddle * weather_rain * 0.55);
		rough_out = mix(rough_out, mix(0.76, 0.24, is_puddle), weather_rain * max(surface_stone, surface_dirt * 0.5));
	}
	if (weather_snow > 0.001) {
		// Crisp pixel-interlocked snow blanket strictly on upward slopes (steep cliffs stay exposed crags!)
		float snow_slope = smoothstep(0.48, 0.80, n.y + hill * 0.06);
		float snow_prob = clamp(weather_snow * 1.18 * snow_slope - (1.0 - weather_snow) * 0.35, 0.0, 1.0);
		// Walked town stone streets & flagstones keep realistic trodden pixel gaps showing stone underneath
		float street_tread = 0.42 + 0.48 * sin(point.x * 0.55 + sin(point.z * 0.48));
		snow_prob *= mix(1.0, clamp(street_tread, 0.38, 0.78), surface_stone);
		float is_snow = step(n_dither * 0.92 + 0.04, snow_prob);
		vec3 snow_col = mix(vec3(0.76, 0.84, 0.92), vec3(0.92, 0.95, 0.98), clamp(0.45 + 0.35 * n.y + 0.20 * n_clump_rnd, 0.0, 1.0));
		painted = mix(painted, snow_col, is_snow * 0.90);
		rough_out = mix(rough_out, 0.82, is_snow);
	}

	// Painterly layered Xianxia distant ridges with crisp ink-jade contour tiers & atmospheric depth
	float dist=length(CAMERA_POSITION_WORLD-point);
	float far_mix=smoothstep(48.0,108.0,dist);
	float contour=n.y*0.85+hill*0.18+point.y*0.036;
	float layer=clamp(floor(contour*6.0)/6.0,0.0,1.0);
	vec3 ridge_shadow=vec3(0.068,0.135,0.168);
	vec3 ridge_mid=vec3(0.145,0.255,0.225);
	vec3 ridge_lit=vec3(0.245,0.345,0.240);
	vec3 ridge=layer<0.5 ? mix(ridge_shadow,ridge_mid,layer*2.0) : mix(ridge_mid,ridge_lit,(layer-0.5)*2.0);
	ridge *= mix(0.84, 1.12, clamp(dot(painted, vec3(0.3, 0.5, 0.2)) * 2.2, 0.0, 1.0));
	if (weather_snow > 0.001) {
		ridge = mix(ridge, mix(vec3(0.55, 0.65, 0.76), vec3(0.84, 0.89, 0.94), layer), weather_snow * 0.72);
	}
	ALBEDO=mix(painted,ridge,0.70*far_mix);
	ROUGHNESS=rough_out;
}
