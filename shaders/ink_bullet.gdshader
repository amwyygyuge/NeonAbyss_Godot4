shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

// Next-gen 2.5D Cyberpunk / Eldritch Projectile Shader (blend_mix + HDR core -> crisp over BOTH dark steel & bright cyan portals!):
// - shape_mode 0.0 : Plasma Spear Bolt (eyeball_drone / boss barrage) — razor-sharp glowing spearhead + undulating energy wake
// - shape_mode 1.0 : Cyber Dart / Golden Parry Lance — sleek supersonic laser lance + crisp core & trail
// - shape_mode 2.0 : Eldritch Swirling Vortex Orb (boss / void) — true circular swirling eldritch energy sphere + comet wake
// - shape_mode 3.0 : Reaper Crimson Crescent Wave (abyss_reaper) — thin razor-sharp curved scythe blade wave + trailing dark-crimson mist

uniform vec4 glow_color : source_color = vec4(1.0, 0.24, 0.34, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.97, 0.92, 1.0);
uniform vec4 accent_color : source_color = vec4(0.68, 0.14, 0.98, 1.0);
uniform float emission_strength : hint_range(0.5, 4.5) = 1.65;
uniform float shape_mode : hint_range(0.0, 3.0) = 0.0;
uniform float quad_aspect : hint_range(0.5, 6.0) = 2.8;
uniform float phase_offset = 0.0;

