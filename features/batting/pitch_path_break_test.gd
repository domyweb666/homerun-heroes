extends SceneTree
## PitchPath 轉彎的測試：往哪彎、彎幾格、是不是一條拋物線、有沒有彎回落點。不開視窗就能跑。
## 蝴蝶球、螺旋球這些特殊球的路線在 pitch_path_special_test.gd，這裡只查四種普通球是不是拋物線。
##
## 執行：Godot --headless --path . --script res://features/batting/pitch_path_break_test.gd
## 有任何一條沒過，結束碼是 1。
## 測不合法輸入時 PitchPath 會照設計印出 ERROR，那幾行是預期的。

# 下面是多米 2026-12-13 核准的數字，測試自己寫一份，不借用被測模組的常數來對答案。
# 往右、往下是正的，單位是好球帶一格。
const EXPECTED_SLIDER_BREAK_CELLS: Vector2 = Vector2(-1.8, 0)
const EXPECTED_CURVEBALL_BREAK_CELLS: Vector2 = Vector2(0, 3)
const SCAN_STEP_COUNT: int = 200
# 浮點數比大小時容許的誤差（格）。
const TOLERANCE_CELLS: float = 0.0001
const INVALID_PITCH_TYPE: int = 99
# 四種普通球：快速球、曲球、變速球、滑球。
const NORMAL_PITCH_TYPE_COUNT: int = 4

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	for pitch_type: PitchPath.PitchType in PitchPath.PITCH_TYPE_COUNT:
		_test_lands_on_target(pitch_type)
	for pitch_type: PitchPath.PitchType in NORMAL_PITCH_TYPE_COUNT:
		_test_is_parabola(pitch_type)
	_test_straight_pitches()
	_test_slider_and_curveball()
	_test_invalid_input()
	print("PitchPath 轉彎測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		print("通過：", description)
		return
	_failure_count += 1
	printerr("沒過：", description)


func _calc_break(travel_fraction: float, pitch_type: PitchPath.PitchType) -> Vector2:
	return PitchPath.calc_break_offset_cells(
		travel_fraction, TimingJudge.SWEET_SPOT_PROGRESS, pitch_type
	)


# 圓環套在落點上、判定只看時間，所以出手時在投手手上，最佳揮擊點那個位置一定彎回落點。
func _test_lands_on_target(pitch_type: PitchPath.PitchType) -> void:
	var sweet_spot := TimingJudge.SWEET_SPOT_PROGRESS
	_check(_calc_break(0.0, pitch_type).is_zero_approx(), "球種 %d：出手時不偏" % pitch_type)
	_check(_calc_break(sweet_spot, pitch_type).is_zero_approx(), "球種 %d：最佳揮擊點彎回落點" % pitch_type)


# 拋物線就是每一步的變化量都差一樣多（二次差固定）。整段一路量到打者面前，中間有折角或換式子就會不一樣。
func _test_is_parabola(pitch_type: PitchPath.PitchType) -> void:
	var step := 1.0 / SCAN_STEP_COUNT
	var path_step := step / TimingJudge.SWEET_SPOT_PROGRESS
	var expected_bend := PitchPath.get_break_cells(pitch_type) * 8.0 * path_step * path_step
	var is_bend_constant := true
	for step_index in range(1, SCAN_STEP_COUNT):
		var travel_fraction := step_index * step
		var bend := (
			_calc_break(minf(travel_fraction + step, 1.0), pitch_type)
			- _calc_break(travel_fraction, pitch_type) * 2.0
			+ _calc_break(travel_fraction - step, pitch_type)
		)
		if bend.distance_to(expected_bend) > TOLERANCE_CELLS:
			is_bend_constant = false
	_check(is_bend_constant, "球種 %d：從出手到打者面前是同一條拋物線，沒有折角" % pitch_type)


func _test_straight_pitches() -> void:
	for pitch_type: PitchPath.PitchType in [
		PitchPath.PitchType.FASTBALL,
		PitchPath.PitchType.CHANGEUP,
		PitchPath.PitchType.CLONE_BALL,
		PitchPath.PitchType.STOP_BALL,
		PitchPath.PitchType.HIDDEN_BALL,
	]:
		var is_straight := true
		for step_index in range(SCAN_STEP_COUNT + 1):
			if not _calc_break(float(step_index) / SCAN_STEP_COUNT, pitch_type).is_zero_approx():
				is_straight = false
		_check(is_straight, "球種 %d 不轉彎，飛法跟加轉彎之前一樣" % pitch_type)


func _test_slider_and_curveball() -> void:
	var slider := PitchPath.PitchType.SLIDER
	var curveball := PitchPath.PitchType.CURVEBALL
	_check(PitchPath.get_break_cells(slider) == EXPECTED_SLIDER_BREAK_CELLS, "滑球往左（打者那邊）彎 1.8 格")
	_check(PitchPath.get_break_cells(curveball) == EXPECTED_CURVEBALL_BREAK_CELLS, "曲球往下掉 3 格")
	var half_way := TimingJudge.SWEET_SPOT_PROGRESS * 0.5
	_check(
		_calc_break(half_way, slider).is_equal_approx(-EXPECTED_SLIDER_BREAK_CELLS),
		"滑球飛到一半偏最多：在直線右邊 1.8 格"
	)
	_check(
		_calc_break(half_way, curveball).is_equal_approx(-EXPECTED_CURVEBALL_BREAK_CELLS),
		"曲球飛到一半偏最多：在直線上面 3 格，看起來先往上飄"
	)
	_check(_calc_break(1.0, slider).x < 0.0, "滑球過了落點繼續往打者那邊掃")
	_check(_calc_break(1.0, curveball).y > 0.0, "曲球過了落點繼續往下掉")
	var first_answer := _calc_break(half_way, slider)
	_check(first_answer == _calc_break(half_way, slider), "同樣的輸入問兩次，答案一模一樣")


func _test_invalid_input() -> void:
	var slider := PitchPath.PitchType.SLIDER
	print("（接下來 7 行 ERROR 是故意餵壞的輸入，屬於預期）")
	for travel_fraction: float in [NAN, -0.1, 1.1]:
		_check(
			_calc_break(travel_fraction, slider) == Vector2.ZERO,
			"飛了多遠不合法（%s）：不轉彎" % travel_fraction
		)
	for bad_sweet_spot: float in [NAN, 0.0, 1.1]:
		_check(
			PitchPath.calc_break_offset_cells(0.5, bad_sweet_spot, slider) == Vector2.ZERO,
			"最佳揮擊點不合法（%s）：不轉彎" % bad_sweet_spot
		)
	_check(PitchPath.get_break_cells(INVALID_PITCH_TYPE) == Vector2.ZERO, "不認得的球種：不轉彎")
