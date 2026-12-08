shader_type canvas_item;
render_mode blend_add, unshaded;

// Dual-halo additive warm candlelight flicker glow for night lamps, bakery windows & hearth embers.
// Smoothly reaches zero before quad boundaries so there are never rectangular edges.

uniform vec4 core_color : source_color = vec4(1.0, 0.96, 0.80, 1.0);
uniform vec4 halo_color : source_color = vec4(1.0, 0.74, 0.38, 1.0);
uniform float intensity : hint_range(0.0, 2.5) = 1.0;
uniform float core_radius : hint_range(0.05, 0.45) = 0.17;
uniform float halo_radius : hint_range(0.15, 0.5) = 0.48;
uniform float flicker_speed : hint_range(0.0, 12.0) = 3.8;
uniform float flicker_amount : hint_range(0.0, 0.35) = 0.10;
uniform float ray_strength : hint_range(0.0, 0.45) = 0.12;
uniform float phase_offset : hint_range(0.0, 6.28318) = 0.0;

void fragment() {
	vec2 p = UV - vec2(0.5);
	float d = length(p);

	// Organic multi-harmonic candlelight flicker
	float t = TIME * flicker_speed + phase_offset;
	float flicker = 1.0 + (sin(t) * 0.55 + sin(t * 2.37 + 1.1) * 0.30 + cos(t * 4.11) * 0.15) * flicker_amount;

	// Clean zero-at-border mask so quad edges are completely invisible
	float edge_fade = 1.0 - smoothstep(halo_radius * 0.55, halo_radius, d);

	// Inner creamy flame core
	float core_glow = exp(-(d * d) / max(0.0008, core_radius * core_radius * 0.45)) * edge_fade;

	// Outer soft honey-amber bloom halo
	float outer_glow = pow(clamp(1.0 - d / max(0.05, halo_radius), 0.0, 1.0), 2.15) * edge_fade;

	// Subtle cozy 6-petal starlight diffraction rays
	float ang = atan(p.y, p.x);
	float rays = pow(max(0.0, cos(ang * 3.0 + sin(t * 0.25) * 0.25)), 6.0) * outer_glow * ray_strength;

	vec3 glow_rgb = core_color.rgb * (core_glow * 0.95 + rays) + halo_color.rgb * (outer_glow * 0.72);
	float glow_a = clamp((core_glow * 0.85 + outer_glow * 0.65 + rays) * intensity * flicker, 0.0, 1.0);

	COLOR = vec4(glow_rgb * intensity * flicker * COLOR.rgb, glow_a * COLOR.a);
}
