// Shared material for every box mesh built by Boxes.gd.
// Colours come from vertex COLOR (written in sRGB). The material id is packed into UV.x (mat * 10 + u):
// 0 plain, 1 wood siding, 2 adobe, 3 sand, 4 crate, 5 gun wood, 6 planks/barrels,
// 7 cactus, 8 roof shingles, 9 metal, 10 canyon rock; 11/12 = siding/adobe without painted doors and windows;
// 13 colour case-hardened steel, 14 checkered gun wood.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform float pat = 1.0;          // pattern scale (14 for the small first-person guns)
uniform bool details = false;     // doors and lit windows on buildings (level mesh only)
uniform bool viewmodel = false;   // first-person gun: depth squashed toward the camera so it never clips into walls
instance uniform vec4 tint = vec4(0.0);   // hit flash
instance uniform float glow = 0.0;        // self-illumination

varying vec3 vloc;
varying vec3 vnrm;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
// The same without sin(): its rounding differs from one square of the pattern to the next, which showed as faint
// straight steps up close. (Rock, sand, stone and plants.)
float hash2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float even(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x), mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x), f.y);
}
float band(float f, float w) { return smoothstep(0.0, w, f) * smoothstep(1.0, 1.0 - w, f); }
vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }
// how far a pattern of `freq` lines per unit has faded to its average at this pixel size (0 sharp, 1 gone)
float fz(float px, float freq) { return clamp(px * freq * 2.0 - 0.5, 0.0, 1.0); }
// band() with edges at least a pixel wide, so thin grooves do not flicker
float aaband(float f, float w, float fw) { float k = max(w, fw); return smoothstep(0.0, k, f) * smoothstep(1.0, 1.0 - k, f); }

void vertex() {
	vloc = VERTEX;
	vnrm = NORMAL;
	// Once a shader writes POSITION it must write it for every draw.
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (viewmodel) {
		POSITION.z = mix(POSITION.z, POSITION.w, 0.85);
	}
}

