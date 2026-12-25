shader_type canvas_item;

// 主角左上角状态栏着色器：圆形正脸头像徽章 + 吞口衔节 + 唐横刀主刃气血条 + 贴腹短锋灵力条（凡人期上锁）
uniform sampler2D portrait_tex : source_color, repeat_disable, filter_linear_mipmap;
uniform vec2 widget_size = vec2(352.0, 96.0);
uniform float hp_ratio : hint_range(0.0, 1.0) = 1.0;
uniform float hp_trail : hint_range(0.0, 1.0) = 1.0;
uniform float qi_ratio : hint_range(0.0, 1.0) = 0.0;
uniform float qi_unlocked : hint_range(0.0, 1.0) = 0.0;
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform float anim_time = 0.0;

float sd_round_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + vec2(r);
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

// 精确 4 顶点凸多边形 SDF（保证唐横刀斜切锋刃与直背各处边框等宽锐利）
float sd_quad(vec2 p, vec2 v0, vec2 v1, vec2 v2, vec2 v3) {
	vec2 v[4];
	v[0] = v0;
	v[1] = v1;
	v[2] = v2;
	v[3] = v3;
	float d = dot(p - v[0], p - v[0]);
	float s = 1.0;
	int j = 3;
	for (int i = 0; i < 4; i++) {
		vec2 vi = v[i];
		vec2 vj = v[j];
		vec2 e = vj - vi;
		vec2 w = p - vi;
		vec2 b = w - e * clamp(dot(w, e) / max(dot(e, e), 1e-5), 0.0, 1.0);
		d = min(d, dot(b, b));
		bool c0 = p.y >= vi.y;
		bool c1 = p.y < vj.y;
		bool c2 = e.x * w.y > e.y * w.x;
		if ((c0 && c1 && c2) || (!c0 && !c1 && !c2)) {
			s = -s;
		}
		j = i;
	}
	return s * sqrt(d);
}

vec4 blend_over(vec4 dst, vec4 src) {
	float a = src.a + dst.a * (1.0 - src.a);
	vec3 rgb = (a > 1e-4) ? ((src.rgb * src.a + dst.rgb * dst.a * (1.0 - src.a)) / a) : vec3(0.0);
	return vec4(rgb, a);
}

