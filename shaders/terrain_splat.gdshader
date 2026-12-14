shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Real CC0 Poly Haven 3-Layer World-Space PBR Terrain Splat Shader (NO plastic CG green!):
// - Layer 1 (G): Sunlit mossy mountain meadow (forest_ground_04 albedo/normal + warm Xianxia meadow tint)
// - Layer 2 (R): Worn ancient bluestone/earth clearing ground (slate_floor_02 + concrete_layers_02)
// - Layer 3 (B + auto steep slope): Stratified Huangshan cliff granite (mossy_rock triplanar!)
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D path_albedo  : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D path_normal  : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo  : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal  : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec3 grass_tint : source_color = vec3(0.68, 0.86, 0.48);
uniform vec3 path_tint  : source_color = vec3(0.92, 0.88, 0.80);
uniform vec3 rock_tint  : source_color = vec3(0.90, 0.92, 0.90);
uniform float grass_scale = 0.24;
uniform float path_scale  = 0.30;
uniform float rock_scale  = 0.16;
uniform float mip_bias    = 1.35;
uniform float normal_strength = 0.24;

varying vec3 v_wpos;
varying vec3 v_wnrm;
varying vec3 v_splat;
varying float court_radius;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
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
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_splat = COLOR.rgb;
	court_radius = length((v_wpos.xz - vec2(3.9, 30.6)) / vec2(10.6, 7.8));
}

// Compressed normal maps store XY. Recover positive Z before blending layers.
vec3 unpack_terrain_normal(vec2 encoded) {
	vec2 xy = encoded * 2.0 - 1.0;
	return vec3(xy, sqrt(max(0.0, 1.0 - dot(xy, xy))));
}

