shader_type spatial;
render_mode blend_mix, depth_test_disabled, depth_draw_never, unshaded, cull_disabled;

// Reverse-Z Occlusion Reveal Silhouette for HD-2D Pixel Hero:
// - Completely invisible when hero is in clear view (scene_depth <= FRAGCOORD.z)
// - When hero walks behind Red Maples, Pavilion Pillars, or Dragon Stele, ONLY the occluded
//   pixels softly glow through with a crisp translucent celadon-jade pixel outline!
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D sprite_tex : source_color, filter_nearest, repeat_disable;
uniform float wind_amount = 0.004;
uniform float wind_speed = 2.4;
uniform float hover_bob = 0.0;

void vertex() {
	VERTEX.y += hover_bob;
}

void fragment() {
	vec2 uv = UV;
	float robe_mask = smoothstep(0.48, 0.92, uv.y);
	float sway = sin(TIME * wind_speed + uv.y * 4.2) * wind_amount * robe_mask;
	uv.x += floor(sway * 96.0 + 0.5) / 96.0;

	vec4 tex = texture(sprite_tex, clamp(uv, vec2(0.0), vec2(1.0)));
	if (tex.a < 0.5) {
		discard;
	}

	// Godot 4.3+ Forward+ Reverse-Z: closer occluder has LARGER depth value than hero FRAGCOORD.z!
	float scene_d = texture(depth_tex, SCREEN_UV).r;
	if (scene_d <= FRAGCOORD.z + 0.00018) {
		discard;
	}

	// Crisp 1-pixel dot-art silhouette contour detection on 96x96 grid
	float px = 1.0 / 96.0;
	float a_l = texture(sprite_tex, clamp(uv + vec2(-px, 0.0), vec2(0.0), vec2(1.0))).a;
	float a_r = texture(sprite_tex, clamp(uv + vec2( px, 0.0), vec2(0.0), vec2(1.0))).a;
	float a_u = texture(sprite_tex, clamp(uv + vec2(0.0, -px), vec2(0.0), vec2(1.0))).a;
	float a_d = texture(sprite_tex, clamp(uv + vec2(0.0,  px), vec2(0.0), vec2(1.0))).a;
	float is_rim = 1.0 - step(0.5, min(min(a_l, a_r), min(a_u, a_d)));

	vec3 fill_col = mix(tex.rgb * 0.65, vec3(0.32, 0.80, 0.72), 0.52);
	vec3 rim_col  = vec3(0.62, 0.98, 0.88);
	ALBEDO = mix(fill_col, rim_col, is_rim);
	ALPHA  = mix(0.38, 0.86, is_rim);
}
