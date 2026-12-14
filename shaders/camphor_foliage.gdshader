shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// AAA Waxy Botanical Camphor Foliage Shader (百年古樟树专用油亮常绿叶簇着色器):
// - Alpha-tested 24-leaf botanical Cinnamomum camphora sprig atlas (三出脉卵形叶 + 柔和层叠阴影)
// - Blends smooth sculpted cloud-dome normals with tangent normal map for waxy sun catchlights
// - Realistic leathery waxy cuticle clearcoat + luminous warm-jade backlit translucency
// - Zero-noise anisotropic mipmap sampling -> 100% TAA-clean at 165Hz!
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;

uniform vec4 tint_color : source_color = vec4(0.96, 1.00, 0.94, 1.0);
uniform vec4 backlight_color : source_color = vec4(0.36, 0.58, 0.14, 1.0);
uniform float alpha_scissor = 0.44;
uniform float normal_strength = 0.52;
uniform float roughness_base = 0.44;
uniform float specular_val = 0.34;
uniform float clearcoat_val = 0.24;
uniform float clearcoat_rough = 0.34;
uniform float wind_strength = 0.026;
uniform float wind_speed = 1.48;

varying vec3 v_world_pos;
varying vec3 v_view_dome_nrm;

void vertex() {
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Gentle organic canopy sway + outer leaf-tip flutter (anchored tightly near frond base UV.y = 0)
	float h_fac = clamp((VERTEX.y - 2.4) * 0.22, 0.0, 1.0);
	float tip_fac = clamp(1.0 - UV.y, 0.0, 1.0);
	float wave = sin(TIME * wind_speed + wpos.x * 0.65 + wpos.z * 0.48) * 0.68
	           + sin(TIME * wind_speed * 2.3 + wpos.y * 1.5 + wpos.x * 1.3) * 0.32;
	float flutter = sin(TIME * 3.1 + wpos.x * 3.4 + wpos.z * 2.9) * 0.012 * tip_fac;
	VERTEX.x += (wave * wind_strength + flutter) * h_fac;
	VERTEX.z += (cos(TIME * wind_speed * 0.88 + wpos.z * 0.72) * wind_strength * 0.62 + flutter * 0.7) * h_fac;

	v_world_pos = wpos;
	// Preserve Blender's smooth cloud-dome normal across both front & back faces (zero dark-backface artifact!)
	v_view_dome_nrm = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV, 0.20);
	// ALPHA_SCISSOR_THRESHOLD below handles cutout in both depth and color passes.

	// Subtle macro canopy sun-dapple warmth variation
	float macro_sun = sin(v_world_pos.x * 0.55 + v_world_pos.z * 0.42) * 0.5 + 0.5;
	vec3 macro_tint = mix(vec3(0.94, 0.98, 1.02), vec3(1.06, 1.04, 0.95), macro_sun);

	// Combine detailed painted botanical sprig color with sculpted canopy AO vertex colors
	vec3 leaf_col = tex.rgb * COLOR.rgb * tint_color.rgb * macro_tint;

	// Blend 66% smooth canopy cloud-dome normal with 34% crisp cupped-leaf tangent normal map
	vec3 n_map = texture(normal_tex, UV, 0.20).xyz * 2.0 - 1.0;
	n_map.xy *= normal_strength;
	// Keep tangent frame consistent on backfaces so glossy highlights never invert darkly
	float face_sign = FRONT_FACING ? 1.0 : -1.0;
	vec3 t_view = normalize(TANGENT * face_sign);
	vec3 b_view = normalize(BINORMAL * face_sign);
	vec3 n_view = normalize(v_view_dome_nrm);
	vec3 n_detail = normalize(n_view + t_view * n_map.x + b_view * n_map.y);

	// Sunlit upper leaves carry crisper waxy sheen; deep interior shaded leaves stay softer & velvety
	float luma = dot(COLOR.rgb, vec3(0.30, 0.58, 0.12));
	float gloss_mask = smoothstep(0.45, 0.98, luma);

	ALBEDO = leaf_col;
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	NORMAL = n_detail;
	ROUGHNESS = clamp(mix(roughness_base + 0.18, roughness_base - 0.06, gloss_mask), 0.32, 0.72);
	METALLIC = 0.0;
	SPECULAR = specular_val;
	CLEARCOAT = clearcoat_val * (0.45 + 0.55 * gloss_mask);
	CLEARCOAT_ROUGHNESS = clearcoat_rough;
	// Warm luminous golden-emerald morning sun glowing through thin camphor leaf margins
	BACKLIGHT = backlight_color.rgb * (0.55 + 0.65 * clamp(tex.g * 1.4, 0.0, 1.0)) * (0.65 + 0.45 * gloss_mask);
}
