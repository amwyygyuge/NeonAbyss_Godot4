shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled;

uniform float hp_ratio : hint_range(0.0, 1.0) = 1.0;
uniform float hp_trail : hint_range(0.0, 1.0) = 1.0;
uniform float stagger_ratio : hint_range(0.0, 1.0) = 0.0;
uniform float is_staggered : hint_range(0.0, 1.0) = 0.0;
uniform float hit_pulse : hint_range(0.0, 1.0) = 0.0;
uniform vec4 hp_color : source_color = vec4(1.0, 0.22, 0.32, 1.0);
uniform vec4 stagger_color : source_color = vec4(1.0, 0.84, 0.18, 1.0);

void vertex() {
	// Clean camera-facing billboard preserving mesh vertex dimensions
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		INV_VIEW_MATRIX[0],
		INV_VIEW_MATRIX[1],
		INV_VIEW_MATRIX[2],
		MODEL_MATRIX[3]
	);
}

void fragment() {
	vec2 uv = UV;
	// Outer thin cyber border
	bool is_border = (uv.x < 0.018 || uv.x > 0.982 || uv.y < 0.06 || uv.y > 0.94);

	// Inner normalized X [0..1]
	float nx = clamp((uv.x - 0.025) / 0.95, 0.0, 1.0);

	vec3 col = vec3(0.04, 0.05, 0.08);
	float alpha = 0.90;

	if (is_border) {
		col = mix(vec3(0.18, 0.24, 0.34), vec3(1.0, 0.85, 0.30), is_staggered * 0.85 + hit_pulse * 0.5);
		alpha = 0.95;
	} else if (uv.y < 0.62) {
		// Top section: HP bar (left-aligned) + bright white delayed damage trail!
		if (nx <= hp_ratio) {
			vec3 base_hp = mix(hp_color.rgb * 1.25, vec3(1.0, 0.96, 0.96), hit_pulse * 0.65);
			// Subtle top bevel highlight
			float bevel = smoothstep(0.58, 0.12, uv.y) * 0.22;
			col = base_hp + vec3(bevel);
		} else if (nx <= hp_trail) {
			// Delayed damage white/pink chunk so every single cut reads unmistakably!
			col = vec3(1.0, 0.92, 0.95) * 1.45;
		} else {
			col = vec3(0.05, 0.04, 0.07);
		}
	} else if (uv.y >= 0.70) {
		// Bottom section: Stagger bar (fills left-to-right in neon gold)
		if (nx <= stagger_ratio) {
			float pulse = is_staggered > 0.5 ? (1.15 + 0.35 * sin(TIME * 20.0)) : 1.0;
			col = stagger_color.rgb * 1.35 * pulse;
		} else {
			col = vec3(0.06, 0.06, 0.09);
		}
	} else {
		// Thin divider line between HP and Stagger
		col = vec3(0.01, 0.01, 0.02);
	}

	ALBEDO = col;
	ALPHA = alpha;
}
