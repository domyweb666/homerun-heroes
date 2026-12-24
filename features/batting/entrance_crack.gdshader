shader_type spatial;
// 投手丘上的裂痕：照土丘的弧度往下彎，從落點往外裂開，裂口裡面發亮。
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D atlas : source_color, filter_linear;
// 圖集裡的哪一格：左上角、大小。
uniform vec4 atlas_rect = vec4(0.0, 0.5, 0.5, 0.5);
uniform vec4 flame_color : source_color = vec4(0.3, 0.7, 1.0, 1.0);
uniform float reveal : hint_range(0.0, 1.0) = 0.0;
uniform float fade : hint_range(0.0, 1.0) = 1.0;
// 土丘頂平的那一圈的半徑、從那裡到平地有多遠、有多高。照球場模型量的。
uniform float mound_top_m = 1.0;
uniform float mound_slope_m = 1.7;
uniform float mound_height_m = 0.25;

void vertex() {
	vec4 world = MODEL_MATRIX * vec4(VERTEX, 1.0);
	float down = clamp((distance(world.xz, MODEL_MATRIX[3].xz) - mound_top_m) / mound_slope_m, 0.0, 1.0);
	world.y -= mound_height_m * down * down;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * world;
}

void fragment() {
	vec4 crack = texture(atlas, atlas_rect.xy + UV * atlas_rect.zw);
	float ember = smoothstep(0.3, 0.8, crack.r);
	ALBEDO = mix(crack.rgb, mix(flame_color.rgb, vec3(1.0), 0.35), ember);
	ALPHA = crack.a * fade * step(distance(UV, vec2(0.5)), reveal * 0.72);
}
