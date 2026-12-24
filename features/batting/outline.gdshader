shader_type spatial;
// 描邊：把模型沿法線撐大一圈、只畫背面，露在原模型外面的那一圈就是邊。
// 掛在卡通上色材質的下一道（next_pass）。
render_mode unshaded, cull_front;

// 深藍紫，跟夜場的配色同一個顏色，不用純黑。
uniform vec4 outline_color : source_color = vec4(0.102, 0.086, 0.188, 1.0);
// 用公尺算，近的角色邊粗、遠的細。
uniform float outline_width_m = 0.014;
// 遠處的投手、外野手照公尺算會細到看不見，所以不管多遠至少這麼粗（把畫面寬當成 screen_width_px 點來算）。
uniform float min_width_px = 1.2;
uniform float screen_width_px = 540.0;
// 外殼會從臉、帽子、手臂的凹處刺出來，變成黑點和裂痕，所以整層沿視線往後退，見 vertex 裡的說明。
// 每個人都先退這麼多公尺。0.02 時打者手臂還有一點裂痕；退越多，手臂壓在身上的那條邊越容易斷。
uniform float base_push_back_m = 0.03;
// 遠的人外殼有保底加粗，加粗多少就再多退這麼多倍。5 倍時投手臉上還有黑點，20 倍才乾淨。
uniform float push_back_scale = 20.0;
// 腳底離地這麼高（模型自己的公尺，大約一隻鞋）以下慢慢收回不退，不然鞋底的邊會退進地面不見。
uniform float shoe_height_m = 0.15;

// 除數不能是 0：離鏡頭的距離最小當成這麼多公尺。
const float MIN_DEPTH_M = 0.01;

void vertex() {
	float model_scale = length(MODEL_MATRIX[0].xyz);
	float depth_m = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
	float m_per_px = 2.0 * depth_m / (PROJECTION_MATRIX[0][0] * screen_width_px);
	float floor_m = min_width_px * m_per_px / model_scale;
	// 算影子那一趟用的是燈的平行投影，照它保底會把外殼撐到很大、整個球場都變成影子，所以那一趟不保底。
	floor_m *= 1.0 - step(0.5, PROJECTION_MATRIX[3][3]);
	float width_m = max(outline_width_m, floor_m);
	VERTEX += NORMAL * width_m;
	// 往後退，凹處的外殼就藏回身體後面。畫面上的位置不變，外面那一圈還是一樣粗。
	float push_m = base_push_back_m + (width_m - outline_width_m) * push_back_scale * model_scale;
	push_m *= smoothstep(0.0, shoe_height_m, VERTEX.y);
	vec4 view_position = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	view_position.xyz *= 1.0 + push_m / max(-view_position.z, MIN_DEPTH_M);
	POSITION = PROJECTION_MATRIX * view_position;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
