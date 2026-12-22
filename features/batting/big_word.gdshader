shader_type canvas_item;
// 大字的字面：上亮下深，中間一刀切開，像鍍過一層的招牌字。

uniform vec4 base_color : source_color = vec4(1.0, 0.85, 0.1, 1.0);
uniform float font_size_px = 200.0;
// 掃過字面的那道白光走到哪：0 還沒進來，1 已經出去。
uniform float shine_progress = 0.0;

varying vec2 glyph_position;

void vertex() {
	// 每個字各自以自己的正中間為原點。
	glyph_position = VERTEX / font_size_px;
}

void fragment() {
	float height = glyph_position.y;
	vec3 top_color = mix(base_color.rgb, vec3(1.0), 0.72);
	vec3 deep_color = base_color.rgb * vec3(0.86, 0.62, 0.7);
	vec3 upper = mix(top_color, base_color.rgb, smoothstep(-0.4, 0.0, height));
	vec3 lower = mix(deep_color, base_color.rgb, smoothstep(0.02, 0.4, height));
	vec3 face = mix(upper, lower, step(0.02 + glyph_position.x * 0.12, height));
	float shine_offset = abs(SCREEN_UV.x + SCREEN_UV.y * 0.4 - mix(-0.1, 1.5, shine_progress));
	// 一寬一窄兩道，像燈光滑過金屬。
	float shine = max(step(shine_offset, 0.022), step(abs(shine_offset - 0.045), 0.007));
	face = mix(face, vec3(1.0), 0.6 * shine);
	COLOR = vec4(face, COLOR.a);
}
