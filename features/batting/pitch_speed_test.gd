extends SceneTree
## PitchSpeed 的測試：越投越快、每位投手的快慢範圍。不開視窗就能跑。每種球飛幾秒、顯示幾公里在 pitch_path_test.gd。
##
## 執行：Godot --headless --path . --script res://features/batting/pitch_speed_test.gd
## 有任何一條沒過，結束碼是 1。

# 全壘打窗口至少要有 60Hz 的兩格（1/30 秒），不然手機上幾乎按不到。
const MIN_HOME_RUN_WINDOW_SEC: float = 1.0 / 30.0
# 2026-12-21 調難的變快表：表上的點、兩點中間的內插、超過最後一點。
const EXPECTED_SPEED_SCALES: Dictionary[int, float] = {
	0: 1.3, 3: 1.415, 6: 1.53, 15: 1.7, 30: 1.83, 100: 1.95, 250: 1.98, 1000: 2.0, 9999: 2.0
}
# 每位投手最慢和最快的球是表上的幾成（多米 2026-12-29 說要每位有自己的範圍）。最後一組是通關後的。
const EXPECTED_SPEED_SHARES: Array[Vector2] = [
	Vector2(0.62, 0.94),
	Vector2(0.58, 0.92),
	Vector2(0.68, 1.06),
	Vector2(0.62, 1.1),
	Vector2(0.7, 1.1),
	Vector2(0.72, 1.09),
	Vector2(0.7, 1.08),
	Vector2(0.6, 1.08),
	Vector2(0.72, 1.07),
	Vector2(0.68, 1.06),
	Vector2(0.6, 1.06),
	Vector2(0.66, 1.06),
	Vector2(0.7, 1.06),
]
const ENDLESS_ORDER: int = 12
# 通關後抽到正中間時是表上的 0.88 倍。
const ENDLESS_MIDDLE_SHARE: float = 0.88
# 一般玩家打到每一位時大約投完幾球（模擬量的）。第四位曾經一次快兩成，多米覺得突然變超難。
const TYPICAL_PITCH_COUNTS: Array[int] = [2, 7, 13, 20, 26, 32, 38, 43, 48, 54, 59, 64]
const STEP_MAX: float = 1.1  # 第四位起，中間的速度每換一位最多快這麼多。
# 同一位投手最快的球至少是最慢的幾倍，才感覺得到一會快一會慢。
const RANGE_RATIO_MIN: float = 1.45

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	_test_speed_scale()
	print("PitchSpeed 測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_failure_count += 1
	print("沒過：" + description)


func _test_speed_ramp() -> void:
	var last_scale := INF
	for pitcher_order in TYPICAL_PITCH_COUNTS.size():
		var pitch_count := TYPICAL_PITCH_COUNTS[pitcher_order]
		var middle_scale := PitchSpeed.calc_speed_scale(pitch_count, 0.5, pitcher_order)
		var step := middle_scale / last_scale
		_check(
			step <= STEP_MAX or pitcher_order < 3, "第 %d 位比上一位快 %.2f 倍" % [pitcher_order + 1, step]
		)
		last_scale = middle_scale
		var slowest := PitchSpeed.calc_speed_scale(pitch_count, 0.0, pitcher_order)
		var ratio := PitchSpeed.calc_speed_scale(pitch_count, 1.0, pitcher_order) / slowest
		_check(ratio >= RANGE_RATIO_MIN, "第 %d 位最快是最慢的 %.2f 倍" % [pitcher_order + 1, ratio])


# 抽到的快慢要多半落在兩頭：四分之一和四分之三那兩點，要比平均分布更靠近最慢和最快。
func _test_speed_range() -> void:
	for pitcher_order in EXPECTED_SPEED_SHARES.size():
		var shares := EXPECTED_SPEED_SHARES[pitcher_order]
		var label := "第 %d 位" % (pitcher_order + 1)
		var slowest := PitchSpeed.calc_speed_scale(0, 0.0, pitcher_order)
		var fastest := PitchSpeed.calc_speed_scale(0, 1.0, pitcher_order)
		_check(is_equal_approx(slowest, 1.3 * shares.x), label + "最慢的球")
		_check(is_equal_approx(fastest, 1.3 * shares.y), label + "最快的球")
		var low_scale := PitchSpeed.calc_speed_scale(0, 0.25, pitcher_order)
		var high_scale := PitchSpeed.calc_speed_scale(0, 0.75, pitcher_order)
		_check(low_scale < lerpf(slowest, fastest, 0.2), label + "抽到偏慢的，真的很慢")
		_check(high_scale > lerpf(slowest, fastest, 0.8), label + "抽到偏快的，真的很快")


func _test_speed_scale() -> void:
	for pitch_count in EXPECTED_SPEED_SCALES:
		var expected := EXPECTED_SPEED_SCALES[pitch_count] * ENDLESS_MIDDLE_SHARE
		var speed_scale := PitchSpeed.calc_speed_scale(pitch_count, 0.5, ENDLESS_ORDER)
		_check(is_equal_approx(speed_scale, expected), "投完 %d 球，快 %.3f 倍" % [pitch_count, expected])
	_check(is_equal_approx(PitchSpeed.calc_speed_scale(100, 1.0, ENDLESS_ORDER), 2.0), "再快也不超過 2 倍")
	_test_speed_range()
	_test_speed_ramp()
	for pitch_type in PitchSpeed.DURATIONS_SEC:
		var fastest_hit_sec := (
			TimingJudge.HIT_WIDTH_PROGRESS * PitchSpeed.DURATIONS_SEC[pitch_type] * 0.5
		)
		_check(
			fastest_hit_sec > MIN_HOME_RUN_WINDOW_SEC,
			"快到 2 倍時，球種 %d 的打中窗口有 60Hz 的 %.2f 格，放得下全壘打" % [pitch_type, fastest_hit_sec * 60.0]
		)
	print("（接下來 4 行 ERROR 是故意餵壞的球數和亂數，屬於預期）")
	_check(
		is_equal_approx(PitchSpeed.calc_speed_scale(-1, 1.0, ENDLESS_ORDER), 1.0), "球數是負的：照原本的速度"
	)
	for bad_roll: float in [-0.1, 1.1, NAN]:
		var speed_scale := PitchSpeed.calc_speed_scale(0, bad_roll, ENDLESS_ORDER)
		_check(
			is_equal_approx(speed_scale, 1.3 * ENDLESS_MIDDLE_SHARE), "壞掉的亂數（%s）：照中間的速度" % bad_roll
		)
	var fastest_kmh := PitchSpeed.get_speed_kmh(PitchPath.PitchType.FASTBALL, 2.0)
	_check(fastest_kmh == 300, "最快時快速球顯示 150 的 2 倍，300 km/h（實際 %d）" % fastest_kmh)
