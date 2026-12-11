shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// ============================================================================
// NEON ABYSS — Independent 2.5D Weapon PBR + Selective HDR Emission Shader
// Supports crisp ink preservation, selective neon blade/core emission, and a
// sweeping golden HDR surge along the weapon during parry-riposte windows!
// ============================================================================

uniform sampler2D sprite_tex : source_color, filter_linear_mipmap;
uniform sampler2D emission_tex : source_color, filter_linear_mipmap;
uniform bool has_emission_tex = false;

uniform float emission_energy : hint_range(0.0, 6.0) = 1.65;
uniform float riposte_gold : hint_range(0.0, 1.0) = 0.0;
uniform float charge_boost : hint_range(0.0, 1.0) = 0.0;
uniform float alpha_scissor : hint_range(0.05, 0.95) = 0.42;
uniform float compat_mode : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 tex = texture(sprite_tex, UV);
	float alpha_val = tex.a * COLOR.a;
	if (tex.a < alpha_scissor) {
		discard;
	}

	float luma = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	float ink_keep = smoothstep(0.008, 0.055, luma);

	// Split Sprite3D.modulate into clean albedo tint + controlled HDR flash
	vec3 base_tint = min(COLOR.rgb, vec3(1.18));
	vec3 hdr_excess = max(COLOR.rgb - vec3(1.18), vec3(0.0));
	vec3 flash_em = (hdr_excess / (vec3(1.0) + hdr_excess * 0.45)) * mix(vec3(0.25), tex.rgb + vec3(0.25), ink_keep);

	vec3 em = vec3(0.0);
	if (has_emission_tex) {
		vec3 raw_em = texture(emission_tex, UV).rgb;
		float pulse = 0.90 + 0.14 * sin(TIME * 5.2 + UV.x * 4.5);
		em = raw_em * (emission_energy * pulse);
		// Sweeping golden surge along weapon barrel/blade during parry riposte!
		if (riposte_gold > 0.01) {
			float sweep = exp(-pow(fract(UV.x - TIME * 2.4) * 3.2 - 1.0, 2.0) * 6.0);
			float em_luma = max(dot(raw_em, vec3(0.333)), 0.12 * ink_keep);
			vec3 gold_col = vec3(1.0, 0.82, 0.24);
			em = mix(em, gold_col * (2.6 + sweep * 2.8) * em_luma, clamp(riposte_gold * 0.92, 0.0, 1.0));
		} else if (charge_boost > 0.01) {
			float c_sweep = 0.75 + 0.55 * sin(UV.x * 8.0 - TIME * 12.0);
			em += raw_em * (charge_boost * 2.4 * c_sweep);
		}
	}

	vec3 compat_em = compat_mode > 0.001 ? tex.rgb * base_tint * 0.20 * compat_mode * ink_keep : vec3(0.0);

	ALBEDO = tex.rgb * base_tint * 1.10;
	EMISSION = em + flash_em + compat_em;
	ROUGHNESS = mix(0.95, 0.42, ink_keep);
	METALLIC = 0.35 * ink_keep;
	SPECULAR = 0.55 * ink_keep;
	ALPHA = alpha_val;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
}
