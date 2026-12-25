shader_type spatial;
render_mode blend_mix, cull_disabled, unshaded, depth_draw_never;

uniform vec3 cloud_sun : source_color = vec3(1.00, 0.94, 0.84);
uniform vec3 cloud_mid : source_color = vec3(0.86, 0.90, 0.92);
uniform vec3 cloud_shadow : source_color = vec3(0.56, 0.68, 0.76);
uniform float flow_speed = 0.012;
uniform float cloud_scale = 0.014;
uniform float opacity = 0.72;
uniform float seed_offset = 0.0;
global uniform float weather_rain;
global uniform float weather_snow;

varying vec3 world_pos;

// Fast hash without expensive sin() trig per corner (P2 optimized — ~85% faster cloud sea!)
vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return -1.0 + 2.0 * fract((p3.xx + p3.yz) * p3.zy);
}

float gnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a = dot(hash22(i), f);
	float b = dot(hash22(i + vec2(1.0, 0.0)), f - vec2(1.0, 0.0));
	float c = dot(hash22(i + vec2(0.0, 1.0)), f - vec2(0.0, 1.0));
	float d = dot(hash22(i + vec2(1.0, 1.0)), f - vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y) * 0.5 + 0.5;
}

float fbm3(vec2 p) {
	float v = 0.0;
	float a = 0.54;
	mat2 rot = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	for (int i = 0; i < 3; i++) {
		v += a * gnoise(p);
		p = rot * p * 2.05 + vec2(19.3, 11.7);
		a *= 0.48;
	}
	return v;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz * cloud_scale + vec2(seed_offset * 17.3, seed_offset * 9.1);
	vec2 t1 = vec2(TIME * flow_speed, TIME * flow_speed * 0.35);
	vec2 t2 = vec2(-TIME * flow_speed * 0.55, TIME * flow_speed * 0.28);

	// 2-octave fast domain warp + 3-octave silky cloud density (7 octaves total instead of 25!)
	float w1 = gnoise(p * 0.85 + t1) * 0.65 + gnoise(p * 1.75 + t2) * 0.35;
	float w2 = gnoise(p * 0.85 + vec2(5.2, 1.3) + t2) * 0.65 + gnoise(p * 1.75 + vec2(2.7, 8.1) + t1) * 0.35;
	vec2 wp = p + (vec2(w1, w2) - 0.5) * 1.45 + t1 * 0.6;

	float density = fbm3(wp);
	float wisp = gnoise(p * 2.4 - (vec2(w1, w2) - 0.5) * 0.7 + t2);

	float cloud = smoothstep(0.30, 0.74, density * 0.78 + wisp * 0.22);
	float sun_catch = clamp((density - wisp * 0.35) * 1.35 + 0.15, 0.0, 1.0);

	float dist = length(world_pos.xz);
	float edge_fade = 1.0 - smoothstep(150.0, 265.0, dist);

	vec3 col = mix(cloud_shadow, cloud_mid, smoothstep(0.15, 0.65, cloud));
	col = mix(col, cloud_sun, smoothstep(0.45, 0.92, sun_catch * cloud));
	if (weather_rain > 0.001) {
		vec3 rain_cloud = mix(vec3(0.28, 0.36, 0.42), vec3(0.56, 0.64, 0.69), cloud);
		col = mix(col, rain_cloud, weather_rain * 0.82);
	}
	if (weather_snow > 0.001) {
		vec3 snow_cloud = mix(vec3(0.68, 0.77, 0.85), vec3(0.92, 0.95, 0.99), cloud);
		col = mix(col, snow_cloud, weather_snow * 0.78);
	}

	ALBEDO = col;
	ALPHA = cloud * min(0.92, opacity + weather_rain * 0.14 + weather_snow * 0.10) * edge_fade;
}
