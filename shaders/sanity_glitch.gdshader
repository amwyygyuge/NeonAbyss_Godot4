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

// Realistic double-beat (lub-dub) heartbeat curve for low-HP pressure
float heartbeat(float t, float bpm_hz) {
	float ph = fract(t * bpm_hz);
	float beat1 = exp(-pow((ph - 0.14) * 14.0, 2.0));
	float beat2 = exp(-pow((ph - 0.32) * 16.0, 2.0)) * 0.72;
	return clamp(beat1 + beat2, 0.0, 1.0);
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
	float crit_injury = max(0.0, injury - 0.45) * 1.8;
	float ca = (0.00045 + madness * 0.0055 + hit_flash * 0.0075 + crit_injury * 0.0032 + impact_flash * 0.0065) * (0.25 + dist * 1.35);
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

	// Dynamic Injury Crimson Vignette & Heartbeat Pressure (center stays crystal clear for reading combat!)
	if (injury > 0.005) {
		// Rectangular + radial hybrid edge mask so all 4 screen borders & corners glow ominously red
		vec2 edge_v = abs(centered) * 2.0;
		float rect_edge = max(edge_v.x, edge_v.y);
		float border_mask = max(
			smoothstep(0.54 - injury * 0.17, 0.94, dist),
			smoothstep(0.68 - injury * 0.18, 1.02, rect_edge) * 0.88
		);
		float hb_rate = mix(0.85, 1.85, injury);
		float hb = heartbeat(time_sec, hb_rate);
		float hb_amp = mix(0.10, 0.42, injury);

		// Organic angular noise along the red rim so it feels visceral rather than flat UI
		float ang = atan(centered.y, centered.x);
		float vein = 0.90 + 0.10 * sin(ang * 9.0 + time_sec * 1.4) * cos(ang * 5.0 - time_sec * 0.9);
		float red_strength = clamp(border_mask * vein * (injury * 0.62 + injury * hb * hb_amp), 0.0, 0.86);

		// Slight outer-edge desaturation when critical (<30% HP) heightens tunnel-vision tension
		float lum_i = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(col, vec3(lum_i * 0.85), border_mask * crit_injury * 0.28);

		vec3 blood_col = mix(vec3(0.68, 0.02, 0.08), vec3(1.0, 0.06, 0.16), hb * 0.65 + injury * 0.35);
		col = mix(col, blood_col, red_strength);
	}

	// Instantaneous damage crimson edge flash (blends seamlessly on top of injury vignette)
	vec2 hit_edge_v = abs(centered) * 2.0;
	float hit_rim = max(smoothstep(0.36, 0.88, dist), smoothstep(0.62, 1.0, max(hit_edge_v.x, hit_edge_v.y)));
	col = mix(col, vec3(1.0, 0.08, 0.18), hit_flash * (0.14 + hit_rim * 0.64));

	COLOR = vec4(col, 1.0);
}
