shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

// ============================================================================
// NEON ABYSS — Unified 3D Holographic Interactable Shader
// mode 0 = Ground Tactical Rune Activation Ring (PlaneMesh)
// mode 1 = Rising Scanline Energy Beam Curtain (CylinderMesh)
// mode 2 = Fresnel Holographic Faceted Core (Mesh)
// ============================================================================

uniform int mode = 0;
uniform vec4 accent_color : source_color = vec4(0.0, 0.94, 1.0, 1.0);
uniform float highlight : hint_range(0.0, 1.0) = 0.0;
uniform float time_sec = 0.0;

void fragment() {
	vec3 col = accent_color.rgb;
	float alpha = 0.0;

	if (mode == 0) {
		// Ground holographic tactical ring on PlaneMesh UV [0..1]
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p);
		if (r > 1.0) {
			discard;
		}
		float ang = atan(p.y, p.x);
		float spd = mix(1.0, 2.3, highlight);

		// Crisp outer ring + dashed rotating inner telemetry ring + 4 cardinal ticks
		float outer = (1.0 - smoothstep(0.015, 0.048, abs(r - 0.91)));
		float dash = step(0.15, sin(ang * 12.0 + time_sec * 1.8 * spd));
		float inner = (1.0 - smoothstep(0.018, 0.046, abs(r - 0.74))) * (0.35 + 0.65 * dash);
		float tick_ang = abs(sin(ang * 2.0));
		float ticks = (1.0 - smoothstep(0.02, 0.06, tick_ang)) * smoothstep(0.68, 0.74, r) * (1.0 - smoothstep(0.92, 0.97, r));

		// Inward radar pulse
		float pulse_r = 1.0 - fract(time_sec * (0.55 + highlight * 0.45));
		float pulse = (1.0 - smoothstep(0.0, 0.14, abs(r - pulse_r))) * (1.0 - r * 0.45) * 0.38;

		float fill = smoothstep(0.95, 0.55, r) * (0.04 + highlight * 0.07);
		float mask = clamp(outer * 0.95 + inner * 0.72 + ticks * 0.85 + pulse + fill, 0.0, 1.0);
		float boost = mix(1.55, 2.35, highlight);
		col = mix(col, vec3(1.0), outer * 0.30) * boost;
		alpha = mask * mix(0.75, 0.95, highlight);
	} else if (mode == 1) {
		// Vertical rising holographic energy beam curtain
		float v_fade = smoothstep(0.0, 0.16, UV.y) * pow(1.0 - UV.y, 1.45);
		float scan = 0.65 + 0.35 * sin(UV.y * 42.0 + time_sec * 8.5);
		float streams = 0.55 + 0.45 * sin(UV.x * 25.1327 + time_sec * 2.2);
		float fresnel = pow(1.0 - abs(dot(NORMAL, VIEW)), 1.3);
		float mask = v_fade * scan * (0.45 + 0.55 * streams) * (0.35 + 0.65 * (1.0 - fresnel * 0.6));
		col = col * mix(1.4, 2.2, highlight);
		alpha = clamp(mask * mix(0.36, 0.62, highlight), 0.0, 0.85);
	} else {
		// Holographic Fresnel core crystal with crisp scanlines
		float fresnel = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 1.75);
		float scan = 0.72 + 0.28 * sin(FRAGCOORD.y * 0.45 - time_sec * 9.0);
		float core = mix(0.32, 1.0, fresnel) * scan;
		col = mix(col, vec3(1.0), fresnel * 0.45) * mix(1.9, 2.9, highlight);
		alpha = clamp(core * mix(0.82, 0.98, highlight), 0.0, 1.0);
	}

	ALBEDO = col;
	ALPHA = alpha;
}
