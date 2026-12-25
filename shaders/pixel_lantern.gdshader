shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

// Object-space 16-bit pixel bamboo-ribbed warm wuxia paper lantern (works on every stall, inn, archway & garland lantern!)
uniform float emit_strength = 1.55;
uniform vec3 paper_tint = vec3(1.0);
varying vec3 lp;
varying vec3 fn;

void vertex() {
	lp = VERTEX;
	fn = NORMAL;
}

void fragment() {
	vec3 n = normalize(fn);
	float ny = clamp(n.y, -1.0, 1.0);
	float az = atan(n.z, n.x) / 6.2831853 + 0.5;

	float py = floor((ny * 0.5 + 0.5) * 18.0);
	float px = floor(az * 24.0);

	// Rich warm golden-amber wuxia candle glow (matches ShopBlacksmith, ShopGeneral & Stone Lanterns under AgX!)
	float core = 1.0 - ny * ny;
	vec3 col;
	if (core > 0.76) {
		col = vec3(1.0, 0.84, 0.42);       // warm honey-gold core
	} else if (core > 0.48) {
		col = vec3(0.98, 0.66, 0.22);      // rich golden amber paper
	} else if (core > 0.20) {
		col = vec3(0.86, 0.44, 0.12);      // warm burnt-amber rim
	} else {
		col = vec3(0.32, 0.17, 0.09);      // dark cedar top/bottom lantern collar
	}

	float rib = float(mod(py, 3.0) < 0.5 && core > 0.20);
	float seam = float(mod(px, 4.0) < 0.5 && core > 0.20);
	col *= mix(1.0, 0.56, rib);
	col *= mix(1.0, 0.85, seam * (1.0 - rib));

	float fres = pow(1.0 - max(dot(normalize(NORMAL), VIEW), 0.0), 2.8);
	col *= (1.0 - 0.18 * fres);

	col *= paper_tint;
	ALBEDO = col;
	ROUGHNESS = 0.88;
	float glow = smoothstep(0.22, 0.55, core) * mix(1.0, 0.38, rib);
	EMISSION = col * emit_strength * glow;
}
