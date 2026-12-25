shader_type spatial;
render_mode specular_disabled;

uniform int species;
uniform sampler2D paint : source_color, filter_nearest_mipmap, repeat_enable;
global uniform float weather_rain;
global uniform float weather_snow;
varying vec3 world;
varying vec3 local;

void vertex() {
	local = VERTEX;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	float breeze = sin(TIME*1.34 + world.z*.96 + world.x*.63);
	if (species == 0) {
		VERTEX.x += (.047 + .024 * weather_rain) * breeze * clamp((5.1-local.y)*.42,0.,1.);
	} else {
		VERTEX.x += breeze * max(0.,local.y) * .063;
	}
}

float grain(vec2 x) {
	vec3 p = fract(x.xyx * vec3(.1031,.1137,.1379));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x+p.y)*p.z);
}

void fragment() {
	vec3 p = floor(world * 58.1) / 58.1;
	float fleck = grain(floor(p.xz*28.0) + floor(p.y*14.0));
	vec3 c;
	if (species == 0) {
		// Solid hanging sprays, with lighter leaf tips and a shaded interior.
		float sun = .46 + .18 * sin(p.x*7.5+p.z*2.5) + .20 * sin(p.z*6.1-p.x*1.3)
		            + .15 * (local.y-3.8) + .12 * (length(local.xz)-1.3);
		float glint = step(.65, fleck);
		vec3 leaf = texture(paint,vec2(.51,.59) + fract(vec2(p.x+p.z*.65,-p.y)*.49)*vec2(.47,.39)).rgb;
		c = mix(vec3(.011,.024,.006),vec3(.109,.163,.026),clamp(sun*.79+.37*glint,0.,1.));
		c *= .57 + .82 * fleck;
		c += leaf*.13;
	} else {
		float h = smoothstep(-.04, .31, local.y);
		float variation = .54 + .23*sin(p.x*2.1+p.z*.97)+.16*cos(p.z*4.26-p.x*.63);
		c = mix(vec3(.047,.060,.009),mix(vec3(.095,.118,.018),vec3(.28,.247,.052),variation),h);
		c += texture(paint,world.xz*.24).rgb * (.06 + .17*fleck);
		if (species == 2 && local.y>.235) {
			float variety = grain(floor(world.xz*1.23));
			c = variety < .64 ? vec3(.96,.85,.51) : (variety < .85 ? vec3(.92,.53,.079) : vec3(.52,.27,.43));
		}
	}
	ALBEDO = mix(c * (1.0-.26*weather_rain), vec3(.78,.81,.87), weather_snow*.85);
	ROUGHNESS = .97;
}
