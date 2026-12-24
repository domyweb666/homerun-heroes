shader_type spatial;
// 角色和球的卡通上色：顏色照模型原本的貼圖和底色，打光只分亮暗兩階，輪廓靠後上方的那一側加一條邊緣光。
// 原本的貼圖和底色由球場那一層（field_view.gd）從模型的材質讀出來填進來。

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, hint_default_white;

// 邊緣光：像球場的燈從後上方打過來，把穿深色衣服的人從深色背景勾出來。
// 只做硬邊的色塊，不做柔光、光暈，跟兩階打光才是同一種畫法。
uniform vec4 rim_color : source_color = vec4(1.0, 0.957, 0.878, 1.0);
uniform float rim_strength = 0.85;
// 表面偏離鏡頭多少才算「邊」，越大那條亮帶越細。
uniform float rim_edge = 0.72;
// 燈來的方向（鏡頭看出去的右上後方）。
uniform vec3 rim_from = vec3(0.5, 0.75, -0.7);
// 表面要多朝向燈那邊才亮，臉的正面才不會亮一片。
uniform float rim_side_edge = 0.42;

// 除數不能是 0：一個像素蓋到的範圍最小當成這麼多。
const float MIN_PIXEL_SPAN = 0.0001;

#include "res://features/batting/toon_light.gdshaderinc"

// 過了門檻就全亮，交界只留一個像素寬，邊才乾淨又不出鋸齒。
float calc_hard_step(float edge, float value) {
	float half_span = max(fwidth(value) * 0.5, MIN_PIXEL_SPAN);
	return smoothstep(edge - half_span, edge + half_span, value);
}

void fragment() {
	vec3 base = albedo_color.rgb * texture(albedo_texture, UV).rgb;
	float rim = calc_hard_step(rim_edge, 1.0 - dot(NORMAL, VIEW));
	rim *= calc_hard_step(rim_side_edge, dot(NORMAL, normalize(rim_from)));
	// 亮帶蓋掉原本的顏色，不是疊上去，深色和淺色衣服上的亮帶才會一樣亮。
	ALBEDO = base * (1.0 - rim);
	EMISSION = rim_color.rgb * rim_strength * rim;
}
