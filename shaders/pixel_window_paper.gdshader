shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

// Authentic 《逸剑风云决》 aged oiled-paper lattice window shader:
// Soft warm candle hearth glow fading naturally toward dark dusty wooden window edges
// (replaces bright flat neon-yellow LED lightbox windows!)
varying vec3 local_p;
varying vec3 world_p;

void vertex() {
	local_p = VERTEX;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Crisp 16-bit quantized paper fiber & subtle interior shadow variation
	vec2 px = floor(world_p.xy * 26.0 + world_p.zy * 26.0);
	float grain = fract(sin(dot(px, vec2(127.1, 311.7))) * 43758.5453);
	// Soft warm candle center fading toward dusty aged mulberry paper along vertical bay edges
	float bay_u = abs(fract(local_p.x * 0.42 + 0.5) - 0.5) * 2.0;
	float bay_v = abs(fract(local_p.y * 0.62) - 0.5) * 2.0;
	float hearth = 1.0 - smoothstep(0.15, 0.95, length(vec2(bay_u * 0.75, bay_v * 0.85)));
	float flicker = 0.94 + 0.06 * sin(TIME * 3.1 + world_p.x * 1.7 + world_p.z * 0.9);

	vec3 edge_paper = vec3(0.24, 0.18, 0.13);
	vec3 warm_core  = vec3(0.62, 0.43, 0.22);
	vec3 col = mix(edge_paper, warm_core, hearth * 0.85) * (0.90 + 0.16 * grain);
	ALBEDO = col;
	EMISSION = mix(vec3(0.08, 0.05, 0.02), vec3(0.40, 0.24, 0.09), hearth) * flicker * (0.92 + 0.14 * grain);
	ROUGHNESS = 0.95;
}
