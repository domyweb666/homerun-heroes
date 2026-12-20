extends SceneTree
## PitchPath 的測試，不開視窗就能跑。
##
## 執行：Godot --headless --path . --script res://features/batting/pitch_path_test.gd
## 有任何一條沒過，結束碼是 1。
## 測不合法輸入時 PitchPath 會照設計印出 ERROR，那幾行是預期的。
## 落點（好球帶九格）的測試在 pitch_path_zone_test.gd，轉彎在 pitch_path_break_test.gd，這個檔案塞不下了。

const INVALID_NEGATIVE_SEC: float = -1.0
const INVALID_NEGATIVE_PROGRESS: float = -0.1
const INVALID_OVER_PROGRESS: float = 1.1
# 下面是多米核准的數字，測試自己寫一份，不借用被測模組的常數來對答案。
# 順序是快速球、曲球、變速球、滑球。秒數照參考錄影量的，滑球取快速球和曲球中間；球速是畫面上要顯示的數字。
const EXPECTED_DURATIONS_SEC: Array[float] = [0.6, 0.73, 0.93, 0.66]
const EXPECTED_SPEEDS_KMH: Array[int] = [150, 132, 100, 141]
# 全壘打窗口至少要有 60Hz 的兩格（1/30 秒），不然手機上幾乎按不到。
const MIN_HOME_RUN_WINDOW_SEC: float = 1.0 / 30.0
const INVALID_PITCH_TYPE: int = 99
const ALL_PITCH_TYPES: Array[PitchPath.PitchType] = [
	PitchPath.PitchType.FASTBALL,
	PitchPath.PitchType.CURVEBALL,
	PitchPath.PitchType.CHANGEUP,
	PitchPath.PitchType.SLIDER,
]
# 照無限難度研究訂的變快表（2026-12-20）：表上的點、兩點中間的內插、超過最後一點。
const EXPECTED_SPEED_SCALES: Dictionary[int, float] = {
	0: 1.0, 3: 1.075, 6: 1.15, 15: 1.32, 40: 1.62, 100: 1.85, 250: 1.95, 1000: 2.0, 9999: 2.0
}
# 掃全程時切成幾段：偏移是不是一路變大、幾成和秒數來回換是不是對得上。
const OFFSET_SCAN_STEP_COUNT: int = 200

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	for pitch_type in ALL_PITCH_TYPES:
		print("—— 球種 %d ——" % pitch_type)
		_test_start_and_end(pitch_type)
		_test_between_start_and_end(pitch_type)
		_test_pitch_finished(pitch_type)
		_test_elapsed_sec(pitch_type)
	_test_invalid_elapsed_sec()
	_test_pitch_types()
	_test_invalid_pitch_type()
	_test_speed_scale()
	print("PitchPath 測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		print("通過：", description)
		return
	_failure_count += 1
	printerr("沒過：", description)


func _test_start_and_end(pitch_type: PitchPath.PitchType) -> void:
	var duration_sec := PitchPath.get_duration_sec(pitch_type)
	_check(is_zero_approx(PitchPath.calc_pitch_progress(0.0, pitch_type)), "第 0 秒球在出手點（0 成）")
	_check(
		is_equal_approx(PitchPath.calc_pitch_progress(duration_sec, pitch_type), 1.0),
		"飛完那一秒球在打者面前（全程）"
	)
	_check(
		is_equal_approx(PitchPath.calc_pitch_progress(duration_sec * 2, pitch_type), 1.0),
		"超過飛完的時間，球停在打者面前不會繼續跑"
	)


func _test_between_start_and_end(pitch_type: PitchPath.PitchType) -> void:
	var duration_sec := PitchPath.get_duration_sec(pitch_type)
	var quarter_progress := PitchPath.calc_pitch_progress(duration_sec * 0.5 * 0.5, pitch_type)
	var half_progress := PitchPath.calc_pitch_progress(duration_sec * 0.5, pitch_type)
	_check(is_equal_approx(half_progress, 0.5), "飛到一半的時間，球剛好飛完一半（等速）")
	_check(is_equal_approx(quarter_progress, 0.5 * 0.5), "飛到四分之一的時間，球飛完四分之一（等速）")
	_check(quarter_progress < half_progress, "時間越後面球越靠近打者")
	_check(
		PitchPath.calc_pitch_progress(duration_sec * 0.5, pitch_type) == half_progress,
		"同一個時間問兩次，答案一模一樣"
	)


func _test_pitch_finished(pitch_type: PitchPath.PitchType) -> void:
	var duration_sec := PitchPath.get_duration_sec(pitch_type)
	_check(not PitchPath.is_pitch_finished(0.0, pitch_type), "第 0 秒還沒飛完")
	_check(not PitchPath.is_pitch_finished(duration_sec * 0.5, pitch_type), "飛到一半還沒飛完")
	_check(PitchPath.is_pitch_finished(duration_sec, pitch_type), "到了總秒數算飛完")
	_check(PitchPath.is_pitch_finished(duration_sec * 2, pitch_type), "超過總秒數算飛完")


func _test_invalid_elapsed_sec() -> void:
	var fastball := PitchPath.PitchType.FASTBALL
	print("（接下來 6 行 ERROR 是故意餵壞的時間，屬於預期）")
	_check(not PitchPath.is_valid_elapsed_sec(INVALID_NEGATIVE_SEC), "負的秒數不合法")
	_check(not PitchPath.is_valid_elapsed_sec(NAN), "不是數字的秒數不合法")
	_check(PitchPath.is_valid_elapsed_sec(0.0), "0 秒合法")
	_check(
		is_zero_approx(PitchPath.calc_pitch_progress(INVALID_NEGATIVE_SEC, fastball)), "負的秒數，球留在出手點"
	)
	_check(is_zero_approx(PitchPath.calc_pitch_progress(NAN, fastball)), "不是數字的秒數，球留在出手點")
	_check(
		is_zero_approx(PitchPath.calc_travel_fraction(INVALID_NEGATIVE_SEC, fastball)),
		"負的秒數，畫的球在出手點"
	)
	_check(is_zero_approx(PitchPath.calc_travel_fraction(NAN, fastball)), "不是數字的秒數，畫的球在出手點")
	_check(PitchPath.is_pitch_finished(INVALID_NEGATIVE_SEC, fastball), "負的秒數當成飛完，畫面才會收尾")
	_check(PitchPath.is_pitch_finished(NAN, fastball), "不是數字的秒數當成飛完，畫面才會收尾")


func _test_elapsed_sec(pitch_type: PitchPath.PitchType) -> void:
	_check(is_zero_approx(PitchPath.calc_elapsed_sec(0.0, pitch_type)), "0 成是第 0 秒")
	_check(
		is_equal_approx(
			PitchPath.calc_elapsed_sec(1.0, pitch_type), PitchPath.get_duration_sec(pitch_type)
		),
		"全程是飛完那一秒"
	)
	var is_round_trip := true
	var is_travel_matched := true
	for step_index in range(OFFSET_SCAN_STEP_COUNT + 1):
		var progress := float(step_index) / OFFSET_SCAN_STEP_COUNT
		var elapsed_sec := PitchPath.calc_elapsed_sec(progress, pitch_type)
		if not is_equal_approx(PitchPath.calc_pitch_progress(elapsed_sec, pitch_type), progress):
			is_round_trip = false
		if not is_equal_approx(PitchPath.calc_travel_fraction(elapsed_sec, pitch_type), progress):
			is_travel_matched = false
	_check(is_round_trip, "幾成換成秒數再換回來，還是同一個幾成")
	# 第 1 步三種球都等速，畫面才會跟拆開之前一模一樣。之後加減速，這條要跟著改。
	_check(is_travel_matched, "等速的球，每一刻飛了多遠都等於時間的幾成")
	var duration_sec := PitchPath.get_duration_sec(pitch_type)
	_check(
		is_equal_approx(PitchPath.calc_travel_fraction(duration_sec * 2, pitch_type), 1.0),
		"超過飛完的時間，畫的球停在打者面前"
	)
	print("（接下來 3 行 ERROR 是故意餵壞的幾成，屬於預期）")
	for invalid_progress: float in [INVALID_NEGATIVE_PROGRESS, INVALID_OVER_PROGRESS, NAN]:
		_check(
			is_zero_approx(PitchPath.calc_elapsed_sec(invalid_progress, pitch_type)),
			"不合法的幾成（%s）當成第 0 秒" % invalid_progress
		)


func _test_pitch_types() -> void:
	_check(ALL_PITCH_TYPES.size() == PitchPath.PITCH_TYPE_COUNT, "一共四種球")
	var type_counts: Array[int] = [0, 0, 0, 0]
	var is_same_every_time := true
	for pitch_roll in range(-PitchPath.PITCH_TYPE_COUNT * 4, PitchPath.PITCH_TYPE_COUNT * 4):
		var pitch_type := PitchPath.calc_pitch_type(pitch_roll)
		if pitch_type != PitchPath.calc_pitch_type(pitch_roll):
			is_same_every_time = false
		if PitchPath.is_valid_pitch_type(pitch_type):
			type_counts[pitch_type] += 1
	_check(
		type_counts.min() == type_counts.max() and type_counts.min() > 0, "負的、零、正的擲數都換得到球種，四種機會一樣"
	)
	_check(is_same_every_time, "同一個擲數問兩次，球種一模一樣")
	_check(
		PitchPath.is_valid_pitch_type(PitchPath.calc_pitch_type(randi())), "Godot 亂數擲出來的大數字也換得到球種"
	)
	for pitch_type in ALL_PITCH_TYPES:
		var duration_sec := PitchPath.get_duration_sec(pitch_type)
		_check(
			is_equal_approx(duration_sec, EXPECTED_DURATIONS_SEC[pitch_type]),
			"球種 %d 飛 %.2f 秒" % [pitch_type, EXPECTED_DURATIONS_SEC[pitch_type]]
		)
		_check(
			PitchPath.get_speed_kmh(pitch_type, 1.0) == EXPECTED_SPEEDS_KMH[pitch_type],
			"球種 %d 顯示 %d km/h" % [pitch_type, EXPECTED_SPEEDS_KMH[pitch_type]]
		)
		var hit_window_sec := TimingJudge.HIT_WIDTH_PROGRESS * duration_sec
		var home_run_window_sec := TimingJudge.HOME_RUN_WIDTH_PROGRESS * duration_sec
		print(
			(
				"球種 %d：打中窗口 %.1f 毫秒，全壘打窗口 %.1f 毫秒"
				% [pitch_type, hit_window_sec * 1000, home_run_window_sec * 1000]
			)
		)
		_check(
			home_run_window_sec >= MIN_HOME_RUN_WINDOW_SEC, "球種 %d 的全壘打窗口不短於 60Hz 的兩格" % pitch_type
		)
	var fast_sec := PitchPath.get_duration_sec(PitchPath.PitchType.FASTBALL)
	var slider_sec := PitchPath.get_duration_sec(PitchPath.PitchType.SLIDER)
	var curve_sec := PitchPath.get_duration_sec(PitchPath.PitchType.CURVEBALL)
	var slow_sec := PitchPath.get_duration_sec(PitchPath.PitchType.CHANGEUP)
	_check(
		fast_sec < slider_sec and slider_sec < curve_sec and curve_sec < slow_sec,
		"快速球最快到，接著滑球、曲球，變速球最慢到"
	)
	var fast_kmh := PitchPath.get_speed_kmh(PitchPath.PitchType.FASTBALL, 1.0)
	var slider_kmh := PitchPath.get_speed_kmh(PitchPath.PitchType.SLIDER, 1.0)
	var curve_kmh := PitchPath.get_speed_kmh(PitchPath.PitchType.CURVEBALL, 1.0)
	var slow_kmh := PitchPath.get_speed_kmh(PitchPath.PitchType.CHANGEUP, 1.0)
	var is_ordered := fast_kmh > slider_kmh and slider_kmh > curve_kmh and curve_kmh > slow_kmh
	_check(is_ordered, "飛得越久的球，顯示的球速越小")


# 壞掉的球種一律當成最慢的球：玩家有最多時間反應。
func _test_invalid_pitch_type() -> void:
	var slow_type := PitchPath.PitchType.CHANGEUP
	var slow_sec := PitchPath.get_duration_sec(slow_type)
	print("（接下來 5 行 ERROR 是故意餵壞的球種，屬於預期）")
	_check(not PitchPath.is_valid_pitch_type(INVALID_PITCH_TYPE), "99 不是合法的球種")
	_check(not PitchPath.is_valid_pitch_type(-1), "-1 不是合法的球種")
	_check(
		is_equal_approx(PitchPath.get_duration_sec(INVALID_PITCH_TYPE), slow_sec), "壞掉的球種飛得跟最慢的球一樣久"
	)
	_check(
		PitchPath.get_speed_kmh(INVALID_PITCH_TYPE, 1.0) == PitchPath.get_speed_kmh(slow_type, 1.0),
		"壞掉的球種顯示最慢的球速"
	)

	_check(
		is_equal_approx(PitchPath.calc_pitch_progress(slow_sec * 0.5, INVALID_PITCH_TYPE), 0.5),
		"壞掉的球種照最慢的球算幾成"
	)
	_check(not PitchPath.is_pitch_finished(slow_sec * 0.5, INVALID_PITCH_TYPE), "壞掉的球種飛到一半還沒飛完")


func _test_speed_scale() -> void:
	for pitch_count in EXPECTED_SPEED_SCALES:
		var expected := EXPECTED_SPEED_SCALES[pitch_count]
		var speed_scale := PitchPath.calc_speed_scale(pitch_count, 0.5)
		_check(is_equal_approx(speed_scale, expected), "投完 %d 球，快 %.3f 倍" % [pitch_count, expected])
	_check(is_equal_approx(PitchPath.calc_speed_scale(0, 0.0), 0.8), "第一球最慢是原速的 0.8 倍")
	_check(is_equal_approx(PitchPath.calc_speed_scale(0, 1.0), 1.2), "第一球最快是原速的 1.2 倍")
	_check(is_equal_approx(PitchPath.calc_speed_scale(100, 1.0), 2.0), "再快也不超過 2 倍")
	var fastest_home_run_sec := (
		TimingJudge.HOME_RUN_WIDTH_PROGRESS * EXPECTED_DURATIONS_SEC[0] * 0.5
	)
	_check(fastest_home_run_sec >= 1.0 / 60.0, "快到 2 倍時，快速球的全壘打窗口還有 60Hz 的一格")
	print("（接下來 4 行 ERROR 是故意餵壞的球數和亂數，屬於預期）")
	_check(is_equal_approx(PitchPath.calc_speed_scale(-1, 1.0), 1.0), "球數是負的：照原本的速度")
	for bad_roll: float in [INVALID_NEGATIVE_PROGRESS, INVALID_OVER_PROGRESS, NAN]:
		_check(PitchPath.calc_speed_scale(0, bad_roll) == 1.0, "壞掉的亂數（%s）：照表上的倍率" % bad_roll)
	var fastest_kmh := PitchPath.get_speed_kmh(PitchPath.PitchType.FASTBALL, 2.0)
	_check(fastest_kmh == 300, "最快時快速球顯示 150 的 2 倍，300 km/h（實際 %d）" % fastest_kmh)
