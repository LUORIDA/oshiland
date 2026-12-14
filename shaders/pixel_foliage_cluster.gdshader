shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

// Authentic 《逸剑风云决》 HD-2D Coarse-Pixel Foliage Cluster Shader
// - Strictly filter_nearest on 32x32 / 40x24 / 32x48 outline-free pixel leaf-sprig textures!
// - Uses baked 3D canopy-dome vertex normals + vertex-color crown AO so hundreds of airy 3D sprig cards
//   shade smoothly as one sunlit sculptural Xianxia canopy with ZERO cardboard seams!
uniform sampler2D sprig : source_color, filter_nearest, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float sway = 0.032;
uniform bool hanging_willow = false;

varying vec3 world_p;
varying vec3 dome_n_view;

void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Gentle organic breeze: willow drapes sway strongest at bottom tips (UV.y=1), crown sprigs flutter softly!
	float flex = hanging_willow ? clamp(UV.y * 1.15, 0.0, 1.0) : clamp((VERTEX.y - 1.4) * 0.24, 0.0, 1.0);
	float phase = TIME * (hanging_willow ? 1.55 : 1.75) + world_p.x * 0.85 + world_p.z * 0.65 + world_p.y * 0.35;
	VERTEX.x += sway * flex * (sin(phase) + 0.32 * sin(phase * 2.15));
	VERTEX.z += sway * 0.55 * flex * cos(phase * 1.35);
	dome_n_view = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec4 tex = texture(sprig, UV);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	// Subtle world-space tree-to-tree natural warmth shift + baked canopy AO from vertex COLOR!
	float tree_var = 0.94 + 0.12 * sin(world_p.x * 0.35 + world_p.z * 0.29);
	vec3 crown_ao = mix(vec3(1.0), COLOR.rgb, 0.72);
	ALBEDO = tex.rgb * tint.rgb * crown_ao * tree_var;
	NORMAL = normalize(dome_n_view);
	BACKLIGHT = ALBEDO * 0.26;
	ROUGHNESS = 0.92;
}
