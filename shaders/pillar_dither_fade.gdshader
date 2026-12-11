shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// ============================================================================
// NEON ABYSS — Anchor Pillar Screen-Space Dither Occlusion Fade Shader
// Preserves full GLB PBR textures (Albedo / Normal / ORM / Emission) while
// smoothly dithering out the upper pillar body when the player stands behind
// it from the camera's viewpoint, keeping combat telegraphs 100% readable!
// ============================================================================

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D emission_tex : source_color, filter_linear_mipmap, repeat_enable;

uniform bool has_albedo_tex = false;
uniform bool has_normal_tex = false;
uniform bool has_orm_tex = false;
uniform bool has_emission_tex = false;

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float roughness_val : hint_range(0.0, 1.0) = 0.5;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.5;
uniform float normal_scale : hint_range(0.0, 2.0) = 1.0;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy : hint_range(0.0, 8.0) = 1.0;

// Driven per-pillar by Arena3DStage (0 = solid, 1 = max dither fade above base)
uniform float occlude_fade : hint_range(0.0, 1.0) = 0.0;
uniform float fade_start_y = 0.78;
uniform float fade_full_y = 1.65;

varying vec3 v_world_pos;

float bayer4(vec2 frag_xy) {
	vec2 p = mod(floor(frag_xy), 4.0);
	float b0 = mod(p.x, 2.0);
	float b1 = floor(p.x * 0.5);
	float c0 = mod(p.y, 2.0);
	float c1 = floor(p.y * 0.5);
	float xor0 = abs(b0 - c0);
	float xor1 = abs(b1 - c1);
	return (xor0 * 8.0 + c0 * 4.0 + xor1 * 2.0 + c1) / 16.0;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (occlude_fade > 0.01) {
		float h_mask = smoothstep(fade_start_y, fade_full_y, v_world_pos.y);
		// Keep ~28% pixel density at full fade so the pillar silhouette & collision footprint remain obvious
		float cut = occlude_fade * h_mask * 0.72;
		if (cut > bayer4(FRAGCOORD.xy)) {
			discard;
		}
	}

	vec4 base = albedo_color;
	if (has_albedo_tex) {
		base *= texture(albedo_tex, UV);
	}
	ALBEDO = base.rgb;

	if (has_normal_tex) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = normal_scale;
	}

	if (has_orm_tex) {
		vec3 orm = texture(orm_tex, UV).rgb;
		AO = orm.r;
		ROUGHNESS = orm.g * roughness_val;
		METALLIC = orm.b * metallic_val;
	} else {
		ROUGHNESS = roughness_val;
		METALLIC = metallic_val;
	}

	vec3 em = emission_color.rgb * emission_energy;
	if (has_emission_tex) {
		em += texture(emission_tex, UV).rgb * emission_energy;
	}
	EMISSION = em;
}
