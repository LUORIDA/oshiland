shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Authentic 《八方旅人2》 / 《逸剑风云决》 HD-2D Dot-Art Character Shader (v2):
// - Resolution-agnostic Nearest-Neighbor pixel grid (auto-snaps to native 64x80 / 80x80 / 96x96 textureSize)
// - Optional 2D Tangent-Space Sprite Normal Map (cylindrical torso/head + cloth fold relief) for real 3D sun/lantern/sword-qi shading!
// - TAA-resistant dark ink silhouette reinforcement + gentle shadow-floor bounce under shop eaves
uniform sampler2D sprite_tex : source_color, filter_nearest, repeat_disable;
uniform vec4 sprite_region = vec4(0.0, 0.0, 1.0, 1.0);
uniform sampler2D normal_tex : hint_normal, filter_nearest, repeat_disable;
uniform bool use_normal_map = false;
uniform float normal_strength = 0.62;
uniform vec4 mood_tint : source_color = vec4(0.99, 0.99, 0.98, 1.0);
uniform float wind_amount = 0.004;
uniform float wind_speed = 2.4;
uniform float breath = 0.0;
uniform float hover_bob = 0.0;
uniform float shadow_lift = 0.065;
uniform float outline_boost = 0.44;
uniform float top_rim_strength = 0.055;
uniform float flash_amount = 0.0;
uniform vec3 flash_color : source_color = vec3(1.0, 0.96, 0.88);
uniform float foot_depth_scale = 0.0;
uniform float stair_foot_lift = 0.0;
uniform vec2 shadow_ray_yz = vec2(-0.809, -0.588);
instance uniform float is_shadow_proxy = 0.0;

varying vec3 base_n_view;
varying vec3 tan_view;
varying vec3 bitan_view;

void vertex() {
	float base_y = VERTEX.y;
	VERTEX.y += hover_bob + breath * sin(TIME * 2.5) * max(VERTEX.y, 0.0);
	if (is_shadow_proxy > 0.5) {
		// 阴影代理：脚底保持在地面上方不埋地，中上部沿太阳射线后移避开可见面片，消除断影与自阴影。
		float d = clamp(base_y / max(0.20, -shadow_ray_yz.y), 0.0, 0.34);
		VERTEX.z += shadow_ray_yz.x * d - 0.04;
		VERTEX.y += shadow_ray_yz.y * d;
	} else if (foot_depth_scale > 0.001 && PROJECTION_MATRIX[3][3] < 0.5) {
		// 主角面片：在顶点阶段将脚底与阶梯踏面余量区域沿视线前移，
		// 保持屏幕投影不变，同时让脚尖脱离石板地板阴影与接触影遮挡，且水平前移 < 0.32m 胶囊半径。
		float foot_depth_m = max(0.0, stair_foot_lift - base_y) * 2.508;
		float sole_eps = 0.072 * (1.0 - smoothstep(-0.02, 0.18, base_y));
		float pull_m = min((foot_depth_m + sole_eps) * foot_depth_scale, 0.335);
		if (pull_m > 0.0005) {
			vec3 view_v = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
			float view_dist = max(length(view_v), 0.1);
			vec3 view_pulled = view_v * max(0.05, 1.0 - pull_m / view_dist);
			VERTEX = (inverse(MODELVIEW_MATRIX) * vec4(view_pulled, 1.0)).xyz;
		}
	}
	// Upward-tilted billboard normal -> smoothly receives overhead sun & sky fill without dark flat faces!
	vec3 base_n = normalize(vec3(0.0, 0.52, 0.85));
	NORMAL = base_n;
	base_n_view = normalize((MODELVIEW_MATRIX * vec4(base_n, 0.0)).xyz);
	tan_view = (MODELVIEW_MATRIX * vec4(TANGENT, 0.0)).xyz;
	bitan_view = (MODELVIEW_MATRIX * vec4(BINORMAL, 0.0)).xyz;
}

