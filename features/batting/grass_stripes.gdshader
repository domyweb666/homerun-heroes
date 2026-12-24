shader_type spatial;
// 草地：內外野都照世界座標畫深淺直條紋，再疊上夜間燈光的亮區和紅土邊的切邊。打光跟角色同一套兩階。
// 球場模型的亮草、暗草兩個材質都換成這一個，條紋只由這裡決定（模型自己那套條紋不再用）。
// 兩種草色由球場那一層（field_view.gd）從模型原本的材質讀出來填進來。
// 條紋和亮區是照位置算的色塊，上面再疊一張很淡的草撮筆觸。全部不會動：球要飛過這片草，花紋不能搶過球。

uniform vec4 light_grass_color : source_color = vec4(1.0);
uniform vec4 dark_grass_color : source_color = vec4(1.0);
// 條紋順著本壘到中外野的方向，中線上那一條是亮的。
uniform float stripe_width_m = 5.0;
// 條紋只用到兩種草色差距的這麼多，再深就會搶過好球帶的白線。
uniform float stripe_strength = 0.85;
// 離鏡頭這麼遠開始變淡，到最遠只剩 stripe_far_strength，外野深處才不會花。
uniform float stripe_fade_start_m = 50.0;
uniform float stripe_fade_end_m = 120.0;
uniform float stripe_far_strength = 0.35;

// 燈光亮區：以內野中間為圓心的橢圓，由裡到外三階，像球場的燈打在場中央。
uniform vec2 light_center_m = vec2(0.0, -11.0);
uniform vec2 light_pool_radius_m = vec2(5.0, 13.0);
// 第二階的範圍是第一階的幾倍。
uniform float middle_ring_scale = 2.6;
// 兩階交界留這麼寬的過渡（占半徑的比例），只為了不出鋸齒。
uniform float step_softness = 0.12;
uniform vec3 pool_tint = vec3(1.28, 1.22, 1.06);
uniform vec3 middle_tint = vec3(0.92, 0.97, 1.0);
// 最外面那一階偏暗偏藍，跟夜空同一個方向。
uniform vec3 outer_tint = vec3(0.50, 0.62, 0.95);

// 草皮切邊：草跟紅土交界，草這一側一圈比較深的綠，等於替地面的形狀描邊。
uniform float edge_width_m = 0.35;
uniform vec3 edge_tint = vec3(0.50, 0.58, 0.62);

// 草撮筆觸的貼圖：灰階，中間灰是沒有草，越黑越深、越白越亮。分成 tuft_strip_count 條，每條的草撮不碰上下邊。
uniform sampler2D tuft_texture : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform vec3 tuft_dark_tint = vec3(0.62, 0.71, 0.78);
uniform vec3 tuft_light_tint = vec3(1.34, 1.19, 1.08);
// 同一張貼圖疊兩層：大撮的一層、小撮的一層，兩層的條高湊不整，才不會排成一列一列。
// 條高換算成「立在地上的草」有幾公尺。
uniform float big_strip_height_m = 0.34;
uniform float small_strip_height_m = 0.19;
uniform float tuft_strip_count = 4.0;
uniform vec2 tuft_texture_size_px = vec2(2048.0, 512.0);
// 草撮越遠畫得越大，不然外野的草比一個像素還小：離鏡頭這麼遠時是眼前的兩倍大，再遠再大。
uniform float tuft_double_distance_m = 24.0;
// 鏡頭幾乎貼著地看，草撮照平常的鏡頭預先拉長，畫面上才是立著的。
// 數字照 batting_camera.gd 的 REST_POSITION_M，鏡頭改位置這裡要一起改。寫死不讀鏡頭，鏡頭震動時草才會釘在地上。
uniform float rest_camera_height_m = 1.2;
uniform float rest_camera_z_m = 4.8;
// 離平常的鏡頭這麼遠開始變淡，到最遠還留 tuft_far_strength。
uniform float tuft_fade_start_m = 14.0;
uniform float tuft_fade_end_m = 100.0;
uniform float tuft_far_strength = 0.8;
// 好球帶後面那一塊淡一點、小撮少一點，白格線和球才清楚。範圍是平常的鏡頭往左右看的斜率，慢慢變回來，看不出邊界。
uniform float calm_slope_start = 0.03;
uniform float calm_slope_end = 0.12;
uniform float calm_big_strength = 0.6;
uniform float calm_small_strength = 0.3;
// 本壘前面那圈切邊的上緣長出密密的草尖，中間夾幾片高的，碰到深的草撮再長高一點，交界才不會是一條直線。
// 只往草地這一側長，不會蓋到紅土。高度是「立在地上的草」，片數是平常的鏡頭每單位斜率幾片。
uniform float edge_blade_height_m = 0.06;
uniform float edge_tall_blade_height_m = 0.12;
uniform float edge_tuft_height_m = 0.035;
uniform float edge_blades_per_slope = 170.0;
uniform float edge_tall_blades_per_slope = 104.0;
// 再遠的切邊只有一兩個像素寬，維持平的。
uniform float edge_ragged_start_m = 11.0;
uniform float edge_ragged_end_m = 16.0;

