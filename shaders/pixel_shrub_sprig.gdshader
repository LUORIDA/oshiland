shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform sampler2D sprig : source_color, filter_nearest, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float sway = 0.022;
uniform bool atlas_2x2 = false;
instance uniform float flora_idx = 0.0;

varying vec3 world_p;
varying vec3 dome_n;

void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Soft upward-biased dome normal keeps criss-cross pixel flora cards seamlessly lit (no harsh card fold seams!)
	vec3 up_n = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.72));
	dome_n = normalize((MODELVIEW_MATRIX * vec4(up_n, 0.0)).xyz);
	float leash = clamp((1.0 - UV.y) * 1.15, 0.0, 1.0);
	float wave = sin(TIME * 1.7 + world_p.x * 1.4 + world_p.z * 1.1);
	VERTEX.x += sway * leash * wave;
}

void fragment() {
	vec2 sample_uv = UV;
	if (atlas_2x2) {
		int idx = int(floor(flora_idx + 0.5)) & 3;
		float col = float(idx & 1);
		float row = float((idx >> 1) & 1);
		// 1% inner margin prevents any texel bleed across 2x2 flora quadrants
		vec2 cell_uv = clamp(UV, vec2(0.015), vec2(0.985));
		sample_uv = (vec2(col, row) + cell_uv) * 0.5;
	}
	vec4 tex = texture(sprig, sample_uv);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	// Subtle per-card natural variation from world position so repeating flora tufts feel alive
	float v = 0.93 + 0.14 * sin(world_p.x * 2.7 + world_p.z * 3.1);
	ALBEDO = tex.rgb * tint.rgb * v;
	NORMAL = normalize(dome_n);
	BACKLIGHT = ALBEDO * 0.26;
	ROUGHNESS = 0.92;
}
