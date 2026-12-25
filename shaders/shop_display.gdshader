shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

global uniform float weather_rain;
global uniform float weather_snow;
uniform vec4 pigment : source_color = vec4(1.0);
uniform bool timber = false;
uniform float heat = 0.0;
varying vec3 pos;
varying float up;

void vertex() {
	pos = VERTEX;
	up = normalize(MODEL_NORMAL_MATRIX * NORMAL).y;
}

float grain(vec3 v) {
	vec3 h = fract(v * vec3(.1031, .1137, .1379));
	h += dot(h, h.yxz + 18.61);
	return fract((h.x + h.y) * h.z);
}

void fragment() {
	// 和 Blender 陈列稿一致，用物件本地坐标固定像素颗粒，木纹沿横向拉长。
	vec3 pixel = floor(pos * 67.0);
	vec3 block = floor(pixel * (timber ? vec3(.09,.35,.30) : vec3(.27)));
	float shade = .68 * grain(block) + .32 * grain(pixel);
	float tone = shade < .18 ? .62 : (shade < .40 ? .82 : (shade < .64 ? 1.0 : (shade < .85 ? 1.19 : 1.36)));
	vec3 paint = pigment.rgb * tone;
	float top = smoothstep(.45, .92, up);
	float snow = heat > 0.0 ? 0.0 : top * weather_snow;
	ALBEDO = mix(paint * (1.0 - weather_rain * (.06 + .15 * top)), vec3(.76,.79,.84), snow * snow);
	ROUGHNESS = .94 - .23 * weather_rain * top;
	EMISSION = paint * heat;
}
