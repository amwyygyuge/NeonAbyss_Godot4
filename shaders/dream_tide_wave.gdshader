shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

// ============================================================================
// NEON ABYSS — Chapter 1 Abyssal Dream Tide Expanding Energy Shockwave Shader
// Renders a razor-sharp eldritch leading wavefront with trailing abyssal mist
// so dash-through timing stays 100% readable while looking truly Lovecraftian!
// ============================================================================

uniform vec4 wave_color : source_color = vec4(0.32, 1.0, 0.46, 1.0);
uniform vec4 abyss_color : source_color = vec4(0.62, 0.18, 0.96, 1.0);
uniform float time_sec = 0.0;
uniform float fade_alpha : hint_range(0.0, 1.0) = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0 || r < 0.62) {
		discard;
	}
	float ang = atan(p.y, p.x);

	// Organic writhing perturbation on the outer wave crest
	float ripple = sin(ang * 14.0 + time_sec * 6.5) * 0.012 + cos(ang * 23.0 - time_sec * 9.0) * 0.008;
	float rr = r + ripple;

	// Razor-sharp leading front at rr ~ 0.955 (exact gameplay hit ring!)
	float leading_edge = exp(-pow((rr - 0.955) / 0.022, 2.0));
	// Secondary crackling electric arc filament
	float arc = exp(-pow((rr - (0.91 + sin(ang * 18.0 - time_sec * 11.0) * 0.016)) / 0.014, 2.0)) * 0.72;
	// Swirling eldritch trailing wake behind the crest
	float trail_band = smoothstep(0.64, 0.95, rr) * (1.0 - smoothstep(0.95, 1.0, rr));
	float swirl = 0.55 + 0.45 * sin(ang * 9.0 - rr * 24.0 + time_sec * 5.2);
	float trail = trail_band * swirl * 0.42;

	vec3 col = mix(abyss_color.rgb, wave_color.rgb, clamp(leading_edge * 1.15 + arc * 0.6, 0.0, 1.0));
	col = mix(col, vec3(1.0, 1.0, 0.92), leading_edge * 0.55) * 2.1;

	float alpha = clamp((leading_edge * 0.96 + arc * 0.68 + trail) * fade_alpha, 0.0, 1.0);
	ALBEDO = col;
	ALPHA = alpha;
}
