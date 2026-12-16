shader_type spatial;
// Heat-haze ring for shockwaves: bends the picture behind it (screen texture) instead of drawing a solid shape.
// wall = true: a low open cylinder, strongest at the bottom and at its silhouette.
// wall = false: a flat disc on the ground with a bright refracting rim and a soft trough behind it.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform bool wall = false;
uniform float strength = 0.035;
uniform float fade = 1.0;
uniform float radius = 1.0;
uniform float width = 0.35;      // ring thickness in metres
uniform vec3 tint : source_color = vec3(0.7, 0.9, 1.0);

varying float hy;
varying vec2 rad_vs;
varying vec2 lxz;      // position on the plane in the mesh's own units (plane is 2 x 2)
// (the distance itself must be taken per pixel: the plane has only 4 corner vertices, all at the same
// distance, so a per-vertex length would be the same everywhere)

void vertex() {
	hy = VERTEX.y + 0.5;
	lxz = VERTEX.xz;
	rad_vs = (MODELVIEW_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 0.0)).xy;
}

vec3 bend(vec2 uv, vec2 off) {
	// slight colour split, like light through a lens
	// always the full-resolution copy (mip 0): blurred mips would show up as a bright halo
	return vec3(textureLod(screen, uv + off * 1.25, 0.0).r, textureLod(screen, uv + off, 0.0).g, textureLod(screen, uv + off * 0.75, 0.0).b);
}

void fragment() {
	float w;
	float glow;
	vec2 dir = normalize(rad_vs + vec2(1e-5));
	if (wall) {
		float band = (1.0 - smoothstep(0.0, 1.0, hy)) * smoothstep(0.0, 0.08, hy);
		float edge = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.0);
		w = band * (0.3 + 0.7 * edge);
		glow = band * edge * 0.12;
	} else {
		float lr = length(lxz);
		float d = lr * radius;      // world-space distance from centre
		// x * x, not pow(x, 2.0): pow of a negative number is undefined in GLSL
		// the ring sits at 80% of the drawn area, so the edge fade below never touches it
		// (scripts draw the disc 1.25x the ring radius)
		float a = (d - radius * 0.8) / width;
		float b = (d - radius * 0.8 + width * 2.6) / (width * 1.7);
		float ring = exp(-a * a);
		float trough = exp(-b * b);
		// fade to nothing before the edge of the round area (lr = 1), so a thick ring never shows the
		// square plane it is drawn on
		float rim = 1.0 - smoothstep(0.88, 1.0, lr);
		w = (ring - 0.45 * trough) * rim;
		glow = ring * 0.35 * rim;
	}
	w *= fade;
	if (abs(w) < 0.004) {
		discard;   // fully invisible away from the ring (otherwise the quad edge can show)
	}
	vec2 off = dir * strength * w;
	ALBEDO = bend(SCREEN_UV, off) + tint * glow * fade;
	ALPHA = clamp(abs(w) * 6.0, 0.0, 1.0);
}
