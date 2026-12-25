shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

uniform sampler2D atlas : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float rough = 0.88;
uniform float spec = 0.05;
uniform float metal = 0.0;
uniform float edge_ink = 0.22;
uniform bool emissive_mode = false;
uniform float emit_strength = 1.85;
uniform bool stone_shade = false;
uniform bool retaining_moss = false;
global uniform float weather_rain;
global uniform float weather_snow;
varying vec3 face_n;
varying vec3 local_p;
varying vec3 world_p;
varying vec3 world_nrm;

void vertex() {
	face_n = NORMAL;
	local_p = VERTEX;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 tex = texture(atlas, UV, -0.35).rgb * tint.rgb;
	vec3 n = normalize(face_n);
	if (stone_shade) {
		// Clean cool-neutral ash-grey weathered limestone (matches ref_crop_bridge.png — ZERO yellow sepia tint!)
		float top = smoothstep(0.35, 0.92, n.y);
		vec3 stone_tone = mix(vec3(0.68, 0.70, 0.70), vec3(0.86, 0.87, 0.84), top);
		float base_ao = mix(0.72, 1.0, smoothstep(0.0, 0.30, local_p.y));
		float moss_crawl = (1.0 - smoothstep(0.02, 0.24, local_p.y)) * (1.0 - top);
		tex *= stone_tone * base_ao;
		tex = mix(tex, vec3(0.22, 0.28, 0.14), moss_crawl * 0.28);
	}
	if (retaining_moss) {
		// Weathered cool-grey mossy retaining wall matching top of ref_crop_mill.png!
		float top = smoothstep(0.45, 0.92, n.y);
		float h_above_valley = world_p.y - (-7.98);
		float wall_wave = 0.5 + 0.5 * sin(world_p.x * 0.72 + sin(world_p.x * 1.9) * 0.8);
		float grime = mix(0.78, 1.0, smoothstep(0.0, 0.48, h_above_valley));
		float moss_mask = (1.0 - smoothstep(0.06, 0.32 + 0.18 * wall_wave, h_above_valley)) * (1.0 - top);
		tex *= grime * mix(0.92, 1.04, wall_wave);
		tex = mix(tex, vec3(0.24, 0.31, 0.14), clamp(moss_mask * 0.40, 0.0, 0.44));
	}
	float fres = pow(1.0 - max(dot(normalize(NORMAL), VIEW), 0.0), 3.0);
	vec3 out_col = tex * (1.0 - edge_ink * fres);
	float out_rough = rough;
	float out_spec = spec;
	if (!emissive_mode) {
		vec3 wn = normalize(world_nrm);
		if (weather_rain > 0.001) {
			float up_w = smoothstep(0.25, 0.85, wn.y);
			out_col *= mix(1.0, 0.72, weather_rain * (0.42 + 0.58 * up_w));
			out_rough = mix(out_rough, 0.30, weather_rain * up_w * 0.85);
			out_spec = mix(out_spec, 0.34, weather_rain * up_w * 0.85);
		}
		if (weather_snow > 0.001) {
			vec2 sc = floor(world_p.xz * 22.0);
			float sd = fract(sin(dot(sc, vec2(127.1, 311.7))) * 43758.5453);
			float up_s = smoothstep(0.45, 0.80, wn.y);
			float s_prob = clamp(weather_snow * 1.22 * up_s - (1.0 - weather_snow) * 0.32, 0.0, 1.0);
			float is_s = step(sd * 0.90 + 0.05, s_prob);
			out_col = mix(out_col, mix(vec3(0.77, 0.85, 0.93), vec3(0.92, 0.95, 0.99), up_s), is_s * 0.90);
			out_rough = mix(out_rough, 0.84, is_s);
		}
	}
	ALBEDO = out_col;
	ROUGHNESS = out_rough;
	SPECULAR = out_spec;
	METALLIC = metal;
	if (emissive_mode) {
		float luma = max(tex.r, max(tex.g, tex.b));
		float glow_mask = smoothstep(0.28, 0.62, luma);
		EMISSION = tex * emit_strength * glow_mask;
	}
}

void light() {
	// Authentic 三渲二 (3D-to-2D) Painterly Soft-Stepped Cel Shading!
	// Note: Godot 4 automatically multiplies DIFFUSE_LIGHT by ALBEDO — NEVER multiply ALBEDO here!
	float lit = max(dot(NORMAL, LIGHT), 0.0) * ATTENUATION;
	float band1 = smoothstep(0.05, 0.18, lit);
	float band2 = smoothstep(0.46, 0.66, lit);
	float stylized = mix(lit, band1 * 0.56 + band2 * 0.44, 0.44);
	DIFFUSE_LIGHT += LIGHT_COLOR * (stylized / 3.14159265);
}
