shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Stylized Volumetric True-3D Foliage Shader:
// - Preserves Blender-baked smooth cloud-dome normals across BOTH front & back leaf faces
// - Adds organic botanical micro-vein & surface cellular texture so even macro close-ups look real!
// - Adds warm translucent morning sunlight backlight + gentle mountain breeze sway
uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 backlight_color : source_color = vec4(0.65, 0.22, 0.06, 1.0);
uniform float roughness_val = 0.72;
uniform float specular_val = 0.14;
uniform float wind_strength = 0.032;
uniform float wind_speed = 1.55;
uniform float color_var_strength = 0.08;
uniform float micro_vein_strength = 0.14;

varying vec3 v_world_pos;
varying vec3 v_local_pos;
varying vec3 v_view_dome_nrm;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float vnoise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash31(i), hash31(i + vec3(1,0,0)), f.x),
		    mix(hash31(i + vec3(0,1,0)), hash31(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash31(i + vec3(0,0,1)), hash31(i + vec3(1,0,1)), f.x),
		    mix(hash31(i + vec3(0,1,1)), hash31(i + vec3(1,1,1)), f.x), f.y),
		f.z
	);
}

void vertex() {
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h_fac = clamp(VERTEX.y * 0.25, 0.0, 1.0);
	float wave = sin(TIME * wind_speed + wpos.x * 0.65 + wpos.z * 0.45) * 0.65
	           + sin(TIME * wind_speed * 2.1 + wpos.y * 1.4 + wpos.x * 1.2) * 0.35;
	VERTEX.x += wave * wind_strength * h_fac;
	VERTEX.z += cos(TIME * wind_speed * 0.85 + wpos.z * 0.7) * wind_strength * 0.6 * h_fac;

	v_world_pos = wpos;
	v_local_pos = VERTEX;
	// Pass Blender's smooth cloud-dome custom normal directly into view space (never flipped on backfaces!)
	v_view_dome_nrm = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float v_shift = sin(v_world_pos.x * 0.7 + v_world_pos.z * 0.5) * 0.5 + 0.5;
	// High-frequency botanical leaf veins & organic speckling (breaks flat vertex-color look up close!)
	float cell_n = vnoise3(v_local_pos * 28.0);
	float vein_n = abs(sin((v_local_pos.x * 38.0 + v_local_pos.z * 32.0) + cell_n * 3.8));
	float micro_detail = mix(1.0 - micro_vein_strength, 1.0 + micro_vein_strength * 0.85, cell_n * 0.6 + vein_n * 0.4);

	vec3 col = COLOR.rgb * tint_color.rgb * mix(1.0 - color_var_strength, 1.0 + color_var_strength, v_shift) * micro_detail;

	ALBEDO = col;
	NORMAL = normalize(v_view_dome_nrm);
	ROUGHNESS = clamp(roughness_val + (cell_n - 0.5) * 0.22, 0.35, 0.92);
	METALLIC = 0.0;
	SPECULAR = specular_val;
	BACKLIGHT = backlight_color.rgb * mix(0.85, 1.25, vein_n);
}
