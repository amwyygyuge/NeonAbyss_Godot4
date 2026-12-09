shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// Clean 2.5D PBR Diorama Sprite Shader (NO artificial 2D outline/stroke!):
// - Uses Godot 4 native Forward+ PBR lighting (DirectionalLight, neon OmniLights, SSIL, sky ambient)
// - 2D sculpted tangent-space Normal Map (flip_x aware) for authentic 3D volume & subtle wet-night highlights
// - Selective RGB Emission Map for crisp HDR Bloom on glowing eyes, plasma sacs, neon blades & visor
// - Gentle ground-contact AO at feet + clean cyber death dissolve

uniform sampler2D sprite_tex : source_color, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform sampler2D emission_tex : source_color, filter_linear_mipmap;

uniform bool use_normal_map = false;
uniform bool use_emission_map = false;
uniform float normal_depth : hint_range(0.0, 2.0) = 0.85;
uniform float flip_x : hint_range(0.0, 1.0) = 0.0;

uniform int hframes = 1;
uniform int vframes = 1;

uniform float albedo_gain : hint_range(0.5, 2.5) = 1.15;
uniform float emission_energy : hint_range(0.0, 4.0) = 1.15;
uniform float pulse_speed : hint_range(0.0, 12.0) = 3.0;
uniform float pulse_phase = 0.0;

uniform float roughness_val : hint_range(0.15, 1.0) = 0.62;
uniform float specular_val : hint_range(0.0, 1.0) = 0.35;
uniform float foot_ao_strength : hint_range(0.0, 0.6) = 0.22;
uniform float alpha_scissor : hint_range(0.05, 0.95) = 0.40;

// Clean soft energy pulse for attack telegraphs (NO cartoon outline!)
uniform vec4 telegraph_color : source_color = vec4(1.0, 0.82, 0.24, 1.0);
uniform float telegraph_amount : hint_range(0.0, 1.0) = 0.0;

// Cyber death dissolve
uniform float dissolve_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 dissolve_color : source_color = vec4(0.0, 0.95, 1.0, 1.0);

// Web gl_compatibility 补偿：SSIL/SSAO 关闭后 ambient 过亮导致精灵发黑，
// 用自发光补偿缺失的 PBR 环境散射贡献
uniform float compat_mode : hint_range(0.0, 1.0) = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec4 tex = texture(sprite_tex, UV);
	float alpha_val = tex.a * COLOR.a;

	vec2 grid = vec2(float(max(hframes, 1)), float(max(vframes, 1)));
	vec2 cell_local = fract(UV * grid);

	// Holographic translucent scanline for phantom/invuln while preserving opaque depth & shadows
	if (COLOR.a < 0.96) {
		float scan = fract(FRAGCOORD.y * 0.5);
		if (scan > COLOR.a * 1.15) {
			discard;
		}
	}

	if (tex.a < alpha_scissor) {
		discard;
	}

	// Cyber block + scanline death dissolve
	vec3 dissolve_em = vec3(0.0);
	if (dissolve_amount > 0.001) {
		vec2 block_uv = floor(cell_local * vec2(26.0, 34.0));
		float n = hash21(block_uv) * 0.68 + (1.0 - cell_local.y) * 0.32;
		float thresh = dissolve_amount * 1.12;
		if (n < thresh) {
			discard;
		}
		float edge = 1.0 - smoothstep(0.0, 0.11, n - thresh);
		dissolve_em = dissolve_color.rgb * (edge * 3.8);
	}

	// Apply 2D sculpted tangent-space normal map (flip_x aware so 3D lights wrap naturally)
	if (use_normal_map) {
		vec3 nm = texture(normal_tex, UV).rgb;
		nm.r = mix(nm.r, 1.0 - nm.r, flip_x);
		NORMAL_MAP = nm;
		NORMAL_MAP_DEPTH = normal_depth;
	}

	// Keep crisp hand-drawn black ink lines truly black
	float luma = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	float ink_keep = smoothstep(0.008, 0.055, luma);

	// Subtle ground-contact AO at the bottom 18% of the sprite frame
	float foot_ao = mix(1.0, 1.0 - foot_ao_strength, smoothstep(0.80, 0.99, cell_local.y));

	// Split Sprite3D.modulate (COLOR) into normal albedo tint + controlled HDR hit/stagger flash
	vec3 base_tint = min(COLOR.rgb, vec3(1.18));
	vec3 hdr_excess = max(COLOR.rgb - vec3(1.18), vec3(0.0));
	vec3 flash_em = (hdr_excess / (vec3(1.0) + hdr_excess * 0.40)) * mix(vec3(0.35), tex.rgb + vec3(0.30), ink_keep);

	vec3 base_col = tex.rgb * base_tint * albedo_gain * foot_ao;

	// Selective HDR Emission Map (eyes, plasma sacs, neon blades, circuits, visor)
	vec3 tex_em = vec3(0.0);
	if (use_emission_map) {
		float pulse = 1.0 + 0.12 * sin(TIME * pulse_speed + pulse_phase);
		vec3 raw_em = texture(emission_tex, UV).rgb;
		tex_em = raw_em * (emission_energy * pulse);
	}

	// Soft surface energy pulse during attack telegraph (no artificial outline stroke)
	vec3 tele_em = vec3(0.0);
	if (telegraph_amount > 0.001) {
		tele_em = telegraph_color.rgb * (telegraph_amount * 0.42) * mix(vec3(0.18), tex.rgb * 1.4 + vec3(0.16), ink_keep);
	}

	vec3 compat_em = compat_mode > 0.001 ? tex.rgb * base_tint * albedo_gain * 0.22 * compat_mode * ink_keep : vec3(0.0);
	ALBEDO = base_col;
	EMISSION = tex_em + flash_em + tele_em + dissolve_em + compat_em;
	ROUGHNESS = mix(0.95, roughness_val, ink_keep);
	METALLIC = 0.08 * ink_keep;
	SPECULAR = specular_val * ink_keep;
	ALPHA = alpha_val;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
}
