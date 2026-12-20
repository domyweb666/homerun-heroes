shader_type spatial;
// 彩帶：一片長方形紙片，黑邊、單色，邊飛邊翻。顏色和翻到幾度由粒子給。
render_mode unshaded, cull_disabled;

uniform vec4 outline_color : source_color = vec4(0.05, 0.05, 0.08, 1.0);
// 黑邊佔紙片寬、高各幾成。紙片是長的，兩個方向分開給，邊看起來才一樣粗。
uniform vec2 outline_uv = vec2(0.16, 0.09);

void vertex() {
	// INSTANCE_CUSTOM.x 是粒子轉到幾度。同一個角度拿來轉兩個軸，紙片才會翻面，不會只像風車一樣轉。
	float angle_rad = INSTANCE_CUSTOM.x;
	float tumble_rad = angle_rad * 0.7;
	mat3 spin = mat3(
		vec3(cos(angle_rad), sin(angle_rad), 0.0),
		vec3(-sin(angle_rad), cos(angle_rad), 0.0),
		vec3(0.0, 0.0, 1.0)
	);
	mat3 tumble = mat3(
		vec3(1.0, 0.0, 0.0),
		vec3(0.0, cos(tumble_rad), sin(tumble_rad)),
		vec3(0.0, -sin(tumble_rad), cos(tumble_rad))
	);
	VERTEX = spin * tumble * VERTEX;
}

void fragment() {
	vec2 edge_distance_uv = min(UV, 1.0 - UV);
	vec2 is_inside = step(outline_uv, edge_distance_uv);
	// 粒子的顏色沒有先換成算光用的數值，直接用會變淡、紅的變粉紅，所以在這裡換。
	vec3 paper_color = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = mix(outline_color.rgb, paper_color, is_inside.x * is_inside.y);
}
