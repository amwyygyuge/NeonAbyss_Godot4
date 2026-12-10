shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;

// VFX 共用加色材质：一个 ShaderMaterial 服务全部环/斩线/光束，
// 每个实例用 instance uniform 携带 HDR 颜色与 alpha，避免每次 spawn 新建材质。

uniform bool textured = false;
uniform sampler2D albedo_tex : source_color, hint_default_white;

instance uniform vec4 tint : source_color = vec4(1.0);

void fragment() {
	if (textured) {
		vec4 tex = texture(albedo_tex, UV);
		ALBEDO = tint.rgb * tex.rgb;
		ALPHA = tint.a * tex.a;
	} else {
		ALBEDO = tint.rgb;
		ALPHA = tint.a;
	}
}
