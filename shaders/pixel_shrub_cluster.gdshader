shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

// Volumetric 3D Pixel Shrub Cluster Shader (matched 1:1 to crop_wall_meadow_path.png & crop_se_bush_grass.png!)
// Deep lush forest-emerald-olive interior shadow contrast against warm sunlit golden-olive grass turf!
uniform sampler2D sprig_atlas : source_color, filter_nearest, repeat_disable;
uniform vec4 tint : source_color = vec4(0.56, 0.74, 0.44, 1.0);
uniform float sway = 0.016;

varying vec3 world_p;
varying vec3 dome_n_view;

void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float flex = clamp(VERTEX.y * 0.95, 0.0, 1.0);
	float phase = TIME * 1.65 + world_p.x * 1.15 + world_p.z * 0.92;
	VERTEX.x += sway * flex * (sin(phase) + 0.30 * sin(phase * 2.2));
	VERTEX.z += sway * 0.55 * flex * cos(phase * 1.45);
	dome_n_view = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec4 tex = texture(sprig_atlas, UV);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.48;
	// Preserve crisp bright white flower blossoms untouched while enriching green shrub foliage to deep lush forest green!
	float is_white_petal = smoothstep(0.70, 0.84, min(tex.r, min(tex.g, tex.b)));
	vec3 leaf_tint = mix(tint.rgb, vec3(1.04, 1.04, 1.00), is_white_petal);
	float bush_var = 0.94 + 0.12 * sin(world_p.x * 0.55 + world_p.z * 0.48);
	// Deep rich forest-shadow interior AO (dark pockets in inner & bottom leaves!)
	vec3 ao = mix(vec3(1.0), COLOR.rgb, 0.90);
	ALBEDO = tex.rgb * leaf_tint * ao * bush_var;
	NORMAL = normalize(dome_n_view);
	BACKLIGHT = ALBEDO * 0.08;
	ROUGHNESS = 0.95;
}
