shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

global uniform float weather_rain;
global uniform float weather_snow;

varying vec3 rest;
varying float height;

void vertex() {
	rest = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	height = VERTEX.y;
	// Rooted stems bend upwards from soil, hanging stems down from the lintel.
	float flex = height < 0.0 ? -height * .025 : height * height * .047;
	float wind = sin(TIME * 1.34 + rest.z * .96 + rest.x * .63);
	VERTEX.x += flex * wind * (1.0 + weather_rain * .44);
}

void fragment() {
	vec3 q = floor(rest * 28.0);
	float pigment = fract(dot(q, vec3(.371, .119, .253)));
	float light = .81 + .16 * step(.34, pigment) + .13 * step(.84, pigment);
	float root = smoothstep(-.04, .38, height);
	vec3 c = COLOR.rgb * light * mix(.66, 1.08, root);
	c *= 1.0 - .22 * weather_rain;
	float snow = weather_snow * smoothstep(-8.53, -8.22, rest.y);
	ALBEDO = mix(c, vec3(.77, .81, .86), .84 * snow);
	ROUGHNESS = .96;
}
