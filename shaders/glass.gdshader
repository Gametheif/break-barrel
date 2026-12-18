shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_opaque;
// Window glass: clear, with smudges, hairline scratches and dust from one big tile (see tools/glass_bake.gd). Every
// pane shows its own part of it (UV, set in glass.gd). The marks are light: they mostly show by dulling the shine
// and catching the light.
// Only the side facing you is drawn (cull_back): with both, every pane was laid over the view twice.

uniform vec4 tint : source_color = vec4(0.58, 0.7, 0.68, 0.11);
uniform sampler2D dirt : hint_default_black, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float smudge = 0.14;    // how much each kind of mark covers what is behind it, at its strongest
uniform float scratch = 0.4;
uniform float dust = 0.16;

void fragment() {
	vec3 d = texture(dirt, UV).rgb;
	float marks = d.r * smudge + d.g * scratch + d.b * dust;
	float a = tint.a + (1.0 - tint.a) * marks;
	// greasy grey film, pale scratches, sandy dust, over the clear glass
	vec3 c = tint.rgb * tint.a + vec3(0.74, 0.76, 0.72) * d.r * smudge + vec3(0.95, 0.97, 0.95) * d.g * scratch + vec3(0.8, 0.68, 0.5) * d.b * dust;
	ALBEDO = c / (tint.a + marks);
	ALPHA = a;
	ROUGHNESS = clamp(0.04 + d.r * 0.45 + d.g * 0.3 + d.b * 0.5, 0.04, 0.7);
	BACKLIGHT = vec3(0.55) * marks / (tint.a + marks);   // dirt scatters light through: it glows against a lamp or the sun
	METALLIC = 0.0;
	SPECULAR = 1.0;
}
