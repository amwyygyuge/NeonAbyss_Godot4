shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// ============================================================================
// NEON ABYSS — Multi-Material Rooftop Helipad & Containment Pit Floor Shader
// Compatible with Desktop Forward+ AND WebGL2 (gl_compatibility)!
// Features:
//  1) Anti-tiling industrial steel deck + bolted panel grid + drainage grating strips
//  2) Procedural rain puddles with crisp mirror-like wet specular reflections (SSR-free Web safe!)
//  3) Helipad perimeter caution stripes, glowing amber "H" & circular containment ring markings
//  4) Transparent/hollow central containment pit aperture revealing the glowing Abyssal Vortex below
//  5) Built-in SAN Reactive Visual Hooks (High-SAN Cyber Grid <-> Low-SAN Abyssal Flesh Corruption)
// ============================================================================

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D smoothness_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D metallic_tex : filter_linear_mipmap_anisotropic, repeat_enable;

// Optional future SAN-low organic flesh override textures (leave unassigned for procedural veins!)
uniform sampler2D abyss_flesh_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_abyss_flesh_tex = false;

uniform vec4 deck_tint : source_color = vec4(0.46, 0.56, 0.70, 1.0);
uniform vec2 arena_half_world = vec2(11.6, 8.2);
uniform float uv_tile_scale = 0.42;
uniform float pit_radius = 2.45;
uniform float wetness = 1.0; // 0 = 干燥场地（剧场章节），1 = 雨夜水洼
uniform float edge_hazard = 1.0; // 0 = 无黄黑警示边（剧场台面），1 = 停机坪边带
uniform float compat_boost = 0.0; // 1.0 on WebGL2 gl_compatibility
uniform float fake_reflection_strength = 0.28; // Auto-raised when SSR is off (Desktop Low/Med & Web)

// --- SAN & Wave Escalation Uniforms (Driven by Arena3DStage.set_san_visual_state / set_stage_intensity) ---
uniform float time_sec = 0.0;
uniform float san_madness : hint_range(0.0, 1.0) = 0.0;        // 0 = sane, 1 = full Abyss Frenzy
uniform float san_cyber_overclock : hint_range(0.0, 1.0) = 0.0; // >0 when SAN >= 75 (Hyperclock)
uniform float abyss_breach : hint_range(0.0, 1.0) = 0.0;       // 0 = Wave 1..3, 0.5 = Wave 4..6, 1.0 = Boss!

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec2 hash22(vec2 p) {
	float n = hash21(p);
	return vec2(n, hash21(p + vec2(37.2, 17.9)));
}

float sd_segment(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0);
	return length(pa - ba * h);
}