void fragment() {
	vec2 p = UV * widget_size;

	// 几何基准
	vec2 c_pos = vec2(46.0, 48.0);
	float r_inner = 31.5;
	float r_outer = 37.5;

	// 唐横刀主刃（气血）：直背 y=26 -> 刀尖 x=336，切刃角 ~29.4° (304,44 -> 336,26)
	float d_hp = sd_quad(p, vec2(70.0, 26.0), vec2(336.0, 26.0), vec2(304.0, 44.0), vec2(70.0, 44.0));
	// 贴腹短锋（灵力）：直背 y=51 -> 锋尖 x=272，同角斜切 (249,64 -> 272,51)
	float d_qi = sd_quad(p, vec2(70.0, 51.0), vec2(272.0, 51.0), vec2(249.0, 64.0), vec2(70.0, 64.0));
	// 吞口 / 刀镡衔节（从头像圆环右侧自然引出双刃）
	float d_collar = sd_quad(p, vec2(74.0, 23.5), vec2(91.0, 23.5), vec2(87.0, 66.5), vec2(74.0, 66.5));
	// 头像圆环
	float d_circ = length(p - c_pos) - r_outer;

	// 1. 统一柔和底层投影
	vec2 sp = p - vec2(1.5, 3.0);
	float sh_hp = sd_quad(sp, vec2(70.0, 26.0), vec2(336.0, 26.0), vec2(304.0, 44.0), vec2(70.0, 44.0));
	float sh_qi = sd_quad(sp, vec2(70.0, 51.0), vec2(272.0, 51.0), vec2(249.0, 64.0), vec2(70.0, 64.0));
	float sh_col = sd_quad(sp, vec2(74.0, 23.5), vec2(91.0, 23.5), vec2(87.0, 66.5), vec2(74.0, 66.5));
	float sh_cir = length(sp - c_pos) - r_outer;
	float d_shadow = min(min(sh_hp, sh_qi), min(sh_col, sh_cir));
	float shadow_a = (1.0 - smoothstep(-1.5, 6.5, d_shadow)) * 0.44;
	vec4 out_col = vec4(0.02, 0.03, 0.04, shadow_a);

	// 2. 贴腹短锋（灵力条：凡人期上锁 / 仙途期青碧灵力）
	float qi_mask = 1.0 - smoothstep(-0.7, 0.7, d_qi);
	if (qi_mask > 0.001) {
		float qv = clamp((p.y - 51.0) / 13.0, 0.0, 1.0);
		float qi_x = mix(89.0, 274.0, qi_ratio) - (p.y - 51.0) * 1.65;
		// 玄铁刀槽底
		vec3 slot_col = mix(vec3(0.09, 0.11, 0.13), vec3(0.14, 0.17, 0.19), 1.0 - qv);
		// 凡人未解锁时的暗封印斜纹
		float hatch = smoothstep(0.35, 0.65, sin((p.x + p.y * 1.15) * 0.72) * 0.5 + 0.5);
		vec3 locked_slot = slot_col + vec3(0.035, 0.04, 0.045) * hatch;

		// 解锁后的青碧玉色灵力流光
		float qi_edge = 1.0 - smoothstep(-1.0, 1.0, p.x - qi_x);
		float qi_wave = sin(p.x * 0.08 - anim_time * 2.6) * 0.5 + 0.5;
		vec3 qi_fill = mix(vec3(0.11, 0.50, 0.47), vec3(0.28, 0.84, 0.75), 1.0 - qv * 0.85);
		qi_fill += vec3(0.20, 0.34, 0.32) * (1.0 - smoothstep(0.0, 0.32, qv));
		qi_fill += vec3(0.06, 0.12, 0.11) * qi_wave;
		vec3 unlocked_slot = mix(slot_col, qi_fill, qi_edge * step(0.001, qi_ratio));

		vec3 inner_qi = mix(locked_slot, unlocked_slot, qi_unlocked);

		// 刀框与冷铁刀脊亮边
		float inner_mask = 1.0 - smoothstep(-2.3, -1.3, d_qi);
		vec3 frame_qi = mix(vec3(0.18, 0.21, 0.24), vec3(0.46, 0.43, 0.36), (1.0 - qv) * 0.75);
		frame_qi = mix(frame_qi, vec3(0.36, 0.64, 0.58), qi_unlocked * (1.0 - qv) * 0.45);
		float top_ridge = (1.0 - smoothstep(0.0, 1.5, abs(p.y - 52.0))) * smoothstep(82.0, 96.0, p.x);
		vec3 qi_rgb = mix(frame_qi, inner_qi, inner_mask);
		qi_rgb += vec3(0.38, 0.42, 0.44) * top_ridge * mix(0.22, 0.40, qi_unlocked);
		// 极细外轮廓压暗
		float rim_dark = smoothstep(-1.1, 0.2, d_qi);
		qi_rgb = mix(qi_rgb, vec3(0.05, 0.06, 0.07), rim_dark * 0.75);

		out_col = blend_over(out_col, vec4(qi_rgb, qi_mask));
	}

	// 3. 唐横刀主刃（气血条）
	float hp_mask = 1.0 - smoothstep(-0.7, 0.7, d_hp);
	if (hp_mask > 0.001) {
		float hv = clamp((p.y - 26.0) / 18.0, 0.0, 1.0);
		// 像素空间斜切刃口：满血严丝合缝灌满刀尖，扣血沿横刀切刃角斜退
		float trail_x = mix(90.0, 338.0, hp_trail) - (p.y - 26.0) * 1.65;
		float hp_x = mix(90.0, 338.0, hp_ratio) - (p.y - 26.0) * 1.65;

		// 深墨铁刀槽 + 中央暗血槽线
		vec3 slot_hp = mix(vec3(0.08, 0.09, 0.11), vec3(0.15, 0.16, 0.19), 1.0 - hv);
		float fuller = 1.0 - smoothstep(0.0, 1.8, abs(p.y - 35.0));
		slot_hp -= vec3(0.03) * fuller;

		// 受伤残血缓降条（暖金白）
		float trail_edge = 1.0 - smoothstep(-1.0, 1.0, p.x - trail_x);
		vec3 trail_col = mix(vec3(0.78, 0.52, 0.22), vec3(0.98, 0.88, 0.62), 1.0 - hv);
		vec3 inner_hp = mix(slot_hp, trail_col, trail_edge * step(0.001, hp_trail));

		// 主气血朱砂暗红渐变 + 刃背寒光
		float hp_edge = 1.0 - smoothstep(-1.0, 1.0, p.x - hp_x);
		vec3 blood_col = mix(vec3(0.56, 0.11, 0.10), vec3(0.84, 0.23, 0.19), 1.0 - hv * 0.82);
		blood_col = mix(blood_col, vec3(0.96, 0.44, 0.30), (1.0 - smoothstep(0.0, 0.28, hv)) * 0.55);
		// 扣血刃口一抹微亮锋芒
		float cg = (p.x - hp_x) * 0.35;
		float cut_glint = exp(-cg * cg) * step(0.02, hp_ratio) * step(hp_ratio, 0.995);
		blood_col += vec3(0.42, 0.24, 0.16) * cut_glint;
		inner_hp = mix(inner_hp, blood_col, hp_edge * step(0.001, hp_ratio));

		// 锻铁 + 暗金刀背边框
		float inner_mask = 1.0 - smoothstep(-2.4, -1.4, d_hp);
		vec3 frame_hp = mix(vec3(0.19, 0.21, 0.24), vec3(0.66, 0.58, 0.44), 1.0 - hv);
		// 刀背寒光脊线
		float spine_glint = (1.0 - smoothstep(0.0, 1.6, abs(p.y - 27.3))) * smoothstep(82.0, 96.0, p.x);
		float tip_sheen = smoothstep(296.0, 334.0, p.x) * (1.0 - hv) * 0.28;
		vec3 hp_rgb = mix(frame_hp, inner_hp, inner_mask);
		hp_rgb += vec3(0.72, 0.76, 0.78) * spine_glint * 0.36 + vec3(0.40, 0.44, 0.48) * tip_sheen;
		hp_rgb += vec3(0.55, 0.18, 0.12) * hit_flash * 0.45;
		// 外沿压黑描线，确保亮石板背景也能一眼锐利
		float rim_dark = smoothstep(-1.1, 0.2, d_hp);
		hp_rgb = mix(hp_rgb, vec3(0.04, 0.05, 0.06), rim_dark * 0.80);

		out_col = blend_over(out_col, vec4(hp_rgb, hp_mask));
	}

	// 4. 吞口 / 刀镡衔节（紧扣头像圆环与双刃根部）
	float col_mask = 1.0 - smoothstep(-0.6, 0.6, d_collar);
	if (col_mask > 0.001) {
		float cv = clamp((p.y - 23.5) / 43.0, 0.0, 1.0);
		float cx = clamp((p.x - 74.0) / 17.0, 0.0, 1.0);
		vec3 metal = mix(vec3(0.24, 0.20, 0.14), vec3(0.76, 0.62, 0.38), sin(cv * 3.14159) * 0.7 + (1.0 - cv) * 0.3);
		// 右侧垂向吞口脊线
		float bx = (cx - 0.72) * 5.5;
		float band = exp(-bx * bx);
		metal += vec3(0.24, 0.20, 0.12) * band;
		float edge_d = smoothstep(-1.5, 0.2, d_collar);
		metal = mix(metal, vec3(0.06, 0.05, 0.04), edge_d * 0.78);
		out_col = blend_over(out_col, vec4(metal, col_mask));
	}

	// 5. 凡人期灵力条「玄金小锁扣」（压在短锋中央，灵力解锁后自动隐去）
	float lock_vis = 1.0 - qi_unlocked;
	if (lock_vis > 0.01) {
		vec2 lp = p - vec2(168.0, 57.5);
		float d_body = sd_round_box(lp - vec2(0.0, 2.2), vec2(5.2, 4.1), 1.3);
		float d_shackle_raw = abs(sd_round_box(lp - vec2(0.0, -1.7), vec2(3.1, 3.8), 3.1)) - 1.15;
		float d_shackle = max(d_shackle_raw, lp.y - 1.0);
		float d_lock = min(d_body, d_shackle);

		// 深墨底衬让小锁扣在槽上立得住
		float halo_a = (1.0 - smoothstep(0.2, 2.1, d_lock)) * 0.85 * lock_vis;
		out_col = blend_over(out_col, vec4(0.04, 0.05, 0.06, halo_a));

		float lock_a = (1.0 - smoothstep(-0.55, 0.55, d_lock)) * lock_vis;
		if (lock_a > 0.001) {
			float lv = clamp((lp.y + 6.0) / 13.0, 0.0, 1.0);
			vec3 gold = mix(vec3(0.92, 0.80, 0.54), vec3(0.48, 0.38, 0.22), lv);
			// 锁体顶部一道微高光
			float body_hl = (1.0 - smoothstep(-0.5, 0.5, d_body)) * (1.0 - smoothstep(0.0, 2.4, abs(lp.y + 1.2)));
			gold += vec3(0.18, 0.16, 0.10) * body_hl;
			// 锁孔
			float d_kh_c = length(lp - vec2(0.0, 1.4)) - 1.15;
			float d_kh_s = sd_round_box(lp - vec2(0.0, 3.0), vec2(0.55, 1.5), 0.25);
			float kh_m = 1.0 - smoothstep(-0.35, 0.45, min(d_kh_c, d_kh_s));
			gold = mix(gold, vec3(0.08, 0.07, 0.06), kh_m);
			out_col = blend_over(out_col, vec4(gold, lock_a));
		}
	}

	// 6. 左侧圆形主角帅脸头像徽章（压在刀根上方，形成由头像引出双刃的一体视觉）
	float dist_c = length(p - c_pos);
	float circ_mask = 1.0 - smoothstep(r_outer - 0.7, r_outer + 0.7, dist_c);
	if (circ_mask > 0.001) {
		vec2 dir = (dist_c > 1e-4) ? ((p - c_pos) / dist_c) : vec2(0.0, -1.0);
		float light_dir = clamp(dot(dir, normalize(vec2(-0.55, -0.83))) * 0.5 + 0.5, 0.0, 1.0);

		// 锻铁外环 + 双道暗金包边
		vec3 bezel = mix(vec3(0.13, 0.15, 0.17), vec3(0.29, 0.32, 0.35), light_dir);
		float og = (dist_c - (r_outer - 1.5)) * 1.15;
		float ig = (dist_c - (r_inner + 1.1)) * 1.25;
		float outer_gold = exp(-og * og);
		float inner_gold = exp(-ig * ig);
		vec3 gold_col = mix(vec3(0.52, 0.41, 0.24), vec3(0.93, 0.82, 0.58), light_dir);
		bezel = mix(bezel, gold_col, clamp(outer_gold * 0.85 + inner_gold * 0.92, 0.0, 1.0));
		// 受击微红环光
		bezel += vec3(0.75, 0.22, 0.16) * hit_flash * 0.55;
		// 最外层极细描黑边
		float outer_ink = smoothstep(r_outer - 1.1, r_outer + 0.1, dist_c);
		bezel = mix(bezel, vec3(0.04, 0.05, 0.06), outer_ink * 0.85);

		// 圆内主角正脸（水墨青灰柔和底衬 + 居中正脸特写）
		float in_mask = 1.0 - smoothstep(r_inner - 0.65, r_inner + 0.65, dist_c);
		vec3 inner_rgb = bezel;
		if (in_mask > 0.001) {
			float rad_n = clamp(dist_c / r_inner, 0.0, 1.0);
			vec3 bg = mix(vec3(0.18, 0.25, 0.28), vec3(0.08, 0.11, 0.13), rad_n * rad_n);
			// 顶部淡淡暖曦微光
			bg += vec3(0.08, 0.09, 0.07) * smoothstep(0.4, -0.8, (p.y - c_pos.y) / r_inner);

			// 精准映射 Google Flow 深墨青底正脸：发髻留呼吸边距，眉眼居中，锁骨自然收入下圈金边
			vec2 face_uv = (p - c_pos) / (r_inner * 2.0) * 0.88 + vec2(0.495, 0.465);
			vec4 face = vec4(0.0);
			if (face_uv.x >= 0.0 && face_uv.x <= 1.0 && face_uv.y >= 0.0 && face_uv.y <= 1.0) {
				face = texture(portrait_tex, face_uv);
			}
			vec3 comp = mix(bg, face.rgb, face.a);
			// 圆环内凹微阴影 + 受击微红光
			float inner_ao = smoothstep(0.74, 1.0, rad_n) * 0.36;
			comp *= (1.0 - inner_ao);
			comp += vec3(0.42, 0.10, 0.08) * hit_flash * 0.35;
			inner_rgb = mix(bezel, comp, in_mask);
		}

		out_col = blend_over(out_col, vec4(inner_rgb, circ_mask));
	}

	COLOR = out_col;
}
