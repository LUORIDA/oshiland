shader_type canvas_item;

// Subtle Wandering-Sword HD-2D lens vignette framing the sunlit miniature diorama center
uniform float strength : hint_range(0.0, 0.8) = 0.26;
uniform float softness : hint_range(0.1, 1.2) = 0.52;
uniform vec3 edge_tint : source_color = vec3(0.06, 0.08, 0.13);

void fragment() {
	vec2 centered = (UV - vec2(0.5)) * vec2(1.18, 1.0);
	float dist = length(centered);
	float vig = smoothstep(0.46, 0.46 + softness, dist) * strength;
	COLOR = vec4(edge_tint, vig);
}
