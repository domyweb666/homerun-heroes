shader_type spatial;
// 投來的球自己的黑邊。球會被拉成橢圓，黑邊要在拉完之後才往外撐，四周才會一樣粗；
// 角色用的 outline.gdshader 是拉之前撐的，用在橢圓上兩頭會比較厚。
render_mode unshaded, cull_front, world_vertex_coords;

uniform vec4 outline_color : source_color = vec4(0.05, 0.05, 0.08, 1.0);
uniform float outline_width_m = 0.011;

void vertex() {
	VERTEX += normalize(NORMAL) * outline_width_m;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
