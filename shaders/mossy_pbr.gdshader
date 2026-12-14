shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Real CC0 Photoscanned Tree Bark PBR (Poly Haven: Diffuse + NormalGL + ARM) + Real Textured Moss Overlay!
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 tint_color : source_color = vec4(1.0, 0.96, 0.92, 1.0);
uniform vec4 moss_tint : source_color = vec4(0.50, 0.68, 0.30, 1.0);
uniform float uv_scale = 0.85;
uniform float moss_uv_scale = 0.95;
uniform float normal_strength = 0.82;
uniform float moss_max_height = 1.45;
uniform float moss_strength = 0.65;
uniform float tex_mip_bias = 0.75;

varying vec3 v_local_pos;
varying vec3 v_local_nrm;
varying vec3 v_world_pos;
varying vec3 v_world_nrm;

void vertex() {
	v_local_pos = VERTEX;
	v_local_nrm = NORMAL;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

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
	vec3 nx = vec3(0.0, tx.y, tx.x);
	vec3 ny = vec3(ty.x, 0.0, ty.y);
	vec3 nz = vec3(tz.x, tz.y, 0.0);
	nx.z *= sign(wn.x);
	ny.z *= -sign(wn.y);
	nz.x *= sign(wn.z);
	return normalize(wn + (nx * w.x + ny * w.y + nz * w.z));
}

void fragment() {
	vec3 wn = normalize(v_world_nrm);
	vec3 w = pow(abs(wn), vec3(4.5));
	w /= max(0.0001, w.x + w.y + w.z);

	vec3 tp = v_local_pos * uv_scale;
	vec3 alb = triplanar_rgb(albedo_tex, tp, w, tex_mip_bias) * tint_color.rgb;
	vec3 arm = triplanar_rgb(arm_tex, tp, w, tex_mip_bias);

	// Subtle bark furrow depth darkening from scanned AO
	alb *= mix(0.68, 1.03, arm.r);

	// Real textured mountain moss ONLY on lower roots & upward crevices (fast 2D noise, skip moss taps when mask==0!)
	float low_zone = clamp(1.0 - v_local_pos.y / max(0.1, moss_max_height), 0.0, 1.0);
	float up_crevice = clamp(normalize(v_local_nrm).y, 0.0, 1.0);
	vec2 np = v_local_pos.xz + vec2(v_local_pos.y * 0.75, -v_local_pos.y * 0.45);
	float patch_n = vnoise2(np * 2.2) * 0.65 + vnoise2(np * 5.8) * 0.35;
	float m_raw = (low_zone * 0.85 + low_zone * up_crevice * 0.65 + up_crevice * 0.14) * patch_n;
	float m_mask = smoothstep(0.36, 0.70, m_raw) * moss_strength;

	vec3 bark_wn = triplanar_world_normal(normal_tex, tp, wn, w, normal_strength, tex_mip_bias + 0.35);
	vec3 final_alb = alb;
	vec3 final_wn = bark_wn;
	if (m_mask > 0.01) {
		vec3 mp = v_local_pos * moss_uv_scale;
		vec3 m_alb = mix(triplanar_rgb(moss_albedo_tex, mp, w, tex_mip_bias + 0.5), vec3(0.40, 0.48, 0.25), 0.35) * moss_tint.rgb;
		vec3 moss_wn = triplanar_world_normal(moss_normal_tex, mp, wn, w, 0.45, tex_mip_bias + 0.6);
		final_alb = mix(alb, m_alb, m_mask);
		final_wn = normalize(mix(bark_wn, moss_wn, m_mask * 0.65));
	}

	ALBEDO = final_alb;
	NORMAL = normalize((VIEW_MATRIX * vec4(final_wn, 0.0)).xyz);
	ROUGHNESS = mix(clamp(arm.g * 0.95 + 0.10, 0.55, 0.96), 0.96, m_mask);
	SPECULAR = 0.12;
	METALLIC = 0.0;
	AO = arm.r;
	AO_LIGHT_AFFECT = 0.58;
}
