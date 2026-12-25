shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

// Lightweight 16-bit HD-2D Pixel Weather Particle Shader
// mode 0 = crisp slanted pixel rain streak (Y-axis camera-facing with gentle wind lean)
// mode 1 = crisp 16-bit pixel snowflake (5x5 pixel cluster diamond/cross)
// mode 2 = crisp 16-bit pixel raindrop ground splash ring
uniform int particle_mode = 0;
uniform vec4 tint : source_color = vec4(0.84, 0.93, 0.98, 0.58);
uniform float wind_lean = -0.14;

varying float v_life_alpha;
varying float v_cam_fade;

void vertex() {
	v_life_alpha = COLOR.a;
	vec3 scale_v = vec3(
		length(MODEL_MATRIX[0].xyz),
		length(MODEL_MATRIX[1].xyz),
		length(MODEL_MATRIX[2].xyz)
	);
	vec3 origin_w = MODEL_MATRIX[3].xyz;
	float cam_dist = length(CAMERA_POSITION_WORLD - origin_w);
	// Fade out particles too close to the camera lens so no oversized thick streaks ever photobomb!
	v_cam_fade = (particle_mode == 2) ? 1.0 : smoothstep(5.8, 12.0, cam_dist);
	if (particle_mode == 0) {
		// Cylindrical Y-axis billboard leaning slightly into the wind so rain streaks stay crisp from any yaw/pitch!
		vec3 up_w = normalize(vec3(wind_lean, 1.0, 0.05));
		vec3 to_cam = CAMERA_POSITION_WORLD - origin_w;
		vec3 right_w = normalize(cross(up_w, to_cam));
		vec3 fwd_w = normalize(cross(right_w, up_w));
		vec3 world_v = origin_w
			+ right_w * (VERTEX.x * scale_v.x)
			+ up_w    * (VERTEX.y * scale_v.y)
			+ fwd_w   * (VERTEX.z * scale_v.z);
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world_v, 1.0);
	} else if (particle_mode == 2) {
		// Flat horizontal ground-plane splash ring
		vec3 world_v = origin_w + vec3(VERTEX.x * scale_v.x, 0.04, VERTEX.y * scale_v.y);
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world_v, 1.0);
	} else {
		// Full screen-facing billboard for crisp square-pixel snowflakes
		vec3 right_w = INV_VIEW_MATRIX[0].xyz;
		vec3 up_w = INV_VIEW_MATRIX[1].xyz;
		vec3 world_v = origin_w
			+ right_w * (VERTEX.x * scale_v.x)
			+ up_w    * (VERTEX.y * scale_v.y);
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world_v, 1.0);
	}
}

void fragment() {
	float a = 0.0;
	vec3 col = tint.rgb;
	if (particle_mode == 0) {
		// Crisp fine 16-bit pixel rain streak, delicate and tapering upward
		vec2 p = floor(UV * vec2(2.0, 14.0)) / vec2(2.0, 14.0);
		float edge_x = 1.0 - abs(UV.x * 2.0 - 1.0);
		float streak = step(0.18, edge_x) * smoothstep(0.0, 0.38, p.y) * (1.0 - smoothstep(0.88, 1.0, p.y));
		a = streak * tint.a * v_life_alpha * v_cam_fade;
		col = mix(tint.rgb * 0.86, vec3(0.95, 0.98, 1.0), p.y * 0.5);
	} else if (particle_mode == 1) {
		// Crisp 5x5 pixel snowflake diamond with subtle icy rim so flakes read over both bright snow and dark pines!
		vec2 cell = floor(UV * 5.0) - vec2(2.0);
		float manhattan = abs(cell.x) + abs(cell.y);
		float mask = step(manhattan, 1.55);
		float core = step(manhattan, 0.55);
		col = mix(vec3(0.74, 0.85, 0.96), vec3(1.0, 1.0, 1.0), core);
		a = mask * tint.a * v_life_alpha * v_cam_fade;
	} else {
		// Expanding 8x8 pixel splash ring on wet ground
		vec2 cell = (floor(UV * 8.0) + 0.5) / 8.0 - vec2(0.5);
		float r = length(cell) * 2.0;
		float ring_r = mix(0.22, 0.90, 1.0 - v_life_alpha);
		float ring = step(abs(r - ring_r), 0.16);
		a = ring * tint.a * v_life_alpha;
	}
	if (a < 0.02) {
		discard;
	}
	ALBEDO = col;
	ALPHA = a;
}
