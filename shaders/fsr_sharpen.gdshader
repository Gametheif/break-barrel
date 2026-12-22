shader_type canvas_item;
render_mode unshaded, blend_disabled;
// FSR 1, second half (RCAS): sharpens the enlarged picture as far as it can without making halos.
// After AMD FidelityFX Super Resolution 1.0 (MIT licence, (c) Advanced Micro Devices, Inc.).
uniform sampler2D screen : hint_screen_texture, filter_nearest, repeat_disable;
uniform float sharp = 0.87;   // 0..1

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec3 b = textureLod(screen, SCREEN_UV - vec2(0.0, px.y), 0.0).rgb;
	vec3 d = textureLod(screen, SCREEN_UV - vec2(px.x, 0.0), 0.0).rgb;
	vec3 e = textureLod(screen, SCREEN_UV, 0.0).rgb;
	vec3 f = textureLod(screen, SCREEN_UV + vec2(px.x, 0.0), 0.0).rgb;
	vec3 h = textureLod(screen, SCREEN_UV + vec2(0.0, px.y), 0.0).rgb;
	vec3 lo = min(min(b, d), min(f, h));
	vec3 hi = max(max(b, d), max(f, h));
	vec3 low = min(lo, e) / max(4.0 * hi, vec3(1e-4));
	vec3 high = (1.0 - max(hi, e)) / min(4.0 * lo - 4.0, vec3(-1e-4));
	vec3 r = max(-low, high);
	float lobe = clamp(max(r.r, max(r.g, r.b)), -0.1875, 0.0) * sharp;
	COLOR = vec4((lobe * (b + d + f + h) + e) / (4.0 * lobe + 1.0), 1.0);
}