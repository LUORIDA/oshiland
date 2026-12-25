shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

global uniform float weather_rain;
global uniform float weather_snow;
uniform float sway = 0.028;
uniform float pixel_size = 0.031;

varying vec3 rest;
varying float upward;

// The colour field lives in the original mesh volume, including the sides and underside.
void vertex() {
	rest = VERTEX;
	upward = normalize(MODEL_NORMAL_MATRIX * NORMAL).y;
	vec3 world = (MODEL_MATRIX * vec4(rest, 1.0)).xyz;
	float flex = smoothstep(0.04, 0.76, rest.y);
	float phase = TIME * 1.63 + dot(world, vec3(0.81, 0.37, 0.56));
	float gust = 0.74 + 0.26 * sin(TIME * 0.73 + world.z * 0.24);
	VERTEX.xz += vec2(sin(phase), 0.52 * cos(phase * 0.81)) * sway * flex * gust * (1.0 + 0.45 * weather_rain);
}

float grain(vec3 cell) {
	vec3 v = fract(cell * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yxz + 33.33);
	return fract((v.x + v.y) * v.z);
}

float patch_value(vec3 p) {
	vec3 a = floor(p);
	vec3 f = smoothstep(vec3(0.0), vec3(1.0), fract(p));
	const vec3 x = vec3(1.0, 0.0, 0.0);
	const vec3 y = vec3(0.0, 1.0, 0.0);
	const vec3 z = vec3(0.0, 0.0, 1.0);
	vec2 lo = mix(vec2(grain(a), grain(a+z)), vec2(grain(a+x), grain(a+x+z)), f.x);
	vec2 hi = mix(vec2(grain(a+y), grain(a+y+z)), vec2(grain(a+x+y), grain(a+x+y+z)), f.x);
	vec2 plane = mix(lo, hi, f.y);
	return mix(plane.x, plane.y, f.z);
}

void fragment() {
	vec3 cell = floor(rest / pixel_size);
	// Small slanted strokes follow larger, irregular pools of shade.
	float broad = patch_value(cell * vec3(0.115, 0.17, 0.115));
	vec3 brush = vec3(cell.x + cell.z * 0.53, cell.y - cell.x * 0.39, cell.z - cell.y * 0.37);
	float leaf = patch_value(brush * vec3(0.26, 0.52, 0.35) + vec3(7.5));
	float tone = broad * 0.53 + leaf * 0.47;
	float band = floor(clamp(tone, 0.0, 0.999) * 6.0);
	vec3 green = COLOR.rgb * (0.71 + band * 0.112);
	green = mix(green, green * vec3(1.22, 1.08, 0.91), step(0.67, tone));
	green *= 1.0 - 0.18 * weather_rain;
	float snow = smoothstep(0.56, 0.91, upward) * weather_snow;
	ALBEDO = mix(green, vec3(0.81, 0.88, 0.96), 0.91 * step(0.09 + leaf * 0.86, snow));
	BACKLIGHT = ALBEDO * 0.23;
	ROUGHNESS = 0.94;
}
