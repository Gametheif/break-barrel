shader_type canvas_item;
// Printer's ink on rough paper: thin in patches, missing in specks. Works on text, textures and lines alike.
uniform float wear = 0.72;
uniform float unit = 1.0;
varying vec2 at;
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

void vertex() { at = VERTEX; }

void fragment() {
	vec2 p = at / unit;
	float patchy = noise(p * 0.05 + 9.0);
	float grain = noise(p * 0.75) * 0.65 + noise(p * 1.7) * 0.35;
	float gone = smoothstep(0.66, 0.84, grain + (patchy - 0.55) * 0.35);
	COLOR.a *= 1.0 - wear * (gone * 0.7 + 0.12 * patchy);
}