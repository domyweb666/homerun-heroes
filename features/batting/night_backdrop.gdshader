shader_type spatial;
// 球場後面的月亮、行星、城市：跟角色一樣分階打光、硬邊，描邊已經做在模型裡。
// 光固定從右上方打過去，不吃場上的燈，所以不影響球場和人物。全部不會動，這裡不准用 TIME。
// 模型是 art/3d/backdrop/build_backdrop.py 產生的，頂點帶哪些資料寫在那支檔頭。
render_mode unshaded, shadows_disabled;

// 每一局的夜色，由煙火（fireworks.gd）給，跟天空一起換。night_mix 是 0 就是模型原本的顏色。
uniform float night_mix = 0.0;
uniform vec3 night_scenery_color : source_color = vec3(0.0);

// 要跟 build_backdrop.py 的 LIGHT_FROM 一樣，光環和行星互相遮住的影子是照它算的。
const vec3 LIGHT_FROM = vec3(0.62, 0.58, 0.42);
// 三階：亮面、半亮、暗面。暗面偏藍紫，不是單純變黑。
const float LIT_EDGE = 0.34;
const float DARK_EDGE = 0.04;
const vec3 HALF_TINT = vec3(0.60, 0.60, 0.74);
const vec3 DARK_TINT = vec3(0.27, 0.27, 0.44);
// 整個背景壓暗一點，高飛的球、全壘打的球從前面經過才看得清楚。
const float BACKDROP_GAIN = 0.80;
// 月亮和行星的邊緣光，跟角色一樣是硬邊的一條。
const vec3 RIM_FROM = vec3(0.62, 0.74, -0.25);
const float RIM_EDGE = 0.60;
const float RIM_SIDE_EDGE = 0.50;
const float RIM_GAIN = 1.45;
// 頂點 UV2.y 是哪一種東西。
const float KIND_WALL_MAX = 0.5;
const float KIND_ROUND_MIN = 1.5;
// 換夜色時染多少，留一點原本的顏色，行星才不會整顆變成單色。
const float DYE_SHARE = 0.72;
const float DYE_GAIN = 1.35;
const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);
// 窗戶：一格的中間這麼大一塊，幾成有亮。
const vec2 WINDOW_HALF = vec2(0.30, 0.31);
const float WINDOW_LIT_SHARE = 0.28;
const float WINDOW_BRIGHT_SHARE = 0.08;
const vec3 WINDOW_COLOR = vec3(0.34, 0.20, 0.07);
const vec3 WINDOW_BRIGHT_COLOR = vec3(0.56, 0.35, 0.13);
const float WINDOW_OFF_TINT = 0.55;
// 除數不能是 0：一個像素蓋到的範圍最小當成這麼多。
const float MIN_PIXEL_SPAN = 0.0001;

varying vec3 world_normal;
varying vec3 world_position;

void vertex() {
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 to_linear(vec3 color) {
	return mix(color / 12.92, pow((color + 0.055) / 1.055, vec3(2.4)), step(0.04045, color));
}

// 過了門檻就全亮，交界只留一個像素寬，跟 toon.gdshader 同一種邊。
float calc_hard_step(float edge, float value) {
	float half_span = max(fwidth(value) * 0.75, MIN_PIXEL_SPAN);
	return smoothstep(edge - half_span, edge + half_span, value);
}

float calc_lot(vec2 cell) {
	return fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
}

// 這一點有幾成在窗戶裡。邊緣照像素大小糊開，鏡頭震動時窗戶才不會一亮一暗。
float calc_window(vec2 grid) {
	vec2 away = abs(fract(grid) - 0.5) - WINDOW_HALF;
	vec2 span = max(fwidth(grid), vec2(MIN_PIXEL_SPAN));
	vec2 inside = clamp(0.5 - away / span, 0.0, 1.0);
	return inside.x * inside.y;
}

void fragment() {
	vec3 color = to_linear(COLOR.rgb);
	vec3 normal = normalize(world_normal);
	float window = 0.0;
	vec3 window_color = vec3(0.0);
	if (UV2.y < KIND_WALL_MAX || UV2.y > KIND_ROUND_MIN) {
		float toward = dot(normal, normalize(LIGHT_FROM));
		float shade = calc_hard_step(0.0, UV2.x);
		float is_lit = calc_hard_step(LIT_EDGE, toward) * shade;
		float is_half = calc_hard_step(DARK_EDGE, toward) * shade;
		color *= mix(mix(DARK_TINT, HALF_TINT, is_half), vec3(1.0), is_lit) * BACKDROP_GAIN;
		if (UV2.y > KIND_ROUND_MIN) {
			vec3 to_eye = normalize(CAMERA_POSITION_WORLD - world_position);
			float rim = calc_hard_step(RIM_EDGE, 1.0 - dot(normal, to_eye));
			rim *= calc_hard_step(RIM_SIDE_EDGE, dot(normal, normalize(RIM_FROM)));
			color *= mix(1.0, RIM_GAIN, rim);
		}
	}
	if (UV.x >= 0.0 && UV.y >= 0.0) {
		window = calc_window(UV);
		float lot = calc_lot(floor(UV));
		window_color = color * WINDOW_OFF_TINT;
		if (lot < WINDOW_LIT_SHARE) {
			window_color = lot < WINDOW_BRIGHT_SHARE ? WINDOW_BRIGHT_COLOR : WINDOW_COLOR;
		}
	}
	vec3 dyed = dot(color, LUMA) * DYE_GAIN * night_scenery_color;
	// 亮著的窗戶不染，每一局都是黃光。
	color = mix(color, dyed, night_mix * DYE_SHARE);
	ALBEDO = mix(color, window_color, window);
}
