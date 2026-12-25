shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_disabled, skip_vertex_transform;

// 《欧世兰德传奇 2.0》 Authentic 16-Bit HD-2D Pixel Terrain3D Shader Override (Terrain3D v1.1.0+)
// Preserves 100% of Terrain3D's native GPU clipmap LOD, sculpting, holes, color-map & paintable control-map!
// Upgrades Terrain3D for 《逸剑风云决》 / 《无日港》 16-bit HD-2D aesthetics:
//   1. `filter_nearest_mipmap` crisp pixel-art sampling (ZERO blurry bilinear terrain mud!)
//   2. Hard-edge pixel-dithered interlocking transitions between ALL painted texture slots (Grass/Cobble/Cliff/Dirt)
//   3. Crisp triplanar cliff projection on steep slopes (v_normal.y < 0.74) -> ZERO stretched vertical cliff rock!
//   4. Mossy cut-bank & wet riverbed shading below stream waterline (Y < -8.02)
//   5. Full automatic slope- & surface-aware dynamic weather (`weather_rain` wet sheen/puddles + `weather_snow` pixel dusting)

#define MAX_REGIONS 1024
#define COLOR_MAP vec4(1.0, 1.0, 1.0, 0.5)
#define DIV_255 0.003921568627450

#define DECODE_BLEND(control) float(control >> 14u & 0xFFu) * DIV_255
#define DECODE_AUTO(control) bool(control & 0x1u)
#define DECODE_BASE(control) int(control >> 27u & 0x1Fu)
#define DECODE_OVER(control) int(control >> 22u & 0x1Fu)
#define DECODE_HOLE(control) bool(control >> 2u & 0x1u)

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	#define fma(a, b, c) ((a) * (b) + (c))
	#define dFdxCoarse(a) dFdx(a)
	#define dFdyCoarse(a) dFdy(a)
#endif

// Private uniforms (auto-populated by Terrain3D C++ GDExtension!)
group_uniforms private;
uniform vec3 _target_pos = vec3(0.f);
uniform float _mesh_size = 48.f;
uniform uint _background_mode = 1u;
uniform uint _mouse_layer = 0x80000000u;
uniform float _vertex_spacing = 0.5;
uniform float _vertex_density = 2.0;
uniform float _subdiv = 1.0;
uniform float _region_size = 256.0;
uniform float _region_texel_size = 0.00390625;
uniform int _region_map_size = 32;
uniform int _region_map[1024];
uniform vec2 _region_locations[MAX_REGIONS];
uniform float _texture_normal_depth_array[32];
uniform float _texture_ao_strength_array[32];
uniform float _texture_ao_affect_array[32];
uniform float _texture_roughness_mod_array[32];
uniform float _texture_uv_scale_array[32];
uniform vec4 _texture_color_array[32];
uniform highp sampler2DArray _height_maps : repeat_disable;
uniform highp sampler2DArray _control_maps : repeat_disable;
uniform highp sampler2DArray _color_maps : source_color, filter_linear_mipmap, repeat_disable;
uniform highp sampler2DArray _texture_array_albedo : source_color, filter_nearest_mipmap, repeat_enable;
uniform highp sampler2DArray _texture_array_normal : hint_normal, filter_nearest_mipmap, repeat_enable;
group_uniforms;

// Public uniforms (editable right inside Godot Inspector!)
group_uniforms general_uniforms;
uniform float ground_level : hint_range(-1000., 1000.) = -7.98;
uniform float region_blend : hint_range(.001, 1., 0.001) = 0.25;
uniform bool flat_terrain_normals = false;
uniform bool textures_enabled = true;
uniform float pixel_snap_density : hint_range(8.0, 48.0) = 28.0;
group_uniforms;

group_uniforms auto_shader;
uniform float auto_slope : hint_range(0, 10) = 2.4;
uniform float auto_height_reduction : hint_range(0, 1) = 0.0;
uniform int auto_base_texture : hint_range(0, 31) = 0;   // 0 = Meadow Grass
uniform int auto_overlay_texture : hint_range(0, 31) = 2; // 2 = Stratified Cliff Stone
group_uniforms;

global uniform float weather_rain;
global uniform float weather_snow;