void fragment() {
	float mat = floor(UV.x / 10.0 + 0.001);
	vec2 uv = vec2(UV.x - mat * 10.0, UV.y);
	bool plainwall = mat > 10.5 && mat < 12.5;
	if (plainwall) mat -= 10.0;
	vec3 n = normalize(vnrm);
	vec3 p = vloc * pat;
	bool side = abs(n.y) < 0.5;
	float hc = abs(n.x) > abs(n.z) ? p.z : p.x;
	vec3 base = lin(COLOR.rgb);
	vec3 em = vec3(0.0);
	float rough = 0.85;
	float metal = 0.0;
	// Anti-aliasing for the procedural patterns: px is how much surface one pixel covers. A pattern
	// with `freq` lines per unit fades to its average (fz()) once a line gets close to a pixel wide,
	// instead of breaking up into flickering moire as you move. Derivatives are taken here, before
	// any branching, so they are valid for every material.
	float px = max(length(fwidth(p)), 1e-5);
	float fuv = max(length(fwidth(uv)), 1e-5);
	if (mat < 0.5) {
		// plain
	} else if (mat < 1.5) {          // horizontal wood siding
		if (side) {
			float row = floor(p.y * 4.0);
			float fy = fract(p.y * 4.0);
			float far = fz(px, 4.0);
			float h = hash(vec2(row, floor(hc * 0.6 + row * 0.37)));
			float grain = noise(vec2(hc * 2.0, p.y * 36.0 + row * 7.0));
			base *= mix(0.78 + 0.22 * h, 0.89, far) * mix(0.85 + 0.15 * grain, 0.925, fz(px, 36.0))
				* mix(mix(0.45, 1.0, aaband(fy, 0.08, px * 4.0)), 0.93, far);
			base *= 1.0 - 0.35 * step(0.985, fract(hc * 0.6 + row * 0.37)) * (1.0 - fz(px, 20.0));
		}
	} else if (mat < 2.5) {          // adobe plaster
		base *= 0.86 + 0.1 * noise(p.xz * 2.0 + p.y * 2.0) + 0.08 * mix(noise(vec2(hc, p.y) * 9.0), 0.5, fz(px, 9.0));
	} else if (mat < 3.5) {          // sand ripples
		// wind ripples in patches, large pale and reddish patches, fine grain
		float patch = even(p.xz * 0.23);
		float r = sin(p.x * 11.0 + p.z * 4.0 + even(p.xz * 0.9) * 7.0) * 0.5 + 0.5;
		r = mix(0.5, mix(r, 0.5, fz(px, 2.2)), smoothstep(0.35, 0.75, patch));
		base *= mix(vec3(0.9, 0.84, 0.8), vec3(1.03, 1.02, 0.98), smoothstep(0.15, 0.85, even(p.xz * 0.4 + 17.0)));
		base *= 0.9 + 0.09 * r + 0.08 * mix(even(p.xz * 21.0), 0.5, fz(px, 21.0));
	} else if (mat < 4.5) {          // crate planks + frame
		vec2 f = fract(uv);
		float e = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
		float pl = fract((side ? p.y : p.x) * 4.0);
		base *= mix(0.85 + 0.15 * noise(vec2(hc * 2.0 + p.y, p.y * 30.0)), 0.925, fz(px, 30.0))
			* mix(mix(0.6, 1.0, aaband(pl, 0.06, px * 4.0)), 0.95, fz(px, 4.0));
		// frame and diagonal brace lines, edges smoothed over a pixel (hard steps crawled as you moved)
		float lw = fuv * 0.75;
		float lines = max(1.0 - smoothstep(0.11 - lw, 0.11 + lw, e), 1.0 - smoothstep(0.05 - lw * 2.0, 0.05 + lw * 2.0, abs(f.x - f.y)));
		base *= mix(1.0 + 0.15 * lines, 1.05, clamp(fuv * 8.0 - 0.5, 0.0, 1.0));
		base *= mix(0.5, 1.0, smoothstep(0.0, max(0.02, fuv * 1.5), e));
	} else if (mat < 5.5) {          // gun-stock wood grain
		float g = sin(p.z * 3.0 + noise(p.xy * 4.0) * 4.0 + p.y * 9.0) * 0.5 + 0.5;
		base *= 0.76 + 0.3 * mix(g, 0.5, fz(px, 9.0));
		rough = 0.5;
	} else if (mat < 6.5) {          // vertical planks (fences, barrels, tower, trim)
		float c = floor(hc * 5.0);
		float fx = fract(hc * 5.0);
		float far = fz(px, 5.0);
		base *= mix(0.74 + 0.26 * hash(vec2(c, 3.1)), 0.87, far) * mix(0.86 + 0.14 * noise(vec2(hc * 20.0, p.y * 2.5)), 0.93, fz(px, 20.0));
		if (side) base *= mix(mix(0.4, 1.0, aaband(fx, 0.09, px * 5.0)), 0.9, far);
	} else if (mat < 7.5) {          // cactus: waxy skin (the ribs are in the mesh, rocks.gd)
		base *= 0.88 + 0.16 * even(vec2(hc * 5.0, p.y * 3.0));
		rough = 0.7;
	} else if (mat < 8.5) {          // roof shingles
		float row = floor(p.x * 3.0);
		float fzr = fract(p.x * 3.0);
		float far = fz(px, 3.0);
		base *= mix(0.75 + 0.25 * hash(vec2(row, floor(p.z * 2.0 + row * 0.5))), 0.875, far)
			* mix(mix(0.55, 1.0, smoothstep(0.0, max(0.2, px * 3.0), fzr)), 0.9, far);
	} else if (mat < 9.5) {          // brushed metal
		base *= 0.86 + 0.14 * mix(noise(vec2(p.z * 30.0, p.y * 3.0 + p.x * 3.0)), 0.5, fz(px, 30.0));
		rough = 0.4;
		metal = 0.35;
	} else if (mat > 21.5) {         // 22 plant: soft streaks upward
		base *= 0.82 + 0.3 * mix(even(vec2(hc * 14.0, p.y * 3.0)), 0.5, fz(px, 14.0));
	} else if (mat > 20.5) {         // 21 loose stone: mottled, darker underneath
		base *= 0.74 + 0.2 * even(p.xz * 2.3 + p.y * 1.7) + 0.16 * mix(even(vec2(hc * 9.0, p.y * 9.0)), 0.5, fz(px, 9.0));
		base *= 0.88 + 0.12 * clamp(n.y + 0.4, 0.0, 1.0);
	} else if (mat > 19.5) {         // 20 plaster: soft stains
		base *= 0.88 + 0.12 * noise(vec2(hc, p.y) * 1.7) + 0.06 * mix(noise(vec2(hc, p.y) * 11.0), 0.5, fz(px, 11.0));
	} else if (mat > 18.5) {         // 19 weathered timber
		float g19 = noise(vec2((side ? hc : p.x) * 26.0, p.y * 1.6 + p.z * 0.4));
		base *= 0.72 + 0.34 * mix(g19, 0.5, fz(px, 26.0)) + 0.08 * noise(vec2(hc * 3.0, p.y * 2.0));
	} else if (mat > 17.5) {         // 18 polished brass
		base *= 0.9 + 0.12 * mix(noise(vec2(p.z * 24.0, p.y * 6.0)), 0.5, fz(px, 24.0));
		rough = 0.28;
		metal = 0.55;
	} else if (mat > 16.5) {         // 17 skin
		base *= 0.95 + 0.07 * mix(noise(vec2(hc, p.y) * 16.0), 0.5, fz(px, 16.0));
		rough = 0.7;
	} else if (mat > 15.5) {         // 16 leather: creased and a little shiny
		base *= 0.8 + 0.26 * mix(noise(vec2(hc * 22.0, p.y * 22.0)), 0.5, fz(px, 22.0));
		rough = 0.55;
	} else if (mat > 14.5) {         // 15 woven cloth with soft folds
		base *= 0.88 + 0.14 * noise(vec2(hc * 5.0, p.y * 4.0)) + 0.06 * mix(noise(vec2(hc, p.y) * 60.0), 0.5, fz(px, 60.0));
		rough = 0.95;
	} else if (mat > 13.5) {         // checkering cut into the grip: small diamonds
		float q = abs(n.x) > abs(n.y) ? p.y : p.x;
		float fc = fz(px, 17.0);
		float d1 = aaband(fract((p.z + q * 0.7) * 17.0), 0.35, px * 17.0);
		float d2 = aaband(fract((p.z - q * 0.7) * 17.0), 0.35, px * 17.0);
		base *= mix(0.42 + 0.68 * d1 * d2, 0.75, fc);
		rough = 0.75;
	} else if (mat > 12.5) {         // colour case-hardened steel: smoky blue, straw and brown clouds
		float a = noise(vec2(p.z * 3.0 + p.y * 2.0, p.y * 4.0 - p.x * 3.0) + 3.0);
		float b = noise(vec2(p.z * 6.0 - p.y * 5.0, p.x * 5.0 + p.y * 3.0) + 11.0);
		vec3 c = mix(vec3(0.66, 0.74, 0.88), vec3(1.0, 0.88, 0.7), smoothstep(0.15, 0.85, a));
		base *= mix(c, vec3(0.6, 0.53, 0.5), smoothstep(0.45, 0.95, b) * 0.7) * (0.85 + 0.3 * b);
		rough = 0.38;
		metal = 0.4;
	} else {                         // canyon rock strata
		float al = p.x * 0.83 + p.z * 1.13;                       // along the face, whichever way it looks
		float wy = p.y + even(p.xz * 0.3) * 1.3;                 // the layers dip and rise a little
		float strata = mix(even(vec2(wy * 2.7, 4.0)), 0.5, fz(px, 2.7));
		float fine = mix(even(vec2(al * 0.5, wy * 11.0)), 0.5, fz(px, 11.0));
		float up = clamp(abs(n.y) * 1.6 - 0.4, 0.0, 1.0);         // (tops show no layers)
		base *= mix(mix(vec3(0.8, 0.66, 0.62), vec3(1.04, 1.03, 1.02), strata), vec3(0.98), up);
		base *= 0.84 + 0.2 * mix(fine, 0.6, up);
		float cc = floor(al * 0.7);                               // here and there a long thin crack down the face
		float cx = 0.2 + 0.6 * hash2(vec2(cc, 5.0)) + 0.1 * (even(vec2(p.y * 1.7, cc)) - 0.5);
		float cw = 0.03 * smoothstep(0.45, 0.8, even(vec2(p.y * 0.55, cc + 31.0)));
		base *= 1.0 - 0.45 * (1.0 - smoothstep(cw * 0.4, cw + px * 0.7, abs(fract(al * 0.7) - cx))) * step(0.001, cw) * (1.0 - up) * (1.0 - fz(px, 14.0));
	}	if (details && !plainwall && side && mat > 0.5 && mat < 2.5) {   // doors, windows, cornice
		vec2 cell = floor(vloc.xz - n.xz * 0.5);
		float h = hash(cell * 1.37 + n.xz * 7.3);
		float layer = floor(vloc.y);
		vec2 f = vec2(fract(abs(n.x) > abs(n.z) ? vloc.z : vloc.x), fract(vloc.y));
		if (h > 0.82 && vloc.y < 1.95) {
			if (f.x > 0.2 && f.x < 0.8) {
				bool fr = f.x < 0.25 || f.x > 0.75 || vloc.y > 1.88;
				base = fr ? lin(vec3(0.28, 0.17, 0.09)) : lin(vec3(0.4, 0.24, 0.12)) * (0.75 + 0.25 * band(fract(f.x * 5.0), 0.12));
				if (abs(f.x - 0.68) < 0.025 && abs(vloc.y - 0.95) < 0.03) { base = lin(vec3(0.85, 0.68, 0.3)); metal = 0.6; }
			}
		} else if (layer > 0.5 && layer < 1.5 && h < 0.55) {
			if (f.x > 0.2 && f.x < 0.8 && f.y > 0.16 && f.y < 0.84) {
				bool wframe = f.x < 0.25 || f.x > 0.75 || f.y < 0.21 || f.y > 0.79 || abs(f.x - 0.5) < 0.02 || abs(f.y - 0.5) < 0.02;
				if (wframe) base = lin(vec3(0.3, 0.19, 0.1));
				else {
					base = vec3(0.003);
					rough = 0.1;
					em = lin(vec3(1.0, 0.55, 0.2)) * step(0.4, hash(cell + 3.0)) * (0.35 + 0.35 * hash(cell + 9.0)) * 1.6;
				}
			}
			if (f.y > 0.84 && f.y < 0.9 && f.x > 0.15 && f.x < 0.85) base *= 0.6;
		}
		if (vloc.y > 2.84) base *= 0.62;
		else if (vloc.y > 2.72 && vloc.y < 2.78) base *= 0.72;
	}
	ALBEDO = mix(base, tint.rgb, tint.a);
	EMISSION = em + base * glow + tint.rgb * tint.a * 0.5;
	ROUGHNESS = rough;
	METALLIC = metal;
}
