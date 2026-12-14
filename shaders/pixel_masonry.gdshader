shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

// Unified Wandering-Sword 16-bit pixel dressed stone & anti-aliased mountain stairs shader.
// - Stair treads (half_run > 0.01): clean chiseled weathered granite blocks, smooth AA nosing & mortar seams (ZERO sawtooth!).
// - Vertical walls & balustrades: stone_masonry_wall.png cut-stone courses (0.0 mip bias -> zero diagonal shimmer!).
// - Inclined stair cheek stringers: smoothly softened dressed granite (no sawtooth diagonal brick zipper!).
// - Horizontal stone decks & caps: ws_pavilion_flagstone.png dressed imperial stone pavers!
instance uniform vec4 tread_frame = vec4(0.0); // centre xz, downhill half-run xz
instance uniform float tread_width = 0.0;
uniform sampler2D wash : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D masonry : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D top_pavers : source_color, filter_nearest_mipmap, repeat_enable;
varying vec3 local;
varying vec3 face;
varying vec3 world_p;

void vertex() {
	local = VERTEX;
	face = NORMAL;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(face);
	vec3 axis = abs(n);
	vec2 surface = axis.y > max(axis.x, axis.z) ? local.xz : (axis.x > axis.z ? local.zy : local.xy);
	float top = smoothstep(0.22, 0.94, n.y);
	float half_run = length(tread_frame.zw);

	if (half_run > 0.01) {
		vec2 down = tread_frame.zw / half_run;
		vec2 offset = local.xz - tread_frame.xy;
		float along = dot(offset, vec2(down.y, -down.x));
		float front = half_run - dot(offset, down);
		float course = floor(dot(tread_frame.xy, vec2(7.0, 13.0)));
		float variant = fract(course * 0.618034);

		// Authentic Wandering-Sword 16-bit hand-painted stone treads (ws_pavilion_flagstone) & chiseled stone risers (stone_masonry_wall)!
		// Let the hand-painted staggered stone block joints in the 16-bit textures lead naturally (ZERO duplicate vertical lines!).
		vec2 tread_uv = vec2(along * 0.44 + variant * 1.73 + course * 0.37, front * 0.56 + course * 0.29);
		vec3 tread_tex = texture(top_pavers, tread_uv).rgb;
		vec2 riser_uv = vec2(along * 0.56 + variant * 1.31 + course * 0.41, local.y * 0.92 + course * 0.19);
		vec3 riser_tex = texture(masonry, riser_uv).rgb * vec3(0.68, 0.71, 0.75);

		vec3 tread_col = tread_tex * vec3(0.95, 0.94, 0.91);
		vec3 riser_col = riser_tex;
		vec3 stone = mix(riser_col, tread_col, top);

		// Crisp weathered pale front nosing highlight (smoothly anti-aliased -> ZERO horizontal sawtooth!)
		float aa_front = max(0.014, 1.40 * fwidth(front));
		float lip = 1.0 - smoothstep(0.036 - aa_front, 0.036 + aa_front, front);
		stone = mix(stone, tread_col * 1.16 + vec3(0.04, 0.04, 0.03), lip * smoothstep(0.30, 0.78, n.y) * 0.65);

		// Subtle recessed edge shadow where step meets cheek stringers
		float side = tread_width * 0.5 - abs(along);
		float aa_side = max(0.016, 1.35 * fwidth(side));
		float border = 1.0 - smoothstep(0.10 - aa_side, 0.10 + aa_side, side);
		stone *= mix(1.0, 0.85, border * 0.70);

		ALBEDO = stone;
	} else {
		// Neutral mip bias (0.0) on carved walls & balustrades eliminates sawtooth diagonal edges!
		vec2 m_uv = surface * vec2(0.84, 0.94);
		vec3 brick = texture(masonry, m_uv).rgb;
		// Soften mortar contrast on inclined 24°-28° stair cheek slopes so diagonal stringers don't zipper!
		float inclined_cheek = smoothstep(0.16, 0.36, n.y) * (1.0 - smoothstep(0.72, 0.88, n.y));
		vec3 calm_stone = mix(vec3(0.42, 0.44, 0.44), brick, 0.38);
		vec3 wall_stone = mix(brick, calm_stone, inclined_cheek * 0.85);

		// Horizontal stone platforms (Pavilion interior deck, balustrade top caps) use refined Wandering-Sword flagstones!
		vec2 p_uv = world_p.xz * 0.42;
		vec3 top_cap = texture(top_pavers, p_uv).rgb;
		vec3 stone = mix(wall_stone, top_cap, smoothstep(0.62, 0.86, n.y));
		vec3 stone_tone = mix(vec3(0.76, 0.78, 0.81), vec3(0.96, 0.95, 0.91), top);

		// Subtle grounded base AO near local y=0 (anchors curbs, plinths & piers cleanly onto stone streets!)
		float base_ao = mix(0.80, 1.0, smoothstep(-0.02, 0.26, local.y));
		float fres = pow(1.0 - max(dot(normalize(NORMAL), VIEW), 0.0), 3.4);
		ALBEDO = stone * stone_tone * base_ao * (1.0 - 0.20 * fres);
	}
	ROUGHNESS = 0.92;
}
