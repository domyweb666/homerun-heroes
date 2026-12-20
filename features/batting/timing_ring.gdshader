shader_type spatial;
// 貼在好球帶平面上的圓環：時機圓環和落點標記的圓都用這個。
// 照參考錄影：半透明的一圈光，最外面最亮，往圓心慢慢淡掉，看得到後面的草地和球。
// 畫在一片正方形上，半徑和線寬用「正方形邊長的幾成」算，實際多大由那片正方形的大小決定。
// 不比深度：圓環是提示，被打者或球棒擋住就看不到時機了。
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never;

// 亮邊的外側只留一點點過渡，圓環多大才看得準。
const float OUTER_SOFT_SHARE = 0.25;

uniform vec4 ring_color : source_color = vec4(1.0);
// 最亮的那一圈在哪裡。
uniform float radius_uv = 0.4;
// 從最亮的地方往圓心淡到看不見要多寬。
uniform float width_uv = 0.04;
// 圓裡面要不要鋪一層淡的底色，0 是空心。
uniform float fill_alpha = 0.0;

void fragment() {
	float from_rim_uv = length(UV - vec2(0.5)) - radius_uv;
	float outer_uv = max(width_uv * OUTER_SOFT_SHARE, fwidth(from_rim_uv));
	float inner = clamp(1.0 + from_rim_uv / width_uv, 0.0, 1.0);
	float outer = 1.0 - smoothstep(0.0, outer_uv, from_rim_uv);
	float band = inner * inner * outer;
	ALBEDO = mix(ring_color.rgb, vec3(1.0), 0.35 * band * band);
	ALPHA = ring_color.a * max(band, fill_alpha * outer);
}
