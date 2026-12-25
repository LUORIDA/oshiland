shader_type spatial;
render_mode blend_mix, unshaded, depth_test_disabled, depth_draw_never, cull_disabled;

// True Zero-Copy 《逸剑风云决》 HD-2D / 三渲二 1px Ink-Wash Edge Accent
// Uses pure alpha-blend (NO hint_screen_texture copy!), so transparent jade water & waterfall
// render 100% untouched while every opaque roof, stone step, pillar, beam & rock gets crisp 1px ink contours!
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D norm_tex  : hint_normal_roughness_texture, filter_nearest;
uniform float depth_threshold = 0.018;
uniform float normal_threshold = 0.36;
uniform float ink_strength = 0.34;
uniform vec3 ink_color : source_color = vec3(0.06, 0.07, 0.06);

float linear_depth(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
	vec3 ndc = vec3(uv * 2.0 - 1.0, d);
	vec4 view = inv_proj * vec4(ndc, 1.0);
	return -view.z / max(view.w, 1e-5);
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	vec2 px = 1.0 / VIEWPORT_SIZE;
	float dc = linear_depth(SCREEN_UV, INV_PROJECTION_MATRIX);
	float dist_fade = 1.0 - smoothstep(42.0, 68.0, dc);

	float dl = linear_depth(SCREEN_UV - vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float dr = linear_depth(SCREEN_UV + vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float du = linear_depth(SCREEN_UV - vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float dd = linear_depth(SCREEN_UV + vec2(0.0, px.y), INV_PROJECTION_MATRIX);

	float d_diff = max(max(abs(dc - dl), abs(dc - dr)), max(abs(dc - du), abs(dc - dd))) / max(dc, 1.0);
	float d_edge = smoothstep(depth_threshold, depth_threshold * 2.4, d_diff);

	vec3 nc = texture(norm_tex, SCREEN_UV).xyz * 2.0 - 1.0;
	vec3 nl = texture(norm_tex, SCREEN_UV - vec2(px.x, 0.0)).xyz * 2.0 - 1.0;
	vec3 nr = texture(norm_tex, SCREEN_UV + vec2(px.x, 0.0)).xyz * 2.0 - 1.0;
	vec3 nu = texture(norm_tex, SCREEN_UV - vec2(0.0, px.y)).xyz * 2.0 - 1.0;
	vec3 nd = texture(norm_tex, SCREEN_UV + vec2(0.0, px.y)).xyz * 2.0 - 1.0;
	float n_diff = max(max(length(nc - nl), length(nc - nr)), max(length(nc - nu), length(nc - nd)));
	float n_edge = smoothstep(normal_threshold, normal_threshold * 2.2, n_diff) * 0.55;

	float sky_mask = step(dc, 220.0);
	float edge = clamp(max(d_edge, n_edge), 0.0, 1.0) * dist_fade * sky_mask;

	ALBEDO = ink_color;
	ALPHA = edge * ink_strength;
}
