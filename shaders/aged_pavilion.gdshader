shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Real CC0 Photoscanned Wood / Lacquer / Glazed Ceramic / Antique Metal PBR Shader for the Pavilion!
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_tex : filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 base_tint : source_color = vec4(0.55, 0.14, 0.09, 1.0);
uniform vec4 wear_tint : source_color = vec4(0.32, 0.16, 0.10, 1.0);
uniform float tint_blend = 0.68; // 0 = pure texture color, 1 = pure multiply tint
uniform float uv_scale = 0.85;
uniform float normal_strength = 0.85;
uniform float roughness_min = 0.32;
uniform float roughness_max = 0.78;
uniform float metallic_val = 0.0;
uniform float clearcoat_val = 0.0;
uniform float clearcoat_rough = 0.25;
uniform float wear_amount = 0.28;
uniform float moss_roof_amount = 0.0;

uniform bool woven_border = false;
varying vec3 cloth_pos;
varying vec3 v_world_pos;
varying vec3 v_world_nrm;

void vertex() {
	cloth_pos = VERTEX;
	// The middle of each canopy breathes in the wind. Tied corners stay fixed.
	if (woven_border && VERTEX.y > 2.0) {
		float slack = (1.0 - smoothstep(0.7, 1.45, abs(VERTEX.x))) * smoothstep(0.18, 0.90, abs(VERTEX.z));
		float phase = TIME * 1.65 + MODEL_MATRIX[3].x + VERTEX.x * 2.2;
		VERTEX.y += 0.022 * slack * (sin(phase) + 0.32 * sin(phase * 2.3));
	}
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float vnoise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	return mix(
		mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
		mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y),
		f.z
	);
}

// Vertical wood grain alignment on vertical walls/pillars (rotates X/Z projections 90 deg!)
uniform bool vertical_grain = false;

vec2 sample_projection(vec2 uv, vec2 dx, vec2 dy, float weight, inout vec3 albedo, inout vec3 arm) {
	albedo += textureGrad(albedo_tex, uv, dx, dy).rgb * weight;
	arm += textureGrad(arm_tex, uv, dx, dy).rgb * weight;
	return (textureGrad(normal_tex, uv, dx, dy).xy * 2.0 - 1.0) * (normal_strength * weight);
}

void fragment() {
	vec3 wn = normalize(v_world_nrm);
	vec3 axis = abs(wn);
	vec3 axis_sq = axis * axis;
	vec3 w = axis_sq * axis_sq * axis;
	w /= max(0.0001, w.x + w.y + w.z);

	vec3 tp = v_world_pos * uv_scale;
	// Beams and plank faces often have a zero-weight projection. Keep explicit
	// gradients so sampling stays anisotropic across faces and bevel boundaries.
	vec3 dx = dFdx(tp);
	vec3 dy = dFdy(tp);
	vec3 tex_alb = vec3(0.0);
	vec3 arm = vec3(0.0);
	vec3 normal_delta = vec3(0.0);
	if (w.x > 0.0) {
		vec2 n = sample_projection(vertical_grain ? tp.yz : tp.zy,
			vertical_grain ? dx.yz : dx.zy, vertical_grain ? dy.yz : dy.zy, w.x, tex_alb, arm);
		n = vertical_grain ? n.yx : n;
		normal_delta += vec3(0.0, n.y, n.x * sign(wn.x));
	}
	if (w.y > 0.0) {
		vec2 n = sample_projection(tp.xz, dx.xz, dy.xz, w.y, tex_alb, arm);
		normal_delta += vec3(n.x, 0.0, n.y * -sign(wn.y));
	}
	if (w.z > 0.0) {
		vec2 n = sample_projection(vertical_grain ? tp.yx : tp.xy,
			vertical_grain ? dx.yx : dx.xy, vertical_grain ? dy.yx : dy.xy, w.z, tex_alb, arm);
		n = vertical_grain ? n.yx : n;
		normal_delta += vec3(n.x * sign(wn.z), n.y, 0.0);
	}

	// Preserve fine scanned luma/grain while faithfully applying ancient Chinese lacquer/jade-glaze/gold color!
	float tex_luma = dot(tex_alb, vec3(0.299, 0.587, 0.114));
	float grain = mix(0.72, 1.22, clamp(tex_luma * 1.35, 0.0, 1.0));
	vec3 col_tinted = mix(tex_alb * base_tint.rgb * 1.4, base_tint.rgb * grain, tint_blend);

	// Organic aging & weather wear (breaks uniform brand-new CG look!)
	float age_n = vnoise3(v_world_pos * 1.15) * 0.65 + vnoise3(v_world_pos * 3.4) * 0.35;
	float wear_m = smoothstep(0.45, 0.82, age_n) * wear_amount;
	vec3 final_alb = mix(col_tinted, wear_tint.rgb * grain, wear_m);

	// Subtle temple roof moss patina in tile valleys on upward roof slopes
	if (moss_roof_amount > 0.01) {
		float r_moss = smoothstep(0.42, 0.78, wn.y * (0.55 + 0.55 * age_n) * (1.25 - arm.r * 0.55)) * moss_roof_amount;
		final_alb = mix(final_alb, vec3(0.18, 0.29, 0.12), r_moss);
	}

	// Double selvedge with a lozenge weave on the sloping canopy panels.
	if (woven_border && cloth_pos.y > 2.0) {
		float edge = abs(cloth_pos.x);
		float band = abs(edge - 1.32);
		float aa = max(0.004, fwidth(edge));
		float hem = 1.0 - smoothstep(0.009, 0.009 + aa, abs(band - 0.089));
		float along = abs(fract(cloth_pos.z * 5.0 + 0.5) - 0.5);
		float diamond = abs(band + along * 0.16 - 0.057);
		float stitch = 1.0 - smoothstep(0.008, 0.008 + aa, diamond);
		vec3 thread = mix(vec3(0.56, 0.40, 0.23), vec3(0.085, 0.11, 0.13), step(0.27, base_tint.r));
		final_alb = mix(final_alb, thread * grain, max(hem, stitch) * 0.72);
	}

	// Multiply real scanned AO
	final_alb *= mix(0.62, 1.0, arm.r);

	vec3 final_wn = normalize(wn + normal_delta);
	float rough = mix(roughness_min, roughness_max, clamp(arm.g * 0.75 + wear_m * 0.45, 0.0, 1.0));

	ALBEDO = final_alb;
	NORMAL = normalize((VIEW_MATRIX * vec4(final_wn, 0.0)).xyz);
	ROUGHNESS = rough;
	METALLIC = metallic_val * (1.0 - wear_m * 0.35);
	CLEARCOAT = clearcoat_val * (1.0 - wear_m * 0.75);
	CLEARCOAT_ROUGHNESS = clearcoat_rough;
	AO = arm.r;
	AO_LIGHT_AFFECT = 0.7;
}
