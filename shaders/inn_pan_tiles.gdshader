shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

// Deep moody 《逸剑风云决》 weathered charcoal-ink clay roof tiles with eave weathering & per-building age variation
uniform sampler2D tiles : source_color, filter_nearest_mipmap, repeat_enable;
uniform bool use_mesh_uv = false;
global uniform float weather_rain;
global uniform float weather_snow;
varying vec3 local;
varying vec3 face;
varying vec3 world_p;
varying vec3 world_nrm;
varying float building_seed;

void vertex() {
	local = VERTEX;
	face = NORMAL;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	building_seed = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	// Deep smoky bronze-charcoal ridge & gable verge caps (fused seamlessly into clay tiles)
	vec3 edge = mix(vec3(0.032, 0.030, 0.029), vec3(0.076, 0.070, 0.064), max(face.y, 0.0));
	// Per-building restrained historic clay tone (cool smoky charcoal-ink <-> warm weathered bronze-clay)
	vec3 age_tint = mix(vec3(0.90, 0.95, 1.04), vec3(1.08, 1.00, 0.90), building_seed);
	// Organic pixel roof patina / sparse moss streaks across slope
	vec2 mcell = floor(world_p.xz * 8.0);
	float mpat = sin(mcell.x * 0.65 + mcell.y * 0.45 + building_seed * 6.28) * cos(mcell.y * 0.85 - mcell.x * 0.35);
	float moss_hint = smoothstep(0.58, 0.86, mpat);

	vec3 clay;
	float cap;
	if (use_mesh_uv) {
		cap = float(UV.x < -0.5);
		clay = texture(tiles, UV, -0.15).rgb;
	} else {
		// build_market_inn.py: 29 runs by 9 courses on each slope, 27 by 3 on the porch.
		bool porch = local.y < 4.0;
		float span = porch ? 8.38 : 8.92;
		float runs = porch ? 27.0 : 29.0;
		float across = (local.x / span + 0.5) * runs;
		float down = porch ? (local.z - 2.38) * (3.0 / 1.22) : abs(local.z) * (9.0 / 3.84);
		vec2 uv = (vec2(across, down) - vec2(0.17, 0.11)) * 0.25;
		clay = texture(tiles, uv, -0.15).rgb;
		cap = float(abs(local.x) > span * 0.5 - 0.076 || (!porch && abs(local.z) < 0.16));
	}
	// Grounded deep charcoal-bronze clay value + subtle dusty moss patina
	clay *= age_tint * 1.08;
	clay = mix(clay, vec3(0.16, 0.21, 0.14), moss_hint * 0.24);
	float painted = (1.0 - cap) * smoothstep(0.04, 0.42, face.y);
	vec3 out_col = mix(edge, clay, painted);
	float out_rough = 0.92;
	vec3 wn = normalize(world_nrm);
	if (weather_rain > 0.001) {
		float wet_up = smoothstep(0.25, 0.80, wn.y);
		out_col *= mix(1.0, 0.68, weather_rain * (0.40 + 0.60 * wet_up));
		out_col += vec3(0.025, 0.035, 0.048) * weather_rain * wet_up;
		out_rough = mix(out_rough, 0.36, weather_rain * wet_up);
	}
	if (weather_snow > 0.001) {
		vec2 sc = floor(world_p.xz * 20.0);
		float sd = fract(sin(dot(sc, vec2(127.1, 311.7))) * 43758.5453);
		float roof_up = smoothstep(0.35, 0.78, wn.y);
		float s_prob = clamp(weather_snow * 1.30 * roof_up - (1.0 - weather_snow) * 0.30, 0.0, 1.0);
		float is_s = step(sd * 0.88 + 0.06, s_prob);
		vec3 s_col = mix(vec3(0.76, 0.84, 0.92), vec3(0.92, 0.95, 0.99), clamp(0.4 + 0.45 * wn.y, 0.0, 1.0));
		out_col = mix(out_col, s_col, is_s * 0.92);
		out_rough = mix(out_rough, 0.84, is_s);
	}
	ALBEDO = out_col;
	ROUGHNESS = out_rough;
}
