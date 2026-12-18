shader_type canvas_item;
// The blood in the health bar (health_bar.gd): a thick, wet liquid whose front edge runs out in rounded tongues and
// loose drops. Everything is in pixels; the liquid is a distance field (inside < 0), so blobs melt into each other.
uniform vec2 size = vec2(240.0, 20.0);
uniform float fill = 1.0;   // 0..1
uniform float clock = 0.0;

float blob(vec2 p, vec2 c, float r) { return length(p - c) - r; }

// smooth union: two blobs near each other join with a neck, as liquid does
float melt(float a, float b, float k) {
	float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
	return mix(b, a, h) - k * h * (1.0 - h);
}

float tongue(vec2 p, float y, float reach, float r) {   // a run of blood reaching `reach` px past the edge, fat at its tip
	float x = clamp(p.x, -8.0, reach);
	return length(p - vec2(x, y)) - r * mix(0.7, 1.0, smoothstep(0.0, reach, x));
}

float blood(vec2 p, float edge) {
	vec2 q = vec2(p.x - edge, p.y / size.y * 20.0);
	float w = sin(clock * 0.9) * 0.8;
	float d = q.x + 1.6 * sin(q.y * 0.55 + clock * 0.5) + 0.9 * sin(q.y * 1.3 - clock * 0.35);
	d = melt(d, tongue(q, 3.4, 7.0 + w, 2.5), 3.5);
	d = melt(d, tongue(q, 9.6, 14.5 - w, 3.3), 4.0);
	d = melt(d, tongue(q, 16.4, 4.5 + w * 0.6, 2.6), 3.5);
	// drops that have come loose
	d = min(d, blob(q, vec2(22.5 - w * 0.5, 10.4), 2.0));
	d = min(d, blob(q, vec2(15.5, 3.6), 1.3));
	d = min(d, blob(q, vec2(13.0, 16.4), 1.7));
	d = min(d, blob(q, vec2(27.5, 7.0), 1.0));
	return d;
}

void fragment() {
	vec2 p = UV * size;
	// full: past the right end; empty: all of it, drops too, past the left end
	float edge = fill * size.x - 28.0 * (1.0 - smoothstep(0.0, 0.04, fill)) + 8.0 * smoothstep(0.9, 1.0, fill);
	float d = blood(p, edge);
	float aa = max(fwidth(d), 0.001);
	float inside = 1.0 - smoothstep(-aa * 0.5, aa * 0.5, d);

	// the trough behind it: dark old wood, stained where blood has been
	float grain = 0.5 + 0.5 * sin(p.y * 2.1 + sin(p.x * 0.05) * 1.5);
	vec3 col = mix(vec3(0.075, 0.04, 0.025), vec3(0.11, 0.06, 0.035), grain);
	col = mix(col, vec3(0.16, 0.012, 0.01), 0.45 * (1.0 - smoothstep(0.0, 34.0, d)));
	col *= 1.0 - 0.45 * (1.0 - smoothstep(0.0, 2.5, d));   // the liquid's own shadow on the wood

	// the liquid: rounded towards its edge (darker rim), a wet shine along the top and on each tongue
	float depth = clamp(-d / 5.0, 0.0, 1.0);
	float v = p.y / size.y;
	vec3 red = mix(vec3(0.30, 0.0, 0.005), vec3(0.66, 0.015, 0.015), depth);
	red *= mix(1.12, 0.62, v);
	red += 0.05 * sin(p.x * 0.07 + clock * 0.4 + sin(p.y * 0.4)) * depth;   // slow swirls
	vec2 e = vec2(0.6, 0.0);
	vec2 n = vec2(blood(p + e.xy, edge) - blood(p - e.xy, edge), blood(p + e.yx, edge) - blood(p - e.yx, edge));
	float lit = max(dot(normalize(n + vec2(0.0001)), normalize(vec2(0.45, -0.9))), 0.0);
	red += vec3(1.0, 0.55, 0.5) * pow(lit, 5.0) * 0.55 * (1.0 - smoothstep(0.5, 2.6, -d));
	red += vec3(1.0, 0.6, 0.55) * 0.22 * (1.0 - smoothstep(0.0, 1.2, abs(p.y - size.y * 0.2))) * smoothstep(2.0, 7.0, -d);
	col = mix(col, red, inside);

	// the wood's edge throws a shadow into the trough
	col *= mix(0.45, 1.0, smoothstep(0.0, 3.5, p.y)) * mix(0.55, 1.0, smoothstep(0.0, 3.0, min(p.x, size.x - p.x)));
	COLOR = vec4(col, 1.0);
}
