shader_type canvas_item;

// Dreamy pastel water caustic shimmer & gentle wave ripple for Koi Pond & Sweet Aquarium.
// Supports both textured water sprites and untextured ColorRect/Polygon2D basins.

uniform vec4 shallow_color : source_color = vec4(0.68, 0.90, 0.95, 0.90);
uniform vec4 deep_color : source_color = vec4(0.45, 0.75, 0.87, 0.95);
uniform vec4 caustic_color : source_color = vec4(1.0, 0.99, 0.92, 1.0);
uniform float flow_speed : hint_range(0.05, 3.0) = 0.55;
uniform float caustic_scale : hint_range(2.0, 24.0) = 8.5;
uniform float caustic_intensity : hint_range(0.0, 1.0) = 0.34;
uniform float wave_strength : hint_range(0.0, 0.04) = 0.008;
uniform float sparkle_intensity : hint_range(0.0, 1.0) = 0.30;
uniform float texture_blend : hint_range(0.0, 1.0) = 0.35;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float caustic_layer(vec2 uv_p, float t) {
	vec2 i = floor(uv_p);
	vec2 f = fract(uv_p);
	float min_dist = 1.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 neighbor = vec2(float(x), float(y));
			float h = hash21(i + neighbor);
			vec2 pt = neighbor + 0.5 + 0.36 * vec2(sin(t + h * 6.2831), cos(t * 0.85 + h * 6.2831));
			float d = length(pt - f);
			min_dist = min(min_dist, d);
		}
	}
	return pow(clamp(min_dist, 0.0, 1.0), 2.6);
}

void fragment() {
	float t = TIME * flow_speed;

	// Gentle surface wave ripple
	vec2 wave_uv = UV;
	wave_uv.x += sin(UV.y * 14.0 + t * 2.1) * wave_strength;
	wave_uv.y += cos(UV.x * 11.0 - t * 1.7) * wave_strength * 0.7;

	// Dual counter-drifting pastel caustic webs (luminous turquoise-cream shimmer)
	float c1 = caustic_layer(wave_uv * caustic_scale + vec2(t * 0.25, t * 0.14), t * 1.3);
	float c2 = caustic_layer(wave_uv * (caustic_scale * 1.35) + vec2(-t * 0.20, t * 0.22), t * 1.1 + 2.0);
	float caustic = smoothstep(0.14, 0.72, (c1 + c2) * 0.70);

	// Soft top-to-bottom pastel water gradient
	vec4 water_grad = mix(shallow_color, deep_color, smoothstep(0.0, 1.0, UV.y));

	// Optional underlying texture blend (preserves sprite alpha cleanly)
	vec4 tex_col = texture(TEXTURE, clamp(wave_uv, vec2(0.0), vec2(1.0)));
	vec3 base_rgb = mix(water_grad.rgb, water_grad.rgb * tex_col.rgb, texture_blend);

	// Soft sunlit surface highlight band + dancing caustic web
	float top_ribbon = exp(-UV.y * 7.5) * (0.68 + 0.32 * sin(UV.x * 18.0 + t * 2.4));
	vec3 final_rgb = base_rgb + caustic_color.rgb * (caustic * caustic_intensity * 1.35 + top_ribbon * 0.24);

	// Twinkling sugar-water surface sparkles
	float sp_wave = sin(UV.x * 26.0 + t * 2.6) * cos(UV.y * 22.0 - t * 2.1);
	float sparkle = smoothstep(0.82, 0.98, sp_wave) * (1.0 - UV.y * 0.45);
	final_rgb += caustic_color.rgb * sparkle * sparkle_intensity * 1.25;

	float out_alpha = clamp(water_grad.a + caustic * caustic_intensity * 0.42 + sparkle * 0.25, 0.0, 0.92) * tex_col.a * COLOR.a;
	COLOR = vec4(clamp(final_rgb * COLOR.rgb, 0.0, 1.0), out_alpha);
}
