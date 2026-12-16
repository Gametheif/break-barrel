// The waterfall set piece (scripts/feat_waterfall.gd): one shader, one material per part.
// part 0 falling sheet (UV.x across 0..1, UV.y metres down; COLOR.r layer 0 back / 1 front, COLOR.g 0..1 down)
// part 1 pool surface (UV = world xz; COLOR.a edge alpha)
// part 2 flowing strip: the stream and the water running over the lip (UV.x across, UV.y metres along)
// part 3 wet sand round the water (COLOR.a how wet)
// part 4 foam where the fall lands (UV 0..1 over the quad)
// part 5 billboards: mist puffs and spray drops, moved here (VERTEX start, UV2 corner, NORMAL velocity,
//        COLOR r phase, g size, b kind 0 mist / 1 spray)
// Patterns are posterised into a few flat bands, to sit with the chunky flat-shaded boxes.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform int part = 0;
uniform vec3 impact = vec3(0.0);   // where the fall hits the pool (world)

varying vec3 wpos;
varying float vt;      // part 5: 0..1 through the puff's life

const vec3 C_DEEP = vec3(0.01, 0.1, 0.12);
const vec3 C_SHALLOW = vec3(0.03, 0.3, 0.31);
const vec3 C_LIGHT = vec3(0.26, 0.5, 0.52);
const vec3 C_FOAM = vec3(0.86, 0.92, 0.92);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) { return noise(p) * 0.6 + noise(p * 2.3 + 7.1) * 0.3 + noise(p * 5.1 + 3.3) * 0.1; }
// flat bands: a value snapped to n steps
float steps(float x, float n) { return floor(x * n + 0.5) / n; }

void vertex() {
	if (part == 5) {
		float kind = COLOR.b;
		float life = kind > 0.5 ? 0.75 : 3.2;
		float t = fract(TIME / life + COLOR.r);
		float tt = t * life;
		vec3 c = VERTEX;
		float size = COLOR.g;
		if (kind > 0.5) {
			c += NORMAL * tt + vec3(0.0, -4.9, 0.0) * tt * tt;
			c.y = max(c.y, 0.06);
		} else {
			c += vec3(0.0, 1.4 * t, 0.0) + NORMAL * tt;
			size *= 0.55 + t * 1.3;
		}
		vt = t;
		vec3 right = INV_VIEW_MATRIX[0].xyz;
		vec3 up = INV_VIEW_MATRIX[1].xyz;
		VERTEX = c + (right * UV2.x + up * UV2.y) * size;
		NORMAL = INV_VIEW_MATRIX[2].xyz;
	}
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 col = C_SHALLOW;
	float a = 1.0;
	float rough = 0.12;
	float em = 0.25;
	float spec = 0.5;
	if (part == 0) {
		float front = COLOR.r;
		float down = COLOR.g;
		float v = UV.y - TIME * (3.2 + front * 0.9);
		float k = fbm(vec2(UV.x * 7.0 + front * 3.0, v * 0.45)) * 0.7 + noise(vec2(UV.x * 21.0, v * 1.3 - TIME)) * 0.3;
		k += down * 0.25;   // more air in it lower down
		float edge = min(UV.x, 1.0 - UV.x);
		float rag = smoothstep(0.0, 0.06 + 0.12 * noise(vec2(v * 0.8, UV.x * 3.0)), edge);
		if (front < 0.5) {
			col = mix(C_DEEP, C_LIGHT, steps(clamp(k * 1.3 - 0.3, 0.0, 1.0), 3.0));
			a = 0.78 * rag;
		} else {
			float f = steps(smoothstep(0.6, 0.86, k), 2.0);
			col = mix(C_LIGHT, C_FOAM, f);
			a = (0.04 + 0.8 * f) * rag;
		}
		a *= smoothstep(0.0, 0.12, UV.y + 0.03);
		em = 0.15;
	} else if (part == 1 || part == 2) {
		vec2 q = part == 1 ? UV : vec2(UV.x * 1.5, UV.y - TIME * 1.4);
		float r = part == 1 ? length(wpos.xz - impact.xz) : 9.0;
		vec2 flow = part == 1 ? normalize(wpos.xz - impact.xz + 0.001) * TIME * 0.45 : vec2(0.0);
		float n = fbm(q * 1.6 - flow + vec2(TIME * 0.05, 0.0));
		float n2 = noise(q * 4.0 + flow * 1.7 - TIME * 0.3);
		// ripples tilt the normal a little (sun glints)
		vec2 g = vec2(noise(q * 3.0 + vec2(0.13, 0.0) + TIME * 0.4) - noise(q * 3.0 + TIME * 0.4), noise(q * 3.0 + vec2(0.0, 0.13) + TIME * 0.4) - noise(q * 3.0 + TIME * 0.4));
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-g.x * 2.5, 1.0, -g.y * 2.5)), 0.0)).xyz);
		col = mix(C_DEEP, C_SHALLOW, steps(clamp(n * 1.2 - 0.1, 0.0, 1.0), 3.0));
		float foam = 0.0;
		if (part == 1) {
			foam = smoothstep(1.15, 0.45, r) * step(0.7 - 0.3 * smoothstep(0.9, 0.3, r), n2);   // churned up round the fall
		} else {
			foam = step(0.78, n2) * 0.8;
		}
		foam = max(foam, step(0.66, n2) * (1.0 - smoothstep(0.1, 0.35, COLOR.a)) * 0.8);   // lapping at the edge
		col = mix(col, C_FOAM, foam);
		a = (0.86 + 0.12 * foam) * COLOR.a;
		spec = 0.25;
		rough = mix(0.3, 0.7, foam);
		em = 0.06 + 0.25 * foam;
	} else if (part == 3) {
		col = vec3(0.16, 0.085, 0.04);
		a = 0.6 * COLOR.a * (0.85 + 0.15 * noise(UV * 3.0));
		rough = 0.45;
		em = 0.0;
	} else if (part == 4) {
		vec2 c = UV - 0.5;
		float r = length(c) * 2.0;
		vec2 dir = normalize(c + 0.0001);
		float n = fbm(dir * 2.5 + vec2(r * 3.0 - TIME * 1.6, 0.0)) + noise(dir * 7.0 + vec2(0.0, r * 8.0 - TIME * 2.5)) * 0.35;
		float f = step(0.45 + r * 0.45, n);
		col = mix(C_LIGHT, C_FOAM, f);
		a = (f * 0.9 + 0.1 * (1.0 - r)) * (1.0 - smoothstep(0.55, 1.0, r));
		rough = 0.7;
		em = 0.2;
	} else {
		float r = length(UV2) * 2.0;
		if (COLOR.b > 0.5) {
			a = step(r, 0.9) * (1.0 - smoothstep(0.7, 1.0, vt));
			col = C_FOAM;
			em = 0.3;
		} else {
			a = (1.0 - smoothstep(0.3, 1.0, r)) * smoothstep(0.0, 0.15, vt) * (1.0 - smoothstep(0.45, 1.0, vt)) * 0.13;
			col = vec3(0.9, 0.93, 0.95);
			em = 0.3;
		}
		rough = 1.0;
	}
	ALBEDO = col;
	EMISSION = col * em;
	ALPHA = clamp(a, 0.0, 1.0);
	ROUGHNESS = rough;
	SPECULAR = spec;
}