varying vec3 v_vertex;
varying float v_vertex_xz_dist;
varying vec3 v_normal;
varying vec3 v_camera_pos;
varying mat3 TBN;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

ivec3 get_index_coord(const vec2 uv) {
	vec2 r_uv = round(uv);
	ivec2 pos = ivec2(floor(r_uv * _region_texel_size)) + (_region_map_size / 2);
	int bounds = int(uint(pos.x | pos.y) < uint(_region_map_size));
	int map_val = _region_map[pos.y * _region_map_size + pos.x];
	int raw_index = map_val - 1;
	int is_region = bounds * int(raw_index >= 0) * int(raw_index < MAX_REGIONS);
	int is_dummy = bounds * int(map_val < 0);
	int layer_index = is_region * raw_index
	               + is_dummy * (map_val - 1)
	               - (1 - is_region - is_dummy);
	return ivec3(ivec2(mod(r_uv, _region_size)), layer_index);
}

vec3 get_index_uv(const vec2 uv2) {
	ivec2 pos = ivec2(floor(uv2)) + (_region_map_size / 2);
	int bounds = int(uint(pos.x | pos.y) < uint(_region_map_size));
	int map_val = _region_map[pos.y * _region_map_size + pos.x];
	int raw_index = map_val - 1;
	int is_region = bounds * int(raw_index >= 0) * int(raw_index < MAX_REGIONS);
	int is_dummy = bounds * int(map_val < 0);
	int layer_index = is_region * raw_index
	               + is_dummy * (map_val - 1)
	               - (1 - is_region - is_dummy);
	return vec3(uv2 - _region_locations[layer_index], float(layer_index));
}

bool is_none_bg(const vec2 uv) {
	ivec4 regions = ivec4(
		get_index_coord(uv - vec2(0.5, 0.0)).z,
		get_index_coord(uv - vec2(0.0, 0.5)).z,
		get_index_coord(uv + vec2(1.0, 0.0)).z,
		get_index_coord(uv + vec2(0.0, 1.0)).z);
	return any(equal(regions, ivec4(-1)));
}

float check_region(const vec2 uv2) {
	ivec2 pos = ivec2(floor(uv2)) + (_region_map_size / 2);
	int bounds = int(uint(pos.x | pos.y) < uint(_region_map_size));
	int raw_index = _region_map[pos.y * _region_map_size + pos.x] - 1;
	int is_valid = bounds * int(raw_index >= 0) * int(raw_index < MAX_REGIONS);
	return float(is_valid);
}

float get_region_blend(vec2 uv2) {
	uv2 -= 0.5011;
	const vec2 offset = vec2(0.0, 1.0);
	float a = check_region(uv2 + offset.xy);
	float b = check_region(uv2 + offset.yy);
	float c = check_region(uv2 + offset.yx);
	float d = check_region(uv2 + offset.xx);
	vec2 blend_factor = vec2(2.0 + 126.0 * (1.0 - region_blend));
	vec2 f = clamp(fract(uv2), 1e-6, 1.0 - 1e-6);
	vec2 w = 1.0 / (1.0 + exp(blend_factor * log((1.0 - f) / f)));
	float blend = mix(mix(d, c, w.x), mix(a, b, w.x), w.y);
	return (1.0 - blend) * 2.0;
}

float interpolated_height(vec2 pos) {
	const vec2 offsets = vec2(0, 1);
	vec2 index_id = floor(pos);
	ivec3 index[4];
	index[0] = get_index_coord(index_id + offsets.xy);
	index[1] = get_index_coord(index_id + offsets.yy);
	index[2] = get_index_coord(index_id + offsets.yx);
	index[3] = get_index_coord(index_id + offsets.xx);
	float h0 = texelFetch(_height_maps, index[0], 0).r;
	float h1 = texelFetch(_height_maps, index[1], 0).r;
	float h2 = texelFetch(_height_maps, index[2], 0).r;
	float h3 = texelFetch(_height_maps, index[3], 0).r;
	vec2 f = fract(pos);
	vec2 i = 1.0 - f;
	vec4 w = vec4(i.x * f.y, f.x * f.y, f.x * i.y, i.x * i.y);
	return h0 * w[0] + h1 * w[1] + h2 * w[2] + h3 * w[3];
}

