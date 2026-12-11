shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

// ============================================================================
// NEON ABYSS — Cyber Execution Reticle & Boss Runic Ground Ring Shader
// mode 0 = Overhead [U] Executable Cyber Crosshair / Slash Diamond (Billboard)
// mode 1 = Ground Execution Lock-On Ring / Boss Runic Aura Ring (PlaneMesh)
// ============================================================================

uniform int mode = 0;
uniform vec4 ring_color : source_color = vec4(1.0, 0.16, 0.30, 1.0);
uniform float time_sec = 0.0;
uniform float urgency : hint_range(0.0, 1.0) = 0.6;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	vec3 col = ring_color.rgb;
	float alpha = 0.0;

	if (mode == 0) {
		// Overhead [U] Execution Target Reticle (billboard quad)
		float a = time_sec * 2.4;
		float ca = cos(a);
		float sa = sin(a);
		vec2 rp = vec2(ca * p.x - sa * p.y, sa * p.x + ca * p.y);

		// Crisp inner diamond core
		float diamond_d = abs(rp.x) + abs(rp.y);
		float core = 1.0 - smoothstep(0.24, 0.30, diamond_d);
		float core_ring = (1.0 - smoothstep(0.03, 0.08, abs(diamond_d - 0.48)));

		// 4 corner targeting brackets (non-rotating, pulsing inward)
		float pulse = 0.72 + 0.10 * sin(time_sec * 12.0);
		vec2 ap = abs(p);
		float in_box = smoothstep(pulse - 0.14, pulse - 0.08, max(ap.x, ap.y)) * (1.0 - smoothstep(pulse, pulse + 0.05, max(ap.x, ap.y)));
		float corner_cut = smoothstep(0.22, 0.28, min(ap.x, ap.y));
		float brackets = in_box * corner_cut;

		// Diagonal katana slash gleam
		float slash = (1.0 - smoothstep(0.025, 0.065, abs(p.x - p.y))) * (1.0 - smoothstep(0.65, 0.92, r));

		float mask = clamp(core * 0.95 + core_ring * 0.75 + brackets * 0.95 + slash * 0.65, 0.0, 1.0);
		col = mix(col, vec3(1.0, 0.92, 0.85), core * 0.65 + slash * 0.4) * (2.2 + urgency * 0.8);
		alpha = mask * 0.96;
	} else {
		// Ground rotating cyber-eldritch lock ring / Boss aura ring
		if (r > 1.0) {
			discard;
		}
		float ang = atan(p.y, p.x);
		float outer = 1.0 - smoothstep(0.018, 0.052, abs(r - 0.92));
		float segs = step(-0.05, sin(ang * 8.0 + time_sec * 2.6));
		float mid = (1.0 - smoothstep(0.016, 0.045, abs(r - 0.78))) * (0.28 + 0.72 * segs);
		float chev = (1.0 - smoothstep(0.03, 0.09, abs(sin(ang * 2.0 - time_sec * 1.4)))) * smoothstep(0.76, 0.82, r) * (1.0 - smoothstep(0.93, 0.98, r));
		float mask = clamp(outer * 0.95 + mid * 0.72 + chev * 0.90, 0.0, 1.0);
		float pulse = 0.85 + 0.15 * sin(time_sec * (5.0 + urgency * 7.0));
		col = mix(col, vec3(1.0), outer * 0.25) * (2.0 * pulse);
		alpha = mask * 0.92;
	}

	ALBEDO = col;
	ALPHA = alpha;
}
