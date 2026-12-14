shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

// Soft radial ground contact shadow beneath the HD-2D pixel hero (eliminates floating look in shaded zones!)
uniform float shadow_opacity = 0.46;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = (1.0 - smoothstep(0.18, 0.96, r)) * shadow_opacity;
	ALBEDO = vec3(0.05, 0.07, 0.11);
	ALPHA = a;
}
