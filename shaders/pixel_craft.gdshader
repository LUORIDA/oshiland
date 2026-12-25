shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

uniform sampler2D paint : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D moss_paint : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec4 dye : source_color = vec4(1.0);
uniform float repeats = 0.25;
uniform float sheen = 0.12;
uniform float metal = 0.0;
uniform bool cloth = false;
uniform bool bark = false;
uniform bool rock = false;
uniform float rock_contrast = 1.0;
uniform bool gold = false;
uniform bool roof = false;
uniform bool radial_roof = false;
uniform bool timber = false;
uniform bool lacquer = false;
uniform bool plaster = false;
uniform bool paving = false;
uniform bool oct_paving = false;
uniform bool pavilion_deck = false;
uniform bool glaze = false;
uniform bool wicker = false;
uniform vec4 thread : source_color = vec4(0.94,0.77,0.49,1.0);
global uniform float weather_rain;
global uniform float weather_snow;
varying vec3 pos;
varying vec3 local_m;
varying vec3 axis;
varying vec3 world_pos;
varying vec3 world_nrm;
varying float building_seed;

void vertex(){
	pos = VERTEX;
	vec3 obj_scale = vec3(
		length(MODEL_MATRIX[0].xyz),
		length(MODEL_MATRIX[1].xyz),
		length(MODEL_MATRIX[2].xyz)
	);
	local_m = VERTEX * obj_scale;
	axis = NORMAL;
	world_pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	world_nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	building_seed = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.9898, 78.233))) * 43758.5453);
	if(cloth && VERTEX.y > 2.0){
		float free_edge = (1.0-smoothstep(0.7,1.45,abs(pos.x))) * smoothstep(0.18,0.90,abs(pos.z));
		float phase = TIME*1.65+MODEL_MATRIX[3].x+pos.x*2.2;
		VERTEX.y += 0.022*free_edge*(sin(phase)+0.32*sin(phase*2.3));
	}
}