void vertex() {
	v_camera_pos = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
	v_vertex = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_vertex_xz_dist = length(v_vertex.xz - _target_pos.xz);

	float scale = MODEL_MATRIX[0][0];
	float inv_scale = 1.0 / scale;
	float max_xz = max(abs(v_vertex.x - _target_pos.x), abs(v_vertex.z - _target_pos.z));
	float vertex_lerp = smoothstep(0.0, 1.0, (max_xz * inv_scale - _mesh_size - 4.0) / (_mesh_size - 4.0));
	vec2 vertex_fract = fract(VERTEX.xz * 0.5) * 2.0;
	vec2 shift = (scale < _vertex_spacing / _subdiv + 1e-6) ?
		mix(vertex_fract, vec2(vertex_fract.x, -vertex_fract.y),
			round(fract(round(mod(v_vertex.z * inv_scale, 4.0)) *
			round(mod(v_vertex.x * inv_scale, 4.0)) * 0.25))) :
		vertex_fract * round((fract(v_vertex.xz * 0.25 * inv_scale) - 0.5) * 4.0);
	vec2 start_pos = v_vertex.xz * _vertex_density;
	vec2 end_pos = (v_vertex.xz - shift * scale) * _vertex_density;
	v_vertex.xz -= shift * scale * vertex_lerp;

	UV = v_vertex.xz * _vertex_density;
	UV2 = fma(UV, vec2(_region_texel_size), vec2(0.5 * _region_texel_size));

	ivec3 v_region = get_index_coord(start_pos);
	uint control = floatBitsToUint(texelFetch(_control_maps, v_region, 0)).r;
	bool hole = DECODE_HOLE(control);

	if (!(CAMERA_VISIBLE_LAYERS == _mouse_layer) &&
			(hole || (_background_mode == 0u && is_none_bg(UV)))) {
		v_vertex.x = 0. / 0.;
	} else {
		float h, u, v;
		if (scale < _vertex_spacing) {
			h = interpolated_height(UV);
			u = interpolated_height(UV + vec2(1, 0));
			v = interpolated_height(UV + vec2(0, 1));
		} else {
			ivec3 coord_a = get_index_coord(start_pos);
			ivec3 coord_b = get_index_coord(end_pos);
			ivec3 coord_ua = get_index_coord(start_pos + vec2(1, 0));
			ivec3 coord_ub = get_index_coord(end_pos + vec2(1, 0));
			ivec3 coord_va = get_index_coord(start_pos + vec2(0, 1));
			ivec3 coord_vb = get_index_coord(end_pos + vec2(0, 1));
			h = mix(texelFetch(_height_maps, coord_a, 0).r, texelFetch(_height_maps, coord_b, 0).r, vertex_lerp);
			u = mix(texelFetch(_height_maps, coord_ua, 0).r, texelFetch(_height_maps, coord_ub, 0).r, vertex_lerp);
			v = mix(texelFetch(_height_maps, coord_va, 0).r, texelFetch(_height_maps, coord_vb, 0).r, vertex_lerp);
		}
		vec2 ruv = UV * _region_texel_size;
		h = mix(h, ground_level, smoothstep(0.0, 1.0, get_region_blend(ruv)));
		u = mix(u, ground_level, smoothstep(0.0, 1.0, get_region_blend(ruv + vec2(_region_texel_size, 0.0))));
		v = mix(v, ground_level, smoothstep(0.0, 1.0, get_region_blend(ruv + vec2(0.0, _region_texel_size))));

		v_vertex.y = h;
		v_normal = normalize(vec3(h - u, _vertex_spacing, h - v));
	}

	VERTEX = (VIEW_MATRIX * vec4(v_vertex, 1.0)).xyz;
	vec3 w_tangent = normalize(cross(v_normal, vec3(0.0, 0.0, 1.0)));
	vec3 w_binormal = normalize(cross(v_normal, w_tangent));
	TBN = mat3(w_tangent, w_binormal, v_normal);
	NORMAL = normalize((VIEW_MATRIX * vec4(v_normal, 0.0)).xyz);
	BINORMAL = normalize((VIEW_MATRIX * vec4(w_binormal, 0.0)).xyz);
	TANGENT = normalize((VIEW_MATRIX * vec4(w_tangent, 0.0)).xyz);
}

