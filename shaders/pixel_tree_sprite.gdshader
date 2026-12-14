shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform sampler2D sprite_tex : source_color, filter_nearest, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float sway = 0.045;
uniform float canopy_center_y = 3.2;

varying vec3 world_p;
varying vec3 dome_n_view;

void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Gentle canopy breeze anchored firmly at roots/trunk (UV.y = 1.0 at bottom, 0.0 at crown top)
	float crown_mask = smoothstep(0.32, 0.92, 1.0 - UV.y);
	float phase = TIME * 1.45 + world_p.x * 0.55 + world_p.z * 0.42;
	VERTEX.x += sway * crown_mask * (sin(phase) + 0.35 * sin(phase * 2.1));
	VERTEX.z += sway * 0.5 * crown_mask * cos(phase * 1.3);

	// Unified spherical-dome lighting normal across all crossed pixel planes -> ZERO card-fold seams!
	vec3 radial = VERTEX - vec3(0.0, canopy_center_y * 0.62, 0.0);
	vec3 up_dome = normalize(mix(vec3(0.0, 1.0, 0.0), normalize(radial + vec3(0.0, 1.2, 0.0)), 0.52));
	dome_n_view = normalize((MODELVIEW_MATRIX * vec4(up_dome, 0.0)).xyz);
}

void fragment() {
	vec4 tex = texture(sprite_tex, UV);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	// Subtle world-space hue/value warmth so clusters of pines/trees never look stamped identically
	float tree_var = 0.94 + 0.12 * sin(world_p.x * 0.41 + world_p.z * 0.37);
	ALBEDO = tex.rgb * tint.rgb * tree_var;
	NORMAL = normalize(dome_n_view);
	BACKLIGHT = ALBEDO * 0.28;
	ROUGHNESS = 0.92;
}