// 下面這些照球場模型的尺寸（art/3d/stadium/README.md），球場模型改尺寸的話這裡要一起改。
uniform float home_apex_z_m = 0.45;
uniform vec2 plate_center_m = vec2(0.0, 0.225);
uniform float home_dirt_radius_m = 4.0;
uniform vec2 mound_center_m = vec2(0.0, -17.8);
uniform float mound_radius_m = 2.7;
uniform float infield_radius_m = 29.0;
// 壘間距 27.4 的正方形，中心到壘包的距離。
uniform float base_half_diagonal_m = 19.375;
uniform float base_dirt_radius_m = 3.5;
uniform float base_path_half_width_m = 1.5;

const float SQRT_HALF = 0.70710678;
// 除數不能是 0：一個像素蓋到的範圍最小當成這麼多。
const float MIN_PIXEL_SPAN = 0.0001;
// 貼圖裡「沒有草」的灰，是 8 位元的 128。
const float TUFT_BLANK = 128.0 / 255.0;
const float MIN_TUFT_DISTANCE_M = 1.0;
// 每條左右錯開的量，用黃金比例，鄰近幾條不會對齊。
const float STRIP_SHIFT = 0.618034;
// 草尖每片的寬度當 1，高低和左右歪各自幾片輪一次。兩個跟 1 都湊不整，看不出重複。
const float EDGE_HEIGHT_RATIO = 0.2764;
const float EDGE_SWAY_RATIO = 0.3819;
// 推擠幾片寬。推太多會有幾片被拉得很寬，變成一坨圓的。
const float EDGE_SWAY_AMOUNT = 0.55;

varying vec3 world_position_m;

#include "res://features/batting/toon_light.gdshaderinc"