// Organic jittered raindrop ripples (eliminates uniform square-grid circle repetition)
float rain_ripple_layer(vec2 wp, float cell_scale, float speed, float active_prob) {
	vec2 scaled = wp * cell_scale;
	vec2 cid = floor(scaled);
	vec2 local = fract(scaled) - 0.5;
	float h = hash21(cid);
	if (h > active_prob) {
		return 0.0;
	}
	vec2 jitter = (hash22(cid + vec2(5.7, 9.1)) - 0.5) * 0.46;
	float cycle = floor(time_sec * speed + h * 19.3);
	// Re-jitter position each raindrop cycle so drops never repeatedly hit the same spot
	vec2 drop_center = jitter * 0.55 + (hash22(cid + vec2(cycle * 1.7, cycle * 3.1)) - 0.5) * 0.34;
	float phase = fract(time_sec * speed + h * 19.3);
	float max_r = mix(0.18, 0.32, hash21(cid + vec2(cycle, 2.3)));
	float d = abs(length(local - drop_center) - phase * max_r);
	float ring = (1.0 - smoothstep(0.010, 0.036, d)) * pow(1.0 - phase, 1.6);
	return ring;
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// WebGL2 只跑三层噪声：地面覆盖大半屏，省一层就是省 25% 的哈希运算。
float fbm(vec2 p) {
	float v = 0.5 * value_noise(p);
	p *= 2.07;
	v += 0.25 * value_noise(p);
	p *= 2.07;
	v += 0.125 * value_noise(p);
	if (compat_boost < 0.5) {
		p *= 2.07;
		v += 0.0625 * value_noise(p);
	} else {
		v *= 0.9375 / 0.875; // 补回少一层噪声损失的动态范围，保持水洼阈值不变
	}
	return v;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	float dist_center = length(wp);

	// 1. Hollow out the central circular containment pit interior (covered by translucent energy grating mesh!)
	if (dist_center < pit_radius - 0.06) {
		discard;
	}

	// 2. Anti-tiling macro variation + base steel PBR sampling
	vec2 uv_main = wp * uv_tile_scale;
	float macro_var = fbm(wp * 0.14);
	float micro_var = value_noise(wp * 1.15);

	vec3 base_albedo = texture(albedo_tex, uv_main).rgb * deck_tint.rgb;
	base_albedo *= mix(0.82, 1.16, macro_var);
	vec3 base_norm = texture(normal_tex, uv_main).rgb;
	float base_rough = clamp((1.0 - texture(smoothness_tex, uv_main).r) * (0.86 - compat_boost * 0.12), 0.18, 0.92);
	float base_metal = clamp(texture(metallic_tex, uv_main).r * 0.55 + 0.24, 0.0, 0.95);

	// 3. Structural Industrial Zone Layering:
	//    a) Drainage steel grating corridors along cross axes (X=0 & Z=0 outside pit)
	float grate_corridor_x = 1.0 - smoothstep(0.62, 0.72, abs(wp.x));
	float grate_corridor_z = 1.0 - smoothstep(0.62, 0.72, abs(wp.y));
	float in_corridor = clamp(max(grate_corridor_x, grate_corridor_z), 0.0, 1.0) * smoothstep(pit_radius + 0.35, pit_radius + 0.65, dist_center);
	float grate_bars = smoothstep(0.35, 0.55, abs(sin(wp.x * 26.0)) * abs(sin(wp.y * 26.0)));
	base_albedo = mix(base_albedo, base_albedo * mix(0.45, 0.92, grate_bars), in_corridor * 0.72);
	base_metal = mix(base_metal, 0.78, in_corridor * 0.65);

	//    b) Concrete/steel heavy panel bevel seams every 2.4m
	vec2 panel_cell = abs(fract(wp / 2.4 + 0.5) - 0.5) * 2.4;
	float seam_mask = 1.0 - smoothstep(0.018, 0.045, min(panel_cell.x, panel_cell.y));
	base_albedo *= mix(1.0, 0.48, seam_mask);

	//    c) 4 Armored Energy Conduit Channels linking the 4 anchor pillars (±4.4, ±3.0) to the central pit!
	vec2 ap = abs(wp);
	vec2 pillar_pt = vec2(4.4, 3.0);
	vec2 conduit_dir = normalize(pillar_pt);
	vec2 pit_port_pt = conduit_dir * (pit_radius + 0.25);
	float conduit_d = sd_segment(ap, pit_port_pt, pillar_pt);
	float conduit_trench = (1.0 - smoothstep(0.11, 0.16, conduit_d)) * edge_hazard;
	float conduit_core = (1.0 - smoothstep(0.016, 0.042, conduit_d)) * edge_hazard;
	base_albedo = mix(base_albedo, base_albedo * 0.42, conduit_trench * 0.85);
	base_metal = mix(base_metal, 0.85, conduit_trench * 0.7);
	base_rough = mix(base_rough, 0.24, conduit_trench * 0.6);

	// 4. Perimeter hazard stripe border near rooftop edge (central dashed helipad ring removed for cleaner combat readability)
	vec2 edge_dist = arena_half_world - abs(wp);
	float near_edge = 1.0 - smoothstep(0.48, 0.54, min(edge_dist.x, edge_dist.y));
	float inner_edge_cut = smoothstep(0.16, 0.22, min(edge_dist.x, edge_dist.y));
	float diag_stripe = step(0.0, sin((wp.x + wp.y) * 9.5));
	float hazard_band = near_edge * inner_edge_cut * edge_hazard;
	vec3 hazard_col = mix(vec3(0.06, 0.07, 0.09), vec3(0.88, 0.64, 0.10), diag_stripe);
	base_albedo = mix(base_albedo, hazard_col, hazard_band * 0.82);

	// 5. Procedural Rain Puddles & Organic Jittered Raindrop Ripples (SSR-free safe!)
	float puddle_n = fbm(wp * 0.28 + vec2(3.1, -1.7));
	float puddle_mask = smoothstep(0.48, 0.74, puddle_n) * (1.0 - in_corridor * 0.75) * (1.0 - conduit_trench * 0.8) * wetness;
	float ripple = rain_ripple_layer(wp, 1.35, 1.15, 0.36);
	if (compat_boost < 0.5) {
		ripple = max(ripple, rain_ripple_layer(wp + vec2(11.3, 4.7), 2.15, 1.55, 0.28) * 0.72);
	}

	base_albedo *= mix(1.0, 0.68, puddle_mask);
	base_rough = mix(base_rough, 0.08 + ripple * 0.18, puddle_mask);
	base_metal = mix(base_metal, 0.55, puddle_mask * 0.5);

	// Emissive channel accumulator
	vec3 emissive_acc = vec3(0.0);

	// Conduit energy flow: calm inward cyan pulse normally; reverses outward into crimson-violet on breach/madness
	float flow_dir = mix(1.0, -1.0, clamp(abyss_breach * 1.15, 0.0, 1.0));
	float flow_wave = 0.55 + 0.45 * sin(dist_center * 3.8 + time_sec * 4.2 * flow_dir);
	vec3 conduit_col = mix(vec3(0.0, 0.78, 0.96), vec3(0.92, 0.18, 0.46), clamp(abyss_breach * 0.85 + san_madness * 0.45, 0.0, 1.0));
	emissive_acc += conduit_col * conduit_core * (0.48 + flow_wave * 0.52 + san_cyber_overclock * 0.45);

	// Subtle glowing pit lip + neon reflections in puddles
	float pit_rim_glow = 1.0 - smoothstep(pit_radius - 0.05, pit_radius + 0.55, dist_center);
	vec3 pit_glow_col = mix(vec3(0.56, 0.16, 0.96), vec3(1.0, 0.14, 0.36), abyss_breach * 0.75);
	float pit_pulse = 0.78 + 0.22 * sin(time_sec * (3.2 + abyss_breach * 4.5));
	emissive_acc += pit_glow_col * pit_rim_glow * (1.05 + abyss_breach * 1.1 + compat_boost * 0.55) * pit_pulse;

	// Puddle fake skylight neon reflection sheen (active whenever SSR is disabled — Desktop Low/Med & Web!)
	vec3 neon_reflect = mix(vec3(0.0, 0.42, 0.64), vec3(0.68, 0.12, 0.44), smoothstep(-6.0, 6.0, wp.x));
	emissive_acc += neon_reflect * puddle_mask * (fake_reflection_strength + ripple * 0.09);

	// =========================================================================
	// 6. SAN-REACTIVE FLOOR MORPH HOOKS (High-SAN Cyber Grid <-> Low-SAN Abyss)
	// =========================================================================

	// 6A. High SAN (Hyperclock): Illuminated precision cyber tactical grid along panel seams!
	if (san_cyber_overclock > 0.01) {
		float scan_wave = 0.55 + 0.45 * sin(dist_center * 1.8 - time_sec * 4.2);
		emissive_acc += vec3(0.0, 0.92, 1.0) * seam_mask * san_cyber_overclock * scan_wave * 1.15;
		base_albedo = mix(base_albedo, base_albedo * vec3(0.86, 1.04, 1.16), san_cyber_overclock * 0.45);
	}

	// 6B. Low SAN (Abyssal Corruption): Subtle, atmospheric eldritch veins radiating from the pit
	// (intentionally restrained brightness so enemy red telegraphs & bullets always stay 100% readable!)
	float corrupt_strength = clamp(san_madness * 0.72 + abyss_breach * 0.38, 0.0, 1.0);
	if (corrupt_strength > 0.02) {
		float reach_r = mix(pit_radius + 0.8, 17.5, corrupt_strength);
		float radial_noise = fbm(wp * 0.36 - normalize(wp + vec2(0.0001)) * time_sec * 0.08);
		float corrupt_mask = 1.0 - smoothstep(reach_r - 3.2, reach_r, dist_center + (radial_noise - 0.5) * 3.8);
		corrupt_mask *= corrupt_strength;

		// Calm, dark-violet organic vein ridges (low frequency heartbeat, never strobes)
		float vein_n = abs(fbm(wp * 0.92 + vec2(time_sec * 0.04, -time_sec * 0.03)) - 0.5);
		float veins = 1.0 - smoothstep(0.012, 0.048, vein_n);
		float heartbeat = 0.72 + 0.28 * sin(time_sec * 2.6 - dist_center * 0.65);

		vec3 flesh_base = has_abyss_flesh_tex
			? texture(abyss_flesh_albedo, wp * 0.28).rgb
			: vec3(0.11, 0.05, 0.14);
		float flesh_mix = has_abyss_flesh_tex ? 0.78 : 0.52;
		base_albedo = mix(base_albedo, flesh_base * 1.18, corrupt_mask * flesh_mix);
		base_rough = mix(base_rough, 0.24, corrupt_mask * 0.52);

		vec3 vein_col = mix(vec3(0.46, 0.12, 0.78), vec3(0.68, 0.10, 0.36), san_madness * 0.65);
		float vein_boost = has_abyss_flesh_tex ? 0.44 : 0.82;
		emissive_acc += vein_col * veins * corrupt_mask * heartbeat * vein_boost;
		if (has_abyss_flesh_tex) {
			float flesh_capillary = smoothstep(0.16, 0.34, flesh_base.r - flesh_base.g * 0.45);
			emissive_acc += vec3(0.56, 0.10, 0.38) * flesh_capillary * corrupt_mask * heartbeat * 0.58;
		}
		emissive_acc += vec3(0.32, 0.08, 0.52) * seam_mask * corrupt_mask * 0.38;
	}

	// Edge vignette darkening toward parapet border
	float border_ao = smoothstep(0.0, 0.85, min(edge_dist.x, edge_dist.y));
	base_albedo *= mix(0.68, 1.0, border_ao);

	ALBEDO = base_albedo * (1.0 + compat_boost * 0.28);
	NORMAL_MAP = base_norm;
	NORMAL_MAP_DEPTH = mix(0.55, 0.12, puddle_mask);
	ROUGHNESS = clamp(base_rough, 0.06, 0.95);
	METALLIC = base_metal;
	SPECULAR = 0.68 + compat_boost * 0.28;
	EMISSION = emissive_acc;
}
