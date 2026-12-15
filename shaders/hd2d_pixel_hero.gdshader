shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Authentic 《逸剑风云决》 HD-2D Dot-Art Character Shader:
// - Crisp Nearest-Neighbor 96x96 pixel grid with TAA-resistant dark ink silhouette reinforcement
// - Delicate inner-top daylight rim separation + gentle shadow-floor bounce so characters stay crystal clear under shop eaves
// - Full genuine 3D directional sunlight, shadows & lantern light integration (zero neon sticker washout)
uniform sampler2D sprite_tex : source_color, filter_nearest, repeat_disable;
uniform vec4 mood_tint : source_color = vec4(0.99, 0.99, 0.98, 1.0);
uniform float wind_amount = 0.004;
uniform float wind_speed = 2.4;
uniform float breath = 0.0;
uniform float hover_bob = 0.0;
uniform float shadow_lift = 0.11;
uniform float outline_boost = 0.34;
uniform float top_rim_strength = 0.075;

void vertex() {
	VERTEX.y += hover_bob + breath * sin(TIME * 2.5) * max(VERTEX.y, 0.0);
	// Upward-tilted billboard normal -> smoothly receives overhead sun & sky fill without dark flat faces!
	NORMAL = normalize(vec3(0.0, 0.62, 0.78));
}

void fragment() {
	vec2 uv = UV;
	// Subtle pixel-quantized breeze sway on lower robes/ribbons (snapped to 96px dot grid!)
	float robe_mask = smoothstep(0.48, 0.92, uv.y);
	float sway = sin(TIME * wind_speed + uv.y * 4.2) * wind_amount * robe_mask;
	uv.x += floor(sway * 96.0 + 0.5) / 96.0;

	vec2 suv = clamp(uv, vec2(0.0), vec2(1.0));
	vec4 tex = texture(sprite_tex, suv);
	if (tex.a < 0.5) {
		discard;
	}

	// Exact 1-texel neighbor probes on the native sprite grid for crisp silhouette pop under TAA + AgX
	vec2 px = 1.0 / vec2(textureSize(sprite_tex, 0));
	float a_up    = (suv.y - px.y >= 0.0) ? texture(sprite_tex, suv + vec2(0.0, -px.y)).a : 0.0;
	float a_down  = (suv.y + px.y <= 1.0) ? texture(sprite_tex, suv + vec2(0.0,  px.y)).a : 0.0;
	float a_left  = (suv.x - px.x >= 0.0) ? texture(sprite_tex, suv + vec2(-px.x, 0.0)).a : 0.0;
	float a_right = (suv.x + px.x <= 1.0) ? texture(sprite_tex, suv + vec2( px.x, 0.0)).a : 0.0;
	float a_up2   = (suv.y - px.y * 2.0 >= 0.0) ? texture(sprite_tex, suv + vec2(0.0, -px.y * 2.0)).a : 0.0;

	float is_outer_edge = (a_up < 0.5 || a_down < 0.5 || a_left < 0.5 || a_right < 0.5) ? 1.0 : 0.0;
	float is_inner_top  = (is_outer_edge < 0.5 && a_up >= 0.5 && a_up2 < 0.5) ? 1.0 : 0.0;

	vec3 col = tex.rgb * mood_tint.rgb;
	// Subtle figure-ground color clarity lift (keeps robes/faces clean against weathered stone & timber)
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = clamp(mix(vec3(luma), col, 1.08), vec3(0.0), vec3(1.0));

	// Reinforce outer 1px dark-plum contour so TAA never washes out character edges
	col = mix(col, col * (1.0 - outline_boost), is_outer_edge);

	// Delicate warm sunlit rim on inner-top pixel of hair crown & shoulders (detaches cleanly from dark eaves)
	vec3 top_rim = vec3(1.0, 0.94, 0.80) * (top_rim_strength * is_inner_top);

	ALBEDO = col;
	ROUGHNESS = 0.90;
	METALLIC = 0.0;
	SPECULAR = 0.03;
	// Soft unshadowed daylight floor keeps NPCs/hero readable inside shop roofs while keeping 1px ink outline crisp!
	EMISSION = col * (shadow_lift * (1.0 - is_outer_edge * 0.78)) + top_rim;
}
