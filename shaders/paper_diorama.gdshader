shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_lambert, specular_disabled;

// 2.5D Diorama Paper-Sprite Shader (100% compatible with Sprite3D modulate / hit-flashes / stagger glows):
// - Reads vertex COLOR (= Sprite3D.modulate) so gameplay hit/parry/stagger/overdrive tints work seamlessly!
// - Soft-clamps 3D dynamic lighting so bright explosions warm-tint sprites without ever washing out cel art or black ink!
// - Ground-contact AO darkening at the bottom 15% of each sprite frame cell so characters anchor firmly to wet tiles.
// - Subtle dark-night cyber rim highlight for razor-sharp figure-ground separation in shadow.

uniform sampler2D sprite_tex : source_color, filter_linear_mipmap;
uniform vec4 rim_color : source_color = vec4(0.16, 0.78, 0.96, 1.0);
uniform float rim_strength : hint_range(0.0, 1.5) = 0.22;
uniform float foot_ao_strength : hint_range(0.0, 0.75) = 0.34;
uniform float alpha_scissor : hint_range(0.05, 0.95) = 0.40;
uniform int vframes = 1;

void fragment() {
	vec4 tex = texture(sprite_tex, UV);
	if (tex.a < alpha_scissor) {
		discard;
	}

	// Preserve crisp hand-drawn black ink outlines against dynamic light washout
	float luma = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	float ink_keep = smoothstep(0.04, 0.17, luma);

	// Ground contact AO gradient inside current sprite frame cell (0 = head, 1 = feet)
	float cell_v = fract(UV.y * float(max(vframes, 1)));
	float foot_ao = mix(1.0, 1.0 - foot_ao_strength, smoothstep(0.75, 0.98, cell_v));

	// Split Sprite3D.modulate (COLOR) into normal albedo tint (<= 1.15) + controlled HDR flash emission (> 1.15)
	vec3 base_tint = min(COLOR.rgb, vec3(1.15));
	vec3 hdr_excess = max(COLOR.rgb - vec3(1.15), vec3(0.0));
	// Soft-compress HDR excess so white/crimson/gold flashes pop cleanly without ugly bloom blowout
	vec3 flash_em = (hdr_excess / (vec3(1.0) + hdr_excess * 0.42)) * mix(vec3(0.45), tex.rgb + vec3(0.35), ink_keep);

	vec3 base_col = tex.rgb * base_tint * foot_ao;

	// Subtle cool cyber rim highlight around silhouette edges
	float fresnel = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.1);
	vec3 rim_em = rim_color.rgb * (fresnel * rim_strength * ink_keep);

	ALBEDO = base_col;
	EMISSION = rim_em + flash_em;
	ROUGHNESS = 0.94;
	METALLIC = 0.0;
	ALPHA = tex.a * COLOR.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
}

void light() {
	// Soft-clamped Lambertian response: explosions warmly rim-light characters while preserving saturated comic colors!
	float ndl = max(dot(NORMAL, LIGHT), 0.30);
	vec3 incoming = LIGHT_COLOR * ATTENUATION * (ndl * 0.44);
	vec3 compressed = incoming / (vec3(1.0) + incoming * 0.68);
	DIFFUSE_LIGHT += compressed * ALBEDO;
}
