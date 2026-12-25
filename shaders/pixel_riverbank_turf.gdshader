shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

// Sculpted Overhanging Grassy Riverbank Turf Cap — exact world-space UV & palette match to pixel_hills.gdshader!
uniform sampler2D south_meadow : source_color, filter_nearest, repeat_enable;
varying vec3 w_pos;
varying vec3 w_nrm;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 sm_raw = texture(south_meadow, w_pos.xz / 4.80).rgb;
	float macro_m = 0.5 + 0.30 * sin(w_pos.x * 0.24 + w_pos.z * 0.19) + 0.20 * cos(w_pos.x * 0.48 - w_pos.z * 0.34);
	vec3 col = sm_raw * mix(vec3(0.84, 0.86, 0.72), vec3(1.08, 1.04, 0.84), clamp(macro_m, 0.0, 1.0));
	// Gentle darkening on the underside drape edge overhanging the earthen cliff!
	float drape = smoothstep(0.65, 0.15, normalize(w_nrm).y);
	col *= mix(1.0, 0.74, drape);
	ALBEDO = col;
	ROUGHNESS = 0.95;
}