// One small, broken silhouette per cell. Red is the body, green the lit rim.
// The world-space pixel grid keeps pebbles and fallen leaves anchored while moving.
vec2 ground_fleck(vec2 pixel, float seed) {
	vec2 cell = floor(pixel / 7.0);
	float pick = hash21(cell + seed);
	vec2 offset = floor(vec2(hash21(cell.yx - seed), pick) * 3.0) - 1.0;
	vec2 q = mod(pixel, 7.0) - 3.0 - offset;
	if (pick > .5) {
		q = q.yx;
	}
	q.y += floor(q.x * .5 + .5) * (pick > .25 && pick < .75 ? 1.0 : -1.0);
	float body = 1.0 - step(1.8, abs(q.x) + 1.45 * abs(q.y));
	return vec2(body, body * step(.5, q.x - q.y));
}

// Sample a Terrain3D texture slot with crisp triplanar projection for steep cliff faces (ID 2)!
vec4 sample_slot_albedo(int id, vec3 wpos, vec3 wnrm, vec4 base_dd) {
	// Street stones are hand-sized setts. Cliff strata span multiple metres.
	float sc = _texture_uv_scale_array[id] * (id == 1 ? 1.25 : (id == 2 ? .31 : .54));
	wpos = floor(wpos * 58.1) / 58.1;
	if (id == 2 && wnrm.y < 0.78) {
		// Crisp triplanar projection on vertical & sloped cliff walls -> ZERO stretched rock!
		vec3 aw = abs(wnrm);
		aw = pow(aw, vec3(4.0));
		aw /= max(0.001, aw.x + aw.y + aw.z);
		vec3 p = wpos * sc;
		p.x += .12 * sin(wpos.z * .74) + .024 * wpos.y;
		p.z += .13 * sin(wpos.x * .63) - .038 * wpos.y;
		p.y += .096 * sin(wpos.x * .61 + wpos.z * .81);
		vec4 ax = texture(_texture_array_albedo, vec3(p.zy, float(id)), -0.35);
		vec4 ay = texture(_texture_array_albedo, vec3(p.xz, float(id)), -0.35);
		vec4 az = texture(_texture_array_albedo, vec3(p.xy, float(id)), -0.35);
		vec4 res = ax * aw.x + ay * aw.y + az * aw.z;
		// Crisp sunlit vs slate shadow facet modulation on chiseled cliffs
		float facet = mix(0.86, 1.08, clamp(wnrm.y * 0.45 + wnrm.z * 0.35 - wnrm.x * 0.20 + 0.45, 0.0, 1.0));
		res.rgb *= _texture_color_array[id].rgb * facet;
		return res;
	}
	vec2 id_uv = fma(wpos.xz, vec2(sc), vec2(0.5));
	if (id == 1) {
		id_uv = mat2(vec2(.96,.28), vec2(-.28,.96)) * id_uv;
		id_uv.y *= 1.12;
	}
	vec4 i_dd = base_dd * sc;
	vec4 alb = textureGrad(_texture_array_albedo, vec3(id_uv, float(id)), i_dd.xy, i_dd.zw);
	alb.rgb *= _texture_color_array[id].rgb;
	return alb;
}

