shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

// Instanced 3D Swaying Pixel Grass & Wildflower Tufts (MultiMeshInstance3D — 1 draw call for 3,500+ tufts!)
// Strictly filter_nearest on Google Flow's ws_grass_blades_flow.png (256x64 = 4 crisp 64x64 sunlit grass clumps).
uniform sampler2D tuft_sheet : source_color, filter_nearest, repeat_disable;
varying float v_variant;
varying float v_tint;
varying vec3 v_world_p;

void vertex() {
	// Per-instance variant index (0..3) & subtle olive/gold hue variation carried cleanly in INSTANCE_CUSTOM!
	v_variant = floor(INSTANCE_CUSTOM.r * 4.0);
	v_tint = INSTANCE_CUSTOM.g;
	// Gentle organic meadow breeze bending only the upper blade tips (UV.y = 0 is top, 1 is grounded root!)
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_p = wp;
	float tip = clamp(1.0 - UV.y, 0.0, 1.0);
	float sway = sin(TIME * 2.0 + wp.x * 0.72 + wp.z * 0.58) + 0.32 * sin(TIME * 3.5 + wp.x * 1.45);
	VERTEX.x += sway * 0.036 * tip * tip;
	VERTEX.z += cos(TIME * 1.7 + wp.z * 0.80) * 0.018 * tip * tip;
	// Upward-biased normal so sunlit blade tips catch afternoon warmth seamlessly with the golden-olive turf beneath!
	NORMAL = normalize(vec3(0.0, 1.0, 0.22));
}

void fragment() {
	float u = (v_variant + clamp(UV.x, 0.015, 0.985)) * 0.25;
	vec4 tex = texture(tuft_sheet, vec2(u, UV.y));
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.48;
	// Natural cool-fresh moss-olive blades blending cleanly into meadow turf (ZERO yellow-brown tint!)
	float macro_m = 0.5 + 0.28 * sin(v_world_p.x * 0.26 + v_world_p.z * 0.21) + 0.18 * cos(v_world_p.x * 0.52 - v_world_p.z * 0.38);
	vec3 hue = mix(vec3(0.80, 0.98, 0.76), vec3(1.04, 1.14, 0.82), clamp(v_tint * 0.45 + macro_m * 0.55, 0.0, 1.0));
	float root_ao = mix(1.08, 0.78, smoothstep(0.45, 1.0, UV.y));
	ALBEDO = tex.rgb * hue * root_ao;
	BACKLIGHT = ALBEDO * 0.24;
	ROUGHNESS = 0.94;
}
