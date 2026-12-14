shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded, fog_disabled;

// Authentic Song-Dynasty 青绿山水 (Blue-Green Ink-Wash) Distant Mountain Shader:
// - fog_disabled prevents Godot exponential fog from washing peaks into flat white cones!
// - Analytical cliff-strata bump shading + deep indigo-teal shadows + emerald ledges + golden sunrise ridge rim!
// - Seamless mist dissolution strictly at the lower cloud-sea waist!
uniform vec3 shadow_rock_color : source_color = vec3(0.11, 0.20, 0.28);
uniform vec3 lit_rock_color : source_color = vec3(0.24, 0.35, 0.42);
uniform vec3 ridge_moss_color : source_color = vec3(0.16, 0.34, 0.26);
uniform vec3 mist_cool_color : source_color = vec3(0.68, 0.77, 0.86);
uniform vec3 sunrise_rim_color : source_color = vec3(0.99, 0.80, 0.54);
uniform float cloud_floor_y = -24.5;
uniform float cloud_mist_top_y = -13.5;
uniform float mist_start_dist = 72.0;
uniform float mist_end_dist = 275.0;
uniform float is_monolith = 0.0;

varying vec3 v_wpos;
varying vec3 v_wnrm;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

float fbm2(vec2 p) {
	return vnoise(p) * 0.65 + vnoise(p * 2.17 + vec2(13.1, 7.4)) * 0.35;
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(v_wnrm);
	float dist = length(v_wpos.xz);

	// Crisp stratified Huangshan granite cliff texture & vertical rock flutes!
	float strata = fbm2(vec2(v_wpos.x * 0.08 + v_wpos.z * 0.08, v_wpos.y * 0.24));
	float flute  = fbm2(vec2(v_wpos.x * 0.22 - v_wpos.z * 0.18, v_wpos.y * 0.07));
	float crag   = clamp(strata * 0.6 + flute * 0.4, 0.0, 1.0);

	// Perturb effective cliff lighting normal slightly so ridges catch crisp golden sunlight!
	vec3 sun_dir = normalize(vec3(-0.532, 0.34, 0.778));
	float ndl = clamp(dot(n, sun_dir) + (crag - 0.5) * 0.42, 0.0, 1.0);
	float lit_band = smoothstep(0.08, 0.78, ndl);

	// Rich ink-indigo shadow side vs weathered blue-slate sunlit face + emerald pine-moss ledges
	vec3 rock = mix(shadow_rock_color, lit_rock_color, lit_band);
	float top_moss = smoothstep(0.46, 0.78, n.y + (flute - 0.5) * 0.25) * (1.0 - is_monolith * 0.90);
	rock = mix(rock, ridge_moss_color, top_moss * 0.78);
	rock *= (0.74 + 0.46 * crag);

	// Golden sunrise crest rim light (glowing edge right along sun-facing mountain ridges & giant sword!)
	float ridge_rim = pow(clamp(dot(n, sun_dir), 0.0, 1.0), 2.4) * (0.34 + 0.32 * is_monolith);
	rock += sunrise_rim_color * ridge_rim * 0.62;

	// Cloud-sea foot mist dissolution (strictly lower waist submerged in cloud sea -> upper peaks stay rich & readable!)
	float cloud_mist = 1.0 - smoothstep(cloud_floor_y, cloud_mist_top_y, v_wpos.y + strata * 3.2);
	// Layered Song-Dynasty aerial perspective (mid peaks stay rich teal-indigo; far ridges melt into golden-azure horizon!)
	float aerial = clamp((dist - mist_start_dist) / max(1.0, mist_end_dist - mist_start_dist), 0.0, 1.0);
	aerial = pow(aerial, 1.15) * 0.68;

	// Warm sunrise glow in the sky behind Giant Sword (-Z/+X) vs cool misty azure elsewhere
	float sun_sky = clamp((-v_wpos.z * 0.75 + v_wpos.x * 0.55) / max(1.0, dist), 0.0, 1.0);
	vec3 mist_col = mix(mist_cool_color, mix(mist_cool_color, sunrise_rim_color, 0.42), sun_sky);

	float mist_amt = clamp(max(cloud_mist * 0.92, aerial), 0.0, 0.82);
	ALBEDO = mix(rock, mist_col, mist_amt);
}
