class_name PitchSpeed
extends RefCounted
## 回答三件事：「這一種球飛幾秒」、「畫面上顯示幾公里」、「這一輪投到第幾球要變多快」。
## 球怎麼飛、現在在哪在 PitchPath。2026-12-24 從那裡拆出來的，一樣只做計算。

# 飛行秒數照參考錄影量的：慢的球從出手到本壘約 0.93 秒，中等的約 0.73 秒，快的取 0.6 秒，滑球取快速球和曲球中間。
# 判定窗口是全程的 14%，球越快，換成時間越短。特殊球都不比快速球快。最慢的是高吊球，變速球是普通球裡最慢的。
const DURATIONS_SEC: Dictionary[PitchPath.PitchType, float] = {
	PitchPath.PitchType.FASTBALL: 0.6,
	PitchPath.PitchType.CURVEBALL: 0.73,
	PitchPath.PitchType.CHANGEUP: 0.93,
	PitchPath.PitchType.SLIDER: 0.66,
	PitchPath.PitchType.KNUCKLEBALL: 0.9,
	PitchPath.PitchType.SPIRAL_BALL: 0.75,
	PitchPath.PitchType.CLONE_BALL: 0.7,
	PitchPath.PitchType.STOP_BALL: 0.82,
	PitchPath.PitchType.HIDDEN_BALL: 0.8,
	PitchPath.PitchType.ROCKET_BALL: 0.78,
	PitchPath.PitchType.BOUNCE_BALL: 0.85,
	PitchPath.PitchType.LOB_BALL: 1.0,
	PitchPath.PitchType.LIGHTNING_BALL: 0.72,
	PitchPath.PitchType.BOOMERANG_BALL: 0.8,
}
# 畫面上顯示的球速。每一種球固定一個數字，飛得越久的數字越小。
const SPEEDS_KMH: Dictionary[PitchPath.PitchType, int] = {
	PitchPath.PitchType.FASTBALL: 150,
	PitchPath.PitchType.CURVEBALL: 132,
	PitchPath.PitchType.CHANGEUP: 100,
	PitchPath.PitchType.SLIDER: 141,
	PitchPath.PitchType.KNUCKLEBALL: 104,
	PitchPath.PitchType.SPIRAL_BALL: 129,
	PitchPath.PitchType.CLONE_BALL: 136,
	PitchPath.PitchType.STOP_BALL: 118,
	PitchPath.PitchType.HIDDEN_BALL: 121,
	PitchPath.PitchType.ROCKET_BALL: 124,
	PitchPath.PitchType.BOUNCE_BALL: 113,
	PitchPath.PitchType.LOB_BALL: 90,
	PitchPath.PitchType.LIGHTNING_BALL: 133,
	PitchPath.PitchType.BOOMERANG_BALL: 121,
}
# 前七位投手的球只有表上的這麼快，照上場順序，第八位起照表。第一次玩的人才過得了第一位、看得到商店，也有機會打贏第一位王牌。
# 第二位的折扣比第一位多，因為表上的倍率一直在升；乘完之後前兩位差不多快，第三位加快。
# 第四位原本就是全速，一次快兩成，又剛好開始投特殊球，多米打到那裡覺得突然變超難（2026-12-28）。
# 現在第四位跟第三位差不多快，之後每位快半成多，到第八位才全速。
# 用 art/arena/tools/score_rate.gd 調的（2026-12-24，玩家誤差是假設值，數字見 .vibe/玩法規劃-比分制.md）。
# 再放慢的話，會挑卡的一般玩家打贏第一位王牌會超過八成。
const EARLY_PITCHER_SPEED_SHARES: Array[float] = [0.8, 0.75, 0.87, 0.84, 0.87, 0.91, 0.95]
# 投完幾球時快幾倍，中間直線內插。球數照倍數排，不等距：撐 5 球的新手和撐 100 球的高手，各自都感覺得到一路變快。
# 第一球就比原速快三成、前 30 球爬最陡（多米 2026-12-21：「目前感覺起來還是太簡單」），用模擬玩家量過。
# 最後一點放在沒人打得到的地方，玩得到的範圍裡難度才會一直升（方法見 E:/無限難度研究/開局就難的難度調法.md）。
# 最後一點是硬上限，抽到快的球也不超過它：再快，快速球的整個打中窗口就剩不到兩格半，全壘打的下限（TimingJudge.HOME_RUN_MIN_SEC）會把安打擠光。
const MAX_SPEED_SCALE: float = 2.0
const SPEED_SCALE_BY_PITCH_COUNT: Dictionary[int, float] = {
	0: 1.3, 6: 1.53, 15: 1.7, 30: 1.83, 100: 1.95, 250: 1.98, 1000: MAX_SPEED_SCALE
}
const BASE_SPEED_SCALE: float = 1.0
# 每一球的快慢在表上的倍率上下差這麼多。球種名稱投之前就亮出來，同一種球每次一樣快的話，
# 背熟每種球的拍子不看球也能一直打（多米 2026-12-20 同意加）。
const PITCH_SPEED_SPREAD: float = 0.2


