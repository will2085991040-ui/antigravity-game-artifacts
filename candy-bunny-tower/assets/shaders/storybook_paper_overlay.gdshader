shader_type canvas_item;
render_mode unshaded;

// Full-screen cold-press watercolor paper grain + warm storybook vignette + smooth dusk/night/season grading.
// Designed for a CanvasLayer (layer 15) between the Tower World and HUD in Godot 4.7 Forward+.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

uniform float grain_strength : hint_range(0.0, 0.25) = 0.048;
uniform float grain_scale : hint_range(0.5, 4.0) = 1.45;
uniform vec4 paper_tint : source_color = vec4(1.0, 0.985, 0.955, 1.0);
uniform float paper_warmth : hint_range(0.0, 0.35) = 0.12;

uniform float vignette_strength : hint_range(0.0, 0.6) = 0.16;
uniform float vignette_softness : hint_range(0.15, 0.95) = 0.58;
uniform vec4 vignette_color : source_color = vec4(0.38, 0.26, 0.20, 1.0);

uniform float dusk_amount : hint_range(0.0, 1.0) = 0.0;
uniform float night_amount : hint_range(0.0, 1.0) = 0.0;
uniform float warm_glow_amount : hint_range(0.0, 1.0) = 0.0;

uniform vec4 season_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float season_strength : hint_range(0.0, 0.35) = 0.08;
uniform float weather_mist : hint_range(0.0, 0.35) = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float cold_press_paper(vec2 frag_xy) {
	// Layer 1: fine cold-press watercolor tooth
	float tooth = value_noise(frag_xy * (0.42 * grain_scale));
	// Layer 2: organic woven cotton paper fibers (horizontal + vertical)
	float fiber_h = value_noise(vec2(frag_xy.x * 0.09, frag_xy.y * 0.36) * grain_scale + vec2(17.3, 4.1));
	float fiber_v = value_noise(vec2(frag_xy.x * 0.34, frag_xy.y * 0.09) * grain_scale + vec2(3.7, 29.5));
	// Layer 3: broad soft pigment wash granulation
	float wash = value_noise(frag_xy * (0.018 * grain_scale) + vec2(11.1, 7.9));
	float paper = tooth * 0.48 + (fiber_h + fiber_v) * 0.20 + wash * 0.12;
	return paper - 0.5;
}

void fragment() {
	vec4 src = texture(screen_texture, SCREEN_UV);
	vec3 col = src.rgb;

	// 1) Gentle seasonal picture-book wash
	col = mix(col, col * season_tint.rgb, season_strength);

	// 2) Smooth dusk golden-apricot grading
	if (dusk_amount > 0.001) {
		vec3 dusk_grade = col * vec3(1.06, 0.92, 0.82) + vec3(0.045, 0.018, 0.004);
		col = mix(col, dusk_grade, dusk_amount * 0.65);
	}

	// 3) Cozy twilight / starry-night grading (pastel periwinkle shadow lift, never muddy black)
	if (night_amount > 0.001) {
		float luma = dot(col, vec3(0.299, 0.587, 0.114));
		vec3 night_base = col * vec3(0.76, 0.80, 0.96);
		// Lift dark shadows slightly with dreamy lavender-blue ink
		vec3 shadow_lift = vec3(0.055, 0.058, 0.115) * (1.0 - smoothstep(0.0, 0.65, luma));
		vec3 night_grade = night_base + shadow_lift;
		col = mix(col, night_grade, night_amount * 0.72);
	}

	// 4) Soft center candlelight warmth lift during dusk/night
	vec2 centered = SCREEN_UV - vec2(0.5, 0.5);
	float dist = length(centered * vec2(1.0, 0.88));
	if (warm_glow_amount > 0.001) {
		float center_warm = exp(-dist * dist * 4.2);
		col += vec3(0.055, 0.036, 0.012) * center_warm * warm_glow_amount;
	}

	// 5) Gentle rainy/snowy atmospheric mist
	if (weather_mist > 0.001) {
		vec3 mist_col = mix(vec3(0.92, 0.95, 0.99), vec3(0.74, 0.78, 0.90), night_amount);
		col = mix(col, mist_col, weather_mist * (0.28 + 0.25 * (1.0 - SCREEN_UV.y)));
	}

	// 6) Cold-press cotton watercolor paper texture + subtle cream paper tint
	float paper_delta = cold_press_paper(FRAGCOORD.xy);
	col = mix(col, col * paper_tint.rgb, paper_warmth);
	// Soft-light style tooth modulation (stronger in midtones, gentle in pure whites/darks)
	float mid_mask = 1.0 - abs(dot(col, vec3(0.299, 0.587, 0.114)) * 2.0 - 1.0) * 0.35;
	col += vec3(paper_delta * grain_strength * mid_mask * 1.15);

	// 7) Soft warm cocoa storybook vignette framing the viewport
	float vig = smoothstep(vignette_softness, vignette_softness + 0.45, dist);
	vec3 vig_target = mix(vignette_color.rgb, vec3(0.18, 0.16, 0.29), night_amount * 0.55);
	float vig_amt = vig * vignette_strength * (1.0 + night_amount * 0.32 + dusk_amount * 0.16);
	col = mix(col, col * mix(vec3(1.0), vig_target * 1.55, 0.75), clamp(vig_amt, 0.0, 0.68));

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
