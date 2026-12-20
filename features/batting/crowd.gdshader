shader_type spatial;
// 看台的觀眾：沿用球場模型原本的貼圖，慶祝時把貼圖往上推，一直排一直排錯開，看起來就是大家在跳。
// hop_rows 是 0 的時候跟模型原本的材質長得一樣。跳多高、跳到第幾下由慶祝動畫（celebration.gd）給。

uniform sampler2D crowd_texture : source_color, filter_linear_mipmap, repeat_enable;
// 貼圖一邊有幾個座位，照球場模型的產生腳本（art/3d/stadium/build_stadium.py）。
uniform float seats_per_side = 32.0;
uniform float hop_rows = 0.0;
uniform float hop_count = 0.0;

void fragment() {
	float seat_column = floor(UV.x * seats_per_side);
	float start_offset = fract(sin(seat_column * 12.9898) * 43758.5453);
	float hop = abs(sin((hop_count + start_offset) * PI)) * hop_rows;
	// 每一直排往上推的量不一樣，直接取樣的話接縫會挑錯縮圖層級、閃一條線，所以照沒推之前的座標挑。
	vec2 hopped_uv = UV + vec2(0.0, hop / seats_per_side);
	ALBEDO = textureGrad(crowd_texture, hopped_uv, dFdx(UV), dFdy(UV)).rgb;
	ROUGHNESS = 1.0;
}
