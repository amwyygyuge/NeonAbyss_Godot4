shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Ground light pool for relic_pale_mask: soft wash + crisp ring, so the hero
// stands inside a stage spotlight without hiding the floor under them.

uniform vec4 tint : source_color = vec4(1.0, 0.82, 0.30, 1.0);
uniform float energy = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = clamp(length(p), 0.0, 1.0);
	float wash = pow(1.0 - d, 2.2) * 0.30;
	float ring = smoothstep(0.62, 0.94, d) * (1.0 - smoothstep(0.94, 1.0, d)) * 0.95;
	float mask = clamp(wash + ring, 0.0, 1.0) * clamp(energy, 0.0, 2.0);
	ALBEDO = tint.rgb * mask;
	ALPHA = mask;
}
