shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

// ============================================================================
// NEON ABYSS — Drifting Rainy Cyberpunk Sub-Deck Cloud & Mist Layer Shader
// Softly grounds the floating rooftop helipad above the misty neon city abyss
// and catches subtle cold-blue flashes during distant rooftop lightning!
// ============================================================================

uniform float time_sec = 0.0;
uniform float drift_speed = 0.018;
uniform float cloud_opacity : hint_range(0.0, 0.8) = 0.34;
uniform float lightning_flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint_a : source_color = vec4(0.06, 0.14, 0.28, 1.0);
uniform vec4 tint_b : source_color = vec4(0.24, 0.08, 0.32, 1.0);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm3(vec2 p) {
	float v = 0.52 * vnoise(p);
	p *= 2.04;
	v += 0.30 * vnoise(p);
	p *= 2.06;
	v += 0.18 * vnoise(p);
	return v;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float edge_fade = 1.0 - smoothstep(0.55, 1.0, length(p));
	vec2 uv1 = UV * 3.4 + vec2(time_sec * drift_speed, -time_sec * drift_speed * 0.42);
	vec2 uv2 = UV * 5.8 - vec2(time_sec * drift_speed * 0.65, time_sec * drift_speed * 0.30);
	float n = fbm3(uv1) * 0.65 + fbm3(uv2) * 0.35;
	float cloud = smoothstep(0.32, 0.78, n) * edge_fade;

	vec3 base_col = mix(tint_a.rgb, tint_b.rgb, smoothstep(0.25, 0.85, UV.x + (n - 0.5) * 0.4));
	vec3 bolt_col = vec3(0.52, 0.78, 1.0) * (lightning_flash * (0.45 + n * 0.85));
	ALBEDO = base_col + bolt_col;
	ALPHA = clamp(cloud * cloud_opacity * (1.0 + lightning_flash * 0.45), 0.0, 0.85);
}
