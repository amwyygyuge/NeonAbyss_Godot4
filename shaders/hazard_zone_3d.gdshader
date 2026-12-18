shader_type spatial;
// 收容井边缘高于地面，不能遮住已经锁定的攻击范围。
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, blend_add;

// High-readability Cyberpunk / Eldritch Telegraphed Ground Hazard Zone Shader:
// - Rotating tactical segmented outer perimeter ring
// - Expanding radial charge wave + subtle cyber scanline grid fill
// - Center lock-on crosshair + high-frequency pre-detonation warning strobe

uniform vec4 zone_color : source_color = vec4(0.64, 0.20, 1.0, 1.0);
uniform vec4 accent_color : source_color = vec4(1.0, 0.22, 0.42, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float fade_out : hint_range(0.0, 1.0) = 0.0;
uniform float time_sec = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - vec2(1.0);
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float ang = atan(p.y, p.x);

	// 1. Crisp outer containment ring + rotating 16-segment tactical dashes
	float outer_solid = exp(-pow((r - 0.955) * 44.0, 2.0));
	float seg_pat = smoothstep(0.18, 0.35, sin((ang + time_sec * 1.15) * 16.0));
	float outer_dashes = exp(-pow((r - 0.885) * 38.0, 2.0)) * seg_pat * 0.85;

	// 2. Expanding charge front (reaches outer ring exactly at detonation!)
	float charge_r = mix(0.08, 0.95, progress);
	float charge_ring = exp(-pow((r - charge_r) * 32.0, 2.0)) * (0.95 + progress * 0.6);
	float inside_charge = 1.0 - smoothstep(charge_r - 0.03, charge_r + 0.02, r);

	// 3. Subtle diagonal cyber hazard scanlines inside charged area
	float diag_scan = 0.5 + 0.5 * sin((p.x + p.y) * 42.0 - time_sec * 10.0);
	float grid_fill = inside_charge * (0.14 + progress * 0.24) * (0.65 + 0.35 * diag_scan);

	// 4. Center eldritch/tactical lock crosshair
	float cross_x = (1.0 - smoothstep(0.012, 0.024, abs(p.y))) * (1.0 - smoothstep(0.10, 0.22, abs(p.x)));
	float cross_y = (1.0 - smoothstep(0.012, 0.024, abs(p.x))) * (1.0 - smoothstep(0.10, 0.22, abs(p.y)));
	float center_dot = exp(-r * r * 140.0);
	float reticle = max(max(cross_x, cross_y) * 0.65, center_dot * 0.85);

	// 5. High-urgency strobe in final 25% before detonation
	float urgent = smoothstep(0.72, 0.98, progress);
	float strobe = 1.0 + urgent * (0.45 + 0.45 * sin(time_sec * 38.0));

	// Detonation flash fade-out expansion
	float det_flash = fade_out > 0.001 ? (1.0 - fade_out) : 1.0;

	vec3 main_col = mix(zone_color.rgb, accent_color.rgb, clamp(urgent * 0.55 + fade_out * 0.8, 0.0, 1.0));
	float intensity = (outer_solid * 1.45 + outer_dashes + charge_ring * 1.55 + grid_fill + reticle * 0.75) * strobe;
	vec3 col = main_col * (intensity * 1.55) + vec3(1.0, 0.96, 0.92) * (charge_ring * urgent * 0.85);

	float alpha = clamp((outer_solid + outer_dashes * 0.8 + charge_ring + grid_fill * 1.2 + reticle * 0.6) * det_flash, 0.0, 1.0);
	if (alpha < 0.01) {
		discard;
	}
	ALBEDO = col;
	ALPHA = alpha;
}
