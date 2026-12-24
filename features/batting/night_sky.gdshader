shader_type sky;
// 夜空：底色漸層，上面疊一張預先畫好的星星。月亮、行星、城市是 3D 模型，見 night_backdrop.gdshader。
// 全部不會動。多米 2026-12-24 說天上飛的東西晃得煩，所以這裡不准用 TIME，也不准做會閃的星星。
// 圖是 art/3d/backdrop/bake_stars.py 產生的，灰階，越白越亮。用圖不當場算：每個點只查一次，
// 而且星星只有一兩個像素大，靠縮圖層級平均，鏡頭震動時才不會一亮一暗。

uniform vec4 top_color : source_color;
uniform vec4 horizon_color : source_color;
uniform float curve = 0.2;
uniform vec4 ground_color : source_color;
uniform float ground_curve = 0.02;
// 每一局的夜色，由煙火（fireworks.gd）給。night_mix 是 0 就是上面原本的深藍。
uniform float night_mix = 0.0;
uniform vec3 night_top_color : source_color = vec3(0.0);
uniform vec3 night_horizon_color : source_color = vec3(0.0);
uniform sampler2D stars : filter_linear_mipmap, repeat_disable;

// 圖蓋住天空的哪一塊，要跟 bake_stars.py 的 CORNER、SPAN 一樣。
// 單位是「往右幾成、往上幾成」（除以往前的距離），跟 hit_flight.gd 的視線座標同一種。
const vec2 STARS_CORNER = vec2(-0.4, 0.14);
const vec2 STARS_SPAN = vec2(0.8, 0.4);
// 星星的顏色，已經換成線性的數字。
const vec3 STAR_COLOR = vec3(0.342, 0.448, 0.888);
// 除數不能是 0。鏡頭不會往後看，那一半隨便算都行。
const float MIN_FORWARD = 0.01;
// 夜空很暗，漸層會看到一圈一圈，加一點固定不動的細點蓋掉。畫法跟 Godot 內建天空的一樣，換天空前後才會同色。
const vec3 DITHER_WAVE = vec3(0.06711056, 0.00583715, 52.9829189);
const float DITHER_STRENGTH = 1.0 / 255.0;

vec3 calc_dither(vec2 screen_px) {
	float noise = fract(DITHER_WAVE.z * fract(dot(screen_px, DITHER_WAVE.xy))) * 2.0 - 1.0;
	return vec3(noise, -noise, noise) * DITHER_STRENGTH;
}

void sky() {
	// 0 是地平線，1 是頭頂正上方，負的是地平線以下。
	float height = 1.0 - acos(clamp(EYEDIR.y, -1.0, 1.0)) / (PI * 0.5);
	bool is_ground = height < 0.0;
	float away = 1.0 - pow(1.0 - abs(height), 1.0 / (is_ground ? ground_curve : curve));
	COLOR = mix(horizon_color.rgb, is_ground ? ground_color.rgb : top_color.rgb, away);
	// 反射用的那一份天空只要原本的底色，球場和人物的亮度才不會因為換了夜色而變。
	if (!AT_CUBEMAP_PASS) {
		vec3 night_color = mix(night_horizon_color, night_top_color, away);
		// 地平線以下不換：球場模型的接縫有幾個針孔會透出底下的天空，換了場上會冒出別的顏色的點。
		float amount = is_ground ? 0.0 : night_mix;
		COLOR = mix(COLOR, night_color, amount);
		vec2 sight = EYEDIR.xy / max(-EYEDIR.z, MIN_FORWARD);
		// 鏡頭抬頭、繞到旁邊時會看到圖外面，把圖倒過來一張接一張。
		vec2 stars_uv = 1.0 - abs(1.0 - mod((sight - STARS_CORNER) / STARS_SPAN, 2.0));
		COLOR = mix(COLOR, STAR_COLOR, texture(stars, vec2(stars_uv.x, 1.0 - stars_uv.y)).r);
	}
	COLOR += calc_dither(FRAGCOORD.xy);
}
