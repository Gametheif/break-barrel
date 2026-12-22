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
float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x), mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x), f.y);
}
float band(float f, float w) { return smoothstep(0.0, w, f) * smoothstep(1.0, 1.0 - w, f); }
vec3 lin(vec3 c) { return pow(max(c, vec3(0.0)), vec3(2.2)); }   // (below zero gives white dots)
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
	// Timber: gr runs across the grain in x and along it in y. A box's grain follows the longer side of the face; round
	// and swept parts say which way in uv.y (2, 3, 4 = along x, y, z; see Boxes.grain); other round shapes: upright.
	vec2 ax = side ? vec2(hc, p.y) : (n.y > 0.0 ? p.xz : p.zx);
	vec2 fu = fwidth(uv);
	vec2 size = fwidth(ax) / max(fu, vec2(1e-6));
	bool said = uv.y > 1.5;
	bool even = max(fu.x, fu.y) < 1e-6;
	vec2 gr = ax;
	if (said) {
		if (uv.y > 3.5) gr = vec2(abs(n.y) > abs(n.x) ? p.x : p.y, p.z);
		else if (uv.y > 2.5) gr = vec2(hc, p.y);
		else gr = vec2(abs(n.y) > abs(n.z) ? p.z : p.y, p.x);
	} else if (!even && size.x > size.y) gr = ax.yx;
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
		float patch = noise2(p.xz * 0.23);
		float r = sin(p.x * 11.0 + p.z * 4.0 + noise2(p.xz * 0.9) * 7.0) * 0.5 + 0.5;
		r = mix(0.5, mix(r, 0.5, fz(px, 2.2)), smoothstep(0.35, 0.75, patch));
		base *= mix(vec3(0.9, 0.84, 0.8), vec3(1.03, 1.02, 0.98), smoothstep(0.15, 0.85, noise2(p.xz * 0.4 + 17.0)));
		base *= 0.9 + 0.09 * r + 0.08 * mix(noise2(p.xz * 21.0), 0.5, fz(px, 21.0));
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
		float across = p.y + p.x * 0.6;   // the grain runs along the gun: broad figure, then fine dark streaks
		float g = sin(across * 9.0 + p.z * 1.6 + noise(vec2(p.z * 1.1, across * 3.0)) * 5.0) * 0.5 + 0.5;
		float fine = noise(vec2(p.z * 1.4, across * 24.0));
		base *= 0.58 + 0.28 * mix(g, 0.5, fz(px, 9.0)) + 0.42 * mix(fine, 0.5, fz(px, 24.0));
		rough = 0.5;
	} else if (mat < 6.5) {          // vertical planks (fences, barrels, tower, trim)
		if (said || (!even && min(size.x, size.y) < 0.3)) {   // a single board: only its grain
			base *= 0.8 + 0.26 * mix(noise(vec2(gr.x * 24.0, gr.y * 1.7)), 0.5, fz(px, 24.0));
		} else {
			float c = floor(ax.x * 5.0);
			float fx = fract(ax.x * 5.0);
			float far = fz(px, 5.0);
			base *= mix(0.74 + 0.26 * hash(vec2(c, 3.1)), 0.87, far) * mix(0.84 + 0.2 * noise(vec2(ax.x * 22.0, ax.y * 1.8 + c * 5.0)), 0.94, fz(px, 22.0));
			base *= mix(mix(side ? 0.42 : 0.6, 1.0, aaband(fx, 0.07, px * 5.0)), 0.92, far);
		}
	} else if (mat < 7.5) {          // cactus: waxy skin (the ribs are in the mesh, rocks.gd)
		base *= 0.88 + 0.16 * noise2(vec2(hc * 5.0, p.y * 3.0));
		rough = 0.7;
	} else if (mat < 8.5) {          // roof shingles
		// rows, each lapping over the next: on a flat roof every third of a metre, on a slope (said) row 2 + n + place in it
		float row = floor(said ? uv.y : p.x * 3.0);
		float fzr = said ? fract(uv.y) : 1.0 - fract(p.x * 3.0);
		float along = (said ? hc * 5.5 : p.z * 4.5) + row * 0.37;
		float far = fz(px, 5.5);
		base *= mix(0.7 + 0.42 * hash(vec2(row, floor(along))), 0.91, far) * mix(1.06 - 0.42 * smoothstep(0.55, 1.0, fzr), 0.95, fz(px, 3.0))
			* mix(mix(0.5, 1.0, aaband(fract(along), 0.07, px * 5.5)), 0.93, far);
	} else if (mat < 9.5) {          // brushed metal
		base *= 0.86 + 0.14 * mix(noise(vec2(p.z * 30.0, p.y * 3.0 + p.x * 3.0)), 0.5, fz(px, 30.0));
		rough = 0.4;
		metal = 0.35;
	} else if (mat > 22.5) {         // 23 raw muscle: wet, its fibres upright, a little fat between them
		float fib = mix(noise(vec2(hc * 85.0, p.y * 7.0)), 0.5, fz(px, 85.0));
		base *= 0.66 + 0.6 * fib;
		base = mix(base, base + vec3(0.12, 0.07, 0.05), smoothstep(0.7, 0.9, noise(vec2(hc * 26.0, p.y * 9.0) + 3.0)) * 0.6 * (1.0 - fz(px, 26.0)));
		rough = 0.3;
	} else if (mat > 21.5) {         // 22 plant: soft streaks upward
		base *= 0.82 + 0.3 * mix(noise2(vec2(hc * 14.0, p.y * 3.0)), 0.5, fz(px, 14.0));
	} else if (mat > 20.5) {         // 21 loose stone: mottled, darker underneath
		base *= 0.74 + 0.2 * noise2(p.xz * 2.3 + p.y * 1.7) + 0.16 * mix(noise2(vec2(hc * 9.0, p.y * 9.0)), 0.5, fz(px, 9.0));
		base *= 0.88 + 0.12 * clamp(n.y + 0.4, 0.0, 1.0);
	} else if (mat > 19.5) {         // 20 plaster: soft stains
		base = lin(max(COLOR.rgb, vec3(0.0)));   // MSAA stretches shaded faces' colours past their edge, below 0: NaN in lin()
		float bare = 1.0;   // how much of the brickwork shows: all of it (said), or where the plaster has flaked off
		vec2 w = side ? vec2(hc, p.y) : p.xz;
		if (!said) {
			base *= 0.86 + 0.14 * noise(w * 1.7) + 0.07 * mix(noise(w * 11.0), 0.5, fz(px, 11.0));
			// (not where the wall bends round a corner: there the spots would smear into streaks)
			float spot = (noise(w * 0.8 + step(abs(n.x), abs(n.z)) * 9.0) + 0.09 * noise(w * 7.0)) * step(0.985, max(abs(n.x), abs(n.z)) + 0.02 * step(0.05, abs(n.y)));
			bare = side ? smoothstep(0.845, 0.865, spot) : 0.0;
			base *= 1.0 - 0.3 * smoothstep(0.82, 0.85, spot) * (1.0 - bare) * (side ? 1.0 : 0.0);
		}
		if (bare > 0.0) {
			float row = floor(w.y * 10.0);
			vec2 b = vec2(w.x * 4.4 + mod(row, 2.0) * 0.5, w.y * 10.0);
			float far = fz(px, 10.0);
			vec3 clay = base * (said ? vec3(1.0) : vec3(0.72, 0.56, 0.47)) * mix(0.78 + 0.4 * hash(vec2(floor(b.x), row)), 0.98, far);
			float joint = aaband(fract(b.x), 0.06, px * 4.4) * aaband(fract(b.y), 0.13, px * 10.0);
			base = mix(base, mix(base * (said ? 1.25 : 0.62), clay, mix(joint, 0.85, far)), bare);
		}
	} else if (mat > 18.5) {         // 19 weathered timber
		base = lin(max(COLOR.rgb, vec3(0.0)));   // MSAA stretches shaded faces' colours past their edge, below 0: NaN in lin()
		float g19 = noise(vec2(gr.x * 26.0, gr.y * 1.6));
		base *= 0.74 + 0.32 * mix(g19, 0.5, fz(px, 26.0)) + 0.08 * noise(vec2(gr.x * 5.0, gr.y * 1.1));
		base *= 1.0 - 0.32 * smoothstep(0.78, 0.9, noise(vec2(gr.x * 13.0, gr.y * 0.9) + 5.0)) * (1.0 - fz(px, 13.0));   // cracks
	} else if (mat > 17.5) {         // 18 polished brass
		base *= 0.9 + 0.12 * mix(noise(vec2(p.z * 24.0, p.y * 6.0)), 0.5, fz(px, 24.0));
		rough = 0.36;
		metal = 0.45;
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
		float wy = p.y + noise2(p.xz * 0.3) * 1.3;                 // the layers dip and rise a little
		float strata = mix(noise2(vec2(wy * 2.7, 4.0)), 0.5, fz(px, 2.7));
		float fine = mix(noise2(vec2(al * 0.5, wy * 11.0)), 0.5, fz(px, 11.0));
		float up = clamp(abs(n.y) * 1.6 - 0.4, 0.0, 1.0);         // (tops show no layers)
		base *= mix(mix(vec3(0.8, 0.66, 0.62), vec3(1.04, 1.03, 1.02), strata), vec3(0.98), up);
		base *= 0.84 + 0.2 * mix(fine, 0.6, up);
		float cc = floor(al * 0.7);                               // here and there a long thin crack down the face
		float cx = 0.2 + 0.6 * hash2(vec2(cc, 5.0)) + 0.1 * (noise2(vec2(p.y * 1.7, cc)) - 0.5);
		float cw = 0.03 * smoothstep(0.45, 0.8, noise2(vec2(p.y * 0.55, cc + 31.0)));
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
