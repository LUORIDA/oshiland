shader_type spatial;
render_mode blend_mix, depth_test_disabled, depth_draw_never, unshaded, cull_disabled;

// Reverse-Z Occlusion Reveal Silhouette for HD-2D Pixel Hero:
// - Completely invisible when hero is in clear view (scene_depth <= FRAGCOORD.z)
// - When hero walks behind Red Maples, Pavilion Pillars, or Dragon Stele, ONLY the occluded
//   pixels softly glow through with a crisp translucent celadon-jade pixel outline!
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D sprite_tex : source_color, filter_nearest, repeat_disable;
uniform vec4 sprite_region = vec4(0.0, 0.0, 1.0, 1.0);
uniform float wind_amount = 0.004;
uniform float wind_speed = 2.4;
uniform float hover_bob = 0.0;
uniform float foot_depth_scale = 0.0;
uniform float stair_foot_lift = 0.0;

void vertex() {
	float base_y = VERTEX.y;
	VERTEX.y += hover_bob;
	if (foot_depth_scale > 0.001 && PROJECTION_MATRIX[3][3] < 0.5) {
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
}

void fragment() {
	vec2 tex_sz = vec2(textureSize(sprite_tex, 0));
	vec2 uv = UV;
	float robe_mask = smoothstep(0.50, 0.92, uv.y);
	float sway = sin(TIME * wind_speed + uv.y * 4.2) * wind_amount * robe_mask;
	float frame_width = tex_sz.x * sprite_region.z;
	uv.x += floor(sway * frame_width + 0.5) / frame_width;
	vec2 margin = 0.5 / (tex_sz * sprite_region.zw);
	uv = sprite_region.xy + clamp(uv, margin, vec2(1.0) - margin) * sprite_region.zw;

	vec4 tex = texture(sprite_tex, clamp(uv, vec2(0.0), vec2(1.0)));
	if (tex.a < 0.5) {
		discard;
	}

	// Godot 4.3+ Forward+ Reverse-Z: closer occluder has LARGER depth value than hero FRAGCOORD.z!
	float scene_d = texture(depth_tex, SCREEN_UV).r;
	if (scene_d <= FRAGCOORD.z + 0.00018) {
		discard;
	}

	// Crisp 1-pixel dot-art silhouette contour detection on native sprite grid
	vec2 px = 1.0 / tex_sz;
	float a_l = texture(sprite_tex, clamp(uv + vec2(-px.x, 0.0), vec2(0.0), vec2(1.0))).a;
	float a_r = texture(sprite_tex, clamp(uv + vec2( px.x, 0.0), vec2(0.0), vec2(1.0))).a;
	float a_u = texture(sprite_tex, clamp(uv + vec2(0.0, -px.y), vec2(0.0), vec2(1.0))).a;
	float a_d = texture(sprite_tex, clamp(uv + vec2(0.0,  px.y), vec2(0.0), vec2(1.0))).a;
	float is_rim = 1.0 - step(0.5, min(min(a_l, a_r), min(a_u, a_d)));

	vec3 fill_col = mix(tex.rgb * 0.65, vec3(0.32, 0.80, 0.72), 0.52);
	vec3 rim_col  = vec3(0.62, 0.98, 0.88);
	ALBEDO = mix(fill_col, rim_col, is_rim);
	ALPHA  = mix(0.38, 0.86, is_rim);
}
