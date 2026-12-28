extends SceneTree
## PitchPath 的測試，不開視窗就能跑。
##
## 執行：Godot --headless --path . --script res://features/batting/pitch_path_test.gd
## 有任何一條沒過，結束碼是 1。
## 測不合法輸入時 PitchPath 會照設計印出 ERROR，那幾行是預期的。
## 落點（好球帶九格）的測試在 pitch_path_zone_test.gd，轉彎在 pitch_path_break_test.gd，
## 五種特殊球什麼時候出現、怎麼飛在 pitch_path_special_test.gd，火箭球到回馬槍怎麼飛在
## pitch_path_trick_test.gd，這個檔案塞不下了。

const INVALID_NEGATIVE_SEC: float = -1.0
const INVALID_NEGATIVE_PROGRESS: float = -0.1
const INVALID_OVER_PROGRESS: float = 1.1
# 下面是多米核准的數字，測試自己寫一份，不借用被測模組的常數來對答案。
# 順序是快速球、曲球、變速球、滑球、蝴蝶球、螺旋球、分身球、急停球、隱身球、
# 火箭球、彈跳球、高吊球、閃電球、回馬槍。
# 前四種秒數照參考錄影量的，滑球取快速球和曲球中間；球速是畫面上要顯示的數字。
const EXPECTED_DURATIONS_SEC: Array[float] = [
	0.6, 0.73, 0.93, 0.66, 0.9, 0.75, 0.7, 0.82, 0.8, 0.78, 0.85, 1.0, 0.72, 0.8
]
const EXPECTED_SPEEDS_KMH: Array[int] = [
	150, 132, 100, 141, 104, 129, 136, 118, 121, 124, 113, 90, 133, 121
]
const SWEET_SPOT: float = 0.8
# 全壘打窗口至少要有 60Hz 的兩格（1/30 秒），不然手機上幾乎按不到。
const MIN_HOME_RUN_WINDOW_SEC: float = 1.0 / 30.0
const INVALID_PITCH_TYPE: int = 99
const ALL_PITCH_TYPES: Array[PitchPath.PitchType] = [
	PitchPath.PitchType.FASTBALL,
	PitchPath.PitchType.CURVEBALL,
	PitchPath.PitchType.CHANGEUP,
	PitchPath.PitchType.SLIDER,
	PitchPath.PitchType.KNUCKLEBALL,
	PitchPath.PitchType.SPIRAL_BALL,
	PitchPath.PitchType.CLONE_BALL,
	PitchPath.PitchType.STOP_BALL,
	PitchPath.PitchType.HIDDEN_BALL,
	PitchPath.PitchType.ROCKET_BALL,
	PitchPath.PitchType.BOUNCE_BALL,
	PitchPath.PitchType.LOB_BALL,
	PitchPath.PitchType.LIGHTNING_BALL,
	PitchPath.PitchType.BOOMERANG_BALL,
]
# 忽快忽慢的球，飛了多遠跟時間的幾成不一樣。
const UNEVEN_PITCH_TYPES: Array[PitchPath.PitchType] = [
	PitchPath.PitchType.STOP_BALL,
	PitchPath.PitchType.ROCKET_BALL,
	PitchPath.PitchType.LIGHTNING_BALL,
	PitchPath.PitchType.BOOMERANG_BALL,
]
# 2026-12-21 調難的變快表：表上的點、兩點中間的內插、超過最後一點。
const EXPECTED_SPEED_SCALES: Dictionary[int, float] = {
	0: 1.3, 3: 1.415, 6: 1.53, 15: 1.7, 30: 1.83, 100: 1.95, 250: 1.98, 1000: 2.0, 9999: 2.0
}
# 前七位投手有球速折扣，第八位起照表。這裡是每一位的第一球（表上 1.3 倍）乘完折扣的倍率。
const EXPECTED_EARLY_SCALES: Array[float] = [1.04, 0.975, 1.131, 1.092, 1.131, 1.183, 1.235, 1.3]
const FULL_SPEED_ORDER: int = 7
# 一般玩家打到每一位時大約投完幾球（模擬量的）。第四位曾經一次快兩成，多米覺得突然變超難。
const TYPICAL_PITCH_COUNTS: Array[int] = [2, 7, 13, 20, 26, 32, 38, 43]
const LATE_STEP_MAX: float = 1.1  # 第四位起，每換一位最多快這麼多。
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
	var duration_sec := PitchSpeed.get_duration_sec(pitch_type)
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
	var duration_sec := PitchSpeed.get_duration_sec(pitch_type)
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
	var duration_sec := PitchSpeed.get_duration_sec(pitch_type)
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
		is_zero_approx(PitchPath.calc_travel_fraction(INVALID_NEGATIVE_SEC, SWEET_SPOT, fastball)),
		"負的秒數，畫的球在出手點"
	)
	_check(
		is_zero_approx(PitchPath.calc_travel_fraction(NAN, SWEET_SPOT, fastball)), "不是數字的秒數，畫的球在出手點"
	)
	_check(PitchPath.is_pitch_finished(INVALID_NEGATIVE_SEC, fastball), "負的秒數當成飛完，畫面才會收尾")
	_check(PitchPath.is_pitch_finished(NAN, fastball), "不是數字的秒數當成飛完，畫面才會收尾")


