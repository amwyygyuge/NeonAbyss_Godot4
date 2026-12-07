shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform vec4 shield_color : source_color = vec4(0.0, 0.94, 1.0, 1.0);
uniform vec4 rim_color : source_color = vec4(0.75, 0.98, 1.0, 1.0);
uniform float parry_flash : hint_range(0.0, 1.0) = 0.0;
uniform float hit_ripple : hint_range(0.0, 1.0) = 0.0;
uniform float deploy_t : hint_range(0.0, 1.0) = 1.0;
uniform float time_sec = 0.0;

// Clean procedural hexagonal grid distance
float hex_dist(vec2 p) {
	p = abs(p);
	float c = dot(p, normalize(vec2(1.0, 1.73205)));
	return max(c, p.x);
}

float hex_edge(vec2 uv, float scale) {
	vec2 p = uv * scale;
	vec2 r = vec2(1.0, 1.73205);
	vec2 h = r * 0.5;
	vec2 a = mod(p, r) - h;
	vec2 b = mod(p - h, r) - h;
	vec2 gv = length(a) < length(b) ? a : b;
	float d = hex_dist(gv);
	return smoothstep(0.41, 0.495, d);
}

void fragment() {
	vec2 uv = UV;
	// Deploy reveal from center outward
	float horiz_dist = abs(uv.x - 0.5) * 2.0;
	if (horiz_dist > deploy_t) {
		discard;
	}

	// Curved energy panel shape with chamfered sci-fi corners
	float v_dist = abs(uv.y - 0.5) * 2.0;
	float corner_cut = horiz_dist + v_dist;
	if (corner_cut > 1.72) {
		discard;
	}

	// Crisp outer neon frame + top/bottom tactical brackets
	float border_x = smoothstep(0.84, 0.99, horiz_dist);
	float border_y = smoothstep(0.82, 0.99, v_dist);
	float corner_rim = smoothstep(1.56, 1.71, corner_cut);
	float frame = max(max(border_x, border_y), corner_rim);

	// Hex honeycomb matrix + downward cyber scanwave
	float hex = hex_edge(vec2(uv.x * 1.45, uv.y), 7.5);
	float scan = smoothstep(0.86, 1.0, sin((uv.y * 5.0 - time_sec * 4.5) * 3.14159));

	// Impact shock ripple radiating from shield center
	float rad = length((uv - vec2(0.5, 0.5)) * vec2(1.4, 1.0));
	float ripple_ring = exp(-pow((rad - (1.0 - hit_ripple) * 0.78) * 14.0, 2.0)) * hit_ripple;

	// Center stays translucent so character silhouette remains crisp!
	float base_fill = 0.09 + hex * 0.34 + scan * 0.22 + frame * 0.95 + ripple_ring * 1.45;
	float parry_boost = parry_flash * (0.55 + frame * 1.2 + hex * 0.5);

	vec3 base_c = mix(shield_color.rgb, vec3(1.0, 0.86, 0.32), parry_flash);
	vec3 col = mix(base_c, rim_color.rgb, clamp(frame + ripple_ring + parry_flash * 0.5, 0.0, 1.0));

	ALBEDO = col * (1.55 + parry_flash * 1.65 + hit_ripple * 1.4);
	ALPHA = clamp((base_fill + parry_boost) * smoothstep(1.0, 0.92, horiz_dist / max(deploy_t, 0.01)), 0.0, 0.96);
}
