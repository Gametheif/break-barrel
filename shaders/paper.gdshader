shader_type canvas_item;
// A sheet of cheap old paper (sheet.gd): torn edges, brown with age, folds, a water stain. All in pixels.
uniform vec2 size = vec2(400.0, 600.0);
uniform float unit = 1.0;      // screen pixels per design pixel
uniform float seed = 1.0;
uniform float folds = 1.0;     // 0: a scrap that was never folded
uniform float shadow = 0.0;    // 1: only the shape, dark and soft
float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1137));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float crease(float d) { return exp(-d * d * 0.35) - exp(-(d - 2.2) * (d - 2.2) * 0.25); }

void fragment() {
	vec2 s = size / unit;
	vec2 p = UV * s;
	vec2 q = p + seed * 57.0;
	vec2 e = min(p, s - p);
	float d = min(e.x, e.y);
	float tear = noise(q * 0.045) * 4.5 + noise(q * 0.21) * 2.2 + noise(q * 0.8) * 1.0;
	float corner = max(0.0, 15.0 * noise(vec2(seed * 3.0, floor(p.x / s.x + 0.5) + 2.0 * floor(p.y / s.y + 0.5))) - (e.x + e.y));
	float cut = d - tear - corner * 1.5;
	if (shadow > 0.5) {
		COLOR = vec4(0.03, 0.015, 0.01, 0.5 * smoothstep(0.0, 7.0, cut));
	} else {
		float blot = noise(q * 0.012) * 0.6 + noise(q * 0.05) * 0.28 + noise(q * 0.22) * 0.12;
		vec3 c = mix(vec3(0.66, 0.54, 0.37), vec3(0.83, 0.74, 0.56), smoothstep(0.2, 0.75, blot));
		c *= 0.95 + 0.08 * noise(q * vec2(0.9, 0.16)) + 0.05 * (hash(floor(q * 1.4)) - 0.5);      // fibres and grit
		c = mix(c, vec3(0.42, 0.28, 0.15), 0.62 * exp(-max(cut, 0.0) / 11.0));                        // browned edge
		vec2 at = s * vec2(0.15 + 0.7 * hash(vec2(seed, 4.0)), 0.3 + 0.6 * hash(vec2(7.0, seed)));
		float r = length((p - at) * vec2(1.0, 1.25)) + 14.0 * noise(q * 0.03) - 74.0;
		c *= 1.0 - folds * (0.13 * exp(-r * r * 0.12) + 0.05 * step(r, 0.0));                         // where something wet stood
		c += folds * 0.11 * (crease(p.x - s.x * 0.5 + noise(q * 0.06) * 2.0) + crease(p.y - s.y * 0.34 + noise(q * 0.05) * 2.0) + crease(p.y - s.y * 0.67 + noise(q * 0.055) * 2.0));
		COLOR = vec4(c, smoothstep(0.0, 1.0, cut));
	}
}