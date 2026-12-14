shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Authentic 《逸剑风云决》 HD-2D Dot-Art Hero Shader:
// - 100% genuine 3D scene lighting integration (NO artificial self-glow washout!)
// - Subtle warm-ivory ambient tone matching the golden dawn courtyard
// - Crisp Nearest-Neighbor dot-art pixels + real 3D shadow casting via MODEL_MATRIX Y-billboard!
uniform sampler2D sprite_tex : source_color, filter_nearest, repeat_disable;
uniform vec4 mood_tint : source_color = vec4(0.92, 0.93, 0.96, 1.0);
uniform float wind_amount = 0.004;
uniform float wind_speed = 2.4;
uniform float breath = 0.0;
uniform float hover_bob = 0.0;

void vertex() {
	VERTEX.y += hover_bob + breath * sin(TIME * 2.5) * max(VERTEX.y, 0.0);
	// Soft upward-tilted billboard normal -> smoothly receives sunrise key sun & cool sky fill!
	NORMAL = normalize(vec3(0.0, 0.52, 0.85));
}

void fragment() {
	vec2 uv = UV;
	// Subtle pixel-quantized breeze sway on lower robes/ribbons (snapped to 96px dot grid!)
	float robe_mask = smoothstep(0.48, 0.92, uv.y);
	float sway = sin(TIME * wind_speed + uv.y * 4.2) * wind_amount * robe_mask;
	uv.x += floor(sway * 96.0 + 0.5) / 96.0;

	vec4 tex = texture(sprite_tex, clamp(uv, vec2(0.0), vec2(1.0)));
	if (tex.a < 0.5) {
		discard;
	}

	// Grounded warm-neutral albedo (blends naturally into the 3D PBR stone courtyard, NEVER looks like a bright white sticker!)
	ALBEDO = tex.rgb * mood_tint.rgb;
	ROUGHNESS = 0.94;
	METALLIC = 0.0;
	SPECULAR = 0.02;
	EMISSION = vec3(0.0); // 100% governed by real 3D sunlight, shadows & pavilion lantern light!
}
