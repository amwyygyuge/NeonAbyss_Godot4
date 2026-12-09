shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float madness : hint_range(0.0, 1.0) = 0.0;
uniform float injury : hint_range(0.0, 1.0) = 0.0;
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform float impact_flash : hint_range(0.0, 1.0) = 0.0;
uniform float time_sec = 0.0;
uniform float cyber_pulse : hint_range(0.0, 1.0) = 0.0;

float rand1d(float n) {
	return fract(sin(n * 91.3458) * 47453.5453);
}

// Slow, smooth low-frequency breath pulse (calm tension, zero rapid strobing)
float injury_breath(float t, float hz) {
	float s = 0.5 - 0.5 * cos(t * hz * 6.2831853);
	return s * s * (3.0 - 2.0 * s);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 centered = uv - vec2(0.5);
	float dist = length(centered);

	// Keep central ~72% combat focus crisp for parry/telegraph readability, while letting outer band show crisp glitches
	float perimeter_only = smoothstep(0.32, 0.72, dist);

	// Rhythmic cyber-neural glitch bursts at low SAN (short crisp pulses rather than constant exhausting jitter!)
	float burst_cycle = sin(time_sec * 3.1) * sin(time_sec * 7.3 + 1.4);
	float burst_env = smoothstep(0.32, 0.80, burst_cycle) * madness;
	float band = floor(uv.y * 44.0);
	float band_noise = rand1d(band + floor(time_sec * 12.0));
	float glitch_gate = step(0.955 - burst_env * 0.22 - madness * 0.045 - hit_flash * 0.24, band_noise);
	float dir_sign = (rand1d(band + floor(time_sec * 18.0)) - 0.5) * 2.0;
	float shift_x = dir_sign * ((0.0045 + burst_env * 0.0115) * madness * (0.28 + 0.72 * perimeter_only) + 0.016 * hit_flash) * glitch_gate;
	vec2 sample_uv = clamp(vec2(uv.x + shift_x, uv.y), vec2(0.001), vec2(0.999));

	// Edge chromatic aberration + extra crisp RGB split inside active glitch bands
	float crit_injury = max(0.0, injury - 0.55) * 1.6;
	float ca = (0.00035 + madness * 0.0020 + burst_env * glitch_gate * 0.0045 + hit_flash * 0.0052 + crit_injury * 0.0016 + impact_flash * 0.0055) * (0.20 + perimeter_only * 1.10);
	float r = texture(screen_texture, clamp(sample_uv + vec2(ca, 0.0), vec2(0.001), vec2(0.999))).r;
	float g = texture(screen_texture, sample_uv).g;
	float b = texture(screen_texture, clamp(sample_uv - vec2(ca, 0.0), vec2(0.001), vec2(0.999))).b;
	vec3 col = vec3(r, g, b);

	// Crisp comic impact-frame contrast & micro-flash pop (0.04~0.06s on heavy hits / rail / shotgun / crit slash)
	if (impact_flash > 0.001) {
		float lum = dot(col, vec3(0.299, 0.587, 0.114));
		vec3 boosted = mix(col, (col - 0.5) * 1.28 + 0.53, impact_flash * 0.50);
		col = boosted + vec3(0.07, 0.10, 0.13) * impact_flash * (0.35 + lum * 0.65);
	}

	// Subtle diorama cinema film grain
	float grain = (fract(sin(dot(uv * vec2(1280.0, 720.0) + time_sec * 14.0, vec2(12.9898, 78.233))) * 43758.5453) - 0.5) * 0.012;
	col += vec3(grain);

	// Tight, calm atmospheric vignette + subtle dark violet eldritch border tint at low SAN (zero harsh strobing)
	float pulse = 0.5 + 0.5 * sin(time_sec * (1.4 + madness * 1.1));
	float vig = smoothstep(0.56, 0.96, dist);
	vec3 vig_tint = mix(vec3(0.018, 0.032, 0.060), vec3(0.24, 0.04, 0.22), (0.45 + 0.55 * pulse) * madness);
	col = mix(col, vig_tint, vig * (0.16 + madness * 0.15));

	// Restrained Outer-Rim Injury Crimson Vignette (tight to screen borders + slow calm breath!)
	if (injury > 0.005) {
		vec2 edge_v = abs(centered) * 2.0;
		float rect_edge = max(edge_v.x, edge_v.y);
		float raw_mask = max(
			smoothstep(0.66 - injury * 0.07, 0.98, dist),
			smoothstep(0.87 - injury * 0.06, 1.01, rect_edge) * 0.92
		);
		float border_mask = pow(clamp(raw_mask, 0.0, 1.0), 1.45);

		float breath_hz = mix(0.40, 0.76, injury);
		float br = injury_breath(time_sec, breath_hz);
		float br_amp = mix(0.04, 0.16, injury);

		float red_strength = clamp(border_mask * (injury * 0.40 + injury * br * br_amp), 0.0, 0.50);

		float lum_i = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(col, vec3(lum_i * 0.92), border_mask * crit_injury * 0.14);

		vec3 blood_col = mix(vec3(0.60, 0.02, 0.07), vec3(0.88, 0.06, 0.14), br * 0.35 + injury * 0.28);
		col = mix(col, blood_col, red_strength);
	}

	// Instantaneous damage crimson rim flash (tight outer border, no muddy full-screen wash)
	vec2 hit_edge_v = abs(centered) * 2.0;
	float hit_rim = max(smoothstep(0.58, 0.96, dist), smoothstep(0.82, 1.0, max(hit_edge_v.x, hit_edge_v.y)));
	col = mix(col, vec3(0.94, 0.08, 0.16), hit_flash * (0.025 + hit_rim * 0.42));
	if (cyber_pulse > 0.001) {
		float radial_boost = (1.0 - smoothstep(0.0, 0.42, dist)) * cyber_pulse;
		col = mix(col, col * vec3(0.82, 1.08, 1.12) + vec3(0.0, 0.04, 0.06) * cyber_pulse, 0.65);
		col += vec3(0.0, 0.08, 0.12) * radial_boost * (0.5 + 0.5 * sin(time_sec * 18.0));
	}

	COLOR = vec4(col, 1.0);
}
