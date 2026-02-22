shader_type canvas_item;

uniform vec4 outline_color : source_color = vec4(0.97, 0.76, 0.45, 1.0);
uniform float outline_size = 0.0;
uniform int samples = 24;
uniform float max_outline_size = 5.0;

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	float a = base.a;

	vec4 out_color = base;

	if (a <= 0.01) {
		float os = min(outline_size, max_outline_size);
		vec2 px = TEXTURE_PIXEL_SIZE * os;

		float max_a = 0.0;

		for (int i = 0; i < 64; i++) {
			if (i >= samples) { break; }
			float t = float(i) / float(samples);
			float ang = t * 6.28318530718;
			vec2 dir = vec2(cos(ang), sin(ang));
			max_a = max(max_a, texture(TEXTURE, UV + dir * px).a);
			if (max_a > 0.01) { break; }
		}

		if (max_a > 0.01) out_color = outline_color;
		else out_color = vec4(0.0);
	}

	COLOR = out_color;
}