void fragment(){
	vec3 n = normalize(axis);
	vec3 a = abs(n);
	vec3 p = (paving ? local_m : pos)*repeats;
	// Project along the length of a beam. Keep wood grain upright on vertical posts & doors.
	vec2 uv = a.y >= max(a.z,a.x) ? p.xz : (a.x>a.z ? p.zy : p.xy);
	if (timber && a.y < 0.55) { uv = uv.yx; }
	if (roof && a.y > 0.4) { uv = p.xz; }
	vec3 col;
	if (radial_roof) {
		// Octagonal pavilion roof ALREADY has real 3D sculpted tile ribs (_TileRibs)!
		// Project horizontal-only antique glazed jade overlap courses radially down the 8 slopes
		// so courses align 100% with the 8 hip ridges and never clash with the 3D barrel ribs!
		float ang = atan(pos.z, pos.x);
		float rad = length(pos.xz);
		float seg = mod(ang + PI + PI * 0.125, PI * 0.25) - PI * 0.125;
		// Perpendicular distance from pavilion axis to the octagonal slope ring -> crisp straight octagonal horizontal courses!
		float down = rad * cos(seg) * repeats;
		float across = rad * sin(seg) * repeats * 0.75;
		vec2 ruv = vec2(across, down);
		float px_step = max(length(dFdx(pos.xz)), length(dFdy(pos.xz))) * repeats * 128.0;
		float lod = clamp(log2(max(px_step, 0.5)), 0.0, 4.0);
		vec3 tile_c = textureLod(paint, ruv, lod).rgb;
		// Subtle warm-cool temple patina & underside eave shadow
		vec3 under_c = vec3(0.055, 0.115, 0.112);
		col = mix(under_c, tile_c, smoothstep(0.08, 0.42, n.y));
	} else if (paving && oct_paving) {
		// Concentric 8-sided octagonal stone paving (八角环砌青石地砖):
		// Every course aligns 100% parallel to ALL 8 octagon edges (all 6 balustrades AND both stair mouths)!
		float ang = atan(local_m.z, local_m.x);
		float sector = round(ang / (PI * 0.25)) * (PI * 0.25);
		float seg = ang - sector;
		float rad = length(local_m.xz);
		float ring_d = rad * cos(seg);
		float tang_d = rad * sin(seg);
		// Exact 8.0 full stone courses across the 4.296m octagon apothem (5 rows/tile -> 1.60 tiles = 8 courses).
		float oct_rep = 1.60 / 4.296;
		float px_step = max(length(dFdx(local_m.xz)), length(dFdy(local_m.xz))) * oct_rep * 128.0;
		float lod = clamp(log2(max(px_step, 0.5)), 0.0, 4.0);
		float center_r = 0.537; // 1.0 stone-course radius octagonal center keystone slab
		if (ring_d < center_r) {
			vec2 cuv = local_m.xz * oct_rep + vec2(0.5, 0.5);
			col = textureLod(paint, cuv, lod).rgb * vec3(1.03, 1.02, 1.00);
		} else {
			// Stagger each concentric ring slightly along tangent so adjacent courses bond naturally.
			float course_idx = floor(ring_d * oct_rep * 5.0);
			vec2 ruv = vec2(tang_d * oct_rep + mod(course_idx, 2.0) * 0.375, ring_d * oct_rep);
			col = textureLod(paint, ruv, lod).rgb;
			// Crisp anti-aliased mortar joint along the 8 diagonal octagon miter lines
			float miter_dist = rad * sin(max(0.0, PI * 0.125 - abs(seg)));
			float aa_m = max(fwidth(miter_dist) * 1.25, 0.012);
			float miter_seam = 1.0 - smoothstep(0.018 - aa_m, 0.018 + aa_m, miter_dist);
			col *= mix(1.0, 0.44, miter_seam * 0.85);
		}
		// Subtle carved octagon border seam framing the center keystone slab
		float aa_c = max(fwidth(ring_d) * 1.25, 0.012);
		float center_seam = 1.0 - smoothstep(0.022 - aa_c, 0.022 + aa_c, abs(ring_d - center_r));
		col *= mix(1.0, 0.42, center_seam * 0.88);
	} else if (paving) {
		// Authentic Wandering-Sword 16-bit weathered flagstones aligned to each deck's true-metre local axes!
		vec2 slab = uv;
		if (!pavilion_deck) {
			slab.x += floor(uv.y) * 0.375;
		}
		col = textureGrad(paint, slab, dFdx(uv), dFdy(uv)).rgb;
	} else if (plaster) {
		// Authentic 《逸剑风云决》 weathered ancient village lime-plaster wall:
		// Crisp 16-bit cracked/aged plaster + damp rising plinth stain + deep under-eave shadow + per-building historic tone!
		vec2 puv = uv + vec2(building_seed * 1.73, 0.0);
		col = textureGrad(paint, puv, dFdx(uv), dFdy(uv)).rgb;
		// Subtle per-building warm dusty ochre vs cool Huizhou ash variation (eliminates cookie-cutter white townhouses!)
		vec3 wall_age = mix(vec3(0.86, 0.87, 0.84), vec3(0.96, 0.90, 0.79), building_seed);
		col *= wall_age;
		// Damp mossy stain creeping up from stone plinth (pos.y = 0.30..1.35)
		vec2 wcell = floor(world_pos.xz * 10.0 + vec2(world_pos.y * 4.0));
		float wnoise = sin(wcell.x * 1.3 + wcell.y * 0.9) * 0.5 + 0.5;
		float plinth_damp = (1.0 - smoothstep(0.32, 1.18 + wnoise * 0.35, pos.y)) * (1.0 - a.y);
		col = mix(col, col * vec3(0.68, 0.72, 0.65), plinth_damp * 0.65);
		// Classic Wandering-Sword deep overhang soot/shadow band beneath eaves (1st & 2nd story rooflines)
		float eave_band1 = smoothstep(2.15, 2.75, pos.y) * (1.0 - smoothstep(3.05, 3.35, pos.y));
		float eave_band2 = smoothstep(4.85, 5.65, pos.y);
		col *= 1.0 - 0.24 * max(eave_band1, eave_band2) * (1.0 - a.y);
	} else if (timber) {
		// Deep weathered Chinese wuxia dark-walnut / aged-cedar architectural timber (matte, grounded, never glossy orange!)
		vec3 timber_mid = lacquer ? vec3(0.48, 0.22, 0.16) : vec3(0.125, 0.072, 0.044);
		if (!lacquer && a.y > 0.82) {
			vec2 gp = floor(pos.xz * 48.0 + 0.5) / 48.0;
			float pw = 0.30;
			float pl = 2.40;
			float row = floor(gp.y / pw);
			float stag = fract(sin(row * 12.9898 + 4.1414) * 43758.5453) * pl;
			float col_id = floor((gp.x + stag) / pl);
			float h = fract(sin(row * 78.233 + col_id * 37.719) * 43758.5453);
			vec2 puv = vec2((gp.x + stag) * repeats * 0.62 + h * 3.17, gp.y * repeats * 1.15 + row * 0.37);
			vec3 raw_w = textureGrad(paint, puv, dFdx(uv * 0.62), dFdy(uv * 1.15)).rgb;
			col = mix(timber_mid, raw_w * vec3(0.72, 0.66, 0.60), 0.52);
			col *= 0.90 + 0.16 * h;
			float ry = fract(gp.y / pw) * pw;
			float rx = fract((gp.x + stag) / pl) * pl;
			float groove = float(ry < 0.022 || rx < 0.022);
			float lip = float((ry >= 0.022 && ry < 0.044) || (rx >= 0.022 && rx < 0.044)) * (1.0 - groove);
			col *= mix(1.0, 0.48, groove);
			col *= mix(1.0, 1.08, lip);
		} else {
			vec2 tuv = vec2(uv.x * 0.72, uv.y * 1.18);
			vec3 raw_w = textureGrad(paint, tuv, dFdx(tuv), dFdy(tuv)).rgb;
			if (lacquer) {
				// Use aged_fir luminance as subtle carved woodgrain inside rich vermilion temple lacquer!
				float grain_l = dot(raw_w, vec3(0.30, 0.50, 0.20));
				col = vec3(0.76 + (grain_l - 0.16) * 1.35);
			} else {
				// Weathered matte dark walnut timber with subtle damp darkening near footing
				col = mix(timber_mid, raw_w * vec3(0.68, 0.62, 0.58), 0.66);
				float wood_base_ao = mix(0.76, 1.0, smoothstep(0.0, 0.52, pos.y));
				col *= wood_base_ao;
			}
		}
	} else {
		col = texture(paint,uv,-0.30).rgb;
	}
	col *= dye.rgb;
	if (rock || bark) {
		vec3 rp = (rock ? world_pos : pos) * repeats;
		if (rock) {
			// Gentle geological strata undulation so flat low-poly cliff triangles break into organic Xianxia crags!
			rp.y += 0.055 * sin(rp.x * 5.2 + rp.z * 2.8) + 0.032 * cos(rp.x * 9.5 - rp.z * 4.4);
		}
		vec3 weights = a*a; weights *= weights; weights *= weights;
		weights /= max(dot(weights,vec3(1.0)),0.0001);
		col = dye.rgb * (
			texture(paint, rp.zy, -0.35).rgb * weights.x +
			texture(paint, rp.xz, -0.35).rgb * weights.y +
			texture(paint, rp.xy, -0.35).rgb * weights.z
		);
		if (rock) {
			col = mix(dye.rgb * vec3(0.18, 0.21, 0.23), col, rock_contrast);
			// Crisp 16-bit Wandering-Sword mossy turf shelf cap on upward cliff ledges & boulders!
			vec3 cell = floor(world_pos * 24.0) / 24.0;
			float damp = sin(cell.x * 1.9 + cell.z * 1.3) * 0.55 + cos(cell.z * 3.1 - cell.x * 2.4) * 0.45;
			float shelf = n.y + damp * 0.20;
			float moss_mask = smoothstep(0.50, 0.72, shelf);
			float rim_shadow = smoothstep(0.42, 0.54, shelf) * (1.0 - moss_mask);
			vec3 turf = texture(moss_paint, world_pos.xz / 4.2, -0.35).rgb * vec3(0.84, 0.92, 0.80);
			col *= mix(1.0, 0.58, rim_shadow * 0.72);
			col = mix(col, turf, moss_mask * 0.90);
		} else {
			vec3 cell = floor(pos * 26.0) / 26.0;
			float damp = sin(cell.x * 3.7 + cell.y * 2.1) + sin(cell.z * 6.3 + cell.y * 3.7);
			float moss = 0.6 - pos.y * 0.86 + damp * 0.24;
			col = mix(col, vec3(0.091, 0.146, 0.054), 0.62 * smoothstep(0.08, 0.30, moss));
		}
	}
	if (cloth && pos.y>2.0){
		// Count stitches in texture space so the paired diamond borders follow the cloth.
		vec2 stitch = floor(vec2(abs(pos.x)-1.32,pos.z)*48.0+0.5);
		float x = abs(stitch.x);
		float z = abs(mod(stitch.y+6.0,12.0)-6.0);
		float knot = float(x==5.0 || x+floor(z*0.66)==3.0 || (x<1.0 && z<2.0));
		// A second broken running stitch just inside each edge.
		knot = max(knot, float(x==7.0 && mod(z,3.0)<2.0)*0.65);
		float visible = 1.0-smoothstep(32.0,48.0,length(world_pos-CAMERA_POSITION_WORLD));
		col = mix(col,thread.rgb,knot*0.83*visible);
	}
	if (glaze) {
		// Wheel-thrown bands, a pale lip and a compact reflected sky highlight.
		float row = mod(floor(pos.y*92.0),13.0);
		float glaze_edge = smoothstep(0.55,0.76,n.y);
		float gleam = dot(normalize(NORMAL),normalize(vec3(-0.40,0.48,0.77)));
		col *= 1.0-0.22*float(row<1.0)*(1.0-a.y);
		col = mix(col,vec3(0.87,0.87,0.67),glaze_edge*0.25+smoothstep(0.971,0.989,gleam)*0.38);
	}
	if (wicker) {
		vec2 pick = floor(uv*128.0);
		float cross = mod(floor(pick.y/2.0)+floor(pick.x/4.0),2.0);
		col *= mix(0.68,1.1,mod(pick.y+cross,2.0));
	}
	if(gold){ col *= 1.18; }
	// Cool bevel shade keeps small silhouettes clear against sunlit plaster.
	float edge = pow(1.0-max(dot(normalize(NORMAL),VIEW),0.0),4.0);
	vec3 final_col = col*(1.0-(paving?0.06:0.22)*edge);
	float final_rough = gold || glaze ? 0.44 : (radial_roof ? 0.72 : (lacquer ? 0.56 : (roof ? 0.88 : (timber ? 0.88 : 0.92))));
	float final_spec = radial_roof ? 0.12 : (lacquer ? 0.22 : (timber ? 0.07 : sheen));

	// Automatic slope & material-aware Rain/Snow weather adaptation
	vec3 wn = normalize(world_nrm);
	if (weather_rain > 0.001) {
		float up_wet = smoothstep(0.25, 0.85, wn.y);
		bool glossy_wet = paving || rock || roof || radial_roof || lacquer || glaze;
		float dark_k = plaster ? 0.84 : (glossy_wet ? 0.58 : 0.74);
		final_col *= mix(1.0, dark_k, weather_rain * (0.48 + 0.52 * up_wet));
		if (glossy_wet) {
			vec2 pw_c = floor(world_pos.xz * 12.0) / 12.0;
			float pud = smoothstep(0.20, 0.65, sin(pw_c.x * 1.4 + sin(pw_c.y * 1.1)) * cos(pw_c.y * 1.3 - pw_c.x * 0.6));
			final_col += vec3(0.035, 0.055, 0.075) * weather_rain * up_wet * (0.35 + 0.65 * pud);
			final_rough = mix(final_rough, mix(0.34, 0.16, pud), weather_rain * up_wet * 0.92);
			final_spec = mix(final_spec, mix(0.38, 0.62, pud), weather_rain * up_wet * 0.92);
		}
	}
	if (weather_snow > 0.001 && !gold) {
		vec2 sc = floor(world_pos.xz * 22.0);
		float sd = fract(sin(dot(sc, vec2(127.1, 311.7))) * 43758.5453);
		float up_s = smoothstep(0.48, 0.80, wn.y);
		// Let walked stone paving show crisp pixel patches of weathered flagstones peeking through snow!
		float tread_patch = paving ? (0.45 + 0.55 * sin(world_pos.x * 0.85 + sin(world_pos.z * 0.75))) : 1.0;
		float snow_scale = paving ? (0.86 * clamp(tread_patch, 0.35, 1.0)) : 1.18;
		float s_prob = clamp(weather_snow * snow_scale * up_s - (1.0 - weather_snow) * 0.32, 0.0, 0.92);
		float is_s = step(sd * 0.90 + 0.05, s_prob);
		vec3 s_col = mix(vec3(0.78, 0.85, 0.93), vec3(0.93, 0.96, 0.99), clamp(0.45 + 0.40 * wn.y, 0.0, 1.0));
		final_col = mix(final_col, s_col, is_s * 0.88);
		final_rough = mix(final_rough, 0.84, is_s);
	}

	ALBEDO = final_col;
	ROUGHNESS = final_rough;
	SPECULAR = final_spec;
	METALLIC = metal;
}
