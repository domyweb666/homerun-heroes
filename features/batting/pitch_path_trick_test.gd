extends SceneTree
## PitchPath 後來加的五種特殊球：火箭球、彈跳球、高吊球、閃電球、回馬槍怎麼飛。不開視窗就能跑。
##
## 執行：Godot --headless --path . --script res://features/batting/pitch_path_trick_test.gd
## 有任何一條沒過，結束碼是 1。
## 測不合法輸入時 PitchPath 會照設計印出 ERROR，那幾行是預期的。

const TRICK_TYPES: Array[PitchPath.PitchType] = [
	PitchPath.PitchType.ROCKET_BALL,
	PitchPath.PitchType.BOUNCE_BALL,
	PitchPath.PitchType.LOB_BALL,
	PitchPath.PitchType.LIGHTNING_BALL,
	PitchPath.PitchType.BOOMERANG_BALL,
]
const FIRST_TRICK_NUMBER: int = 9
const NAMES: Array[String] = ["火箭球", "彈跳球", "高吊球", "閃電球", "回馬槍"]
const SWEET_SPOT: float = 0.8
const STEP_COUNT: int = 1000
const STEP: float = 1.0 / STEP_COUNT
# 一步裡最多飛這麼遠、偏這麼多格。跳一下的話會遠遠超過。偏最快的是高吊球，過了落點往下掉時一步 0.105 格。
const MAX_TRAVEL_STEP: float = 0.004
const MAX_OFFSET_STEP_CELLS: float = 0.11
# 接點前後的速度（等速是 1）最多差這麼多。
const MAX_JOIN_SPEED_GAP: float = 0.05
# 球場實際量到的高度，單位公尺。出手點是人類和外星人投手，落點是好球帶最上、中間、最下排的格子中心。
const RELEASE_HEIGHTS_M: Array[float] = [2.12, 2.15]
const TARGET_HEIGHTS_M: Array[float] = [0.78, 0.64, 0.5]
const CELL_SIZE_M: float = 0.14
# 球貼地時球心的高度，也是畫面那一層擋住的高度。
const GROUND_BALL_HEIGHT_M: float = 0.131
# 最快 2 倍時 60Hz 一格過了幾成時間：1 ÷ 60 × 2 ÷ 0.85 秒。
const FASTEST_BOUNCE_FRAME_PROGRESS: float = 0.0393

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	for trick_index in TRICK_TYPES.size():
		_test_common(trick_index)
	_test_rocket()
	for release_height_m in RELEASE_HEIGHTS_M:
		for target_height_m in TARGET_HEIGHTS_M:
			_test_bounce(release_height_m, target_height_m)
	_test_lob()
	_test_lightning()
	_test_boomerang()
	print("PitchPath 新特殊球測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		print("通過：", description)
		return
	_failure_count += 1
	printerr("沒過：", description)


func _calc_travel(progress: float, pitch_type: PitchPath.PitchType) -> float:
	var elapsed_sec := PitchPath.calc_elapsed_sec(clampf(progress, 0.0, 1.0), pitch_type)
	return PitchPath.calc_travel_fraction(elapsed_sec, SWEET_SPOT, pitch_type)


func _calc_offset(progress: float, pitch_type: PitchPath.PitchType) -> Vector2:
	var travel_fraction := _calc_travel(progress, pitch_type)
	return PitchPath.calc_break_offset_cells(travel_fraction, SWEET_SPOT, pitch_type)


func _test_common(trick_index: int) -> void:
	var pitch_type := TRICK_TYPES[trick_index]
	var title := NAMES[trick_index]
	_check(pitch_type == FIRST_TRICK_NUMBER + trick_index, title + "排在舊球種後面，編號照順序")
	_check(PitchPath.is_special_pitch(pitch_type), title + "是特殊球")
	_check(BattingHud.PITCH_TYPE_TEXTS.get(pitch_type, "") == title, title + "畫面上有名字")
	var has_speed := PitchSpeed.DURATIONS_SEC.has(pitch_type)
	_check(has_speed and PitchSpeed.SPEEDS_KMH.has(pitch_type), title + "有秒數和球速")
	_check(is_zero_approx(_calc_travel(0.0, pitch_type)), title + "出手那一刻在出手點")
	_check(_calc_offset(0.0, pitch_type).is_zero_approx(), title + "出手那一刻不偏")
	_check(is_equal_approx(_calc_travel(SWEET_SPOT, pitch_type), SWEET_SPOT), title + "準時飛到最佳揮擊點")
	_check(_calc_offset(SWEET_SPOT, pitch_type).is_zero_approx(), title + "到最佳揮擊點時在落點上")
	_check(is_equal_approx(_calc_travel(1.0, pitch_type), 1.0), title + "飛完時在打者面前")
	_test_no_jump(pitch_type, title)
	print("（接下來 4 行 ERROR 是故意餵壞的輸入，屬於預期）")
	_check(PitchPath.calc_travel_fraction(NAN, SWEET_SPOT, pitch_type) == 0.0, title + "秒數壞掉：在出手點")
	_check(
		PitchPath.calc_break_offset_cells(NAN, SWEET_SPOT, pitch_type) == Vector2.ZERO,
		title + "飛了多遠壞掉：不偏"
	)
	_check(
		PitchPath.calc_break_offset_cells(0.5, NAN, pitch_type) == Vector2.ZERO,
		title + "最佳揮擊點壞掉：不偏"
	)
	_check(PitchPath.calc_travel_fraction(-1.0, SWEET_SPOT, pitch_type) == 0.0, title + "負的秒數：在出手點")


func _test_no_jump(pitch_type: PitchPath.PitchType, title: String) -> void:
	var max_travel_step := 0.0
	var max_offset_step := 0.0
	var is_in_range := true
	for step_index in STEP_COUNT:
		var here := _calc_travel(step_index * STEP, pitch_type)
		var next := _calc_travel((step_index + 1) * STEP, pitch_type)
		is_in_range = is_in_range and here >= 0.0 and next <= 1.0
		max_travel_step = maxf(max_travel_step, absf(next - here))
		var here_cells := _calc_offset(step_index * STEP, pitch_type)
		var next_cells := _calc_offset((step_index + 1) * STEP, pitch_type)
		max_offset_step = maxf(max_offset_step, here_cells.distance_to(next_cells))
	_check(is_in_range, title + "全程都在出手點和打者面前之間")
	_check(max_travel_step < MAX_TRAVEL_STEP, "%s往前沒有跳（一步最多 %.4f）" % [title, max_travel_step])
	_check(
		max_offset_step < MAX_OFFSET_STEP_CELLS, "%s偏移沒有跳（一步最多 %.3f 格）" % [title, max_offset_step]
	)
	var speed_before := (SWEET_SPOT - _calc_travel(SWEET_SPOT - STEP, pitch_type)) / STEP
	var speed_after := (_calc_travel(SWEET_SPOT + STEP, pitch_type) - SWEET_SPOT) / STEP
	_check(
		absf(speed_before - speed_after) < MAX_JOIN_SPEED_GAP,
		"%s過最佳揮擊點前後一樣快（%.2f、%.2f）" % [title, speed_before, speed_after]
	)


# 時間和路都算到最佳揮擊點為止。
func _test_rocket() -> void:
	var rocket := PitchPath.PitchType.ROCKET_BALL
	var slow_share := _calc_travel(SWEET_SPOT * 0.6, rocket) / SWEET_SPOT
	_check(slow_share < 0.35, "火箭球前六成時間只飛 %.2f 的路" % slow_share)
	var slow_speed := (_calc_travel(0.3, rocket) - _calc_travel(0.2, rocket)) / 0.1
	var rush_speed := (_calc_travel(0.75, rocket) - _calc_travel(0.65, rocket)) / 0.1
	_check(rush_speed > slow_speed * 3.0, "火箭球後段比前段快三倍以上（%.2f、%.2f）" % [slow_speed, rush_speed])


# 高度照畫面那一層的換算：直線上的高度減掉往下偏的格子，最低擋在地面上。
func _calc_ball_height_m(progress: float, release_m: float, target_m: float) -> float:
	var bounce := PitchPath.PitchType.BOUNCE_BALL
	var line_height_m := lerpf(release_m, target_m, _calc_travel(progress, bounce) / SWEET_SPOT)
	return line_height_m - _calc_offset(progress, bounce).y * CELL_SIZE_M


func _test_bounce(release_m: float, target_m: float) -> void:
	var touch_count := 0
	var first_touch := 0.0
	var last_touch := 0.0
	var was_touching := false
	for step_index in range(floori(SWEET_SPOT * STEP_COUNT) + 1):
		var progress := step_index * STEP
		var is_touching := (
			_calc_ball_height_m(progress, release_m, target_m) <= GROUND_BALL_HEIGHT_M
		)
		if is_touching and not was_touching:
			touch_count += 1
			first_touch = progress
		last_touch = progress if is_touching else last_touch
		was_touching = is_touching
	var title := "彈跳球從 %.2f 公尺飛到 %.2f 公尺：" % [release_m, target_m]
	_check(touch_count == 1, title + "落地 %d 次" % touch_count)
	var is_near_share := first_touch < SWEET_SPOT * 0.6 and last_touch > SWEET_SPOT * 0.6
	_check(is_near_share, title + "路走六成時在地上（時間 %.3f 到 %.3f）" % [first_touch, last_touch])
	_check(last_touch - first_touch > FASTEST_BOUNCE_FRAME_PROGRESS, title + "快到 2 倍時也畫得到貼地那一格")


func _test_lob() -> void:
	var highest := 0.0
	for step_index in STEP_COUNT:
		highest = minf(highest, _calc_offset(step_index * STEP, PitchPath.PitchType.LOB_BALL).y)
	# 高吊球要越過看板。六格時白球疊在看板的數字上，看不出來。
	_check(highest <= -13.0 and highest >= -15.0, "高吊球最高比直線高 %.1f 格" % -highest)
	for duration_sec: float in PitchSpeed.DURATIONS_SEC.values():
		var lob_sec := PitchSpeed.get_duration_sec(PitchPath.PitchType.LOB_BALL)
		_check(duration_sec <= lob_sec, "高吊球不比飛 %.2f 秒的球快" % duration_sec)


func _test_lightning() -> void:
	var lightning := PitchPath.PitchType.LIGHTNING_BALL
	var fold_times: Array[float] = [0.0]
	var fold_offsets: Array[float] = []
	var previous_side := 0.0
	for step_index in range(1, STEP_COUNT):
		var here := _calc_offset(step_index * STEP, lightning).x
		var side := signf(_calc_offset((step_index + 1) * STEP, lightning).x - here)
		if previous_side != 0.0 and side != previous_side:
			fold_times.append(step_index * STEP)
			fold_offsets.append(here)
		previous_side = side
	fold_times.append(SWEET_SPOT)
	_check(fold_offsets.size() == 3, "閃電球左右折 %d 次" % fold_offsets.size())
	if fold_offsets.size() != 3:
		return
	var is_zigzag := fold_offsets[0] > 1.5 and fold_offsets[1] < -1.5 and fold_offsets[2] > 1.5
	_check(is_zigzag, "閃電球右、左、右各折超過一格半（%s）" % [fold_offsets])
	for segment_index in range(1, fold_times.size() - 1):
		var previous_sec := fold_times[segment_index] - fold_times[segment_index - 1]
		var next_sec := fold_times[segment_index + 1] - fold_times[segment_index]
		_check(
			next_sec < previous_sec,
			"閃電球折第 %d 次之後那段比前一段短（%.3f、%.3f）" % [segment_index, previous_sec, next_sec]
		)


func _test_boomerang() -> void:
	var boomerang := PitchPath.PitchType.BOOMERANG_BALL
	var farthest := 0.0
	var deepest_retreat := 0.0
	var retreat_count := 0
	var was_retreating := false
	for step_index in STEP_COUNT:
		var travel_fraction := _calc_travel(step_index * STEP, boomerang)
		farthest = maxf(farthest, travel_fraction)
		if step_index * STEP < SWEET_SPOT:
			deepest_retreat = maxf(deepest_retreat, farthest - travel_fraction)
		var is_retreating := _calc_travel((step_index + 1) * STEP, boomerang) < travel_fraction
		retreat_count += 1 if is_retreating and not was_retreating else 0
		was_retreating = is_retreating
	_check(retreat_count == 1, "回馬槍倒退 %d 次" % retreat_count)
	var retreat_share := deepest_retreat / SWEET_SPOT
	_check(retreat_share > 0.2, "回馬槍往投手那邊退回 %.2f 的路，急停球一步都不退" % retreat_share)
	var turn_share := _calc_travel(SWEET_SPOT * 0.36, boomerang) / SWEET_SPOT
	_check(turn_share > 0.5, "回馬槍飛過半（%.2f）才倒退" % turn_share)
