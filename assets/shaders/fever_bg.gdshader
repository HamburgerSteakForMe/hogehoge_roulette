shader_type canvas_item;

// Ultra-lightweight single-pass shader for neon pulse & FEVER rainbow wave.
uniform float fever_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float time_speed : hint_range(0.0, 8.0) = 2.0;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	// Subtle animated scanline shimmer
	float scan = 0.96 + 0.04 * sin(UV.y * 360.0 * 3.14159);
	vec3 col = tex.rgb * scan;

	if (fever_intensity > 0.001) {
		float t = TIME * time_speed;
		float wave = UV.x * 4.0 + UV.y * 2.5 - t;
		vec3 rainbow = vec3(
			0.5 + 0.5 * sin(wave),
			0.5 + 0.5 * sin(wave + 2.094),
			0.5 + 0.5 * sin(wave + 4.188)
		);
		float pulse = 0.22 + 0.12 * sin(t * 3.0);
		col = mix(col, col + rainbow * 0.45, fever_intensity * pulse);
	}
	COLOR = vec4(col, tex.a);
}
