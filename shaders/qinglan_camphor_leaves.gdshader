shader_type spatial;
render_mode cull_back, ambient_light_disabled, specular_disabled;

global uniform float weather_rain;
global uniform float weather_snow;

varying vec3 rest;
varying float upward;

void vertex() {
	rest = VERTEX;
	upward = normalize(MODEL_NORMAL_MATRIX * NORMAL).y;
	vec3 p = (MODEL_MATRIX * vec4(rest, 1.0)).xyz;
	float phase = TIME * 1.42 + dot(p, vec3(.62, .28, .43));
	float gust = .76 + .24 * sin(TIME * .79 + p.z * .26);
	float drift = .024 * gust * (1.0 + weather_rain * .5);
	VERTEX.xz += vec2(sin(phase), .55*cos(phase*.89)) * drift * (.58 + .42*UV.y);
	VERTEX.y += .008 * UV.y * sin(phase*2.1);
}

// 同一棵树共用一套明暗。大部分枝下为冷墨绿，只给受光梢头留黄绿。
vec3 foliage(float v) {
	if (v < .095) return vec3(.006, .016, .013);
	if (v < .170) return vec3(.010, .027, .019);
	if (v < .245) return vec3(.016, .043, .025);
	if (v < .329) return vec3(.030, .070, .034);
	if (v < .425) return vec3(.054, .113, .039);
	if (v < .536) return vec3(.102, .173, .045);
	if (v < .650) return vec3(.189, .269, .046);
	if (v < .756) return vec3(.325, .398, .060);
	if (v < .857) return vec3(.492, .552, .083);
	return vec3(.736, .753, .154);
}

void fragment() {
	// UV.x 是烘到叶脉和叶缘上的明度。局部坐标锁住像素，不随镜头平移闪烁。
	vec3 cell = floor(rest * 34.0);
	vec3 v = fract(cell * vec3(.1031, .1030, .0973));
	v += dot(v, v.yxz + 33.33);
	float fleck = fract((v.x + v.y) * v.z);
	vec3 paint = foliage(UV.x + .048 * (fleck - .5));
	paint *= 1.0 - .21*weather_rain;
	float snow = weather_snow * smoothstep(.58, .96, upward);
	paint = mix(paint, vec3(.78, .88, .96), step(.08 + .84*fleck, snow)*.9);
	ALBEDO = paint;
	EMISSION = paint * .70;
	ROUGHNESS = 1.0;
}

void light() {
	// 已在叶簇中画出日照，只叠少量环境变化和灯笼暖光，避免整片树冠二次曝光。
	float incidence = max(dot(NORMAL, LIGHT), 0.0);
	float gain = LIGHT_IS_DIRECTIONAL ? .045 : .012;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * gain * (.32 + .68*incidence);
}
