shader_type spatial;
// 一發煙火，畫在一片正方形上：一圈水滴形的火花往外射，長短、兩個顏色交錯，黑邊、白芯，最後縮到不見。
// 形狀全部算出來，邊是利的，不是一團糊光。炸到哪由慶祝動畫（celebration.gd）給。
render_mode unshaded, cull_disabled, depth_draw_never;

uniform vec4 outline_color : source_color = vec4(0.05, 0.05, 0.08, 1.0);
uniform float petal_count = 14.0;
// 下面的長度都用「正方形邊長的一半」當 1。
uniform float long_reach = 0.9;
uniform float short_reach = 0.58;
uniform float petal_width = 0.075;
uniform float outline_width = 0.028;
instance uniform vec4 long_color : source_color = vec4(1.0, 0.82, 0.1, 1.0);
instance uniform vec4 short_color : source_color = vec4(1.0, 0.3, 0.35, 1.0);
// 0 剛炸開，1 全部縮掉。
instance uniform float burst_progress = 0.0;

void fragment() {
	vec2 offset = (UV - vec2(0.5)) * 2.0;
	float sector_rad = TAU / petal_count;
	float sector = atan(offset.y, offset.x) / sector_rad;
	float petal_index = floor(sector + 0.5);
	float petal_angle_rad = (sector - petal_index) * sector_rad;
	// 這一點在自己那根火花上的位置：x 沿著火花往外，y 是偏離中線多遠。
	vec2 petal_position = length(offset) * vec2(cos(petal_angle_rad), abs(sin(petal_angle_rad)));
	bool is_long = mod(petal_index, 2.0) < 0.5;
	float reach = is_long ? long_reach : short_reach;

	// 頭先衝出去再慢下來，尾巴晚一點才跟上，火花才會先拉長再縮短。
	float head = reach * (1.0 - pow(1.0 - burst_progress, 3.0));
	float tail = head * smoothstep(0.1, 1.0, burst_progress);
	float along = clamp((petal_position.x - tail) / max(head - tail, 0.001), 0.0, 1.0);
	float shrink = 1.0 - smoothstep(0.6, 1.0, burst_progress);
	// 頭粗尾細才像水滴。
	float half_width = petal_width * shrink * mix(0.25, 1.0, along);
	float nearest = mix(tail, head, along);
	float edge_distance = distance(petal_position, vec2(nearest, 0.0)) - half_width;

	float softness = fwidth(length(offset));
	float outline = outline_width * shrink;
	float is_petal = 1.0 - smoothstep(-softness, softness, edge_distance);
	float is_core = 1.0 - smoothstep(-softness, softness, edge_distance + half_width * 0.55);
	vec3 petal_color = is_long ? long_color.rgb : short_color.rgb;
	ALBEDO = mix(outline_color.rgb, mix(petal_color, vec3(1.0), is_core), is_petal);
	ALPHA = (1.0 - smoothstep(-softness, softness, edge_distance - outline)) * step(0.001, shrink);
}
