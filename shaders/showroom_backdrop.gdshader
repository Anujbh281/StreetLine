shader_type canvas_item;

uniform vec4 color_edge : source_color = vec4(0.039, 0.031, 0.094, 1.0);       // #0A0818
uniform vec4 color_mid : source_color = vec4(0.169, 0.051, 0.306, 1.0);        // #2B0D4E
uniform vec4 color_halo : source_color = vec4(0.290, 0.078, 0.471, 1.0);       // #4A1478
uniform vec4 color_streak_magenta : source_color = vec4(0.753, 0.259, 0.898, 1.0);
uniform vec4 color_streak_cyan : source_color = vec4(0.306, 0.765, 0.969, 1.0);
uniform float time_offset : hint_range(0.0, 100.0) = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 uv = UV;
	float aspect = (1.0 / max(SCREEN_PIXEL_SIZE.y, 0.0001)) > 0.0
		? (SCREEN_PIXEL_SIZE.y / max(SCREEN_PIXEL_SIZE.x, 0.0001))
		: 1.7778;

	// Center halo slightly above middle behind the hero car on the turntable.
	vec2 halo_center = vec2(0.5, 0.45);
	vec2 d = uv - halo_center;
	d.x *= aspect * 0.72;
	float dist = length(d);

	vec3 col = mix(color_halo.rgb, color_mid.rgb, smoothstep(0.0, 0.48, dist));
	col = mix(col, color_edge.rgb, smoothstep(0.36, 1.02, dist));

	// Soft secondary magenta bloom slightly left-of-center & cyan rim behind right.
	vec2 m_pos = uv - vec2(0.24, 0.34);
	m_pos.x *= aspect * 0.65;
	float m_glow = exp(-dot(m_pos, m_pos) * 5.2);
	col += vec3(0.24, 0.04, 0.32) * m_glow * 0.55;

	vec2 c_pos = uv - vec2(0.76, 0.40);
	c_pos.x *= aspect * 0.65;
	float c_glow = exp(-dot(c_pos, c_pos) * 5.6);
	col += vec3(0.04, 0.16, 0.28) * c_glow * 0.50;

	// Subtle diagonal speed-light streaks sweeping across the showroom backdrop.
	vec2 s_uv = vec2(uv.x * aspect, uv.y);
	float diag_a = s_uv.x * 0.76 + s_uv.y * 0.65;
	float diag_b = s_uv.x * 0.76 - s_uv.y * 0.22;
	float t = TIME * 0.18 + time_offset;

	float streak_1 = smoothstep(0.055, 0.0, abs(fract(diag_a * 0.62 - 0.15) - 0.5));
	float mask_1 = smoothstep(0.08, 0.42, uv.y) * smoothstep(0.95, 0.38, uv.y);
	col += color_streak_magenta.rgb * streak_1 * mask_1 * 0.065;

	float streak_2 = smoothstep(0.022, 0.0, abs(fract(diag_a * 1.42 + 0.28) - 0.5));
	float pulse_2 = 0.7 + 0.3 * sin(diag_b * 2.0 - t * 1.5);
	col += color_streak_magenta.rgb * streak_2 * mask_1 * pulse_2 * 0.055;

	float streak_3 = smoothstep(0.016, 0.0, abs(fract(diag_a * 2.35 - 0.04) - 0.5));
	col += color_streak_cyan.rgb * streak_3 * smoothstep(0.15, 0.55, uv.y) * smoothstep(0.92, 0.50, uv.y) * 0.045;

	// Crisp thin diagonal showroom accent beams near upper flanks.
	float beam_l = smoothstep(0.008, 0.0, abs((s_uv.x * 0.62 + s_uv.y * 0.78) - 0.66));
	float beam_r = smoothstep(0.008, 0.0, abs((s_uv.x * 0.62 + s_uv.y * 0.78) - 1.58));
	col += color_streak_magenta.rgb * (beam_l + beam_r) * smoothstep(0.85, 0.10, uv.y) * 0.06;

	// Deep showroom floor horizon band and icy floor bounce glow under pedestal.
	float floor_band = smoothstep(0.56, 0.90, uv.y);
	col = mix(col, vec3(0.028, 0.022, 0.072), floor_band * 0.68);

	vec2 floor_glow_uv = (uv - vec2(0.5, 0.695));
	floor_glow_uv.x *= aspect * 0.42;
	floor_glow_uv.y *= 2.45;
	float floor_halo = exp(-dot(floor_glow_uv, floor_glow_uv) * 6.5);
	col += color_streak_cyan.rgb * floor_halo * 0.22;

	// Faint showroom perspective lines on the dark floor for depth.
	if (uv.y > 0.60) {
		float fy = max(uv.y - 0.54, 0.001);
		float px = (uv.x - 0.5) * aspect / fy;
		float radial_lines = smoothstep(0.025, 0.0, abs(fract(px * 0.45) - 0.5));
		float horizon_fade = smoothstep(0.60, 0.72, uv.y) * smoothstep(1.0, 0.72, uv.y);
		col += vec3(0.35, 0.52, 0.85) * radial_lines * horizon_fade * 0.032;
	}

	// Edge vignette to frame the hero car.
	float vig = smoothstep(0.42, 1.05, length((uv - vec2(0.5, 0.5)) * vec2(1.22, 1.05)));
	col *= 1.0 - vig * 0.42;

	// Subtle filmic dither to prevent gradient banding on dark purples.
	float dither = (hash21(FRAGCOORD.xy) - 0.5) / 255.0;
	col += dither;

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
