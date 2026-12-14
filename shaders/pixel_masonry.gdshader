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
		surface = vec2(along, mix(local.y, front, top) + variant * 3.0);

		// Staggered chiseled granite step blocks (3-4 dressed blocks across stair width, matching ws_steam_09.jpg!)
		float block_w = 0.88;
		float block_u = along / block_w + 0.35 + step(0.5, variant) * 0.42;
		float block_id = floor(block_u);
		float block_hash = fract(sin(block_id * 127.1 + course * 311.7) * 43758.5453);

		// Restrained weathered stone tread + cool deep shadow riser (ZERO harsh aliased lines!)
		vec3 tread_col = mix(vec3(0.215, 0.228, 0.225), vec3(0.275, 0.275, 0.258), block_hash);
		vec3 riser_col = mix(vec3(0.112, 0.126, 0.136), vec3(0.145, 0.156, 0.162), block_hash);
		vec3 stone = mix(riser_col, tread_col, top);

		// Neutral mip bias (0.0) prevents diagonal stair aliasing/shimmer!
		float ink = texture(wash, surface * vec2(0.42, 0.62)).g;
		stone *= 0.88 + ink * 0.24;

		// Softly anti-aliased worn pale granite front nosing lip (smooth transition -> ZERO horizontal sawtooth!)
		float aa_front = max(0.016, 1.45 * fwidth(front));
		float lip = 1.0 - smoothstep(0.042 - aa_front, 0.042 + aa_front, front);
		stone = mix(stone, vec3(0.365, 0.360, 0.325), lip * smoothstep(0.28, 0.72, n.y) * 0.82);

		// Subtle overhang shadow band directly beneath step lip on riser face
		float riser_ao = (1.0 - top) * smoothstep(0.24, 0.0, fract(local.y * 4.5));
		stone *= mix(1.0, 0.78, riser_ao * 0.60);

		// Subtle darker outer curb stone flank (NO razor-thin shimmering gold/white edge lines!)
		float side = tread_width * 0.5 - abs(along);
		float aa_side = max(0.018, 1.45 * fwidth(side));
		float border = 1.0 - smoothstep(0.15 - aa_side, 0.15 + aa_side, side);
		stone = mix(stone, vec3(0.145, 0.165, 0.170), border * 0.55);

		// Smooth anti-aliased block-to-block mortar joint across each stair tread
		float seam = abs(fract(block_u) - 0.5) * block_w;
		float aa_seam = max(0.014, 1.45 * fwidth(along));
		float joint_mask = (1.0 - border) * (1.0 - smoothstep(0.004, 0.012 + aa_seam, seam));
		stone *= 1.0 - 0.34 * joint_mask;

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
