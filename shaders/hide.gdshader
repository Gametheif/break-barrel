// Clothes and skin being torn off an outlaw and later thrown out of the breech (scripts/flay.gd). The movement is a cloth
// simulation worked out beforehand (tools/hide_bake.gd): `clip` holds every point's place in each saved frame in its left
// half and the way it faces in the right half. Nothing is simulated while you play.
shader_type spatial;
render_mode world_vertex_coords, cull_disabled, diffuse_lambert, specular_schlick_ggx;

uniform sampler2D clip : filter_nearest, repeat_disable;
uniform int points = 1;
uniform int first_row = 0;
uniform int frames = 1;
uniform float t = 0.0;              // 0..1 through the clip
uniform bool thrown = false;        // out of the breech (else: off the body)
uniform vec3 origin;                // where the clip's own zero is in the world
uniform vec3 ax_x;                  // and its axes
uniform vec3 ax_y;
uniform vec3 ax_z;
uniform vec3 shift;                 // pull: moves the cloth on towards a gun nearer or further than in the clip
uniform float drop = 1.0;           // thrown: how much deeper the ground is than in the clip
uniform vec4 bones[39];             // three rows per bone: where the body's parts are now
uniform vec2 turn = vec2(1.0, 0.0); // the gun's direction seen from the body (cos, sin)
uniform float flip = 1.0;           // -1: the body has its back to the gun, so left is right
uniform vec4 skin = vec4(0.0);      // a > 0: this layer is the skin, in this colour
uniform float thin = 0.0;           // how far under the clothes it starts, m

varying float sheet;

vec3 lin(vec3 c) { return pow(max(c, vec3(0.0)), vec3(2.2)); }
float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	int id = int(UV2.x + 0.5);
	float at = clamp(t, 0.0, 1.0) * float(frames - 1);
	int a = first_row + int(floor(at));
	int b = min(a + 1, first_row + frames - 1);
	vec3 p = mix(texelFetch(clip, ivec2(id, a), 0).xyz, texelFetch(clip, ivec2(id, b), 0).xyz, fract(at));
	vec3 n = mix(texelFetch(clip, ivec2(id + points, a), 0).xyz, texelFetch(clip, ivec2(id + points, b), 0).xyz, fract(at));
	mat3 axes = mat3(ax_x, ax_y, ax_z);
	if (thrown) {
		p.y *= p.y < 0.0 ? drop : 1.0;
		VERTEX = origin + axes * p;
		NORMAL = normalize(axes * n + vec3(0.0, 0.0001, 0.0));
	} else {
		vec3 away = origin + axes * p + shift;
		// still on the body: this point of its part, wherever that is now
		vec3 r = CUSTOM0.xyz * (1.0 - thin / max(length(CUSTOM0.xyz), 0.03));
		r = vec3(r.x * turn.x - r.z * turn.y, r.y, r.x * turn.y + r.z * turn.x);
		vec4 q = vec4(vec3(VERTEX.x * flip, VERTEX.yz) + r, 1.0);
		int k = int(CUSTOM0.w + 0.5) * 3;
		vec3 on = vec3(dot(bones[k], q), dot(bones[k + 1], q), dot(bones[k + 2], q));
		vec3 rn = vec3(dot(bones[k].xyz, r), dot(bones[k + 1].xyz, r), dot(bones[k + 2].xyz, r));
		float go = smoothstep(UV2.y, UV2.y + 0.13, t);
		VERTEX = mix(on, away, go);
		NORMAL = normalize(mix(normalize(rn + vec3(0.0001)), axes * n, go) + vec3(0.0, 0.0001, 0.0));
	}
	sheet = floor(UV.x * 0.1 + 0.001);
}

void fragment() {
	vec2 uv = vec2(UV.x - floor(sheet + 0.5) * 10.0, UV.y);
	// torn edges, and in the face the holes where eyes and mouth were
	float edge = min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y));
	float rag = noise(uv * vec2(9.0, 13.0) + sheet * 7.0) * 0.6 + noise(uv * 31.0 + sheet * 3.0) * 0.4;
	if (edge < rag * 0.09 - 0.01) discard;
	bool inside = !FRONT_FACING;
	vec3 c;
	float rough = 0.95;
	if (skin.a > 0.5) {
		if (sheet > 0.5 && sheet < 1.5) {
			vec2 e = vec2((abs(uv.x - 0.5) - 0.075) * 1.7, uv.y - 0.5);
			vec2 m = vec2((uv.x - 0.5) * 0.9, (uv.y - 0.78) * 1.5);
			if (dot(e, e) < 0.0016 || dot(m, m) < 0.0028) discard;
		}
		c = lin(skin.rgb) * (0.86 + 0.2 * noise(uv * 24.0));
		rough = 0.6;
		if (inside) {      // the raw side
			c = mix(vec3(0.34, 0.03, 0.025), vec3(0.62, 0.2, 0.15), noise(uv * vec2(22.0, 9.0) + 4.0) * 0.8);
			rough = 0.3;
		}
	} else {
		c = lin(COLOR.rgb) * (0.86 + 0.2 * noise(uv * 26.0)) * (inside ? 0.5 : 1.0);
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = 0.4;
}
