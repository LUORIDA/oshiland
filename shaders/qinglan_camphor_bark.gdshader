shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform sampler2D grain : source_color, filter_nearest_mipmap, repeat_enable;
global uniform float weather_snow;
global uniform float weather_rain;

varying vec3 rest;
varying vec3 world_normal;

void vertex() {
	rest = VERTEX;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

float noise_at(vec3 p) {
	vec3 h = fract(p * vec3(.1131,.1031,.0973));
	h += dot(h, h.yxz + 19.19);
	return fract((h.x + h.y) * h.z);
}

void fragment() {
	// 盘根与枝干的 UV 都沿生长方向延伸。按实际周长取样，细枝不会挤成细白线。
	vec3 p = floor(rest * 35.0);
	vec3 n = normalize(world_normal);
	float radius = UV2.x;
	float relief = clamp(UV2.y, .0, 1.0);
	float along = floor(UV.y * 48.0) / 48.0;
	float ring = floor(UV.x * 80.0) / 80.0;
	float bend = .025 * sin(along * 11.0 + ring * 12.56637) + .008 * sin(along * 27.0);
	float u = (ring + bend) * max(1.0, floor(radius*5.0 + .5));
	float ridge = texture(grain, vec2(u, along * .42)).r;
	float split = noise_at(floor(vec3(u*29.0, along*6.0, 1.0)));
	float fleck = noise_at(p);
	float light = max(0.0, dot(n, normalize(vec3(-.52,.34,.78))));
	float value = .27*relief + .22*split + .13*fleck + min(.24, ridge*1.28) + .24*light;
	// 枝腋和近地处压暗，高光断成短笔触。
	value -= .14*(1.0 - smoothstep(.035,.17,radius));
	value -= .09*(1.0 - smoothstep(.64,1.1,rest.y));
	vec3 wood = vec3(.011,.006,.004);
	if (value > .33) wood = vec3(.023,.012,.007);
	if (value > .48) wood = vec3(.044,.022,.011);
	if (value > .60) wood = vec3(.079,.039,.016);
	if (value > .72) wood = vec3(.14,.074,.032);
	if (value > .82) wood = vec3(.27,.146,.067);
	if (value > .93) wood = vec3(.47,.296,.133);
	float moss = (1.0 - smoothstep(.70,1.11,rest.y)) * smoothstep(.31,.88,n.y);
	float patch = noise_at(floor(p*.17)) * .7 + fleck * .3;
	wood = mix(wood, vec3(.046,.065,.012) * (.62 + patch), .73 * step(.51,moss * patch));
	wood *= 1.0 - weather_rain*.2;
	float snow = weather_snow * smoothstep(.59,.94,n.y);
	wood = mix(wood, vec3(.78,.85,.91), .89 * step(.22 + .61*fleck, snow));
	ALBEDO = wood * .60;
	EMISSION = wood * .28;
	ROUGHNESS = .97;
}
