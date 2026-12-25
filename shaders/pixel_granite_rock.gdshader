shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

// Crisp Faceted 16-Bit Granite Boulder Shader (matched 1:1 to crop_sw_foreground_grass.png!)
// - Vertical & steep faces: 100% pure chiseled dry grey granite (Google Flow ws_granite_rock_flow.png)
// - Horizontal flat top ledges ONLY (n.y > 0.70): crisp pixel-dithered golden-olive moss (ws_meadow_turf_flow.png)
// - Grounded crevice darkening near soil base + crisp facet contrast!
uniform sampler2D granite_tex : source_color, filter_nearest, repeat_enable;
uniform sampler2D moss_tex    : source_color, filter_nearest, repeat_enable;
uniform float tex_scale = 2.60;
uniform float moss_amount = 1.0;
uniform vec4 stone_tint : source_color = vec4(0.95, 0.95, 0.92, 1.0);
global uniform float weather_rain;
global uniform float weather_snow;

varying vec3 w_pos;
varying vec3 w_nrm;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = normalize(w_nrm);
	vec3 blend = abs(n);
	blend = pow(blend, vec3(4.0));
	blend /= max(0.001, blend.x + blend.y + blend.z);

	vec3 p = w_pos / tex_scale;
	vec3 rock_x = texture(granite_tex, p.zy).rgb;
	vec3 rock_y = texture(granite_tex, p.xz).rgb;
	vec3 rock_z = texture(granite_tex, p.xy).rgb;
	vec3 rock = (rock_x * blend.x + rock_y * blend.y + rock_z * blend.z) * stone_tint.rgb;

	// Crisp facet-based shading boost so planar granite cuts catch sharp sunlight & cool slate shadows!
	float facet_var = mix(0.84, 1.08, clamp(n.y * 0.55 + n.z * 0.30 - n.x * 0.25 + 0.45, 0.0, 1.0));
	rock *= facet_var;

	// Golden-olive moss cap STRICTLY on horizontal upward-facing flat ledges (n.y > 0.68)!
	float px_dith = hash21(floor(w_pos.xz * 24.0));
	float moss_prob = smoothstep(0.66, 0.88, n.y) * moss_amount;
	// Keep submerged / wet waterline undersides completely moss-free!
	moss_prob *= smoothstep(-8.55, -8.32, w_pos.y);
	float is_moss = step(px_dith * 0.82, moss_prob - 0.08);
	vec3 moss = texture(moss_tex, w_pos.xz / 4.2).rgb * vec3(0.96, 0.98, 0.82);

	vec3 col = mix(rock, moss, is_moss);
	// Wet waterline darkening near stream surface (Y = -8.62) for realism!
	float wet = 1.0 - smoothstep(-8.64, -8.40, w_pos.y);
	float rain_wet = weather_rain * (0.45 + 0.55 * smoothstep(0.25, 0.82, n.y));
	float total_wet = max(wet * 0.85, rain_wet);
	col *= mix(1.0, 0.68, total_wet);
	float out_rough = mix(0.94, 0.42, total_wet);
	if (weather_snow > 0.001) {
		float s_prob = clamp(weather_snow * 1.25 * smoothstep(0.50, 0.82, n.y) - (1.0 - weather_snow) * 0.30, 0.0, 1.0);
		s_prob *= smoothstep(-8.55, -8.32, w_pos.y);
		float is_s = step(px_dith * 0.88 + 0.06, s_prob);
		col = mix(col, mix(vec3(0.78, 0.85, 0.93), vec3(0.93, 0.96, 0.99), smoothstep(0.5, 0.95, n.y)), is_s * 0.92);
		out_rough = mix(out_rough, 0.84, is_s);
	}
	ALBEDO = col;
	ROUGHNESS = out_rough;
}

void light() {
	// Crisp 三渲二 faceted stone shading (Godot 4 auto-multiplies ALBEDO!)
	float lit = max(dot(NORMAL, LIGHT), 0.0) * ATTENUATION;
	float band1 = smoothstep(0.06, 0.20, lit);
	float band2 = smoothstep(0.48, 0.68, lit);
	float stylized = mix(lit, band1 * 0.54 + band2 * 0.46, 0.46);
	DIFFUSE_LIGHT += LIGHT_COLOR * (stylized / 3.14159265);
}
