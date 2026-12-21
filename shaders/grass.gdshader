// Dry grass tufts (scripts/grass.gd). UV.x: the blade's own shade, UV.y: root 0 .. tip 1.
// INSTANCE_CUSTOM.r: a random number per tuft.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;

varying vec3 tone;

vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float t = TIME * 1.7 + root.x * 0.5 + root.z * 0.35;
	float bend = (sin(t) * 0.6 + sin(t * 2.3 + INSTANCE_CUSTOM.r * 6.0) * 0.4) * 0.045 * UV.y * UV.y;
	VERTEX.x += bend;
	VERTEX.z += bend * 0.6;
	vec3 straw = mix(lin(vec3(0.98, 0.89, 0.62)), lin(vec3(0.90, 0.78, 0.51)), INSTANCE_CUSTOM.r);
	vec3 low = lin(vec3(0.70, 0.57, 0.35));
	tone = mix(low, straw, smoothstep(0.0, 0.75, UV.y)) * (0.82 + 0.3 * UV.x);
}

void fragment() {
	ALBEDO = tone;
	EMISSION = tone * 0.13;   // thin blades let light through: still straw-coloured in the shade
	ROUGHNESS = 1.0;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;   // lit from above on both sides
	}
}
