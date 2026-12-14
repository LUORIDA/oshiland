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
uniform bool pavilion_deck = false;
uniform bool glaze = false;
uniform bool wicker = false;
uniform vec4 thread : source_color = vec4(0.94,0.77,0.49,1.0);
varying vec3 pos;
varying vec3 axis;
varying vec3 world_pos;

void vertex(){
	pos = VERTEX;
	axis = NORMAL;
	world_pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	if(cloth && VERTEX.y > 2.0){
		float free_edge = (1.0-smoothstep(0.7,1.45,abs(pos.x))) * smoothstep(0.18,0.90,abs(pos.z));
		float phase = TIME*1.65+MODEL_MATRIX[3].x+pos.x*2.2;
		VERTEX.y += 0.022*free_edge*(sin(phase)+0.32*sin(phase*2.3));
	}
}

void fragment(){
	vec3 n = normalize(axis);
	vec3 a = abs(n);
	vec3 p = (paving ? world_pos : pos)*repeats;
	// Project along the length of a beam. Keep wood grain upright on vertical posts & doors.
	vec2 uv = a.y >= max(a.z,a.x) ? p.xz : (a.x>a.z ? p.zy : p.xy);
	if (timber && a.y < 0.55) { uv = uv.yx; }
	if (roof && a.y > 0.4) { uv = p.xz; }
	vec3 col;
	if (radial_roof) {
		// Octagonal Xianxia pavilion roof: project imperial glazed pan-tiles radially down each of the 8 curved hips!
		float ang = atan(pos.z, pos.x);
		float rad = length(pos.xz);
		float seg = mod(ang + PI + PI * 0.125, PI * 0.25) - PI * 0.125;
		float across = tan(seg) * rad;
		float down = (rad / max(cos(seg), 0.7)) * 1.18;
		vec2 ruv = vec2(across, down) * repeats;
		// Smooth screen-space LOD from continuous pos.xz -> ZERO mip-seam artifact across the 8 hip ridges!
		float px_step = max(length(dFdx(pos.xz)), length(dFdy(pos.xz))) * repeats * 128.0;
		float lod = clamp(log2(max(px_step, 0.25)) - 0.35, 0.0, 4.0);
		vec3 tile_c = textureLod(paint, ruv, lod).rgb;
		vec3 under_c = vec3(0.055, 0.135, 0.135);
		col = mix(under_c, tile_c, smoothstep(0.06, 0.38, n.y));
	} else if (paving) {
		// Break the long joint at each five-course boundary. Sample with the
		// original gradients so the shift doesn't blur across a whole slab.
		vec2 slab = uv;
		slab.x += floor(uv.y)*0.317;
		col = textureGrad(paint,slab,dFdx(uv),dFdy(uv)).rgb;
		if (pavilion_deck) {
			// Warm imperial white-jade / dove-stone octagonal pavilion terrace pavers
			col = mix(col, vec3(0.36, 0.35, 0.31), 0.26);
		} else {
			col = mix(col, vec3(0.245, 0.254, 0.249), 0.36);
		}
		// Crisp dark stone collar framing the inlaid 16-bit Taiji plaza mosaic (r = 2.70m)
		if (!pavilion_deck && world_pos.y > -0.6 && a.y > 0.85) {
			float radius = length(world_pos.xz-vec2(0.3,0.9));
			float aa = max(fwidth(radius),0.005);
			float band = 1.0-smoothstep(0.11-aa,0.11+aa,abs(radius-2.72));
			float rim = 1.0-smoothstep(0.012,0.012+aa,abs(abs(radius-2.72)-0.085));
			col = mix(col,vec3(0.085,0.115,0.132),band*0.86);
			col = mix(col,vec3(0.45,0.38,0.24),rim*0.72);
		}
	} else if (plaster) {
		// Mirror adjacent repeats so the plaster wash meets smoothly at the boundary.
		vec2 mirrored = 1.0-abs(mod(uv,2.0)-1.0);
		col = textureGrad(paint,mirrored,dFdx(uv),dFdy(uv)).rgb;
	} else if (timber) {
		// Dressed architectural timber: calm straight planed grain (no mirrored bark swirls!)
		// + crisp 48px/m staggered floorboards on horizontal decks, floors & tabletops.
		vec3 timber_mid = lacquer ? vec3(0.48, 0.22, 0.16) : vec3(0.172, 0.0591, 0.0246);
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
			col = mix(timber_mid, raw_w, 0.52);
			col *= 0.92 + 0.16 * h;
			float ry = fract(gp.y / pw) * pw;
			float rx = fract((gp.x + stag) / pl) * pl;
			float groove = float(ry < 0.022 || rx < 0.022);
			float lip = float((ry >= 0.022 && ry < 0.044) || (rx >= 0.022 && rx < 0.044)) * (1.0 - groove);
			col *= mix(1.0, 0.50, groove);
			col *= mix(1.0, 1.10, lip);
		} else {
			vec2 tuv = vec2(uv.x * 0.72, uv.y * 1.18);
			vec3 raw_w = textureGrad(paint, tuv, dFdx(tuv), dFdy(tuv)).rgb;
			if (lacquer) {
				// Use aged_fir luminance as subtle carved woodgrain inside rich vermilion temple lacquer!
				float grain_l = dot(raw_w, vec3(0.30, 0.50, 0.20));
				col = vec3(0.76 + (grain_l - 0.16) * 1.35);
			} else {
				col = mix(timber_mid, raw_w, 0.68);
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
	ALBEDO = col*(1.0-(paving?0.06:0.22)*edge);
	ROUGHNESS = gold || glaze ? 0.44 : (radial_roof ? 0.54 : (lacquer ? 0.56 : (roof ? 0.70 : (timber ? 0.74 : 0.90))));
	SPECULAR = radial_roof ? 0.24 : (lacquer ? 0.22 : (timber ? 0.16 : sheen));
	METALLIC = metal;
}
