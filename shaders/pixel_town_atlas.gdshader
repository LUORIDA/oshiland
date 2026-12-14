shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

uniform sampler2D atlas : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float rough = 0.84;
uniform float spec = 0.10;
uniform float metal = 0.0;
uniform float edge_ink = 0.26;
uniform bool emissive_mode = false;
uniform float emit_strength = 1.85;
uniform bool stone_shade = false;
varying vec3 face_n;
varying vec3 local_p;

void vertex() {
	face_n = NORMAL;
	local_p = VERTEX;
}

void fragment() {
	vec3 tex = texture(atlas, UV, -0.35).rgb * tint.rgb;
	vec3 n = normalize(face_n);
	if (stone_shade) {
		// Calibrated aged Wandering-Sword stone tone + subtle dark ground-contact grounding near y=0!
		float top = smoothstep(0.35, 0.92, n.y);
		vec3 stone_tone = mix(vec3(0.72, 0.72, 0.75), vec3(0.88, 0.86, 0.81), top);
		float base_ao = mix(0.76, 1.0, smoothstep(0.0, 0.24, local_p.y));
		tex *= stone_tone * base_ao;
	}
	float fres = pow(1.0 - max(dot(normalize(NORMAL), VIEW), 0.0), 3.2);
	ALBEDO = tex * (1.0 - edge_ink * fres);
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = metal;
	if (emissive_mode) {
		// Selective emission: dark wood mullions / bamboo ribs / coal chunks stay dark & crisp,
		// while warm paper panes & molten embers glow brightly!
		float luma = max(tex.r, max(tex.g, tex.b));
		float glow_mask = smoothstep(0.28, 0.62, luma);
		EMISSION = tex * emit_strength * glow_mask;
	}
}
