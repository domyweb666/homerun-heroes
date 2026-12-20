shader_type spatial;
// 投來的球後面那道光：靠球是白的，往後轉成青綠再淡掉，兩側柔柔地散開，沒有邊線。
// 網格上每一點存兩個頂點，都擺在球走過的路上，往兩邊撐開多寬在這裡照鏡頭算。
// 材質的 render_priority 要比人物高：先畫尾巴的話，打者被尾巴蓋到的那一塊會整個不見，而不是透出來。
// 寫深度是為了彎球：尾巴在畫面上折回來疊到自己時，後畫的那一段會被擋掉，不會疊出一塊更亮的。
render_mode unshaded, cull_disabled, skip_vertex_transform, depth_draw_always, shadows_disabled;

// 跟 ball_tail.gd 的 TAIL_POINT_COUNT 一樣大，要改兩邊一起改。
const int TAIL_POINT_COUNT = 40;

// 第 0 點是球心，最後一點是尾端，世界座標。
uniform vec3 tail_points_m[TAIL_POINT_COUNT];
// 球現在的半徑加黑邊，ball_tail.gd 每一步傳進來。
uniform float head_half_width_m = 0.1;
// 兩側會淡掉，看起來比實際窄，所以撐寬一點，看得到的部分才跟球一樣寬。
uniform float head_width_share = 1.12;
// 0 是照遠近收細，1 是從頭到尾在畫面上一樣寬。參考錄影的光到了遠處還很寬，所以取中間。
uniform float far_width_keep = 0.6;
// 球比這個距離更靠近鏡頭之後，後面的光不再跟著變寬，才不會蓋掉半個畫面。
uniform float widest_at_depth_m = 2.5;
uniform vec4 head_color : source_color = vec4(1.0, 1.0, 0.94, 1.0);
// 參考錄影的光疊在草地上是 #51FFDF。半透明會被地面沖淡，所以這裡用更飽和的同一個色系。
uniform vec4 body_color : source_color = vec4(0.0, 1.0, 0.88, 1.0);
// 比球遠幾成：到這裡還是白的，到下面那個數字全部變成青綠。照遠近算，畫面上白色才會一直是靠球那一小段。
uniform float white_end_farness = 0.08;
uniform float body_start_farness = 0.42;
// 從中線往外，最外面這幾成慢慢淡到看不見。
uniform float side_fade_share = 0.35;
// 尾巴至少要比球心遠這麼多個球半徑。球的黑邊畫在球背面那一側，尾巴比它近的話會在球的左右兩側咬掉一小塊黑邊。
uniform float behind_ball_share = 1.05;
// 蓋住背景幾成。參考錄影青綠那段透出約五成，白的那段透得比較少；打者的腳、白線都要看得到。
uniform float head_alpha = 0.64;
uniform float body_alpha = 0.56;
// 越大，尾巴前段越實、最後才淡掉。
uniform float fade_power = 3.0;

varying float back_share;
varying float side_share;
varying float farness;

void vertex() {
	back_share = UV.x;
	side_share = UV.y;
	int point_index = int(round(UV.x * float(TAIL_POINT_COUNT - 1)));
	vec3 ball_side_m = tail_points_m[max(point_index - 1, 0)];
	vec3 end_side_m = tail_points_m[min(point_index + 1, TAIL_POINT_COUNT - 1)];
	vec3 view_position = (VIEW_MATRIX * vec4(tail_points_m[point_index], 1.0)).xyz;
	vec3 ball_position = (VIEW_MATRIX * vec4(tail_points_m[0], 1.0)).xyz;
	vec3 toward_ball = (VIEW_MATRIX * vec4(ball_side_m, 1.0)).xyz;
	vec3 toward_end = (VIEW_MATRIX * vec4(end_side_m, 1.0)).xyz;
	vec2 direction = toward_ball.xy / -toward_ball.z - toward_end.xy / -toward_end.z;
	float direction_length = length(direction);
	direction = direction_length > 0.000001 ? direction / direction_length : vec2(0.0, -1.0);
	float depth_ratio = max(-view_position.z / max(-ball_position.z, widest_at_depth_m), 1.0);
	farness = 1.0 - 1.0 / depth_ratio;
	float half_width_m = head_half_width_m * head_width_share * pow(depth_ratio, far_width_keep);
	view_position.xy += vec2(-direction.y, direction.x) * side_share * half_width_m;
	// 順著視線往後推，畫面上的位置和寬度都不變，只有前後順序變。
	float min_depth_m = -ball_position.z + head_half_width_m * behind_ball_share;
	VERTEX = view_position * max(min_depth_m / max(-view_position.z, 0.001), 1.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float body = smoothstep(white_end_farness, body_start_farness, farness);
	float alpha = mix(head_alpha, body_alpha, body) * (1.0 - pow(back_share, fade_power));
	alpha *= 1.0 - smoothstep(1.0 - side_fade_share, 1.0, abs(side_share));
	if (alpha < 0.01) {
		discard;
	}
	ALBEDO = mix(head_color.rgb, body_color.rgb, body);
	ALPHA = alpha;
}