void fragment() {
	float t = TIME + phase_offset;
	// p.x in [-1, 1] (+x = forward nose), p.y in [-1, 1]
	vec2 p = UV * 2.0 - vec2(1.0);

	float core = 0.0;
	float body = 0.0;
	float rim_dark = 0.0;
	float halo = 0.0;
	float accent_mix = 0.0;

	if (shape_mode < 0.5) {
		// === MODE 0: PLASMA SPEAR BOLT + DYNAMIC ENERGY WAKE ===
		// Aspect-corrected spearhead centered near x = +0.52
		float hx = (p.x - 0.50) * (quad_aspect * 0.48);
		float hy = p.y * 1.45;
		float nose_pinch = hx > 0.0 ? (1.0 + hx * 0.95) : 1.0;
		float head_d = length(vec2(hx, hy * nose_pinch));

		float head_core = 1.0 - smoothstep(0.14, 0.34, head_d);
		float head_body = 1.0 - smoothstep(0.32, 0.62, head_d);
		float head_rim = (1.0 - smoothstep(0.58, 0.78, head_d)) * (1.0 - head_body * 0.85);
		float head_halo = exp(-head_d * head_d * 1.8) * 0.42;

		// Undulating high-energy plasma wake behind head
		float tail_u = clamp((0.50 - p.x) / 1.50, 0.0, 1.0);
		float behind = smoothstep(0.56, 0.34, p.x);
		float tail_w = mix(0.30, 0.02, pow(tail_u, 0.80));
		float wave = sin(p.x * 16.0 - t * 28.0) * 0.05 * tail_u + sin(p.x * 29.0 - t * 42.0) * 0.022 * tail_u;
		float dy = abs(p.y - wave);
		float tail_fade = pow(1.0 - tail_u, 1.35) * behind;

		float streak = 0.76 + 0.24 * sin(p.x * 24.0 - t * 36.0);
		float tail_core = (1.0 - smoothstep(tail_w * 0.10, tail_w * 0.42, dy)) * tail_fade * 0.78;
		float tail_body = (1.0 - smoothstep(tail_w * 0.30, tail_w * 1.20, dy)) * tail_fade * streak;
		float tail_halo = exp(-(dy * dy) / max(tail_w * tail_w * 2.4, 0.008)) * tail_fade * 0.32;

		core = clamp(max(head_core, tail_core * 0.65), 0.0, 1.0);
		body = clamp(max(head_body, tail_body), 0.0, 1.0);
		rim_dark = clamp(head_rim * 0.65, 0.0, 1.0);
		halo = clamp(max(head_halo, tail_halo), 0.0, 1.0);
		accent_mix = clamp(tail_u * 0.78 * tail_body, 0.0, 1.0);

	} else if (shape_mode < 1.5) {
		// === MODE 1: RAZOR CYBER DART / GOLDEN PARRY LANCE ===
		float hx = (p.x - 0.62) * (quad_aspect * 0.42);
		float hy = p.y * 1.9;
		float head_d = length(vec2(hx, hy));
		float head_core = 1.0 - smoothstep(0.14, 0.36, head_d);

		float tail_u = clamp((0.70 - p.x) / 1.70, 0.0, 1.0);
		float front_cut = smoothstep(0.96, 0.64, p.x);
		float taper = mix(0.24, 0.015, pow(tail_u, 0.75)) * front_cut;
		float dy = abs(p.y);
		float fade = pow(1.0 - tail_u, 1.15) * front_cut;

		core = clamp(max(head_core, (1.0 - smoothstep(taper * 0.10, taper * 0.42, dy)) * fade), 0.0, 1.0);
		body = clamp((1.0 - smoothstep(taper * 0.34, taper * 1.25, dy)) * fade + head_core * 0.85, 0.0, 1.0);
		rim_dark = clamp(((1.0 - smoothstep(taper * 1.1, taper * 1.65, dy)) * fade) * 0.45, 0.0, 1.0);
		halo = clamp(exp(-(dy * dy) / max(taper * taper * 2.8, 0.006)) * fade * 0.38, 0.0, 1.0);
		accent_mix = tail_u * 0.52;

	} else if (shape_mode < 2.5) {
		// === MODE 2: ELDRITCH SWIRLING VORTEX ORB + COMET TAIL ===
		// True 1:1 circular coordinates centered at x = +0.34
		vec2 q = vec2((p.x - 0.34) * quad_aspect, p.y);
		float r = length(q);
		float ang = atan(q.y, q.x);

		// Crisp dark-tinted energy shell + swirling internal eldritch vortex bands
		float swirl = sin(ang * 3.0 - t * 8.5 + r * 9.0) * 0.5 + 0.5;
		float swirl2 = sin(ang * 5.0 + t * 6.5 - r * 7.0) * 0.5 + 0.5;

		float orb_core = 1.0 - smoothstep(0.14, 0.30, r);
		float orb_shell = (1.0 - smoothstep(0.56, 0.72, r));
		float vortex_ring = exp(-pow((r - 0.50) * 9.5, 2.0)) * (0.55 + 0.65 * swirl);
		float orb_rim = (1.0 - smoothstep(0.68, 0.84, r)) * (1.0 - orb_shell * 0.80);
		float orb_halo = exp(-r * r * 2.2) * (0.36 + 0.18 * swirl2);

		// Sleek comet wake streaming behind the orb
		float tail_u = clamp((0.34 - p.x) / 1.34, 0.0, 1.0);
		float behind = smoothstep(0.38, 0.12, p.x);
		float tw = mix(0.38, 0.03, pow(tail_u, 0.88));
		float w_off = sin(p.x * 11.0 - t * 18.0) * 0.07 * tail_u;
		float dy = abs(p.y - w_off);
		float t_fade = pow(1.0 - tail_u, 1.45) * behind;
		float tail_body = (1.0 - smoothstep(tw * 0.15, tw * 1.15, dy)) * t_fade * 0.62;
		float tail_halo = exp(-(dy * dy) / max(tw * tw * 2.2, 0.01)) * t_fade * 0.28;

		core = clamp(orb_core, 0.0, 1.0);
		body = clamp(max(orb_shell * (0.48 + 0.52 * swirl) + vortex_ring * 0.75, tail_body), 0.0, 1.0);
		rim_dark = clamp(orb_rim * 0.78, 0.0, 1.0);
		halo = clamp(max(orb_halo, tail_halo), 0.0, 1.0);
		accent_mix = clamp(swirl * orb_shell * 0.72 + tail_body * 0.75, 0.0, 1.0);

	} else {
		// === MODE 3: REAPER RAZOR-THIN CRIMSON CRESCENT SCYTHE WAVE ===
		// True 1:1 physical coords: narrow, sweeping forward-curved scythe arc pointing +X
		vec2 q = vec2(p.x * quad_aspect, p.y);
		// Outer leading edge & inner trailing edge closely spaced -> razor-sharp curved scythe blade!
		float outer_r = length(q - vec2(-0.46, 0.0));
		float inner_r = length(q - vec2(-0.68, 0.0));
		float wing_taper = 1.0 - smoothstep(0.68, 0.96, abs(q.y));
		float fwd_mask = smoothstep(-0.18, 0.12, q.x) * wing_taper;

		float in_outer = 1.0 - smoothstep(0.86, 0.93, outer_r);
		float out_inner = smoothstep(0.82, 0.94, inner_r);
		float blade_body = in_outer * out_inner * fwd_mask;

		// Razor-thin hot leading cutting edge
		float lead_edge = exp(-pow((outer_r - 0.875) * 28.0, 2.0)) * out_inner * smoothstep(-0.04, 0.22, q.x) * wing_taper;

		// Clean thin translucent crimson trailing mist (no dark blotch behind the blade!)
		float streak_r = length(q - vec2(-0.54, 0.0));
		float trail_band = (1.0 - smoothstep(0.84, 0.94, outer_r)) * smoothstep(0.56, 0.84, streak_r) * smoothstep(-0.42, 0.08, q.x) * wing_taper;
		float slash_tex = 0.65 + 0.35 * sin(q.y * 26.0 - t * 28.0);

		core = clamp(lead_edge * 1.05, 0.0, 1.0);
		body = clamp(blade_body * 0.95 + lead_edge * 0.45, 0.0, 1.0);
		rim_dark = 0.0;
		halo = clamp(trail_band * 0.38 * slash_tex, 0.0, 1.0);
		accent_mix = clamp(trail_band * 0.85, 0.0, 1.0);
	}

	// Rich deep-dark backing color prevents washout over bright cyan arena portals while keeping HDR core bloom
	vec3 dark_sheath = mix(vec3(0.05, 0.02, 0.08), glow_color.rgb * 0.22, 0.45);
	vec3 vivid_body = mix(glow_color.rgb, accent_color.rgb, accent_mix * 0.62) * emission_strength;
	vec3 hot_core = core_color.rgb * (emission_strength * 1.18);

	// Layer composition: soft outer halo -> dark contrast sheath -> vivid neon body -> hot white-tinted core
	vec3 col = mix(glow_color.rgb, accent_color.rgb, accent_mix * 0.5) * (emission_strength * 0.72);
	col = mix(col, dark_sheath, clamp(rim_dark * 1.15, 0.0, 1.0));
	col = mix(col, vivid_body, clamp(body, 0.0, 1.0));
	col = mix(col, hot_core, clamp(core, 0.0, 1.0));

	float alpha = clamp(max(max(halo, rim_dark * 0.88), max(body, core)), 0.0, 1.0);
	if (alpha < 0.015) {
		discard;
	}

	ALBEDO = col;
	ALPHA = alpha;
}
