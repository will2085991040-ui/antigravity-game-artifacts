shader_type canvas_item;

// Subtle warm cold-press watercolor paper wash & soft border pigment tint for cozy UI cards & panels.
// Preserves StyleBoxFlat rounded alpha and TextureRect alpha cleanly.

uniform float grain_strength : hint_range(0.0, 0.18) = 0.036;
uniform float grain_scale : hint_range(0.5, 4.0) = 1.35;
uniform vec4 wash_color : source_color = vec4(1.0, 0.975, 0.935, 1.0);
uniform float wash_strength : hint_range(0.0, 0.4) = 0.14;
uniform vec4 border_tint_color : source_color = vec4(0.88, 0.74, 0.64, 1.0);
uniform float border_tint_strength : hint_range(0.0, 0.35) = 0.14;
uniform float highlight_strength : hint_range(0.0, 0.25) = 0.07;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.17);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void fragment() {
	vec4 base_col = texture(TEXTURE, UV) * COLOR;
	if (base_col.a <= 0.001) {
		COLOR = base_col;
	} else {
		// Soft organic cold-press paper grain anchored to screen pixels so UI cards never stretch noise
		float fine = value_noise(FRAGCOORD.xy * (0.36 * grain_scale));
		float fiber = value_noise(vec2(FRAGCOORD.xy.x * 0.08, FRAGCOORD.xy.y * 0.28) * grain_scale);
		float grain = (fine * 0.65 + fiber * 0.35) - 0.5;

		// Soft watercolor pigment pooling around card borders
		vec2 edge_d = min(UV, 1.0 - UV);
		float edge_factor = 1.0 - smoothstep(0.0, 0.18, min(edge_d.x, edge_d.y));

		// Gentle warm top-left parchment sheen
		float sheen = smoothstep(0.75, 0.0, length(UV - vec2(0.22, 0.12))) * highlight_strength;

		vec3 rgb = mix(base_col.rgb, base_col.rgb * wash_color.rgb, wash_strength);
		rgb = mix(rgb, rgb * border_tint_color.rgb, edge_factor * border_tint_strength);
		rgb += vec3(sheen + grain * grain_strength);

		COLOR = vec4(clamp(rgb, 0.0, 1.0), base_col.a);
	}
}
