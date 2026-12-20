shader_type spatial;
// 黑色描邊：把模型沿法線撐大一圈、只畫背面，露在原模型外面的那一圈就是邊。
// 掛在卡通上色材質的下一道（next_pass）。
render_mode unshaded, cull_front;

uniform vec4 outline_color : source_color = vec4(0.05, 0.05, 0.08, 1.0);
// 用公尺算，遠的角色邊跟著變細，不會糊成一團黑。
uniform float outline_width_m = 0.012;

void vertex() {
	VERTEX += NORMAL * outline_width_m;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
