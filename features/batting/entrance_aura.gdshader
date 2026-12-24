shader_type spatial;
// 投手身上往上竄的氣焰：站在他背後的一片，火舌一路往上跑，外面黑邊、中間本色、裡面亮，都是硬邊的色塊。
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 flame_color : source_color = vec4(0.2, 0.55, 1.0, 1.0);
uniform vec4 ink_color : source_color = vec4(0.1, 0.086, 0.188, 1.0);
// 竄多高：0 沒有，1 全滿。
uniform float power : hint_range(0.0, 1.0) = 0.0;

uniform float tongue_count = 7.0;

float hash(float seed) {
	return fract(sin(seed * 78.233) * 43758.5453);
}

// 這個位置的火舌有多高。一根火舌一個尖，各自忽高忽低。
float calc_flame_height(float side, float seed, float speed) {
	float place = side * tongue_count * 0.5 + seed;
	float tongue = floor(place);
	float peak = 1.0 - abs(fract(place) - 0.5) * 2.0;
	float jump = 0.72 + 0.28 * sin(TIME * speed + hash(tongue + seed) * TAU);
	float envelope = pow(max(1.0 - side * side, 0.0), 0.7);
	return envelope * (0.22 + 0.78 * jump * peak);
}

void vertex() {
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz));
	vec3 center = MODEL_MATRIX[3].xyz;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(center + side * VERTEX.x + vec3(0.0, VERTEX.y, 0.0), 1.0);
}

void fragment() {
	float up = 1.0 - UV.y;
	float height = up / max(power, 0.01);
	// 越上面搖得越大，火舌才會彎。
	float side = (UV.x - 0.5) * 2.0;
	side += (sin(up * 7.0 - TIME * 11.0) * 0.13 + sin(up * 15.0 - TIME * 17.0) * 0.04) * height;
	float outer = max(calc_flame_height(side * 1.12, 0.0, 13.0), 0.8 * calc_flame_height(side, 3.4, 17.0));
	float inner = calc_flame_height(side * 1.45, 1.7, 15.0) * 0.72;
	vec3 color = mix(ink_color.rgb, flame_color.rgb, step(height, outer - 0.035));
	color = mix(color, mix(flame_color.rgb, vec3(1.0), 0.55), step(height, inner));
	ALBEDO = color;
	ALPHA = step(height, outer) * step(0.02, power);
}
