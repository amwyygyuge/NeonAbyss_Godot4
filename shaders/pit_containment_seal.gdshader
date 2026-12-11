shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

// ============================================================================
// NEON ABYSS — Central Containment Pit Holographic Hex-Grid Seal Shader
// Replaces the opaque-looking cyan disc so the abyssal vortex below stays
// sharply visible while preserving a crisp sci-fi containment barrier!
// Compatible with Desktop Forward+ AND WebGL2 (gl_compatibility).
// ============================================================================

uniform float time_sec = 0.0;
uniform float pit_radius = 2.45;
uniform float abyss_breach : hint_range(0.0, 1.0) = 0.0;      // 0 = sealed, 0.5 = leaking, 1.0 = breach
uniform float shatter_progress : hint_range(0.0, 1.0) = 0.0;  // 0 = intact, 1 = shattered (outer rim remains)
uniform vec4 seal_color_safe : source_color = vec4(0.0, 0.94, 1.0, 1.0);
uniform vec4 seal_color_danger : source_color = vec4(1.0, 0.16, 0.36, 1.0);

varying vec3 v_local_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

// Flat-top hexagonal grid distance to cell border (returns 0 on edge, >0 inside)
vec3 hex_grid(vec2 p) {
	const vec2 s = vec2(1.0, 1.7320508);
	vec2 h = s * 0.5;
	vec2 a = mod(p, s) - h;
	vec2 b = mod(p - h, s) - h;
	vec2 gv = dot(a, a) < dot(b, b) ? a : b;
	vec2 id = p - gv;
	float edge_d = 0.5 - max(abs(gv.x), dot(abs(gv), normalize(s)));
	return vec3(edge_d, id.x, id.y);
}

void vertex() {
	v_local_pos = VERTEX;
}

void fragment() {
	vec2 p = v_local_pos.xz;
	float r = length(p);
	float rn = r / max(pit_radius, 0.01);

	if (rn > 1.0) {
		discard;
	}

	// Hexagonal energy lattice (crisp fine glowing wireframe, crystal-clear interior)
	vec3 hx = hex_grid(p * 2.35);
	float hex_edge = 1.0 - smoothstep(0.012, 0.036, hx.x);
	float cell_hash = hash21(floor(hx.yz * 2.0 + 0.5));

	// Concentric containment rings + 4 radial anchor conduits aligned toward the 4 pillars
	float outer_ring = smoothstep(0.86, 0.95, rn) * (1.0 - smoothstep(0.96, 1.0, rn));
	float inner_ring = 1.0 - smoothstep(0.012, 0.032, abs(rn - 0.56));
	float core_ring = 1.0 - smoothstep(0.010, 0.028, abs(rn - 0.22));

	// 4 anchor axes point to (±4.4, ±3.0) -> slope ~ 3.0 / 4.4 = 0.6818
	vec2 ap = abs(p);
	float axis_dist = abs(ap.x * 0.563 - ap.y * 0.826);
	float radial_spoke = (1.0 - smoothstep(0.025, 0.070, axis_dist)) * smoothstep(0.20, 0.28, rn) * (1.0 - smoothstep(0.92, 0.99, rn));

	// Gentle outward scan wave
	float scan_r = fract(time_sec * (0.28 + abyss_breach * 0.32));
	float scan_band = (1.0 - smoothstep(0.0, 0.09, abs(rn - scan_r))) * (1.0 - scan_r) * 0.45;

	// Wave 4..6 leaking instability: occasional dead hex cells
	float leak_flicker = 1.0;
	if (abyss_breach > 0.15) {
		float flick = sin(time_sec * (7.5 + cell_hash * 9.0) + cell_hash * 18.0);
		float dead_thresh = mix(0.95, 0.42, abyss_breach);
		if (cell_hash > dead_thresh && flick < 0.0) {
			leak_flicker = 0.18;
		}
	}

	// Boss shatter dissolution: expands from center outward, leaving a broken emergency rim arc
	float shatter_mask = 1.0;
	float shatter_edge_glow = 0.0;
	if (shatter_progress > 0.001) {
		float angle = atan(p.y, p.x);
		float jagged = sin(angle * 7.0 + 1.2) * 0.045 + cos(angle * 11.0 - 0.6) * 0.03;
		float cutout_r = shatter_progress * 0.90 + jagged;
		float dist_to_front = rn - cutout_r;
		if (dist_to_front < 0.0) {
			discard;
		}
		shatter_edge_glow = (1.0 - smoothstep(0.0, 0.11, dist_to_front)) * (1.0 - smoothstep(0.85, 1.0, shatter_progress) * 0.55);
		// Once fully breached, keep only fragile broken rim fragments (rn > 0.84) with flickering gaps
		if (shatter_progress > 0.92) {
			float arc_gap = sin(angle * 5.0 + time_sec * 1.6);
			if (arc_gap < -0.15 && rn < 0.95) {
				shatter_mask *= 0.22;
			}
		}
	}

	// Combine structure with very low interior fill so the vortex below reads clearly!
	float structure = clamp(
		hex_edge * 0.58 * leak_flicker +
		outer_ring * 0.95 +
		inner_ring * 0.55 +
		core_ring * 0.42 +
		radial_spoke * 0.72 +
		scan_band * (0.28 + hex_edge * 0.72),
		0.0,
		1.0
	);

	// Very subtle frosted holographic sheen only near the outer rim (center stays crystal clear)
	float glass_sheen = mix(0.015, 0.075, smoothstep(0.45, 0.98, rn)) * (1.0 - shatter_progress * 0.85);
	float alpha = clamp((structure * 0.50 + glass_sheen + shatter_edge_glow * 0.85) * shatter_mask, 0.0, 0.88);

	vec3 base_col = mix(seal_color_safe.rgb, seal_color_danger.rgb, clamp(abyss_breach * 0.92, 0.0, 1.0));
	// Highlight fracture edge in hot white-crimson during Boss breach
	vec3 col = base_col * (0.95 + structure * 0.65);
	col = mix(col, vec3(1.8, 0.55, 0.68), clamp(shatter_edge_glow, 0.0, 1.0));

	ALBEDO = col;
	ALPHA = alpha;
}
