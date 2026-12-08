shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
uniform float remaining : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	// A dedicated clockwise golden arc, separate from the overdrive aura.
	// Torus UV.x follows the circumference independently of camera orientation.
	float angle = UV.x;
	if (angle > remaining) { discard; }
	float pulse = remaining < 0.30 ? 0.78 + 0.22 * sin(TIME * 24.0) : 1.0;
	ALBEDO = vec3(1.8, 0.85, 0.06);
	ALPHA = pulse * 0.92;
}