void fragment() {
	vec3 wn = normalize(v_normal);
	vec2 uv = UV;
	vec2 uv2 = UV2;
	vec3 region_uv = get_index_uv(uv2);

	vec3 base_ddx = dFdxCoarse(v_vertex);
	vec3 base_ddy = dFdyCoarse(v_vertex);
	vec4 base_dd = vec4(base_ddx.xz, base_ddy.xz);
	float region_mip = log2(max(length(base_ddx.xz), length(base_ddy.xz)) * _vertex_density);
	vec4 color_map = region_uv.z > -1.0 ? textureLod(_color_maps, region_uv, region_mip) : COLOR_MAP;
	// Untinted areas keep their original palette. Fade tiny marks away at distance.
	float brush = smoothstep(.0, .12, 1.0 - min(color_map.r, min(color_map.g, color_map.b)));
	float detail = brush * (1.0 - smoothstep(.028, .082, max(length(base_ddx), length(base_ddy))));

	// Pixel-quantized dither threshold for crisp 《无日港》 / 《逸剑风云决》 hard-edge interlocking borders!
	vec2 p_cell = floor(v_vertex.xz * pixel_snap_density);
	vec2 p_clump = floor(v_vertex.xz * (pixel_snap_density * 0.5));
	float dither_thr = mix(hash21(p_clump), hash21(p_cell), 0.52);

	// Subtle organic pixel-aligned wobble on Terrain3D control-map lookup so brush edges interlock like hand-painted pixel art!
	vec2 wob_off = vec2(
		sin(p_cell.y * 0.14 + p_cell.x * 0.08),
		cos(p_cell.x * 0.14 - p_cell.y * 0.09)
	) * 0.18 * _vertex_density;
	vec2 uv_wob = uv + wob_off;
	vec2 index_id = floor(uv_wob);
	vec2 weight = min(fract(uv_wob), 1.0 - 1e-7);
	vec2 invert = 1.0 - weight;
	vec4 weights = vec4(
		invert.x * weight.y,
		weight.x * weight.y,
		weight.x * invert.y,
		invert.x * invert.y
	);

	const vec3 offsets = vec3(0, 1, 2);
	ivec3 index[4];
	index[0] = get_index_coord(index_id + offsets.xy);
	index[1] = get_index_coord(index_id + offsets.yy);
	index[2] = get_index_coord(index_id + offsets.yx);
	index[3] = get_index_coord(index_id + offsets.xx);

	vec3 col = vec3(0.45, 0.58, 0.35);
	int winning_id = 0;

	if (textures_enabled) {
		uvec4 control = floatBitsToUint(vec4(
			texelFetch(_control_maps, index[0], 0).r,
			texelFetch(_control_maps, index[1], 0).r,
			texelFetch(_control_maps, index[2], 0).r,
			texelFetch(_control_maps, index[3], 0).r));

		// Auto-slope cliff rock strictly on steep slopes (above streambed!) when control pixel has auto=true
		float slope_val = clamp((0.80 - wn.y) * auto_slope, 0.0, 1.0);
		float auto_blend = clamp(slope_val - auto_height_reduction * 0.01 * v_vertex.y, 0.0, 1.0);
		uvec4 is_auto = (control & uvec4(0x1u)) |
			uvec4(lessThan(ivec4(index[0].z, index[1].z, index[2].z, index[3].z), ivec4(0)));
		uint u_auto =
			((uint(auto_base_texture) & 0x1Fu) << 27u) |
			((uint(auto_overlay_texture) & 0x1Fu) << 22u) |
			((uint(fma(auto_blend, 255.0, 0.5)) & 0xFFu) << 14u);
		control = control * (1u - is_auto) + u_auto * is_auto;

		// Accumulate weights for our 4 primary terrain materials (0=Grass, 1=Cobble, 2=Cliff, 3=Dirt)
		float slot_w[4] = {0.0, 0.0, 0.0, 0.0};
		for (int i = 0; i < 4; i++) {
			int b_id = clamp(int(control[i] >> 27u & 0x1Fu), 0, 3);
			int o_id = clamp(int(control[i] >> 22u & 0x1Fu), 0, 3);
			float bw = float(control[i] >> 14u & 0xFFu) * DIV_255;
			slot_w[b_id] += weights[i] * (1.0 - bw);
			slot_w[o_id] += weights[i] * bw;
		}
		// Force cliff rock onto genuinely steep sculpted slopes (n.y < 0.72) even over hand-painted grass!
		float force_cliff = (1.0 - smoothstep(.55, .76, wn.y)) * smoothstep(-8.15, -7.75, v_vertex.y);
		if (force_cliff > 0.01) {
			slot_w[0] *= (1.0 - force_cliff);
			slot_w[3] *= (1.0 - force_cliff);
			slot_w[2] += force_cliff * (1.0 - slot_w[1]);
		}

		// Interlock the four painted surfaces with patches of exposed earth.
		vec2 p = p_cell / pixel_snap_density;
		float patch = .50 + .21 * sin(p.x * .57 + p.y * .81) + .15 * cos(p.x * 1.73 - p.y * .64)
		              + .11 * sin(p.x * 2.6 + p.y * 1.85);
		float grit = hash21(floor(p * 7.0)) * .55 + dither_thr * .45;
		float stain = .5 + .22 * sin(dot(p, vec2(2.17, 1.39)) + patch * 5.0)
			+ .17 * cos(dot(p, vec2(-3.1, 4.46))) + .11 * (grit - .5);
		float cliff = smoothstep(.14, .73, slot_w[2] + .32 * (patch - .5) + .22 * (grit - .5));
		float paving = smoothstep(.07, .91, slot_w[1] + .32 * (grit - .5));
		float dust = smoothstep(.06, .96, slot_w[3] + .39 * (grit - .5));
		winning_id = paving > .48 ? 1 : (cliff > .48 ? 2 : (dust > .48 ? 3 : 0));
		vec3 grass = sample_slot_albedo(0, v_vertex, wn, base_dd).rgb;
		col = grass * mix(vec3(.37,.36,.29),vec3(.76,.75,.66),patch) * (.85+.26*grit);
		float straw = smoothstep(.065, .30, color_map.g - color_map.b) * step(.68, stain + .16 * grit);
		col = mix(col, col * vec3(1.32, 1.01, .79) + vec3(.036, .014, .002), straw * detail);
		if (cliff > 0.0) {
			vec3 rock = sample_slot_albedo(2, v_vertex, wn, base_dd).rgb;
			rock *= vec3(.86,.79,.67) * (.72+.46*patch);
			col = mix(col, rock, cliff);
		}
		if (dust + paving > 0.0) {
			vec3 earth = sample_slot_albedo(3, v_vertex, wn, base_dd).rgb;
			earth *= vec3(.63,.67,.63) * (.82+.31*patch);
			// Loose grit gathers on path shoulders. Keep the tread comparatively clear.
			float verge = 1.0 - smoothstep(.52, .94, slot_w[3]);
			float gravel = step(.92 - .23 * verge, hash21(floor(p_cell / 7.0) + 8.7)) * detail;
			vec2 chip = ground_fleck(p_cell, 8.7);
			earth = mix(earth, vec3(.151, .126, .088) + chip.y * vec3(.17, .16, .13), gravel * chip.x * .76);
			col = mix(col, earth, dust);
			if (paving > 0.0) {
				vec3 stone_pos = v_vertex;
				stone_pos.xz += .045 * brush * vec2(sin(p.y * 1.73 + p.x * .84), cos(p.x * 1.25 - p.y * .68));
				vec3 sett = sample_slot_albedo(1, stone_pos, wn, base_dd).rgb;
				float luma = dot(sett, vec3(.27,.61,.12));
				sett = mix(sett, vec3(luma), .45) * vec3(.59,.61,.59) + vec3(.034,.030,.019);
				sett *= .86+.22*patch;
				// Use the source stones' dark joints. A worn edge reveals the earth underneath.
				float joint = 1.0 - smoothstep(.064, .171, luma);
				float wear = 1.0 - smoothstep(.42, .97, slot_w[1]);
				float moss = joint * smoothstep(.44, .74, stain + .16 * wear) * detail;
				sett = mix(sett, grass * vec3(.38, .48, .31), moss * .76);
				float gap = smoothstep(.60, .77, stain + .08 * joint) * wear * brush;
				sett = mix(sett, earth, gap);
				// 实体砖下露出夯土和细砾，避免砖缝中再出现一层完整的卵石路。
				vec2 road = abs(p - vec2(-.1, 25.57)) - vec2(10.44, 3.23);
				vec2 street = abs(p - vec2(-5.32, 29.99)) - vec2(10.77, 1.48);
				vec2 east = abs(p - vec2(13.2, 28.75)) - vec2(5.14, .98);
				float border = min(max(road.x,road.y), min(max(street.x,street.y), max(east.x,east.y)));
				float bed = (1.0 - smoothstep(-1.6,.86,border + (stain - .5) * 1.24))
						* (1.0 - smoothstep(.08,.32,abs(v_vertex.y + 6.4)));
				sett = mix(sett, earth * vec3(.73,.74,.69), bed * .88);
				col = mix(col, sett, paving);
			}
		}
		// Warm umber brush strokes under the trees carry small drifts of leaf litter.
		float litter = smoothstep(.095, .245, color_map.r - color_map.g) * detail;
		if (litter > .0) {
			vec2 leaf = ground_fleck(p_cell, 31.2);
			float hue = hash21(floor(p_cell / 7.0) - 6.5);
			vec3 ochre = mix(vec3(.34, .074, .016), vec3(.61, .335, .059), hue);
			float scatter = step(.69 - .37 * stain, hash21(floor(p_cell / 7.0) + 13.8));
			col = mix(col, ochre * (.79 + .43 * leaf.y), scatter * litter * leaf.x);
		}
	}

	// The water plane is at -8.65. Break up the exposed bank with damp silt and moss.
	if (v_vertex.y < -8.04) {
		float bank_y = v_vertex.y + brush * (.074 * sin(v_vertex.x * 2.7 + v_vertex.z * 1.52)
			+ .048 * (hash21(floor(p_cell / 5.0)) - .5));
		float cut = 1.0 - smoothstep(-8.22, -8.04, min(bank_y, v_vertex.y));
		float wet_bed = 1.0 - smoothstep(-9.10, -8.55, v_vertex.y);
		vec3 rock_bank = sample_slot_albedo(2, v_vertex, wn, base_dd).rgb * vec3(0.76, 0.82, 0.78);
		vec3 dirt_bank = sample_slot_albedo(3, v_vertex, wn, base_dd).rgb * vec3(0.68, 0.65, 0.56);
		float use_rock = step(dither_thr, (1.0 - smoothstep(-8.48, -8.12, bank_y)) * 0.82 + (1.0 - wn.y) * 0.45);
		vec3 bank_col = mix(dirt_bank, rock_bank, use_rock);
		float damp = 1.0 - smoothstep(-8.66, -8.27, bank_y);
		float bank_moss = smoothstep(-8.54, -8.24, bank_y) * step(.54, hash21(floor(p_cell / 9.0)) + .17 * wn.y);
		bank_col *= mix(vec3(1.0), vec3(.65, .78, .80), damp * brush);
		bank_col = mix(bank_col, bank_col * vec3(.51, .81, .39), bank_moss * brush);
		vec3 bed_col  = mix(dirt_bank * 0.62, rock_bank * 0.58, 0.55);
		col = mix(col, mix(bank_col, bed_col, wet_bed), cut);
	}
	col *= color_map.rgb;

	// Dynamic 4-Season Weather Adaptation (Rain + Snow)
	float flat_up = smoothstep(0.60, 0.88, wn.y);
	float surface_hard = (winning_id == 1 || winning_id == 2) ? 1.0 : ((winning_id == 3) ? 0.65 : 0.0);
	float out_rough = 0.94;
	if (weather_rain > 0.001) {
		float wet_dark = mix(0.78, 0.64, surface_hard);
		col *= mix(1.0, wet_dark, weather_rain);
		vec2 p_px = floor(v_vertex.xz * 24.0) / 24.0;
		float pn = 0.50 * sin(p_px.x * 0.42 + p_px.y * 0.31) * cos(p_px.x * 0.27 - p_px.y * 0.49)
		         + 0.32 * sin(p_px.x * 1.15 - p_px.y * 0.92 + 1.4)
		         + 0.18 * cos(p_px.x * 2.10 + p_px.y * 1.85);
		float puddle = step(dither_thr * 0.45 + 0.18, smoothstep(0.10, 0.56, pn)) * flat_up * surface_hard * weather_rain;
		col = mix(col, col * 0.70 + vec3(0.05, 0.08, 0.10), puddle * 0.58);
		out_rough = mix(0.94, mix(0.52, 0.12, puddle), weather_rain);
	}
	if (weather_snow > 0.001) {
		float s_slope = smoothstep(0.50, 0.86, wn.y);
		float s_bias = (winning_id == 1) ? -0.06 : 0.12;
		float s_prob = clamp(weather_snow * 1.14 * s_slope + s_bias - (1.0 - weather_snow) * 0.26, 0.0, 1.0);
		float is_snow = step(dither_thr * 0.92 + 0.04, s_prob);
		vec3 snow_col = mix(vec3(0.84, 0.89, 0.95), vec3(0.96, 0.98, 1.00), clamp(0.45 + 0.55 * wn.y, 0.0, 1.0));
		col = mix(col, snow_col, is_snow * 0.94);
	}

	ALBEDO = col;
	ROUGHNESS = out_rough;
}
