shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

// Sculpted Vertical Cut-Earth & Embedded Stone Riverbank Cliff Shader (crop_nw_meadow_cape.png 1:1!)
uniform sampler2D cliff_tex : source_color, filter_nearest, repeat_enable;
varying vec3 w_pos;
varying vec3 w_nrm;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 tex = texture(cliff_tex, UV).rgb;
	// Damp mossy earth & dark weathered stone riverbank (matches south_suburb_concept.png earthy dark bank!)
	float wet = 1.0 - smoothstep(-8.66, -8.30, w_pos.y);
	float top_shade = smoothstep(-8.00, -8.18, w_pos.y);
	vec3 col = tex * mix(vec3(0.56, 0.56, 0.44), vec3(0.76, 0.72, 0.60), top_shade);
	// Soft mossy green tint clinging to upper cliff pockets
	float moss_p = smoothstep(0.35, 0.72, sin(w_pos.x * 2.1 + w_pos.y * 4.0) * 0.5 + 0.5) * (1.0 - wet);
	col = mix(col, vec3(0.22, 0.27, 0.14), moss_p * 0.34);
	col *= mix(1.0, 0.54, wet * 0.88);
	ALBEDO = col;
	ROUGHNESS = mix(0.95, 0.55, wet);
}