void vertex() {
	world_position_m = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// 一亮一暗輪流的條紋（1、-1），取這個像素蓋到的範圍裡的平均。
// 遠處一個像素蓋住好幾條時自己變成 0，不會擠成雜紋。
float calc_stripe(float stripe_index) {
	float span = max(fwidth(stripe_index), MIN_PIXEL_SPAN);
	float from = 1.0 - abs(mod(stripe_index - 0.5 * span, 2.0) - 1.0);
	float to = 1.0 - abs(mod(stripe_index + 0.5 * span, 2.0) - 1.0);
	return (to - from) / span;
}

// 離最近的紅土多遠。內野紅土是「扇形」挖掉「中間那塊方形草地」，再加上本壘、三個壘包、投手丘的圓。
float calc_dirt_distance_m(vec2 ground_m) {
	float side_m = abs(ground_m.x);
	float path_inset_m = base_path_half_width_m / SQRT_HALF;
	float wedge_m = (side_m + ground_m.y - home_apex_z_m - path_inset_m) * SQRT_HALF;
	float arc_m = distance(ground_m, mound_center_m) - infield_radius_m;
	float diamond_center_z_m = home_apex_z_m - base_half_diagonal_m;
	float inner_grass_m = (base_half_diagonal_m - path_inset_m
			- side_m - abs(ground_m.y - diamond_center_z_m)) * SQRT_HALF;
	float dirt_m = max(max(wedge_m, arc_m), inner_grass_m);
	dirt_m = min(dirt_m, distance(ground_m, plate_center_m) - home_dirt_radius_m);
	dirt_m = min(dirt_m, distance(ground_m, mound_center_m) - mound_radius_m);
	vec2 side_base_m = vec2(base_half_diagonal_m, diamond_center_z_m);
	dirt_m = min(dirt_m, distance(vec2(side_m, ground_m.y), side_base_m) - base_dirt_radius_m);
	vec2 second_base_m = vec2(0.0, diamond_center_z_m - base_half_diagonal_m);
	return min(dirt_m, distance(ground_m, second_base_m) - base_dirt_radius_m);
}

// 一格寬度裡從 0 升到 1 再降回 0。
float calc_spike(float position) {
	return 1.0 - abs(fract(position) * 2.0 - 1.0);
}

// 一排草尖有多高（0 到 1）。高高低低靠幾排寬度湊不整的尖角，不用另外查貼圖。
float calc_edge_tip(float blade) {
	// 位置先推擠一下，草尖才會有寬有窄、有的往左歪有的往右歪，不像鋸子。
	float swayed_blade = blade + EDGE_SWAY_AMOUNT * calc_spike(blade * EDGE_SWAY_RATIO);
	return calc_spike(swayed_blade) * mix(0.1, 1.0, calc_spike(swayed_blade * EDGE_HEIGHT_RATIO));
}

// 切邊上緣的草尖往草地那一側多長幾公尺。
float calc_edge_blade_m(vec2 ground_m, float tuft) {
	float distance_m = max(rest_camera_z_m - ground_m.y, MIN_TUFT_DISTANCE_M);
	float slope = ground_m.x / distance_m;
	float upright_m = max(calc_edge_tip(slope * edge_blades_per_slope) * edge_blade_height_m,
			calc_edge_tip(slope * edge_tall_blades_per_slope) * edge_tall_blade_height_m);
	upright_m += max(-tuft, 0.0) * edge_tuft_height_m;
	// 立著的高度換算成在地上要拉多長，見 rest_camera_height_m。
	return upright_m * distance_m / rest_camera_height_m
			* (1.0 - smoothstep(edge_ragged_start_m, edge_ragged_end_m, distance_m));
}

// 一層草撮：-1 是深的草葉、1 是亮的、0 是空地。每層只查一次貼圖。
// 照平常的鏡頭把地面切成一條一條，每條在畫面上一樣是正的。near_m 是把「越遠畫越大」算進去之後的距離。
float calc_tuft_layer(vec2 view_slope, float slope_per_pixel, float distance_m, float strip_height_m) {
	float near_m = distance_m / (1.0 + distance_m / tuft_double_distance_m);
	float strip = rest_camera_height_m * log(near_m) / strip_height_m;
	float strip_near_m = exp(floor(strip) * strip_height_m / rest_camera_height_m);
	// 貼圖的長寬比固定，左右重複一次的寬度從條高換算，草撮才不會變胖變瘦。
	float repeat_width_m = strip_height_m * tuft_strip_count
			* tuft_texture_size_px.x / tuft_texture_size_px.y;
	vec2 tuft_uv = vec2(
			view_slope.x * strip_near_m / repeat_width_m + floor(strip) * STRIP_SHIFT,
			-strip / tuft_strip_count);
	// 每條的縮放不一樣，交界的座標不連續，縮圖層級要自己從連續的 view_slope 算。
	float texel_span = slope_per_pixel * near_m * tuft_texture_size_px.x / repeat_width_m;
	float level = log2(max(texel_span, 1.0));
	return (textureLod(tuft_texture, tuft_uv, level).r - TUFT_BLANK) * 2.0;
}

// 大撮和小撮兩層疊起來，好球帶後面和遠處變淡。
float calc_tuft(vec2 ground_m) {
	float distance_m = max(rest_camera_z_m - ground_m.y, MIN_TUFT_DISTANCE_M);
	vec2 view_slope = vec2(ground_m.x, rest_camera_height_m) / distance_m;
	float slope_per_pixel = max(length(dFdx(view_slope)), length(dFdy(view_slope)));
	float busy = smoothstep(calm_slope_start, calm_slope_end, abs(view_slope.x));
	float big = calc_tuft_layer(view_slope, slope_per_pixel, distance_m, big_strip_height_m);
	float small = calc_tuft_layer(view_slope, slope_per_pixel, distance_m, small_strip_height_m);
	float tuft = big * mix(calm_big_strength, 1.0, busy) + small * mix(calm_small_strength, 1.0, busy);
	return clamp(tuft, -1.0, 1.0) * mix(1.0, tuft_far_strength,
			smoothstep(tuft_fade_start_m, tuft_fade_end_m, distance_m));
}

void fragment() {
	vec2 ground_m = world_position_m.xz;
	float strength = stripe_strength * mix(1.0, stripe_far_strength,
			smoothstep(stripe_fade_start_m, stripe_fade_end_m, length(VERTEX)));
	float dark_share = 0.5 - 0.5 * strength * calc_stripe(ground_m.x / stripe_width_m + 0.5);
	vec3 grass = mix(light_grass_color.rgb, dark_grass_color.rgb, dark_share);

	float reach = length((ground_m - light_center_m) / light_pool_radius_m);
	vec3 tint = mix(pool_tint, middle_tint,
			smoothstep(1.0 - step_softness, 1.0 + step_softness, reach));
	tint = mix(tint, outer_tint,
			smoothstep(1.0 - step_softness, 1.0 + step_softness, reach / middle_ring_scale));

	float tuft = calc_tuft(ground_m);
	tint *= mix(vec3(1.0), tuft < 0.0 ? tuft_dark_tint : tuft_light_tint, abs(tuft));

	float dirt_m = calc_dirt_distance_m(ground_m);
	float pixel_m = max(fwidth(dirt_m), MIN_PIXEL_SPAN);
	float inside_edge_m = edge_width_m + calc_edge_blade_m(ground_m, tuft) - dirt_m;
	float edge = clamp(inside_edge_m / max(fwidth(inside_edge_m), MIN_PIXEL_SPAN) + 0.5, 0.0, 1.0);
	// 遠處一個像素比切邊還寬，照比例變淡，不會閃。
	edge *= min(1.0, edge_width_m / pixel_m);
	ALBEDO = grass * tint * mix(vec3(1.0), edge_tint, edge);
}
