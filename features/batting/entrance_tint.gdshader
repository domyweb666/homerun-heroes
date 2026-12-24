shader_type spatial;
// 圖集裡的特效染色：黑邊留著，灰的地方是這位投手的顏色，白的地方亮到接近白，看起來才是「中間最燙」。
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D atlas : source_color, filter_linear;
// 圖集裡的哪一格：左上角、大小。
uniform vec4 atlas_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 flame_color : source_color = vec4(1.0);
// 白的地方有多白。
uniform float hot_share : hint_range(0.0, 1.0) = 0.85;

void fragment() {
	vec4 picture = texture(atlas, atlas_rect.xy + UV * atlas_rect.zw);
	float hot = smoothstep(0.7, 0.9, picture.r);
	float ink = smoothstep(0.1, 0.5, picture.r);
	vec3 body = mix(picture.rgb, flame_color.rgb, ink);
	ALBEDO = mix(body, mix(flame_color.rgb, vec3(1.0), hot_share), hot);
	ALPHA = picture.a;
}