void fragment() {
	vec2 tex_sz = vec2(textureSize(sprite_tex, 0));
	vec2 uv = UV;
	// Subtle pixel-quantized breeze sway on lower robes/ribbons (snapped strictly to native dot grid!)
	float robe_mask = smoothstep(0.50, 0.92, uv.y);
	float sway = sin(TIME * wind_speed + uv.y * 4.2) * wind_amount * robe_mask;
	float frame_width = tex_sz.x * sprite_region.z;
	uv.x += floor(sway * frame_width + 0.5) / frame_width;

	// 先在单帧内计算衣摆，再映射到图集。半个纹素的边距避免采到相邻帧。
	vec2 margin = 0.5 / (tex_sz * sprite_region.zw);
	vec2 suv = sprite_region.xy + clamp(uv, margin, vec2(1.0) - margin) * sprite_region.zw;
	vec4 tex = texture(sprite_tex, suv);
	if (tex.a < 0.5) {
		discard;
	}

	// Exact 1-texel neighbor probes on the native sprite grid for crisp silhouette pop under TAA + AgX
	vec2 px = 1.0 / tex_sz;
	float a_up    = (suv.y - px.y >= 0.0) ? texture(sprite_tex, suv + vec2(0.0, -px.y)).a : 0.0;
	float a_down  = (suv.y + px.y <= 1.0) ? texture(sprite_tex, suv + vec2(0.0,  px.y)).a : 0.0;
	float a_left  = (suv.x - px.x >= 0.0) ? texture(sprite_tex, suv + vec2(-px.x, 0.0)).a : 0.0;
	float a_right = (suv.x + px.x <= 1.0) ? texture(sprite_tex, suv + vec2( px.x, 0.0)).a : 0.0;
	float a_up2   = (suv.y - px.y * 2.0 >= 0.0) ? texture(sprite_tex, suv + vec2(0.0, -px.y * 2.0)).a : 0.0;

	float is_outer_edge = (a_up < 0.5 || a_down < 0.5 || a_left < 0.5 || a_right < 0.5) ? 1.0 : 0.0;
	float is_inner_top  = (is_outer_edge < 0.5 && a_up >= 0.5 && a_up2 < 0.5) ? 1.0 : 0.0;

	vec3 col = tex.rgb * mood_tint.rgb;
	// 主角图集的衣料已经有彩绘明暗，留出日光和灯笼照亮受光面的余量。
	bool painted = sprite_region.z < 1.0;
	// Subtle figure-ground color clarity lift + highlight rolloff so sunlit ivory robes keep crisp fold & cloud-hem contrast under AgX!
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = clamp(mix(vec3(luma), col, painted ? 0.96 : 1.12), vec3(0.0), vec3(1.0));
	if (painted) {
		col *= vec3(0.88, 0.85, 0.80);
	}
	col *= mix(1.0, 0.84, smoothstep(0.58, 0.92, luma));

	// Reinforce outer 1px dark-plum contour so TAA never washes out character edges
	col = mix(col, col * (1.0 - outline_boost), is_outer_edge);

	// Delicate warm sunlit rim on inner-top pixel of hair crown & shoulders (detaches cleanly from dark eaves)
	vec3 top_rim = vec3(1.0, 0.94, 0.80) * (top_rim_strength * is_inner_top);
	if (painted) {
		top_rim *= 0.22;
	}

	if (use_normal_map) {
		vec3 N = normalize(base_n_view);
		vec3 nm = texture(normal_tex, suv).rgb * 2.0 - 1.0;
		// Orthonormal view-space frame: T along +U (right), B_up along -V (up, matching OpenGL +G normal)
		vec3 T = tan_view - N * dot(tan_view, N);
		float t_len = length(T);
		T = (t_len > 1e-4) ? (T / t_len) : normalize(cross(abs(N.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0), N));
		vec3 B_up = -bitan_view;
		B_up = B_up - N * dot(B_up, N);
		float b_len = length(B_up);
		B_up = (b_len > 1e-4) ? (B_up / b_len) : normalize(cross(N, T));
		// Keep outer 1px ink outline crisp without noisy tangent tilt
		float n_amt = normal_strength * (1.0 - is_outer_edge * 0.70);
		if (painted) {
			// 导出法线的绿色正方向是人物头顶。保留部分面板法线，避免转身时半边脸全黑。
			B_up = normalize(cross(N, T));
			n_amt *= 0.68;
		}
		NORMAL = normalize(N + (T * nm.x + B_up * nm.y) * n_amt);
	}

	ALBEDO = mix(col, flash_color, clamp(flash_amount, 0.0, 1.0));
	ROUGHNESS = 0.88;
	METALLIC = 0.0;
	SPECULAR = 0.04;
	// Soft unshadowed daylight floor keeps NPCs/hero readable inside shop roofs while keeping 1px ink outline crisp!
	float fill = painted ? 0.018 : shadow_lift;
	EMISSION = col * (fill * (1.0 - is_outer_edge * 0.78)) + top_rim + flash_color * (flash_amount * 1.15);
}
