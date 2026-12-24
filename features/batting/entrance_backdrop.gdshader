shader_type spatial;
// 進場時投手背後的那一層：把球場壓暗、撞擊時的放射集中線、落下時往上刷的速度線、落雷照亮的一瞬間。
// 一片蓋滿畫面的方形，深度固定在投手背後一點，所以人和腳下的土都在它前面，不會被壓暗。
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// 比投手腳底高多少是集中線的中心，這一層在他背後多遠。
uniform float focus_height_m = 0.8;
uniform float behind_m = 2.6;
uniform vec4 dark_color : source_color = vec4(0.03, 0.02, 0.1, 1.0);
uniform vec4 flame_color : source_color = vec4(1.0);
uniform float dark : hint_range(0.0, 1.0) = 0.0;
uniform float glow : hint_range(0.0, 1.0) = 0.0;
// 集中線：0 沒有，1 全滿。越大越往中間收。
uniform float burst : hint_range(0.0, 1.0) = 0.0;
uniform float rush : hint_range(0.0, 1.0) = 0.0;
uniform float burst_count = 64.0;
uniform float rush_count = 26.0;

varying vec2 screen_position;
varying flat vec2 focus_position;

float hash(float seed) {
	return fract(sin(seed * 78.233) * 43758.5453);
}

vec4 to_clip(vec3 world_position, mat4 view, mat4 projection) {
	return projection * view * vec4(world_position, 1.0);
}

void vertex() {
	vec3 focus_position_m = MODEL_MATRIX[3].xyz + vec3(0.0, focus_height_m, 0.0);
	vec4 focus = to_clip(focus_position_m, VIEW_MATRIX, PROJECTION_MATRIX);
	vec4 behind = to_clip(focus_position_m - INV_VIEW_MATRIX[2].xyz * behind_m, VIEW_MATRIX, PROJECTION_MATRIX);
	float aspect = PROJECTION_MATRIX[0][0] / PROJECTION_MATRIX[1][1];
	POSITION = vec4(VERTEX.xy * 2.0, behind.z / behind.w, 1.0);
	screen_position = VERTEX.xy * 2.0 * vec2(1.0, aspect);
	focus_position = focus.xy / focus.w * vec2(1.0, aspect);
}

float calc_burst() {
	vec2 from_focus = screen_position - focus_position;
	float turn = (atan(from_focus.y, from_focus.x) / TAU + 0.5) * burst_count;
	float line = floor(turn);
	float start = mix(2.4, 0.75 + 0.6 * hash(line), burst);
	float reach = max(length(from_focus) - start, 0.0);
	float half_width = min(reach * 0.55, 0.12 + 0.3 * hash(line + 7.0));
	return step(abs(fract(turn) - 0.5), half_width);
}

float calc_rush() {
	float column = screen_position.x * rush_count * 0.5;
	float line = floor(column);
	float travel = screen_position.y * 0.18 - TIME * (3.0 + 2.0 * hash(line)) + hash(line + 3.0);
	float along = fract(travel);
	float half_width = 0.28 * hash(line + 11.0) * smoothstep(0.0, 0.5, along);
	return step(abs(fract(column) - 0.5), half_width) * step(along, 0.72);
}

void fragment() {
	float line = max(calc_burst() * step(0.001, burst), calc_rush() * rush);
	vec3 back = mix(dark_color.rgb, flame_color.rgb, glow);
	ALBEDO = mix(back, flame_color.rgb, line);
	ALPHA = max(max(dark, glow * 0.75), line * 0.85);
}
