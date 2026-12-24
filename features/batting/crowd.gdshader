shader_type spatial;
// 看台的觀眾：沿用球場模型原本的貼圖，慶祝時把貼圖往上推，一直排一直排錯開，看起來就是大家在跳。
// hop_rows 是 0 的時候跟模型原本的材質長得一樣。跳多高、跳到第幾下由慶祝動畫（celebration.gd）給。

uniform sampler2D crowd_texture : source_color, filter_linear_mipmap, repeat_enable;
// 貼圖一邊有幾個座位，照球場模型的產生腳本（art/3d/stadium/build_stadium.py）。
uniform float seats_per_side = 32.0;
uniform float hop_rows = 0.0;
uniform float hop_count = 0.0;
// 全壘打時觀眾亮手機燈，由煙火（fireworks.gd）給。0 是全關，畫面跟沒有這段時一樣。
uniform float phone_light = 0.0;
// 幾成的方塊有亮。每一塊抽到的號碼固定，成數變大時原本亮的照亮、再多亮一些。
uniform float phone_share = 0.0;
uniform vec3 phone_color : source_color = vec3(1.0, 0.93, 0.76);

// 看台切成一塊一塊，一塊最多一個人亮燈，燈才不會擠成一團。以下的單位都是座位。
const float BLOCK_SEATS = 3.0;
// 燈是一個小亮點加一圈暈。暈要小於 1，才不會被自己那一塊的邊切掉。
const float PHONE_CORE = 0.55;
const float PHONE_HALO = 0.98;
const float PHONE_HALO_STRENGTH = 0.8;
// 看台受燈光照，要比白色再亮一點才像自己在發光。
const float PHONE_BRIGHTNESS = 1.5;
// 不是同一瞬間全亮：最慢的等到淡入走了這麼多才開始亮。
const float PHONE_LATEST_START = 0.5;

float calc_lot(vec2 cell) {
	return fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
}

// 這一直排的人現在跳到幾排座位高。
float calc_hop(float seat_column) {
	float start_offset = fract(sin(seat_column * 12.9898) * 43758.5453);
	return abs(sin((hop_count + start_offset) * PI)) * hop_rows;
}

// 某一塊的手機燈照到這一點有多亮。seats_per_px 是畫面一個像素跨幾個座位。
float calc_block_glow(vec2 block, vec2 seat_position, float seats_per_px) {
	float lot = calc_lot(block);
	if (lot >= phone_share) {
		return 0.0;
	}
	float row_lot = calc_lot(block + 0.5);
	vec2 holder = block * BLOCK_SEATS + vec2(1.5, 1.0 + row_lot);
	// 人跳起來燈跟著上去。
	holder.y -= calc_hop(floor(holder.x));
	float away = distance(seat_position, holder);
	// 亮點的邊至少糊一個像素，鏡頭一動才不會一亮一暗。
	float blur = max(seats_per_px, 0.2) * 0.5;
	float core = 1.0 - smoothstep(PHONE_CORE - blur, PHONE_CORE + blur, away);
	float halo = max(1.0 - away / PHONE_HALO, 0.0);
	float start = lot / phone_share * PHONE_LATEST_START;
	float fade = smoothstep(start, start + 1.0 - PHONE_LATEST_START, phone_light);
	// 座位縮到比像素小時照比例變暗。
	return max(core, halo * halo * PHONE_HALO_STRENGTH) * fade / max(seats_per_px, 1.0);
}

void fragment() {
	float hop = calc_hop(floor(UV.x * seats_per_side));
	// 每一直排往上推的量不一樣，直接取樣的話接縫會挑錯縮圖層級、閃一條線，所以照沒推之前的座標挑。
	vec2 hopped_uv = UV + vec2(0.0, hop / seats_per_side);
	ALBEDO = textureGrad(crowd_texture, hopped_uv, dFdx(UV), dFdy(UV)).rgb;
	if (phone_light > 0.0) {
		vec2 seat_position = UV * seats_per_side;
		vec2 footprint = max(abs(dFdx(UV)), abs(dFdy(UV))) * seats_per_side;
		float seats_per_px = max(footprint.x, footprint.y);
		// 下面那一塊的人跳起來，燈會跑到這一塊來。
		vec2 block = floor(seat_position / BLOCK_SEATS);
		float glow = max(
			calc_block_glow(block, seat_position, seats_per_px),
			calc_block_glow(block + vec2(0.0, 1.0), seat_position, seats_per_px)
		);
		ALBEDO = mix(ALBEDO, phone_color * PHONE_BRIGHTNESS, glow);
	}
	ROUGHNESS = 1.0;
}
