shader_type canvas_item;

// Smooth bottom-anchored wind sway vertex shader for trees, plants, bunting, and hanging ornaments.
// Keeps the base (UV.y = 1.0) firmly rooted while bending the crown smoothly with organic gust waves.

uniform float sway_speed : hint_range(0.1, 8.0) = 1.85;
uniform float sway_amplitude : hint_range(0.0, 32.0) = 5.5;
uniform float gust_strength : hint_range(0.0, 1.5) = 0.35;
uniform float bend_power : hint_range(1.0, 4.0) = 1.85;
uniform float phase_offset : hint_range(0.0, 6.28318) = 0.0;
uniform float anchor_bottom : hint_range(0.0, 1.0) = 1.0; // 1.0 = bottom-rooted (plants), 0.0 = top-pinned (hanging charms)

void vertex() {
	float flex_t = mix(UV.y, 1.0 - UV.y, anchor_bottom);
	float bend = pow(clamp(flex_t, 0.0, 1.0), bend_power);

	float t = TIME * sway_speed + phase_offset;
	float primary_wave = sin(t);
	float secondary_gust = sin(t * 2.13 + 1.27) * 0.42 + cos(t * 0.57 - 0.8) * 0.30;
	float offset_x = (primary_wave + secondary_gust * gust_strength) * sway_amplitude * bend;

	VERTEX.x += offset_x;
	// Subtle arc compression so bending stems dip naturally rather than stretching
	VERTEX.y += abs(offset_x) * 0.09 * mix(-1.0, 1.0, anchor_bottom);
}

void fragment() {
	COLOR = texture(TEXTURE, UV) * COLOR;
}
