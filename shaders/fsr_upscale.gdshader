shader_type canvas_item;
render_mode unshaded, blend_disabled;
// FSR 1, first half (EASU): enlarges the small 3D picture, following edges instead of blurring across them.
// Written for the light renderer after AMD FidelityFX Super Resolution 1.0 (MIT licence, (c) Advanced Micro Devices, Inc.).
uniform sampler2D small : filter_nearest, repeat_disable;

void look(inout vec2 dir, inout float len, float w, float a, float b, float c, float d, float e) {
	float x = d - b;
	float y = e - a;
	dir += vec2(x, y) * w;
	float lx = clamp(abs(x) / max(max(abs(d - c), abs(c - b)), 1e-5), 0.0, 1.0);
	float ly = clamp(abs(y) / max(max(abs(e - c), abs(c - a)), 1e-5), 0.0, 1.0);
	len += (lx * lx + ly * ly) * w;
}

void tap(inout vec3 sum, inout float all, vec2 off, vec2 dir, vec2 len, float lob, float clp, vec3 c) {
	vec2 v = vec2(dot(off, dir), dot(off, vec2(-dir.y, dir.x))) * len;
	float d2 = min(dot(v, v), clp);
	float wb = 0.4 * d2 - 1.0;
	float wa = lob * d2 - 1.0;
	float w = (1.5625 * wb * wb - 0.5625) * wa * wa;
	sum += c * w;
	all += w;
}

float luma(vec3 c) { return c.g + 0.5 * (c.r + c.b); }

void fragment() {
	ivec2 top = textureSize(small, 0) - 1;
	vec2 pp = UV * vec2(top + 1) - 0.5;
	ivec2 at = ivec2(floor(pp));
	pp = fract(pp);
	vec3 b = texelFetch(small, clamp(at + ivec2(0, -1), ivec2(0), top), 0).rgb;
	vec3 c = texelFetch(small, clamp(at + ivec2(1, -1), ivec2(0), top), 0).rgb;
	vec3 e = texelFetch(small, clamp(at + ivec2(-1, 0), ivec2(0), top), 0).rgb;
	vec3 f = texelFetch(small, clamp(at, ivec2(0), top), 0).rgb;
	vec3 g = texelFetch(small, clamp(at + ivec2(1, 0), ivec2(0), top), 0).rgb;
	vec3 h = texelFetch(small, clamp(at + ivec2(2, 0), ivec2(0), top), 0).rgb;
	vec3 i = texelFetch(small, clamp(at + ivec2(-1, 1), ivec2(0), top), 0).rgb;
	vec3 j = texelFetch(small, clamp(at + ivec2(0, 1), ivec2(0), top), 0).rgb;
	vec3 k = texelFetch(small, clamp(at + ivec2(1, 1), ivec2(0), top), 0).rgb;
	vec3 l = texelFetch(small, clamp(at + ivec2(2, 1), ivec2(0), top), 0).rgb;
	vec3 n = texelFetch(small, clamp(at + ivec2(0, 2), ivec2(0), top), 0).rgb;
	vec3 o = texelFetch(small, clamp(at + ivec2(1, 2), ivec2(0), top), 0).rgb;
	float lb = luma(b); float lc = luma(c); float le = luma(e); float lf = luma(f);
	float lg = luma(g); float lh = luma(h); float li = luma(i); float lj = luma(j);
	float lk = luma(k); float ll = luma(l); float ln = luma(n); float lo = luma(o);
	// which way the edge here runs, and how clear it is
	vec2 dir = vec2(0.0);
	float len = 0.0;
	look(dir, len, (1.0 - pp.x) * (1.0 - pp.y), lb, le, lf, lg, lj);
	look(dir, len, pp.x * (1.0 - pp.y), lc, lf, lg, lh, lk);
	look(dir, len, (1.0 - pp.x) * pp.y, lf, li, lj, lk, ln);
	look(dir, len, pp.x * pp.y, lg, lj, lk, ll, lo);
	float d2 = dot(dir, dir);
	dir = d2 < 1.0 / 32768.0 ? vec2(1.0, 0.0) : dir * inversesqrt(d2);
	len = len * 0.5;
	len *= len;
	float stretch = 1.0 / max(abs(dir.x), abs(dir.y));
	vec2 len2 = vec2(1.0 + (stretch - 1.0) * len, 1.0 - 0.5 * len);
	float lob = 0.5 - 0.29 * len;
	float clp = 1.0 / lob;
	vec3 sum = vec3(0.0);
	float all = 0.0;
	tap(sum, all, vec2(0.0, -1.0) - pp, dir, len2, lob, clp, b);
	tap(sum, all, vec2(1.0, -1.0) - pp, dir, len2, lob, clp, c);
	tap(sum, all, vec2(-1.0, 1.0) - pp, dir, len2, lob, clp, i);
	tap(sum, all, vec2(0.0, 1.0) - pp, dir, len2, lob, clp, j);
	tap(sum, all, -pp, dir, len2, lob, clp, f);
	tap(sum, all, vec2(-1.0, 0.0) - pp, dir, len2, lob, clp, e);
	tap(sum, all, vec2(1.0, 1.0) - pp, dir, len2, lob, clp, k);
	tap(sum, all, vec2(2.0, 1.0) - pp, dir, len2, lob, clp, l);
	tap(sum, all, vec2(2.0, 0.0) - pp, dir, len2, lob, clp, h);
	tap(sum, all, vec2(1.0, 0.0) - pp, dir, len2, lob, clp, g);
	tap(sum, all, vec2(1.0, 2.0) - pp, dir, len2, lob, clp, o);
	tap(sum, all, vec2(0.0, 2.0) - pp, dir, len2, lob, clp, n);
	COLOR = vec4(clamp(sum / all, min(min(f, g), min(j, k)), max(max(f, g), max(j, k))), 1.0);
}