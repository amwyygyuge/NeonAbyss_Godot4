shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

// 聚光灯地面黄印：程序化圆环 + 内圈符纹 + 柔和边缘，替代实心圆盘。
// ART-CH2-011 的地面 decal 落盘后只需替换 sigil_texture 分支。

uniform vec4 ring_color : source_color = vec4(1.0, 0.80, 0.24, 1.0);
uniform float ring_radius : hint_range(0.0, 0.5) = 0.42;
uniform float ring_width : hint_range(0.001, 0.2) = 0.022;
uniform float sigil_gain : hint_range(0.0, 2.0) = 0.55;
uniform float fill_gain : hint_range(0.0, 1.0) = 0.12;
uniform float time_sec = 0.0;

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float d = length(uv);
	float ring = smoothstep(ring_width, 0.0, abs(d - ring_radius));
	// 内圈符纹：八向短刻线，缓慢旋转
	float ang = atan(uv.y, uv.x) + time_sec * 0.35;
	float spokes = smoothstep(0.86, 1.0, abs(sin(ang * 4.0)));
	float sigil = spokes * smoothstep(ring_radius - 0.16, ring_radius - 0.02, d) * smoothstep(ring_radius - 0.005, ring_radius - 0.03, d);
	float fill = smoothstep(ring_radius, 0.0, d) * fill_gain;
	float a = clamp(ring + sigil * sigil_gain + fill, 0.0, 1.0) * smoothstep(1.0, 0.92, d);

	ALBEDO = ring_color.rgb;
	EMISSION = ring_color.rgb * a * 2.0;
	ALPHA = a;
}
