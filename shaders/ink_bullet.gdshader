shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

// High-readability ink-outlined glowing capsule/dart projectile shader (reference diorama style)
uniform vec4 glow_color : source_color = vec4(1.0, 0.36, 0.14, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.96, 0.90, 1.0);
uniform vec4 outline_color : source_color = vec4(0.04, 0.03, 0.06, 1.0);
uniform float emission_strength : hint_range(0.5, 6.0) = 2.4;
uniform float capsule_aspect : hint_range(0.1, 0.85) = 0.42; // half-segment length in UV space
uniform float shape_mode : hint_range(0.0, 2.0) = 0.0; // 0 = capsule, 1 = dart, 2 = orb

void fragment() {
	vec2 p = UV * 2.0 - vec2(1.0);
	float d = 1.0;

	if (shape_mode < 0.5) {
		// Capsule (vertical/horizontal stretched along X)
		vec2 q = p;
		q.x = max(abs(q.x) - capsule_aspect, 0.0);
		d = length(q) / (1.0 - capsule_aspect * 0.58);
	} else if (shape_mode < 1.5) {
		// Sharp cyber dart pointing +X
		float ax = p.x;
		float ay = abs(p.y);
		float taper = mix(0.68, 0.02, clamp((ax + 0.65) / 1.55, 0.0, 1.0));
		float tail = smoothstep(-0.92, -0.52, ax);
		float body_d = ay / max(taper, 0.06);
		float cap_x = max(abs(ax - 0.02) - 0.85, 0.0) * 5.0;
		d = max(body_d, cap_x);
		d = mix(1.5, d, tail);
	} else {
		// Crisp round bullet-hell orb
		d = length(p) * 1.15;
	}

	// Layers: crisp white core -> saturated neon mid-band -> thick crisp ink outline -> soft outer halo
	float core_mask = 1.0 - smoothstep(0.32, 0.50, d);
	float mid_mask = 1.0 - smoothstep(0.58, 0.72, d);
	float outline_outer = 1.0 - smoothstep(0.84, 0.93, d);
	float halo = (1.0 - smoothstep(0.82, 1.28, d)) * 0.34;

	vec3 col = mix(outline_color.rgb, glow_color.rgb * emission_strength, mid_mask);
	col = mix(col, core_color.rgb * (emission_strength * 0.92), core_mask);

	// Blend soft outer glow outside the dark ink rim
	vec3 final_rgb = mix(glow_color.rgb * (emission_strength * 0.75), col, outline_outer);
	float alpha = clamp(max(outline_outer, halo), 0.0, 1.0);

	if (alpha < 0.015) {
		discard;
	}
	ALBEDO = final_rgb;
	ALPHA = alpha;
}
