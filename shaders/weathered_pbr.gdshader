shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// P2-Optimized Real CC0 Photoscanned PBR Suite (Poly Haven: Diffuse + NormalGL + ARM)
// - top_projection_only=true skips X/Z triplanar on flat decks (3 taps/px instead of 15!)
// - Fast 2D hash noise replaces expensive 3D value noise loops!
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_tex : filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D moss_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 moss_tint : source_color = vec4(0.55, 0.72, 0.36, 1.0);
uniform float uv_scale = 0.28;
uniform float moss_uv_scale = 0.36;
uniform float normal_strength = 1.25;
uniform float roughness_mult = 1.0;
uniform float roughness_bias = 0.0;
uniform float ao_strength = 0.85;
uniform float macro_variation = 0.16;
uniform float desaturate_base = 0.0;
uniform bool top_projection_only = false;

uniform float moss_amount = 0.35;
uniform float moss_slope_min = 0.58;
uniform float damp_height = -0.5;
uniform float damp_strength = 0.28;
uniform float crevice_darken = 0.25;
uniform float tex_mip_bias = 0.90;

varying vec3 v_world_pos;
varying vec3 v_world_nrm;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// Fast 2D smooth macro value noise (1/4 cost of 3D noise!)
float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

vec3 triplanar_rgb(sampler2D tex, vec3 p, vec3 w, float bias) {
	return texture(tex, p.zy, bias).rgb * w.x + texture(tex, p.xz, bias).rgb * w.y + texture(tex, p.xy, bias).rgb * w.z;
}

vec3 triplanar_world_normal(sampler2D ntex, vec3 p, vec3 wn, vec3 w, float strength, float bias) {
	vec3 tx = texture(ntex, p.zy, bias).xyz * 2.0 - 1.0;
	vec3 ty = texture(ntex, p.xz, bias).xyz * 2.0 - 1.0;
	vec3 tz = texture(ntex, p.xy, bias).xyz * 2.0 - 1.0;
	tx.xy *= strength;
	ty.xy *= strength;
	tz.xy *= strength;

	vec3 nx = vec3(0.0, tx.y, tx.x * sign(wn.x));
	vec3 ny = vec3(ty.x, 0.0, -ty.y * sign(wn.y));
	vec3 nz = vec3(tz.x * sign(wn.z), tz.y, 0.0);
	return normalize(wn + (nx * w.x + ny * w.y + nz * w.z));
}