func _test_elapsed_sec(pitch_type: PitchPath.PitchType) -> void:
	_check(is_zero_approx(PitchPath.calc_elapsed_sec(0.0, pitch_type)), "0 成是第 0 秒")
	_check(
		is_equal_approx(
			PitchPath.calc_elapsed_sec(1.0, pitch_type), PitchSpeed.get_duration_sec(pitch_type)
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
		var travel_fraction := PitchPath.calc_travel_fraction(elapsed_sec, SWEET_SPOT, pitch_type)
		if not is_equal_approx(travel_fraction, progress):
			is_travel_matched = false
	_check(is_round_trip, "幾成換成秒數再換回來，還是同一個幾成")
	var is_uneven := pitch_type in UNEVEN_PITCH_TYPES
	_check(is_travel_matched != is_uneven, "只有急停球、火箭球、閃電球、回馬槍忽快忽慢，其他飛了多遠都等於時間的幾成")
	var duration_sec := PitchSpeed.get_duration_sec(pitch_type)
	_check(
		is_equal_approx(
			PitchPath.calc_travel_fraction(duration_sec * 2, SWEET_SPOT, pitch_type), 1.0
		),
		"超過飛完的時間，畫的球停在打者面前"
	)
	print("（接下來 3 行 ERROR 是故意餵壞的幾成，屬於預期）")
	for invalid_progress: float in [INVALID_NEGATIVE_PROGRESS, INVALID_OVER_PROGRESS, NAN]:
		_check(
			is_zero_approx(PitchPath.calc_elapsed_sec(invalid_progress, pitch_type)),
			"不合法的幾成（%s）當成第 0 秒" % invalid_progress
		)


func _test_pitch_types() -> void:
	_check(ALL_PITCH_TYPES.size() == PitchPath.PITCH_TYPE_COUNT, "一共十四種球")
	for pitch_type in ALL_PITCH_TYPES:
		var duration_sec := PitchSpeed.get_duration_sec(pitch_type)
		_check(
			is_equal_approx(duration_sec, EXPECTED_DURATIONS_SEC[pitch_type]),
			"球種 %d 飛 %.2f 秒" % [pitch_type, EXPECTED_DURATIONS_SEC[pitch_type]]
		)
		_check(
			PitchSpeed.get_speed_kmh(pitch_type, 1.0) == EXPECTED_SPEEDS_KMH[pitch_type],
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
	var fast_sec := PitchSpeed.get_duration_sec(PitchPath.PitchType.FASTBALL)
	var slider_sec := PitchSpeed.get_duration_sec(PitchPath.PitchType.SLIDER)
	var curve_sec := PitchSpeed.get_duration_sec(PitchPath.PitchType.CURVEBALL)
	var slow_sec := PitchSpeed.get_duration_sec(PitchPath.PitchType.CHANGEUP)
	_check(
		fast_sec < slider_sec and slider_sec < curve_sec and curve_sec < slow_sec,
		"快速球最快到，接著滑球、曲球，普通球裡變速球最慢到"
	)
	var fast_kmh := PitchSpeed.get_speed_kmh(PitchPath.PitchType.FASTBALL, 1.0)
	var slider_kmh := PitchSpeed.get_speed_kmh(PitchPath.PitchType.SLIDER, 1.0)
	var curve_kmh := PitchSpeed.get_speed_kmh(PitchPath.PitchType.CURVEBALL, 1.0)
	var slow_kmh := PitchSpeed.get_speed_kmh(PitchPath.PitchType.CHANGEUP, 1.0)
	var is_ordered := fast_kmh > slider_kmh and slider_kmh > curve_kmh and curve_kmh > slow_kmh
	_check(is_ordered, "飛得越久的球，顯示的球速越小")


# 壞掉的球種一律當成最慢的球：玩家有最多時間反應。
func _test_invalid_pitch_type() -> void:
	var slow_type := PitchPath.PitchType.LOB_BALL
	var slow_sec := PitchSpeed.get_duration_sec(slow_type)
	_check(is_equal_approx(slow_sec, EXPECTED_DURATIONS_SEC.max()), "高吊球是全部球種裡最慢的")
	print("（接下來 5 行 ERROR 是故意餵壞的球種，屬於預期）")
	_check(not PitchPath.is_valid_pitch_type(INVALID_PITCH_TYPE), "99 不是合法的球種")
	_check(not PitchPath.is_valid_pitch_type(-1), "-1 不是合法的球種")
	_check(
		is_equal_approx(PitchSpeed.get_duration_sec(INVALID_PITCH_TYPE), slow_sec),
		"壞掉的球種飛得跟最慢的球一樣久"
	)
	_check(
		(
			PitchSpeed.get_speed_kmh(INVALID_PITCH_TYPE, 1.0)
			== PitchSpeed.get_speed_kmh(slow_type, 1.0)
		),
		"壞掉的球種顯示最慢的球速"
	)

	_check(
		is_equal_approx(PitchPath.calc_pitch_progress(slow_sec * 0.5, INVALID_PITCH_TYPE), 0.5),
		"壞掉的球種照最慢的球算幾成"
	)
	_check(not PitchPath.is_pitch_finished(slow_sec * 0.5, INVALID_PITCH_TYPE), "壞掉的球種飛到一半還沒飛完")


func _test_speed_ramp() -> void:
	var last_scale := INF
	for pitcher_order in TYPICAL_PITCH_COUNTS.size():
		var pitch_count := TYPICAL_PITCH_COUNTS[pitcher_order]
		var speed_scale := PitchSpeed.calc_speed_scale(pitch_count, 0.5, pitcher_order)
		var step := speed_scale / last_scale
		var is_smooth := step >= 1.0 and step <= LATE_STEP_MAX
		_check(is_smooth or pitcher_order < 3, "第 %d 位比上一位快 %.2f 倍" % [pitcher_order + 1, step])
		last_scale = speed_scale


func _test_speed_scale() -> void:
	for pitch_count in EXPECTED_SPEED_SCALES:
		var expected := EXPECTED_SPEED_SCALES[pitch_count]
		var speed_scale := PitchSpeed.calc_speed_scale(pitch_count, 0.5, FULL_SPEED_ORDER)
		_check(is_equal_approx(speed_scale, expected), "投完 %d 球，快 %.3f 倍" % [pitch_count, expected])
	_check(
		is_equal_approx(PitchSpeed.calc_speed_scale(0, 0.0, FULL_SPEED_ORDER), 1.04),
		"第一球最慢是原速的 1.04 倍"
	)
	_check(
		is_equal_approx(PitchSpeed.calc_speed_scale(0, 1.0, FULL_SPEED_ORDER), 1.56),
		"第一球最快是原速的 1.56 倍"
	)
	_check(
		is_equal_approx(PitchSpeed.calc_speed_scale(100, 1.0, FULL_SPEED_ORDER), 2.0), "再快也不超過 2 倍"
	)
	for pitcher_order in EXPECTED_EARLY_SCALES.size():
		var early_scale := PitchSpeed.calc_speed_scale(0, 0.5, pitcher_order)
		var early_expected := EXPECTED_EARLY_SCALES[pitcher_order]
		_check(
			is_equal_approx(early_scale, early_expected),
			"第 %d 位的第一球是原速的 %.3f 倍" % [pitcher_order + 1, early_expected]
		)
	_test_speed_ramp()
	for pitch_type in ALL_PITCH_TYPES:
		var fastest_hit_sec := (
			TimingJudge.HIT_WIDTH_PROGRESS * EXPECTED_DURATIONS_SEC[pitch_type] * 0.5
		)
		_check(
			fastest_hit_sec > MIN_HOME_RUN_WINDOW_SEC,
			"快到 2 倍時，球種 %d 的打中窗口有 60Hz 的 %.2f 格，放得下全壘打" % [pitch_type, fastest_hit_sec * 60.0]
		)
	print("（接下來 4 行 ERROR 是故意餵壞的球數和亂數，屬於預期）")
	_check(
		is_equal_approx(PitchSpeed.calc_speed_scale(-1, 1.0, FULL_SPEED_ORDER), 1.0), "球數是負的：照原本的速度"
	)
	for bad_roll: float in [INVALID_NEGATIVE_PROGRESS, INVALID_OVER_PROGRESS, NAN]:
		var speed_scale := PitchSpeed.calc_speed_scale(0, bad_roll, FULL_SPEED_ORDER)
		_check(is_equal_approx(speed_scale, 1.3), "壞掉的亂數（%s）：照表上的倍率" % bad_roll)
	var fastest_kmh := PitchSpeed.get_speed_kmh(PitchPath.PitchType.FASTBALL, 2.0)
	_check(fastest_kmh == 300, "最快時快速球顯示 150 的 2 倍，300 km/h（實際 %d）" % fastest_kmh)
