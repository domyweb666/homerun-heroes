shader_type spatial;
// 角色和球的卡通上色：顏色照模型原本的貼圖和底色，打光只分亮暗兩階。
// 原本的貼圖和底色由球場那一層（field_view.gd）從模型的材質讀出來填進來。

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, hint_default_white;

#include "res://features/batting/toon_light.gdshaderinc"

void fragment() {
	ALBEDO = albedo_color.rgb * texture(albedo_texture, UV).rgb;
}
