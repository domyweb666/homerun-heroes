extends SceneTree
## 全壘打範圍的下限：球再快，60Hz 一格一格走，全壘打都至少佔兩格（多米 2026-12-28 同意）。
##
## 執行：Godot --headless --path . --script res://features/batting/home_run_floor_test.gd
## 有任何一條沒過，結束碼是 1。
## 測不合法輸入時 TimingJudge 會照設計印出 ERROR，那幾行是預期的。

# 多米同意的數字，測試自己寫一份，不借用被測模組的常數來對答案。
const TICK_SEC: float = 1.0 / 60.0
const MIN_TICK_COUNT: int = 2
const BASE_WIDTH_PROGRESS: float = 0.172 / 3.0
const HIT_WIDTH_PROGRESS: float = 0.14
const SWEET_SPOT: float = 0.8
const DOUBLE_DISTANCE_M: int = 70
const HIT_RESULTS: Array[TimingJudge.SwingResult] = [
	TimingJudge.SwingResult.SINGLE, TimingJudge.SwingResult.DOUBLE, TimingJudge.SwingResult.HOME_RUN
]
# 遊戲裡最慢到最快的倍率，中間每 0.01 倍都走一遍。第一位最慢是 1.3 × 0.8 × 0.8。
const SLOWEST_SCALE_PERCENT: int = 83
const FASTEST_SCALE_PERCENT: int = 200
# 量範圍多寬時一次挪這麼多。
const SCAN_STEP_PROGRESS: float = 0.00001
const WIDTH_ERROR_PROGRESS: float = 0.00005

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	for pitch_type: PitchPath.PitchType in PitchPath.PitchType.values():
		_test_ticks(pitch_type)
		for speed_scale: float in [1.0, 1.04, 1.3, 1.74, 2.0]:
			_test_widths(pitch_type, speed_scale)
	_test_invalid_flight_sec()
	print("全壘打下限測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_failure_count += 1
	print("沒過：" + description)


# 跟打擊畫面一樣：秒數一格一格加上去，每一格問一次，圓圈和判定都看同一個幾成。
func _test_ticks(pitch_type: PitchPath.PitchType) -> void:
	var fewest_count := 99
	var ring_mismatch_count := 0
	for percent in range(SLOWEST_SCALE_PERCENT, FASTEST_SCALE_PERCENT + 1):
		var speed_scale := percent / 100.0
		var flight_sec := PitchSpeed.get_duration_sec(pitch_type) / speed_scale
		var elapsed_sec := 0.0
		var home_run_count := 0
		while not PitchPath.is_pitch_finished(elapsed_sec, pitch_type):
			var progress := PitchPath.calc_pitch_progress(elapsed_sec, pitch_type)
			var result := TimingJudge.judge_swing(progress, flight_sec).result
			home_run_count += int(result == TimingJudge.SwingResult.HOME_RUN)
			var is_green := TimingJudge.is_in_hit_window(progress)
			ring_mismatch_count += int(is_green != (result in HIT_RESULTS))
			elapsed_sec += TICK_SEC * speed_scale
		fewest_count = mini(fewest_count, home_run_count)
	var type_name: String = PitchPath.PitchType.keys()[pitch_type]
	_check(fewest_count >= MIN_TICK_COUNT, "%s：全壘打最少只佔 %d 格" % [type_name, fewest_count])
	_check(ring_mismatch_count == 0, "%s：圓圈變綠跟打中對不上" % type_name)


# 一點一點挪，量出每種結果各佔多寬，跟自己算的比。
func _test_widths(pitch_type: PitchPath.PitchType, speed_scale: float) -> void:
	var flight_sec := PitchSpeed.get_duration_sec(pitch_type) / speed_scale
	var home_run_half := 0.0
	var double_half := 0.0
	var hit_half := 0.0
	var bad_distance_count := 0
	var last_distance_m := 999
	for step_index in range(ceili(HIT_WIDTH_PROGRESS * 0.5 / SCAN_STEP_PROGRESS) + 10):
		var offset := step_index * SCAN_STEP_PROGRESS
		var outcome := TimingJudge.judge_swing(SWEET_SPOT + offset, flight_sec)
		if outcome.result == TimingJudge.SwingResult.HOME_RUN:
			home_run_half = offset
		if outcome.result in [TimingJudge.SwingResult.HOME_RUN, TimingJudge.SwingResult.DOUBLE]:
			double_half = offset
		if outcome.result in HIT_RESULTS:
			hit_half = offset
		var is_double := outcome.result == TimingJudge.SwingResult.DOUBLE
		var is_single := outcome.result == TimingJudge.SwingResult.SINGLE
		bad_distance_count += int(outcome.distance_m > last_distance_m)
		bad_distance_count += int(is_double and outcome.distance_m < DOUBLE_DISTANCE_M)
		bad_distance_count += int(is_single and outcome.distance_m >= DOUBLE_DISTANCE_M)
		last_distance_m = outcome.distance_m
	var label := "%s 快 %.2f 倍" % [PitchPath.PitchType.keys()[pitch_type], speed_scale]
	var expected_width := maxf(BASE_WIDTH_PROGRESS, MIN_TICK_COUNT * TICK_SEC / flight_sec)
	_check(
		absf(home_run_half - expected_width * 0.5) < WIDTH_ERROR_PROGRESS,
		"%s：全壘打半寬應該 %.5f，實際 %.5f" % [label, expected_width * 0.5, home_run_half]
	)
	_check(
		absf(hit_half - HIT_WIDTH_PROGRESS * 0.5) < WIDTH_ERROR_PROGRESS,
		"%s：打中範圍不變（%.5f）" % [label, hit_half]
	)
	# 70 公尺剛好在 40 到 100 的正中間，二壘安打佔剩下範圍的一半（距離取整數，差不到百分之一）。
	var double_share := (double_half - home_run_half) / (hit_half - home_run_half)
	_check(absf(double_share - 0.5) < 0.02, "%s：二壘安打佔剩下的 %.3f" % [label, double_share])
	_check(bad_distance_count == 0, "%s：越偏越近，70 公尺分一壘和二壘" % label)


func _test_invalid_flight_sec() -> void:
	print("（接下來 3 行 ERROR 是故意餵壞的秒數，屬於預期）")
	for flight_sec: float in [0.0, -1.0, NAN]:
		var width := TimingJudge.calc_home_run_width_progress(flight_sec)
		_check(is_equal_approx(width, BASE_WIDTH_PROGRESS), "壞掉的秒數（%s）：照平常的寬度" % flight_sec)
	var widest := TimingJudge.calc_home_run_width_progress(0.01)
	_check(is_equal_approx(widest, HIT_WIDTH_PROGRESS), "再快，全壘打也不超過打中範圍")
