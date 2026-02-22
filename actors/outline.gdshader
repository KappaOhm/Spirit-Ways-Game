shader_type canvas_item;

uniform vec4 outline_color : source_color = vec4(0.0, 1.0, 1.0, 1.0);
uniform float outline_size = 5.0; // pixels
uniform int samples = 24;         // 8, 12, 16, 24

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	float a = base.a;

	vec4 out_color = base;

	if (a <= 0.01) {
		vec2 px = TEXTURE_PIXEL_SIZE * outline_size;

		float max_a = 0.0;

		// Ring sample around the pixel; avoids octagon/triangle artifacts at big outline_size
		for (int i = 0; i < 64; i++) {
			if (i >= samples) { break; }
			float t = float(i) / float(samples);
			float ang = t * 6.28318530718; // TAU
			vec2 dir = vec2(cos(ang), sin(ang));
			max_a = max(max_a, texture(TEXTURE, UV + dir * px).a);
			if (max_a > 0.01) { break; }
		}

		if (max_a > 0.01) {
			out_color = outline_color;
		} else {
			out_color = vec4(0.0);
		}
	}

	COLOR = out_color;
}