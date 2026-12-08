shader_type canvas_item;

// Hand-drawn cocoa-brown ink outline + optional warm golden rim-light glow + cozy ambient night tint.
// Works cleanly on crisp AI PNGs, stickers, bunnies, stations, and props in Godot 4.7 Forward+.

uniform vec4 outline_color : source_color = vec4(0.427, 0.298, 0.239, 1.0); // #6D4C3D cocoa ink
uniform float outline_width : hint_range(0.0, 8.0) = 1.8;
uniform float outline_alpha_threshold : hint_range(0.02, 0.8) = 0.22;
uniform float ink_wobble : hint_range(0.0, 1.5) = 0.18;

uniform vec4 rim_color : source_color = vec4(1.0, 0.90, 0.58, 1.0);
uniform float rim_strength : hint_range(0.0, 1.5) = 0.0;
uniform float rim_width : hint_range(0.5, 8.0) = 2.6;
uniform float rim_pulse_speed : hint_range(0.0, 8.0) = 2.6;

uniform vec4 ambient_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float night_warmth : hint_range(0.0, 1.0) = 0.0;

const vec2 SAMPLE_DIRS[8] = {
	vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0),
	vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071), vec2(0.7071, -0.7071), vec2(-0.7071, -0.7071)
};

void fragment() {
	vec4 base_tex = texture(TEXTURE, UV);
	vec4 sprite_col = base_tex * COLOR;

	// Apply gentle ambient night tint while preserving cozy highlights
	vec3 graded_rgb = sprite_col.rgb * ambient_tint.rgb;
	if (night_warmth > 0.001) {
		float luma = dot(sprite_col.rgb, vec3(0.299, 0.587, 0.114));
		graded_rgb += vec3(0.08, 0.055, 0.02) * night_warmth * smoothstep(0.25, 0.95, luma);
	}
	sprite_col.rgb = graded_rgb;

	// Slight organic pencil-wobble modulation on outline thickness
	float wobble = 1.0 + sin(UV.x * 38.0 + UV.y * 29.0) * 0.14 * ink_wobble;
	vec2 px = TEXTURE_PIXEL_SIZE * outline_width * wobble;

	// 8-direction alpha neighbor scan for rounded hand-inked outline (direct TEXTURE sampling for Godot 4.7 Forward+)
	float max_neighbor_a = 0.0;
	if (outline_width > 0.01) {
		for (int i = 0; i < 8; i++) {
			vec2 nuv = UV + SAMPLE_DIRS[i] * px;
			float in_bounds = step(0.0, nuv.x) * step(nuv.x, 1.0) * step(0.0, nuv.y) * step(nuv.y, 1.0);
			float na = texture(TEXTURE, clamp(nuv, vec2(0.0), vec2(1.0))).a * in_bounds;
			max_neighbor_a = max(max_neighbor_a, na);
		}
	}

	// Optional warm golden SSR / lantern rim-light (inner edge highlight + soft outer halo)
	float pulse = 1.0 + sin(TIME * rim_pulse_speed) * 0.16;
	float effective_rim = rim_strength * pulse;
	float outer_glow = 0.0;
	float inner_rim = 0.0;
	if (effective_rim > 0.005) {
		vec2 rpx = TEXTURE_PIXEL_SIZE * rim_width;
		float ring_sum = 0.0;
		for (int i = 0; i < 8; i++) {
			vec2 ruv = UV + SAMPLE_DIRS[i] * rpx;
			float in_bounds = step(0.0, ruv.x) * step(ruv.x, 1.0) * step(0.0, ruv.y) * step(ruv.y, 1.0);
			ring_sum += texture(TEXTURE, clamp(ruv, vec2(0.0), vec2(1.0))).a * in_bounds;
		}
		float ring_avg = ring_sum * 0.125;
		outer_glow = smoothstep(0.05, 0.75, ring_avg) * (1.0 - base_tex.a);
		float top_bias = clamp(1.15 - UV.y * 0.55, 0.45, 1.15);
		inner_rim = (1.0 - smoothstep(0.15, 0.92, ring_avg)) * base_tex.a * top_bias;
	}

	// Composite: outer golden halo -> cocoa ink outline -> sprite with inner warm rim
	vec4 out_col = sprite_col;
	out_col.rgb = mix(out_col.rgb, out_col.rgb + rim_color.rgb * 0.65, clamp(inner_rim * effective_rim, 0.0, 0.85));

	float outline_mask = smoothstep(outline_alpha_threshold, outline_alpha_threshold + 0.25, max_neighbor_a) * (1.0 - base_tex.a);
	vec4 ink_layer = vec4(outline_color.rgb * ambient_tint.rgb, outline_color.a * COLOR.a * outline_mask);
	vec4 halo_layer = vec4(rim_color.rgb, clamp(outer_glow * effective_rim * 0.52 * COLOR.a, 0.0, 0.85));

	vec4 behind = vec4(
		mix(halo_layer.rgb, ink_layer.rgb, ink_layer.a),
		clamp(ink_layer.a + halo_layer.a * (1.0 - ink_layer.a), 0.0, 1.0)
	);
	float final_a = clamp(out_col.a + behind.a * (1.0 - out_col.a), 0.0, 1.0);
	vec3 final_rgb = (final_a > 0.001)
		? (out_col.rgb * out_col.a + behind.rgb * behind.a * (1.0 - out_col.a)) / final_a
		: out_col.rgb;

	COLOR = vec4(final_rgb, final_a);
}
