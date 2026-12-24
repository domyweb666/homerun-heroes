shader_type spatial;
// 火箭球後面的火焰：外圈橘紅、中間黃、靠球一點白芯，邊緣乾淨不糊，跟卡通上色的人物同一種感覺。
// 一片正方形照鏡頭擺在球後面，往球飛來的方向拉長。用畫面上的方向擺，不用球場上的長度：
// 球幾乎正對鏡頭飛，照真的長度畫會被球自己擋光。
// 蓋在尾巴上面、壓在圓環下面：材質的 render_priority 跟尾巴一樣，節點的 sorting_offset 讓它比尾巴晚畫。
render_mode unshaded, cull_disabled, skip_vertex_transform, depth_draw_never, shadows_disabled;

uniform vec3 ball_position_m;
// 球飛來的路上比較遠的一點，世界座標。
uniform vec3 trail_end_m;
uniform float ball_radius_m = 0.1;
// 從球心到火焰尖端有幾個球半徑，rocket_flame.gd 每一步傳進來。
uniform float length_radii = 3.6;
// 時間過了幾成，拿來讓火舌跳動。跟著球的時間走，畫面停住時火也停住。
uniform float flicker_progress = 0.0;
// 時間從頭到尾，火舌的波往後推幾弧度。
uniform float flicker_speed = 60.0;
// 這片正方形的半寬是幾個球半徑，火焰最寬不會超過它。
uniform float half_width_radii = 1.6;
// 火焰最寬的地方是球寬的幾倍。
uniform float flame_width_radii = 1.12;
// 球比這個距離更靠近鏡頭之後，火焰不再跟著變長，才不會蓋掉半個畫面。
uniform float longest_at_depth_m = 2.5;
// 比尾巴（1.05）近一點點，才不會被尾巴的深度擋掉；再近會咬掉球的黑邊。
uniform float behind_ball_share = 1.03;
uniform vec4 outer_color : source_color = vec4(1.0, 0.3, 0.04, 1.0);
uniform vec4 middle_color : source_color = vec4(1.0, 0.66, 0.05, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.98, 0.82, 1.0);
uniform float outer_alpha = 0.92;

varying float back_radii;
varying float side_radii;
varying float shown_length_radii;

void vertex() {
	vec3 ball_view_m = (VIEW_MATRIX * vec4(ball_position_m, 1.0)).xyz;
	vec3 end_view_m = (VIEW_MATRIX * vec4(trail_end_m, 1.0)).xyz;
	float depth_m = max(-ball_view_m.z, 0.001);
	vec2 back = end_view_m.xy / max(-end_view_m.z, 0.001) - ball_view_m.xy / depth_m;
	float back_length = length(back);
	back = back_length > 0.000001 ? back / back_length : vec2(0.0, 1.0);
	shown_length_radii = length_radii * min(depth_m / longest_at_depth_m, 1.0);
	back_radii = UV.y * shown_length_radii;
	side_radii = (UV.x * 2.0 - 1.0) * half_width_radii;
	vec2 offset_radii = back * back_radii + vec2(-back.y, back.x) * side_radii;
	vec3 corner_m = ball_view_m + vec3(offset_radii * ball_radius_m, 0.0);
	// 順著視線往後推到球的背面，畫面上的位置和大小不變。
	VERTEX = corner_m * (1.0 + ball_radius_m * behind_ball_share / depth_m);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

// 回傳正的在火焰裡面。size_share 越小，那一層越短越細。
float flame_inside(float size_share, float wobble) {
	float along = back_radii / (shown_length_radii * size_share);
	float width = flame_width_radii * mix(size_share, 1.0, 0.15) * (1.0 - pow(along, 1.4));
	return width - abs(side_radii + wobble * min(along, 1.0));
}

float soft_edge(float inside) {
	return clamp(inside / max(fwidth(inside), 0.0001) + 0.5, 0.0, 1.0);
}

void fragment() {
	float run = flicker_progress * flicker_speed;
	// 左右兩邊錯開一點，火舌才不會像一條整齊的波浪。
	float side_phase = side_radii * 1.3;
	float wobble = 0.42 * sin(back_radii * 1.7 - run + side_phase);
	wobble += 0.24 * sin(back_radii * 3.1 - run * 1.6 + side_phase * 2.0);
	float outer = soft_edge(flame_inside(1.0, wobble));
	float middle = soft_edge(flame_inside(0.64, wobble));
	float core = soft_edge(flame_inside(0.3, wobble));
	if (outer < 0.01) {
		discard;
	}
	ALBEDO = mix(mix(outer_color.rgb, middle_color.rgb, middle), core_color.rgb, core);
	ALPHA = outer * outer_alpha;
}
