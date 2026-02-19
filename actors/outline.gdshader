shader_type canvas_item;

uniform vec4 outline_color : source_color = vec4(0.0, 1.0, 1.0, 1.0);
uniform float outline_size = 100.0; // pixels

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	float a = base.a;

	vec4 out_color = base;

	if (a <= 0.01) {
		vec2 px = TEXTURE_PIXEL_SIZE * outline_size;

		float neighbor =
			texture(TEXTURE, UV + vec2( px.x, 0.0)).a +
			texture(TEXTURE, UV + vec2(-px.x, 0.0)).a +
			texture(TEXTURE, UV + vec2(0.0,  px.y)).a +
			texture(TEXTURE, UV + vec2(0.0, -px.y)).a +
			texture(TEXTURE, UV + vec2( px.x,  px.y)).a +
			texture(TEXTURE, UV + vec2(-px.x,  px.y)).a +
			texture(TEXTURE, UV + vec2( px.x, -px.y)).a +
			texture(TEXTURE, UV + vec2(-px.x, -px.y)).a;

		if (neighbor > 0.01) {
			out_color = outline_color;
		} else {
			out_color = vec4(0.0);
		}
	}

	COLOR = out_color;
}
