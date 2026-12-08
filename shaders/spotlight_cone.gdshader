shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

// 黄印聚光灯体积光锥：轴向衰减 + 侧缘增强（假体积感）+ 轻微抖动。
// 不依赖任何美术贴图；ART-CH2-011 落盘后可把 cone_texture 接进 body_mult，
// 其余参数与逻辑保持不变。

uniform vec4 cone_color : source_color = vec4(1.0, 0.72, 0.02, 1.0);
uniform float intensity : hint_range(0.0, 3.0) = 0.34;
uniform float axial_power : hint_range(0.4, 4.0) = 1.7;
uniform float rim_gain : hint_range(0.0, 2.0) = 0.75;
uniform float flicker : hint_range(0.0, 1.0) = 0.16;
uniform float time_sec = 0.0;

void fragment() {
	// UV.y: 0 在锥底（舞台地面），1 在锥顶（灯体）
	float axial = pow(clamp(UV.y, 0.0, 1.0), axial_power);
	float rim = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	float body = mix(1.0, 1.0 + rim_gain, rim);
	float pulse = 1.0 + flicker * sin(time_sec * 8.5 + UV.x * 6.2831);
	float a = clamp(intensity * axial * body * pulse, 0.0, 1.0);

	ALBEDO = cone_color.rgb;
	EMISSION = cone_color.rgb * a * 2.2;
	ALPHA = a;
}
