shader_type spatial;
// 一發煙火。每一片小長條是一顆火星的光尾，位置照「炸開、被空氣擋慢、往下掉」算出來，尾巴沿著走過的路彎下去。
// 編號 0 是炸開的閃光，1 是升空的尾巴，其他是火星。什麼時候炸由煙火（fireworks.gd）給。
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, shadows_disabled;

const int STYLE_PEONY = 1;
const int STYLE_WILLOW = 2;
const int STYLE_RING = 3;

uniform float spark_count = 96.0;
// 公尺。
uniform float spark_width_m = 0.56;
uniform float rise_height_m = 26.0;
uniform float brightness = 1.5;
// 下面的長度都用煙火的半徑當 1。
uniform float flash_radius = 1.15;
// 0 菊花（長尾巴）、1 牡丹（短尾巴、內外兩層）、2 垂柳（往下掛）、3 光環（一圈加一顆心）。
instance uniform int style = 0;
instance uniform vec4 outer_color : source_color = vec4(1.0, 0.8, 0.1, 1.0);
instance uniform vec4 inner_color : source_color = vec4(1.0, 0.3, 0.3, 1.0);
instance uniform float life_sec = 1.0;
instance uniform float size_scale = 1.0;
// 0 是炸開那一刻，負的是還在升空。
instance uniform float age_sec = 0.0;

varying vec3 glow_color;
varying float glow_alpha;
varying flat int part;

float hash(float seed) {
	return fract(sin(seed * 78.233) * 43758.5453);
}

// 火星炸開之後第幾秒在哪裡。
vec2 calc_spark_position(vec2 velocity, float drag, float fall, float time_sec) {
	float travelled = (1.0 - exp(-drag * time_sec)) / (1.0 - exp(-drag));
	return velocity * travelled - vec2(0.0, fall * time_sec * time_sec);
}

vec2 calc_rise_position(float time_sec, float height) {
	float remaining = clamp(-time_sec / 0.3, 0.0, 1.0);
	return vec2(sin(remaining * 9.0) * 0.03, -height * remaining);
}

void vertex() {
	float along = UV.x;
	float side = UV.y - 0.5;
	float spark = float(INSTANCE_ID) - 2.0;
	float radius_m = length(MODEL_MATRIX[1].xyz) * size_scale;
	float seed = spark + MODEL_MATRIX[3].x * 3.7;
	part = min(INSTANCE_ID, 2);
	vec2 place = vec2(0.0);

	if (INSTANCE_ID == 0) {
		place = (UV - vec2(0.5)) * 2.0 * flash_radius;
		glow_color = mix(outer_color.rgb, vec3(1.0), 0.35);
		glow_alpha = step(0.0, age_sec) * (exp(-age_sec * 18.0) * 0.9 + 0.16 * exp(-age_sec * 3.0));
	} else if (INSTANCE_ID == 1) {
		float height = rise_height_m / radius_m;
		float time_sec = age_sec - along * 0.12;
		place = calc_rise_position(time_sec, height);
		place.x += side * spark_width_m * 1.3 / radius_m * (1.0 - along * 0.7);
		glow_color = mix(vec3(1.0, 0.95, 0.8), outer_color.rgb, along);
		glow_alpha = (1.0 - along) * step(age_sec, 0.03);
	} else {
		// 平均撒在一顆球面上，看起來才是立體的球，不是一圈。
		float height_share = 1.0 - 2.0 * (spark + 0.5) / spark_count;
		float turn = spark * 2.39996 + hash(seed) * 0.5;
		vec2 direction = vec2(cos(turn) * sqrt(1.0 - height_share * height_share), height_share);
		float reach = 0.88 + 0.16 * hash(seed + 5.0);
		float trail_sec = 0.24;
		float drag = 4.5;
		float fall = 0.42;
		bool is_inner = false;
		if (style == STYLE_PEONY) {
			is_inner = mod(spark, 3.0) < 1.0;
			reach *= is_inner ? 0.5 : 1.0;
			trail_sec = 0.13;
			drag = 5.5;
		} else if (style == STYLE_WILLOW) {
			trail_sec = 0.42;
			fall = 1.0;
			reach *= 0.55 + 0.45 * hash(seed + 9.0);
		} else if (style == STYLE_RING) {
			is_inner = spark < spark_count * 0.35;
			float ring_turn = spark / (spark_count * 0.65) * TAU;
			vec2 ring = vec2(cos(ring_turn), sin(ring_turn) * 0.42);
			direction = is_inner ? direction * 0.42 : mat2(vec2(0.9, 0.35), vec2(-0.35, 0.9)) * ring;
			reach = is_inner ? reach : 1.0;
			trail_sec = 0.1;
		}
		float time_sec = max(age_sec - along * trail_sec, 0.0);
		vec2 velocity = direction * reach;
		place = calc_spark_position(velocity, drag, fall, time_sec);
		vec2 ahead = calc_spark_position(velocity, drag, fall, time_sec + 0.01) - place;
		vec2 across = normalize(vec2(-ahead.y, ahead.x) + vec2(0.00001, 0.0));
		// 頭尖一點、尾巴收細。
		float taper = smoothstep(-0.06, 0.08, along) * (1.0 - 0.75 * along);
		place += across * side * spark_width_m / radius_m * taper;

		float burnt = age_sec / life_sec;
		float fade = 1.0 - smoothstep(0.5 + 0.3 * hash(seed + 2.0), 1.0, burnt);
		// 快熄的時候一閃一閃。
		float blink = step(0.45, hash(seed + floor(age_sec * 24.0) * 7.0));
		fade *= mix(1.0, blink * 1.5, smoothstep(0.45, 0.7, burnt));
		vec3 base_color = is_inner ? inner_color.rgb : outer_color.rgb;
		vec3 tail_color = is_inner ? outer_color.rgb : inner_color.rgb;
		glow_color = mix(base_color, tail_color, smoothstep(0.25, 1.0, along));
		glow_color = mix(glow_color, vec3(1.0), (1.0 - smoothstep(0.0, 0.3, along)) * 0.6);
		glow_alpha = step(0.0, age_sec) * fade * pow(1.0 - along, 1.2);
		// 剛炸開全部疊在一起，亮度相加會白成一坨，先壓暗再放亮。
		glow_alpha *= mix(0.3, 1.0, smoothstep(0.0, 0.22, age_sec));
	}
	VERTEX = vec3(place * size_scale, 0.0);
}

void fragment() {
	float shape = 1.0 - pow(abs(UV.y - 0.5) * 2.0, 2.0);
	if (part == 0) {
		shape = pow(max(1.0 - length(UV - vec2(0.5)) * 2.0, 0.0), 2.0);
	}
	ALBEDO = glow_color * brightness;
	ALPHA = clamp(shape * glow_alpha, 0.0, 1.0);
}
