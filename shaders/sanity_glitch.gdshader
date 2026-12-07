shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float madness : hint_range(0.0, 1.0) = 0.0;
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform float impact_flash : hint_range(0.0, 1.0) = 0.0;
uniform float time_sec = 0.0;

float rand1d(float n) {
	return fract(sin(n * 91.3458) * 47453.5453);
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

	// Very clean edge chromatic aberration (ramps with madness/hit + crisp 0.05s weapon impact punch!)
	float ca = (0.00045 + madness * 0.0055 + hit_flash * 0.007 + impact_flash * 0.0065) * (0.25 + dist * 1.35);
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

	// Damage crimson edge flash
	col = mix(col, vec3(1.0, 0.12, 0.26), hit_flash * (0.14 + vig * 0.42));

	COLOR = vec4(col, 1.0);
}
