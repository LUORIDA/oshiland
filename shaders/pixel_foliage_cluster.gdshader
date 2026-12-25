shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

// Authentic 《逸剑风云决》 HD-2D Pixel Foliage Cluster Shader (v2)
// - Strictly filter_nearest on pixel-grid aligned, <=24-color 2x2 leaf cluster atlases!
// - Blends baked 3D canopy-dome vertex normals with synthesized 2D pixel cluster normal maps
//   (macro cluster pillow dome + micro leaf-overlap relief) for sculptural real-time lighting!
// - Per-cluster independent looping breeze via UV2 (card phase + tip flex) while trunks stay anchored!
uniform sampler2D sprig : source_color, filter_nearest, repeat_disable;
uniform sampler2D sprig_normal : hint_normal, filter_nearest, repeat_disable;
uniform bool use_normal_map = false;
uniform float normal_strength = 0.68;
uniform bool per_cluster_sway = false;
uniform vec4 tint : source_color = vec4(1.0);
uniform float sway = 0.032;
uniform bool hanging_willow = false;
global uniform float weather_rain;
global uniform float weather_snow;

varying vec3 world_p;
varying vec3 dome_n_world;
varying vec3 dome_n_view;
varying vec3 tan_view;
varying vec3 bitan_view;

void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float rain_wind_boost = 1.0 + weather_rain * 0.45;
	if (per_cluster_sway) {
		float c_phase = UV2.x;
		float c_flex = clamp(UV2.y, 0.0, 1.5);
		float wind_t = TIME * (hanging_willow ? 1.65 : 1.85) * (1.0 + weather_rain * 0.20) + c_phase;
		float gust = 0.68 + 0.32 * sin(TIME * 0.72 + world_p.x * 0.22 + world_p.z * 0.18);
		float dx = sin(wind_t) + 0.28 * sin(wind_t * 2.0 + 0.8);
		float dz = 0.62 * cos(wind_t + 0.45);
		float dy = (hanging_willow ? 0.10 : 0.20) * sin(wind_t * 2.0 + 0.3);
		VERTEX.x += sway * rain_wind_boost * c_flex * gust * dx;
		VERTEX.z += sway * rain_wind_boost * c_flex * gust * dz;
		VERTEX.y += sway * rain_wind_boost * c_flex * gust * dy;
	} else {
		// Legacy fallback for meshes without UV2 cluster encoding
		float flex = hanging_willow ? clamp(UV.y * 1.15, 0.0, 1.0) : clamp((VERTEX.y - 1.4) * 0.24, 0.0, 1.0);
		float phase = TIME * (hanging_willow ? 1.55 : 1.75) + world_p.x * 0.85 + world_p.z * 0.65 + world_p.y * 0.35;
		VERTEX.x += sway * rain_wind_boost * flex * (sin(phase) + 0.32 * sin(phase * 2.15));
		VERTEX.z += sway * rain_wind_boost * 0.55 * flex * cos(phase * 1.35);
	}
	dome_n_world = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	dome_n_view = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	tan_view = (MODELVIEW_MATRIX * vec4(TANGENT, 0.0)).xyz;
	bitan_view = (MODELVIEW_MATRIX * vec4(BINORMAL, 0.0)).xyz;
}

void fragment() {
	vec4 tex = texture(sprig, UV);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	// Subtle world-space tree-to-tree natural warmth shift + baked canopy AO from vertex COLOR!
	float tree_var = 0.95 + 0.10 * sin(world_p.x * 0.35 + world_p.z * 0.29);
	vec3 crown_ao = mix(vec3(1.0), COLOR.rgb, 0.68);
	vec3 leaf_col = tex.rgb * tint.rgb * crown_ao * tree_var;
	if (weather_rain > 0.001) {
		// Rain-washed foliage becomes deeper and richer
		leaf_col *= mix(1.0, 0.80, weather_rain);
	}
	if (weather_snow > 0.001) {
		// Crisp pixel-dithered snow dusting STRICTLY on upper canopy shelves (keeps rich red maple / deep pine visible underneath!)
		vec3 wn = normalize(dome_n_world);
		vec2 px_uv = floor(UV * 128.0);
		float sd = fract(sin(dot(px_uv, vec2(127.1, 311.7))) * 43758.5453);
		float crown_up = smoothstep(0.54, 0.88, wn.y);
		float s_prob = clamp(weather_snow * 0.96 * crown_up - (1.0 - weather_snow) * 0.30, 0.0, 0.88);
		float is_s = step(sd * 0.92 + 0.04, s_prob);
		leaf_col = mix(leaf_col, mix(vec3(0.82, 0.89, 0.96), vec3(0.95, 0.97, 1.0), crown_up), is_s * 0.86);
	}
	ALBEDO = leaf_col;

	vec3 N = normalize(dome_n_view);
	if (use_normal_map) {
		vec3 nm = texture(sprig_normal, UV).rgb * 2.0 - 1.0;
		// Orthonormal frame anchored on the smooth 3D canopy dome normal:
		// T follows +U (right on sprite), B_up follows -V (up on sprite, matching OpenGL +G normal).
		vec3 T = tan_view - N * dot(tan_view, N);
		float t_len = length(T);
		T = (t_len > 1e-4) ? (T / t_len) : normalize(cross(abs(N.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0), N));
		vec3 B_up = -bitan_view;
		B_up = B_up - N * dot(B_up, N);
		float b_len = length(B_up);
		B_up = (b_len > 1e-4) ? (B_up / b_len) : normalize(cross(N, T));
		N = normalize(N + (T * nm.x + B_up * nm.y) * normal_strength);
	}
	NORMAL = N;
	BACKLIGHT = ALBEDO * 0.28;
	ROUGHNESS = 0.92;
}
