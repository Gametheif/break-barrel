// The dusk sky (main.gd): purple down to orange at the horizon, a hazy sun and soft layers of cloud. Nothing moves, so
// Godot works out its light on the world only once.
shader_type sky;

uniform vec3 top_color : source_color = vec3(0.2, 0.25, 0.5);
uniform vec3 horizon_color : source_color = vec3(1.0, 0.62, 0.36);
uniform vec3 ground_horizon : source_color = vec3(0.85, 0.55, 0.38);
uniform vec3 ground_bottom : source_color = vec3(0.5, 0.32, 0.24);
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.74, 0.55);
uniform vec3 cloud_shade : source_color = vec3(0.52, 0.36, 0.5);
uniform sampler2D clouds : filter_linear_mipmap, repeat_enable;   // soft seamless noise

void sky() {
	float up = EYEDIR.y;
	float c = 1.0 - acos(clamp(up, -1.0, 1.0)) / (PI * 0.5);
	if (up >= 0.0) {
		vec3 col = mix(horizon_color, top_color, clamp(1.0 - pow(1.0 - c, 1.0 / 0.15), 0.0, 1.0));
		float sun = 0.0;
		if (LIGHT0_ENABLED) {
			float a = acos(clamp(dot(LIGHT0_DIRECTION, EYEDIR), -1.0, 1.0));
			float s = clamp((a - LIGHT0_SIZE) / (radians(25.0) - LIGHT0_SIZE), 0.0, 1.0);
			sun = pow(1.0 - s, 1.0 / 0.15);
			col = mix(col, LIGHT0_COLOR * LIGHT0_ENERGY, sun);
		}
		// two flat sheets of cloud, drawn out along the wind, thinning towards the horizon and overhead
		vec2 q = EYEDIR.xz / (up + 0.16);
		q = vec2(q.x * 0.8 + q.y * 0.6, q.y * 0.8 - q.x * 0.6);
		float a = textureLod(clouds, q * vec2(0.05, 0.15), 0.0).r;
		float b = textureLod(clouds, q * vec2(0.13, 0.37) + 0.37, 0.0).r;
		float body = a * 0.72 + b * 0.28;
		float thick = smoothstep(0.52, 0.78, body);
		vec3 cl = mix(cloud_lit, cloud_shade, clamp((body - 0.58) * 3.2, 0.0, 1.0) * (1.0 - 0.6 * sun));
		cl = mix(horizon_color, cl, smoothstep(0.02, 0.3, up));
		col = mix(col, cl, thick * 0.62 * smoothstep(0.03, 0.16, up));
		COLOR = col;
	} else {
		COLOR = mix(ground_horizon, ground_bottom, clamp(1.0 - pow(1.0 + c, 1.0 / 0.02), 0.0, 1.0));
	}
}