shader_type spatial;
// 草地：外野和界外照世界座標畫深淺條紋，內野是單色。打光跟角色同一套兩階。
// 球場模型的亮草、暗草兩個材質都換成這一個，條紋只由這裡決定（模型自己那套條紋不再用）。
// 兩種草色由球場那一層（field_view.gd）從模型原本的材質讀出來填進來。

uniform vec4 light_grass_color : source_color = vec4(1.0);
uniform vec4 dark_grass_color : source_color = vec4(1.0);
// 下面四個照球場模型的尺寸（art/3d/stadium/README.md）：條紋寬、投手丘中心、內野紅土外緣、本壘板尖角。
uniform float stripe_width_m = 5.0;
uniform vec2 mound_center_m = vec2(0.0, -17.8);
uniform float infield_radius_m = 29.0;
uniform float home_apex_z_m = 0.45;

varying vec3 world_position_m;

#include "res://features/batting/toon_light.gdshaderinc"

void vertex() {
	world_position_m = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// 條紋順著本壘到中外野的方向，中線上那一條是亮的。
	float stripe_index = floor(world_position_m.x / stripe_width_m + 0.5);
	float is_dark_stripe = mod(stripe_index, 2.0);
	bool is_fair = home_apex_z_m - world_position_m.z > abs(world_position_m.x);
	bool is_infield = is_fair && distance(world_position_m.xz, mound_center_m) < infield_radius_m;
	float dark_share = is_infield ? 0.0 : is_dark_stripe;
	ALBEDO = mix(light_grass_color.rgb, dark_grass_color.rgb, dark_share);
}