# 越投越快：這一輪已經投完幾球，換成時間走多快。每種球一起變快，打擊畫面拿它乘每一步的秒數，
# 球、圓環、判定窗口就一起變快。球數壞掉時回 1，照原本的速度投。
# 快慢的亂數由打擊畫面擲好傳進來：0 是最慢、0.5 剛好是表上的倍率、1 是最快。亂數壞掉時照表上的倍率。
static func calc_speed_scale(pitch_count: int, speed_roll: float, pitcher_order: int) -> float:
	if pitch_count < 0:
		push_error("PitchSpeed.calc_speed_scale：球數不合法（%d），照原本的速度" % pitch_count)
		return BASE_SPEED_SCALE
	var table_scale := _calc_table_speed_scale(pitch_count)
	if pitcher_order >= 0 and pitcher_order < EARLY_PITCHER_SPEED_SHARES.size():
		table_scale *= EARLY_PITCHER_SPEED_SHARES[pitcher_order]
	if is_nan(speed_roll) or speed_roll < 0.0 or speed_roll > 1.0:
		push_error("PitchSpeed.calc_speed_scale：快慢的亂數不合法（%s），照表上的倍率" % speed_roll)
		return table_scale
	var spread_scale := lerpf(1.0 - PITCH_SPEED_SPREAD, 1.0 + PITCH_SPEED_SPREAD, speed_roll)
	return minf(table_scale * spread_scale, MAX_SPEED_SCALE)


static func _calc_table_speed_scale(pitch_count: int) -> float:
	var previous_count := 0
	var previous_scale := BASE_SPEED_SCALE
	for next_count in SPEED_SCALE_BY_PITCH_COUNT:
		var next_scale := SPEED_SCALE_BY_PITCH_COUNT[next_count]
		if pitch_count < next_count:
			return remap(pitch_count, previous_count, next_count, previous_scale, next_scale)
		previous_count = next_count
		previous_scale = next_scale
	return previous_scale


# 球種壞掉時當成最慢的那種：玩家有最多時間反應，這一球照樣打得完。
static func get_duration_sec(pitch_type: PitchPath.PitchType) -> float:
	if not PitchPath.is_valid_pitch_type(pitch_type):
		push_error("PitchSpeed.get_duration_sec：不認得的球種（%d），當成最慢的球" % pitch_type)
		return DURATIONS_SEC[PitchPath.PitchType.LOB_BALL]
	return DURATIONS_SEC[pitch_type]


# 畫面上顯示的球速，跟著這一球變快的倍率走。
static func get_speed_kmh(pitch_type: PitchPath.PitchType, speed_scale: float) -> int:
	if not PitchPath.is_valid_pitch_type(pitch_type):
		push_error("PitchSpeed.get_speed_kmh：不認得的球種（%d），當成最慢的球" % pitch_type)
		return roundi(SPEEDS_KMH[PitchPath.PitchType.LOB_BALL] * speed_scale)
	return roundi(SPEEDS_KMH[pitch_type] * speed_scale)
