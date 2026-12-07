shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float madness : hint_range(0.0, 1.0) = 0.0;
uniform float injury : hint_range(0.0, 1.0) = 0.0;
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform float impact_flash : hint_range(0.0, 1.0) = 0.0;
uniform float time_sec = 0.0;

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

	// Subtle horizontal glitch slices only when SAN drops or on hit
	float band = floor(uv.y * 56.0);
	float glitch_gate = step(0.955 - madness * 0.14 - hit_flash * 0.25, rand1d(band + floor(time_sec * 16.0)));
	float shift_x = (rand1d(band + floor(time_sec * 24.0)) - 0.5) * (0.015 * madness + 0.022 * hit_flash) * glitch_gate;
	vec2 sample_uv = clamp(vec2(uv.x + shift_x, uv.y), vec2(0.001), vec2(0.999));

	// Very clean edge chromatic aberration (ramps with madness/hit/critical injury + crisp weapon impact punch!)
	float crit_injury = max(0.0, injury - 0.55) * 1.6;
	float ca = (0.00045 + madness * 0.0055 + hit_flash * 0.0065 + crit_injury * 0.0020 + impact_flash * 0.0065) * (0.25 + dist * 1.35);
	float r = texture(screen_texture, clamp(sample_uv + vec2(ca, 0.0), vec2(0.001), vec2(0.999))).r;
	float g = texture(screen_texture, sample_uv).g;
	float b = texture(screen_texture, clamp(sample_uv - vec2(ca, 0.0), vec2(0.001), vec2(0.999))).b;
	vec3 col = vec3(r, g, b);

	// Crisp comic impact-frame contrast & micro-flash pop (0.04~0.06s on heavy hits / rail / shotgun / crit slash)
	if (impact_flash > 0.001) {
		float lum = dot(col, vec3(0.299, 0.587, 0.114));
		vec3 boosted = mix(col, (col - 0.5) * 1.32 + 0.54, impact_flash * 0.55);
		col = boosted + vec3(0.08, 0.11, 0.14) * impact_flash * (0.35 + lum * 0.65);
	}

	// Film grain (subtle diorama cinema texture, no muddy scanlines)
	float grain = (fract(sin(dot(uv * vec2(1280.0, 720.0) + time_sec * 17.0, vec2(12.9898, 78.233))) * 43758.5453) - 0.5) * 0.016;
	col += vec3(grain);

	// Clean atmospheric vignette + eldritch pulsing tint at low SAN
	float pulse = 0.5 + 0.5 * sin(time_sec * (2.5 + madness * 5.0));
	float vig = smoothstep(0.42, 0.92, dist);
	vec3 vig_tint = mix(vec3(0.02, 0.035, 0.065), vec3(0.38, 0.03, 0.22), pulse * madness);
	col = mix(col, vig_tint, vig * (0.22 + madness * 0.36));

	// Restrained Outer-Rim Injury Crimson Vignette (tight to screen borders + slow calm breath!)
	if (injury > 0.005) {
		vec2 edge_v = abs(centered) * 2.0;
		float rect_edge = max(edge_v.x, edge_v.y);
		// Hugs only the outermost ~8-14% screen perimeter & corners; 85%+ arena stays untouched
		float raw_mask = max(
			smoothstep(0.64 - injury * 0.08, 0.98, dist),
			smoothstep(0.86 - injury * 0.07, 1.01, rect_edge) * 0.92
		);
		float border_mask = pow(clamp(raw_mask, 0.0, 1.0), 1.45);

		// Slow breathing cadence: 0.42 Hz (2.4s cycle) -> 0.82 Hz (1.2s cycle at critical HP)
		float breath_hz = mix(0.42, 0.82, injury);
		float br = injury_breath(time_sec, breath_hz);
		float br_amp = mix(0.05, 0.20, injury);

		float red_strength = clamp(border_mask * (injury * 0.44 + injury * br * br_amp), 0.0, 0.56);

		// Subtle outer-border desaturation only near critical HP
		float lum_i = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(col, vec3(lum_i * 0.90), border_mask * crit_injury * 0.16);

		vec3 blood_col = mix(vec3(0.62, 0.02, 0.07), vec3(0.92, 0.06, 0.14), br * 0.40 + injury * 0.30);
		col = mix(col, blood_col, red_strength);
	}

	// Instantaneous damage crimson rim flash (tight outer border, no muddy full-screen wash)
	vec2 hit_edge_v = abs(centered) * 2.0;
	float hit_rim = max(smoothstep(0.56, 0.96, dist), smoothstep(0.80, 1.0, max(hit_edge_v.x, hit_edge_v.y)));
	col = mix(col, vec3(0.96, 0.08, 0.16), hit_flash * (0.03 + hit_rim * 0.46));

	COLOR = vec4(col, 1.0);
}
