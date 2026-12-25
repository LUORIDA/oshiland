shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

global uniform float weather_rain;
global uniform float weather_snow;
uniform sampler2D grain : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec4 tones[7];
uniform int tone_count = 1;
uniform float glow = 0.0;
uniform bool street_stone = false;
uniform bool wall_foot = false;
varying vec3 stone_pos;
varying float street_rim;
varying float upward;

void vertex() {
	upward = normalize(MODEL_NORMAL_MATRIX * NORMAL).y;
	stone_pos = street_stone ? (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz : VERTEX;
	street_rim = clamp((1.0 - length(MODEL_MATRIX[0].xyz)) / .18, 0., 1.);
}

void fragment() {
	// 同原稿色阶节点，按线性亮度选色。使用模型 UV 保留木纹和瓦垄方向。
	vec3 paint = tones[0].rgb;
	if (tone_count > 1) {
		float value = dot(texture(grain, UV).rgb, vec3(.2126, .7152, .0722));
		for (int i = 1; i < tone_count; i++) {
			if (value >= tones[i].a) paint = tones[i].rgb;
		}
	}
	float top = smoothstep(.44, .90, upward);
	if (wall_foot || street_stone) {
		vec3 cell = floor(stone_pos * 32.0) / 32.0;
		vec2 patch_uv = cell.xz + vec2(.0, cell.y);
		float stain = texture(grain, patch_uv * .46).g;
		float grit = texture(grain, patch_uv * 1.72).r;
		if (wall_foot) {
			// 只在台基底部积灰，潮斑随砖缝起伏。
			float band = 1.0 - smoothstep(.035, .12 + .24 * stain, cell.y);
			paint = mix(paint, paint * vec3(.61, .53, .41), band);
			paint = mix(paint, vec3(.088,.102,.036), band * step(.39, stain + .36 * grit) * .69);
		} else {
			// 西侧手推车驶过的两条磨亮带，边缘积土，向广场逐渐消失。
			float line = 29.63 + .095 * (cell.x + 10.0) + .09 * sin(cell.x * .91);
			float track = abs(abs(cell.z - line) - .49 + .043 * (grit - .4));
			float span = smoothstep(-14.6,-11.0,cell.x) * (1.0 - smoothstep(-6.6,-2.7,cell.x));
			float wear = span * (1.0 - smoothstep(.024,.108,track)) * top;
			// 路肩石块逐渐缩小，取实例横向缩放同步积土范围。
			float dust = street_rim * (.56 + .44 * smoothstep(.18,.56,stain + grit * .46));
			paint = mix(paint * vec3(.68,.71,.74), vec3(.145,.132,.105), .24);
			paint = mix(paint, vec3(.164,.115,.057), .81 * dust + .16 * wear);
			paint *= 1.0 - .24 * wear - .29 * (1.0 - top);
		}
	}
	float snow = weather_snow * top;
	ALBEDO = mix(paint * (1.0 - weather_rain * (.06 + .15 * top)), vec3(.76,.79,.84), snow * snow);
	ROUGHNESS = .95 - weather_rain * top * .23;
	EMISSION = paint * glow;
}