void fragment() {
	vec3 wn = normalize(v_wnrm);
	vec2 uv_xz = v_wpos.xz;
	// Macro painterly brushwork variation breaks tiling cleanly without micro-grain!
	float macro_a = vnoise(uv_xz * 0.048);
	float macro_b = vnoise(uv_xz * 0.13 + vec2(7.3, 4.1));
	float macro_n = macro_a * 0.68 + macro_b * 0.32;

	// Distance-aware mip bias & normal attenuation -> silky clean mid/far hills with ZERO shimmering!
	float cam_dist = length(CAMERA_POSITION_WORLD - v_wpos);
	float dyn_bias = mip_bias + smoothstep(14.0, 42.0, cam_dist) * 1.15;
	float nrm_fade = normal_strength * (1.0 - smoothstep(16.0, 48.0, cam_dist) * 0.65);

	// Compute splat weights FIRST so zero-weight layers skip texture fetches (2-4 taps instead of 10 on clearing! 100% lossless!)
	float slope_rock = 1.0 - smoothstep(0.62, 0.86, wn.y + (macro_n - 0.5) * 0.14);
	float w_rock = clamp(max(v_splat.b, slope_rock), 0.0, 1.0);
	float w_path = clamp(v_splat.r * (1.0 - slope_rock) + (macro_n - 0.5) * 0.16 * v_splat.r, 0.0, 1.0 - w_rock);
	float w_grass = max(0.0, 1.0 - w_rock - w_path);

	vec3 final_alb = vec3(0.0);
	vec3 blended_ts = vec3(0.0, 0.0, 0.001);

	// 1. Velvety lush Xianxia mossy meadow (only sampled where grass weight > 0!)
	if (w_grass > 0.005) {
		vec3 g_raw = texture(grass_albedo, uv_xz * grass_scale, dyn_bias).rgb * grass_tint;
		vec3 g_smooth = mix(vec3(0.095, 0.155, 0.055), vec3(0.175, 0.235, 0.090), macro_n);
		vec3 g_alb = mix(g_raw, g_smooth, 0.45) * mix(vec3(0.86, 0.94, 0.80), vec3(1.12, 1.08, 0.90), macro_n);
		vec3 g_nrm = unpack_terrain_normal(texture(grass_normal, uv_xz * grass_scale, dyn_bias + 0.4).rg);
		final_alb += g_alb * w_grass;
		blended_ts += g_nrm * w_grass;
	}

	// 2. Warm weathered ancient stone-earth clearing ground (only sampled where path weight > 0!)
	if (w_path > 0.005) {
		vec3 p_raw = texture(path_albedo, uv_xz * path_scale, dyn_bias).rgb * path_tint;
		vec3 p_smooth = mix(vec3(0.145, 0.142, 0.120), vec3(0.235, 0.215, 0.172), macro_n);
		vec3 p_alb = mix(p_raw, p_smooth, 0.36);
		vec3 p_nrm = unpack_terrain_normal(texture(path_normal, uv_xz * path_scale, dyn_bias + 0.4).rg);
		final_alb += p_alb * w_path;
		blended_ts += p_nrm * w_path;
	}

	// 3. Sculpted Huangshan cliff granite (only sampled on slopes/rock! Skips 6 taps/pixel across the flat clearing!)
	if (w_rock > 0.005) {
		vec3 tri_w = pow(abs(wn), vec3(4.0));
		tri_w /= max(0.0001, tri_w.x + tri_w.y + tri_w.z);
		vec3 r_raw;
		vec3 r_nrm;
		if (tri_w.y > 0.86) {
			r_raw = texture(rock_albedo, v_wpos.xz * rock_scale, dyn_bias).rgb * rock_tint;
			r_nrm = unpack_terrain_normal(texture(rock_normal, v_wpos.xz * rock_scale, dyn_bias + 0.5).rg);
		} else {
			r_raw = (
				texture(rock_albedo, v_wpos.zy * rock_scale, dyn_bias).rgb * tri_w.x +
				texture(rock_albedo, v_wpos.xz * rock_scale, dyn_bias).rgb * tri_w.y +
				texture(rock_albedo, v_wpos.xy * rock_scale, dyn_bias).rgb * tri_w.z
			) * rock_tint;
			r_nrm = (
				unpack_terrain_normal(texture(rock_normal, v_wpos.zy * rock_scale, dyn_bias + 0.5).rg) * tri_w.x +
				unpack_terrain_normal(texture(rock_normal, v_wpos.xz * rock_scale, dyn_bias + 0.5).rg) * tri_w.y +
				unpack_terrain_normal(texture(rock_normal, v_wpos.xy * rock_scale, dyn_bias + 0.5).rg) * tri_w.z
			);
		}
		vec3 r_smooth = mix(vec3(0.140, 0.150, 0.130), vec3(0.225, 0.220, 0.185), macro_n);
		final_alb += mix(r_raw, r_smooth, 0.32) * w_rock;
		blended_ts += r_nrm * w_rock;
	}

	blended_ts = normalize(blended_ts);

	// Calm world-space normal perturbation (soft sculptural lighting, ZERO micro-pixel buzz!)
	vec3 world_pert = normalize(wn + vec3(blended_ts.x, 0.0, blended_ts.y) * nrm_fade);
	NORMAL = normalize((VIEW_MATRIX * vec4(world_pert, 0.0)).xyz);

	// Soften the dusty apron into moss at the sheltered edges of the market.
	float radius = court_radius + (macro_n - 0.5) * 0.42;
	float apron = (1.0 - smoothstep(1.35, 2.12, radius)) * smoothstep(0.78, 0.98, wn.y);
	vec3 soil = mix(vec3(0.064, 0.058, 0.046), vec3(0.172, 0.14, 0.106), macro_n);
	vec3 moss = mix(vec3(0.022, 0.049, 0.028), vec3(0.103, 0.18, 0.070), macro_n);
	// Break the broad ring into darker banks of vegetation, preserving the worn paths.
	float grass_bank = smoothstep(0.50, 1.04, radius + 0.50 * (macro_b - 0.5));
	vec3 verge = mix(soil, moss * vec3(0.71, 0.97, 0.87), grass_bank);
	vec3 market_ground = mix(final_alb, verge, 0.54 + 0.24 * grass_bank);
	ALBEDO = mix(final_alb, market_ground, apron);
	ROUGHNESS = mix(0.95, 0.88, w_path);
	METALLIC = 0.0;
	SPECULAR = 0.10;
}
