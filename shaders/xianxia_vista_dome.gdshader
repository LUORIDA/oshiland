shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_front, unshaded, fog_disabled;

// Seamless 360° Painterly Xianxia Mountain Vista Cylinder Backdrop (HD-2D Matte Painting):
// - World-space azimuth mapping aligns Floating Immortal Temple Isle (+10°) & Colossal Stone Sword Peak (+33°)
//   directly inside the Plan B Ground & Front camera vista window with exact 1:1 unstretched aspect ratio!
// - 6-sector ping-pong wrap (6 x 60° = 360°) -> ZERO vertical seam anywhere during 360° Sword Flight!
// - Smooth top-sky feather into Godot sunrise sky & bottom blend into animated 3D valley cloud sea!
uniform sampler2D vista_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float azimuth_start_deg = -8.0;
uniform float sector_span_deg = 60.0;
uniform float exposure_mult = 0.94;
uniform float mist_soften = 0.08;
uniform vec3 mist_tint : source_color = vec3(0.92, 0.90, 0.88);

varying vec3 v_wpos;

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Azimuth = 0 along -Z (forward into vista), +90° along +X (right overlook)
	float az_deg = degrees(atan(v_wpos.x, -v_wpos.z));
	float rel = (az_deg - azimuth_start_deg) / sector_span_deg;
	// Seamless ping-pong across even number of sectors (6 x 60° = 360°): 0->1, 1->0, 0->1...
	float cyc = mod(rel, 2.0);
	float u = (cyc <= 1.0) ? cyc : (2.0 - cyc);
	u = clamp(u, 0.002, 0.998);
	// Map top 64% of deep cylinder to full sky + peaks + floating isle + giant sword + cloud sea,
	// while lower 36% extends luminous sunlit cloud-sea mist cleanly down into the abyss (zero horizon cutoff in Flight mode!)
	float v = clamp(UV.y, 0.0, 1.0);
	float v_img = clamp(v / 0.68, 0.0, 0.996);

	vec3 col = texture(vista_tex, vec2(u, v_img)).rgb * exposure_mult;
	// Gently soften lowest abyss clouds into cohesive warm-mist cloud floor
	float abyss_t = smoothstep(0.66, 0.95, v);
	col = mix(col, vec3(0.82, 0.85, 0.90), abyss_t * 0.45);
	col = mix(col, mist_tint, mist_soften);

	// Soft feather top edge into ProceduralSkyMaterial zenith
	float top_a = smoothstep(0.0, 0.07, v);

	ALBEDO = col;
	ALPHA = top_a;
}
