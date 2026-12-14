shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

// Unified 16-bit pixel dressed stone & chiseled mountain stairs shader.
// - Stair treads (half_run > 0.01): crisp dark-slate chiseled granite treads, pale worn nosing, dark shadow risers & carved side trim.
// - All other carved stonework (plinths, curbs, piers, walls, pavilion terrace): ChatGPT-painted stone_masonry_wall.png pixel blocks + grounded base AO!
instance uniform vec4 tread_frame = vec4(0.0); // centre xz, downhill half-run xz
instance uniform float tread_width = 0.0;
uniform sampler2D wash : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D masonry : source_color, filter_nearest_mipmap, repeat_enable;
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

		// Weathered Wandering-Sword dark-slate granite stair riser + worn warm-grey tread + crisp pale nosing lip!
		vec3 stone = mix(vec3(0.115, 0.130, 0.148), vec3(0.255, 0.268, 0.270), top);
		stone *= 0.93 + 0.12 * variant;
		// Subtle hand-chiseled pixel granite grain from wash + stone_masonry_wall
		float ink = texture(wash, surface * vec2(0.45, 0.68)).g;
		vec3 grain_tex = texture(masonry, surface * vec2(0.55, 0.85), -0.35).rgb;
		stone *= mix(0.82 + ink * 0.34, dot(grain_tex, vec3(0.333)) * 1.45, 0.42);

		float aa = max(0.003, 0.55 * fwidth(front));
		float lip = 1.0 - smoothstep(0.049 - aa, 0.049 + aa, front);
		stone = mix(stone, vec3(0.45, 0.44, 0.39), lip * smoothstep(0.14, 0.60, n.y));
		// Deep overhang shadow line right below top of riser
		float riser_shade = (1.0 - top) * smoothstep(0.25, 0.0, fract(local.y * 4.5));
		stone *= mix(1.0, 0.72, riser_shade * 0.55);

		float side = tread_width * 0.5 - abs(along);
		float border = 1.0 - smoothstep(0.16, 0.19, side);
		stone = mix(stone, vec3(0.088, 0.135, 0.142), border * 0.74);
		float trim = 1.0 - smoothstep(0.008, 0.023, abs(abs(side - 0.122) - 0.048));
		vec2 key = floor(vec2(side - 0.122, front - 0.23) * 64.0 + 0.5);
		float diamond = float(abs(key.x) + abs(key.y) * 0.5 <= 2.0);
		stone = mix(stone, vec3(0.46, 0.40, 0.27), top * max(trim, diamond) * 0.78);

		float seam = abs(fract(along / 1.22 + 0.37 + step(0.5, variant) * 0.26) - 0.5) * 1.22;
		float width = max(0.003, 0.5 * fwidth(along));
		stone *= 1.0 - 0.28 * (1.0 - border) * (1.0 - smoothstep(0.002, 0.012 + width, seam)) * min(1.0, 0.014 / width);
		ALBEDO = stone;
	} else {
		// Hand-painted 16-bit dressed pixel stone masonry (stone_masonry_wall.png) for curbs, plinths, piers & terrace!
		vec2 m_uv = surface * vec2(0.82, 0.92);
		vec3 brick = texture(masonry, m_uv, -0.35).rgb;
		// Top faces show cleaner dressed slab stone (softened mortar contrast) with sunlit warm dove highlight
		vec3 flat_slab = texture(masonry, vec2(fract(surface.x * 0.45) * 0.44 + 0.05, fract(surface.y * 0.45) * 0.18 + 0.04), -0.35).rgb;
		vec3 stone = mix(brick, flat_slab, top * 0.62);
		vec3 stone_tone = mix(vec3(0.73, 0.74, 0.79), vec3(0.89, 0.87, 0.82), top);
		// Subtle grounded base AO near local y=0 (anchors curbs, plinths & piers onto bluestone streets!)
		float base_ao = mix(0.78, 1.0, smoothstep(-0.02, 0.26, local.y));
		float fres = pow(1.0 - max(dot(normalize(NORMAL), VIEW), 0.0), 3.2);
		ALBEDO = stone * stone_tone * base_ao * (1.0 - 0.24 * fres);
	}
	ROUGHNESS = 0.92;
}
