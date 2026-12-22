shader_type spatial;
// Stains and bullet holes (scripts/marks.gd): each instance is a thin box laid over a surface. The surface behind it is found
// in the depth picture and painted where it lies inside the box, so a mark follows whatever is there (rock, planks, trim).
// Instance: y axis = out of the surface, x = along the mark. COLOR tints it. INSTANCE_CUSTOM: tile (RUN = a trickle, drawn
// here), roughness, a random number, and for a trickle how much of a bead hangs at its lower (+x) end.
render_mode blend_mix, depth_draw_never, cull_back, diffuse_lambert, specular_schlick_ggx;

uniform sampler2DArray tiles : filter_linear_mipmap, repeat_disable;   // (sRGB, converted below: the light renderer does not do it for an array)
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
const float RUN = 50.0;

varying flat vec3 ax;      // the box's axes, each divided by its length squared: a dot product gives -0.5 .. 0.5
varying flat vec3 ay;
varying flat vec3 az;
varying flat vec3 mid;
varying flat vec4 info;
varying flat vec3 tone;
varying flat float solid;

void vertex() {
	ax = MODEL_MATRIX[0].xyz / dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);
	ay = MODEL_MATRIX[1].xyz / dot(MODEL_MATRIX[1].xyz, MODEL_MATRIX[1].xyz);
	az = MODEL_MATRIX[2].xyz / dot(MODEL_MATRIX[2].xyz, MODEL_MATRIX[2].xyz);
	mid = MODEL_MATRIX[3].xyz;
	info = INSTANCE_CUSTOM;
	tone = pow(COLOR.rgb, vec3(2.2));
	solid = COLOR.a;
}

void fragment() {
	float d = textureLod(depth_tex, SCREEN_UV, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, d) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, d);
#endif
	vec4 v = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	v.xyz /= v.w;
	vec3 w = (INV_VIEW_MATRIX * vec4(v.xyz, 1.0)).xyz;
	vec3 up = normalize(ay);
	vec3 face = cross(dFdx(w), dFdy(w));
	float facing = abs(dot(face, up)) / max(length(face), 1e-9);
	vec3 l = vec3(dot(w - mid, ax), dot(w - mid, ay), dot(w - mid, az));
	if (abs(l.x) > 0.5 || abs(l.y) > 0.5 || abs(l.z) > 0.5 || facing < 0.35) {
		discard;    // nothing here to paint, or a face that turns away (it would smear)
	}
	float px = abs(v.z * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y));   // what one pixel covers there, m (the light renderer draws upside down: below 0)
	vec2 size = vec2(1.0 / length(ax), 1.0 / length(az));
	vec4 c;
	vec3 tilt = vec3(0.0);
	if (info.x > RUN - 1.0) {
		// a trickle: thin, a little uneven, with a heavier rounded end while it still runs
		vec2 p = l.xz * size;
		float r = size.y * 0.5;
		float half_len = max(size.x * 0.5 - r, 0.0001);
		float h = clamp(p.x, -half_len, half_len);
		float to_end = half_len - h;
		float thick = r * (0.5 + 0.1 * sin(h * 90.0 + info.z * 40.0) + 0.06 * sin(h * 37.0 + info.z * 90.0));
		thick = mix(thick, r * 0.95, info.w * (1.0 - smoothstep(0.0, r * 3.0, to_end)));
		float e = length(p - vec2(h, 0.0)) - thick;
		float aa = max(px * 0.8, 0.0006);
		float a = 1.0 - smoothstep(-aa, aa, e);
		// the bead bulges out and catches the light
		vec2 bulge = (p - vec2(h, 0.0)) / max(r, 1e-5) * info.w * (1.0 - smoothstep(0.0, r * 2.0, to_end));
		tilt = (normalize(ax) * bulge.x + normalize(az) * bulge.y) * 0.9;
		// dries darker at its rim
		c = vec4(vec3(1.0) * mix(1.0, 0.6, smoothstep(-thick * 0.55, 0.0, e)), a * min(1.0, thick * 2.0 / px));
	} else {
		float lod = log2(max(px * 128.0 / max(size.x, size.y), 1.0));
		c = textureLod(tiles, vec3(l.xz + 0.5, floor(info.x + 0.5)), lod);
		c.rgb = pow(c.rgb, vec3(2.2));
	}
	c.a *= solid * (1.0 - smoothstep(0.42, 0.5, abs(l.y)));
	if (c.a < 0.01) {
		discard;
	}
	ALBEDO = c.rgb * tone;
	ALPHA = c.a;
	ROUGHNESS = info.y;
	SPECULAR = 0.2;   // (more, and blood in the shade turns grey with the sky it mirrors)
	NORMAL = normalize((VIEW_MATRIX * vec4(up + tilt, 0.0)).xyz);
}