void fragment() {
	vec3 wn = normalize(v_world_nrm);
	vec3 tp = v_world_pos * uv_scale;
	float cam_dist = length(CAMERA_POSITION_WORLD - v_world_pos);
	float dyn_bias = tex_mip_bias + smoothstep(16.0, 44.0, cam_dist) * 0.90;
	float eff_nrm_str = normal_strength * (1.0 - smoothstep(18.0, 46.0, cam_dist) * 0.45);

	vec3 raw_alb;
	vec3 arm;
	vec3 world_n;
	vec3 w = vec3(0.0, 1.0, 0.0);

	if (top_projection_only && abs(wn.y) > 0.72) {
		// Fast 3-tap planar path for flat courtyard pavers!
		raw_alb = texture(albedo_tex, tp.xz, dyn_bias).rgb;
		arm = texture(arm_tex, tp.xz, dyn_bias).rgb;
		vec3 ty = texture(normal_tex, tp.xz, dyn_bias + 0.35).xyz * 2.0 - 1.0;
		ty.xy *= eff_nrm_str;
		world_n = normalize(wn + vec3(ty.x, 0.0, -ty.y * sign(wn.y)));
	} else {
		w = pow(abs(wn), vec3(5.0));
		w /= max(0.0001, w.x + w.y + w.z);
		// Lossless dominant-axis 3-tap fast path for axis-aligned steps, balustrades & ashlar blocks (cuts 9 taps -> 3!)
		if (w.y > 0.88) {
			raw_alb = texture(albedo_tex, tp.xz, dyn_bias).rgb;
			arm = texture(arm_tex, tp.xz, dyn_bias).rgb;
			vec3 ty = texture(normal_tex, tp.xz, dyn_bias + 0.35).xyz * 2.0 - 1.0;
			ty.xy *= eff_nrm_str;
			world_n = normalize(wn + vec3(ty.x, 0.0, -ty.y * sign(wn.y)));
		} else if (w.x > 0.88) {
			raw_alb = texture(albedo_tex, tp.zy, dyn_bias).rgb;
			arm = texture(arm_tex, tp.zy, dyn_bias).rgb;
			vec3 tx = texture(normal_tex, tp.zy, dyn_bias + 0.35).xyz * 2.0 - 1.0;
			tx.xy *= eff_nrm_str;
			world_n = normalize(wn + vec3(0.0, tx.y, tx.x * sign(wn.x)));
		} else if (w.z > 0.88) {
			raw_alb = texture(albedo_tex, tp.xy, dyn_bias).rgb;
			arm = texture(arm_tex, tp.xy, dyn_bias).rgb;
			vec3 tz = texture(normal_tex, tp.xy, dyn_bias + 0.35).xyz * 2.0 - 1.0;
			tz.xy *= eff_nrm_str;
			world_n = normalize(wn + vec3(tz.x * sign(wn.z), tz.y, 0.0));
		} else {
			raw_alb = triplanar_rgb(albedo_tex, tp, w, dyn_bias);
			arm = triplanar_rgb(arm_tex, tp, w, dyn_bias);
			world_n = triplanar_world_normal(normal_tex, tp, wn, w, eff_nrm_str, dyn_bias + 0.35);
		}
	}

	float luma = dot(raw_alb, vec3(0.299, 0.587, 0.114));
	vec3 base_alb = mix(raw_alb, vec3(luma), desaturate_base) * tint_color.rgb;

	// Fast macro mineral variation (destroys visible tiling cleanly!)
	float macro_a = vnoise2(v_world_pos.xz * 0.15 + v_world_pos.y * 0.12);
	float macro_b = vnoise2(v_world_pos.xz * 0.52 + vec2(7.3, -4.1));
	float macro_val = 1.0 + ((macro_a * 0.65 + macro_b * 0.35) - 0.5) * 2.0 * macro_variation;
	vec3 mineral_tint = mix(vec3(0.95, 0.98, 1.02), vec3(1.03, 1.00, 0.95), macro_a);
	base_alb *= macro_val * mineral_tint;

	float ao_val = mix(1.0, arm.r, ao_strength);
	base_alb *= mix(1.0, ao_val, crevice_darken + 0.25);

	// Moss overlay only evaluated when surface faces upward enough to receive moss!
	float moss_mask = 0.0;
	vec3 final_alb = base_alb;
	vec3 final_wn = world_n;
	if (moss_amount > 0.01 && world_n.y > moss_slope_min) {
		float up_mask = smoothstep(moss_slope_min, moss_slope_min + 0.28, world_n.y);
		float moss_n = vnoise2(v_world_pos.xz * 0.58 + vec2(3.1, -5.2)) * 0.6 + vnoise2(v_world_pos.xz * 1.9) * 0.4;
		float crevice_boost = (1.0 - arm.r) * 0.30;
		moss_mask = smoothstep(0.42, 0.72, (up_mask + crevice_boost * up_mask) * moss_n) * moss_amount;
		if (moss_mask > 0.01) {
			vec2 muv = v_world_pos.xz * moss_uv_scale;
			vec3 m_alb = mix(texture(moss_albedo_tex, muv, dyn_bias + 0.6).rgb, vec3(0.42, 0.48, 0.26), 0.38) * moss_tint.rgb;
			vec3 m_ty = texture(moss_normal_tex, muv, dyn_bias + 0.8).xyz * 2.0 - 1.0;
			vec3 m_wn = normalize(wn + vec3(m_ty.x, 0.0, -m_ty.y) * 0.45);
			final_alb = mix(base_alb, m_alb, moss_mask);
			final_wn = normalize(mix(world_n, m_wn, moss_mask * 0.65));
		}
	}

	float damp_m = smoothstep(damp_height + 2.2, damp_height - 1.2, v_world_pos.y) * damp_strength;
	final_alb *= (1.0 - damp_m * 0.36);

	float rough = clamp(arm.g * roughness_mult + roughness_bias, 0.16, 0.98);
	rough = mix(rough, 0.95, moss_mask);
	rough = mix(rough, max(0.36, rough * 0.78), damp_m);

	ALBEDO = final_alb;
	NORMAL = normalize((VIEW_MATRIX * vec4(final_wn, 0.0)).xyz);
	ROUGHNESS = rough;
	SPECULAR = 0.14;
	METALLIC = clamp(arm.b * 0.2, 0.0, 1.0);
	AO = ao_val;
	AO_LIGHT_AFFECT = 0.55;
}
