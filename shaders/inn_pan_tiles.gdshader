shader_type spatial;
render_mode cull_back, diffuse_lambert;

uniform sampler2D tiles : source_color, filter_nearest_mipmap, repeat_enable;
uniform bool use_mesh_uv = false;
varying vec3 local;
varying vec3 face;

void vertex() {
	local = VERTEX;
	face = NORMAL;
}

void fragment() {
	vec3 edge = mix(vec3(0.048,0.058,0.076),vec3(0.155,0.18,0.20),max(face.y,0.0));
	if (use_mesh_uv) {
		float cap = float(UV.x < -0.5);
		vec3 clay = texture(tiles, UV, -0.25).rgb;
		float painted = (1.0 - cap) * smoothstep(0.04, 0.42, face.y);
		ALBEDO = mix(edge, clay, painted);
		ROUGHNESS = 0.86;
		SPECULAR = 0.10;
	} else {
		// build_market_inn.py: 29 runs by 9 courses on each slope, 27 by 3 on the porch.
		// One painted repeat contains four convex caps and four overlapping lips.
		bool porch = local.y < 4.0;
		float span = porch ? 8.38 : 8.92;
		float runs = porch ? 27.0 : 29.0;
		float across = (local.x / span + 0.5) * runs;
		float down = porch ? (local.z - 2.38) * (3.0 / 1.22) : abs(local.z) * (9.0 / 3.84);
		vec2 uv = (vec2(across, down) - vec2(0.17, 0.11)) * 0.25;
		vec3 clay = texture(tiles, uv, -0.25).rgb;
		// Keep the solid ridge, verge and end faces free of stretched tile bands.
		float cap = float(abs(local.x) > span * 0.5 - 0.076 || (!porch && abs(local.z) < 0.16));
		float painted = (1.0 - cap) * smoothstep(0.04, 0.42, face.y);
		ALBEDO = mix(edge, clay, painted);
		ROUGHNESS = 0.86;
		SPECULAR = 0.10;
	}
}
