extends SceneTree
## PitchPath 五種特殊球的測試：哪一位投手會投（BossRules）、怎麼飛、什麼時候看不見、分身在哪。不開視窗就能跑。
##
## 執行：Godot --headless --path . --script res://features/batting/pitch_path_special_test.gd
## 有任何一條沒過，結束碼是 1。

# 前 12 位加無盡前 6 位的招牌球，照上場順序。王牌沒有招牌球，寫 BOSS。
# 測試自己寫一份，不借用被測模組的常數來對答案。
const BOSS: int = -1
const SIGNATURES: Array[int] = [
	PitchPath.PitchType.FASTBALL,
	PitchPath.PitchType.CHANGEUP,
	BOSS,
	PitchPath.PitchType.KNUCKLEBALL,
	PitchPath.PitchType.SPIRAL_BALL,
	BOSS,
	PitchPath.PitchType.CLONE_BALL,
	PitchPath.PitchType.STOP_BALL,
	BOSS,
	PitchPath.PitchType.HIDDEN_BALL,
	PitchPath.PitchType.KNUCKLEBALL,
	BOSS,
	PitchPath.PitchType.SPIRAL_BALL,
	PitchPath.PitchType.CLONE_BALL,
	BOSS,
	PitchPath.PitchType.STOP_BALL,
	PitchPath.PitchType.HIDDEN_BALL,
	BOSS,
]
# 每位投手會投前幾種球：四種普通球，加上前面的投手投過的特殊球。招牌球另外算。
const MIXED_TYPE_COUNTS: Array[int] = [4, 4, 4, 4, 5, 6, 6, 7, 8, 8, 9, 9, 9, 9, 9, 9, 9, 9]
const TERMINATOR_ROLL_COUNT: int = 2000
const NORMAL_TYPE_COUNT: int = 4
const ALL_TYPE_COUNT: int = 9
const SWEET_SPOT: float = 0.8
const STEP_COUNT: int = 1000
const STEP: float = 1.0 / STEP_COUNT
# 路線有折角的話，速度會在一步之內突然跳掉。平滑曲線一步的速度差跟步長成正比，遠比這個小。
const MAX_SPEED_JUMP_CELLS: float = 4.0
const MAX_STOP_SPEED_JUMP: float = 0.05
const HIDDEN_BALL_SEC: float = 0.8
# 隱身球第一次出現時大約變快 1.7 倍。
const HIDDEN_FIRST_SPEED_SCALE: float = 1.7
const MIN_REACTION_SEC: float = 0.1

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	_test_special_flags()
	_test_signatures()
	_test_terminator_rolls()
	_test_smooth_path(PitchPath.PitchType.KNUCKLEBALL)
	_test_smooth_path(PitchPath.PitchType.SPIRAL_BALL)
	_test_knuckleball_and_spiral()
	_test_stop_ball()
	_test_hidden_ball()
	for clone_index in 2:
		_test_clone(clone_index)
	_test_clone_order()
	print("PitchPath 特殊球測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		print("通過：", description)
		return
	_failure_count += 1
	printerr("沒過：", description)


func _test_special_flags() -> void:
	for pitch_type: PitchPath.PitchType in ALL_TYPE_COUNT:
		var is_expected := pitch_type >= NORMAL_TYPE_COUNT
		_check(
			PitchPath.is_special_pitch(pitch_type) == is_expected,
			"球種 %d %s特殊球" % [pitch_type, "是" if is_expected else "不是"]
		)


# 會投的是普通球、前面的人投過的特殊球，和自己的招牌球。還沒遇過的特殊球不在裡面。第一球必投招牌球。
func _test_signatures() -> void:
	for pitcher_order in SIGNATURES.size():
		var signature_type := SIGNATURES[pitcher_order]
		var title := "第 %d 位" % (pitcher_order + 1)
		# 拿沒有招牌球的冠軍來看會的球有幾種，別的王牌在 boss_rules_test.gd。
		var is_boss := signature_type == BOSS
		var rule := BossRules.Boss.CHAMPION if is_boss else BossRules.Boss.NONE
		var expected: Array = range(MIXED_TYPE_COUNTS[pitcher_order])
		if not is_boss and not expected.has(signature_type):
			expected.append(signature_type)
		var known_types := Array(BossRules.find_known_types(rule, pitcher_order))
		_check(known_types == expected, title + "會的球對")
		var has_signature := BossRules.has_signature(rule, pitcher_order)
		_check(has_signature == (not is_boss and pitcher_order > 0), title + "有沒有招牌球對")
		if not is_boss:
			var first_type := PitchBrain.new().pick_pitch_type(rule, pitcher_order, false, randi())
			_check(first_type == signature_type, title + "第一球投球種 %d" % signature_type)


func _test_terminator_rolls() -> void:
	var seen_types: Dictionary[PitchPath.PitchType, bool] = {}
	var brain := PitchBrain.new()
	for _roll in TERMINATOR_ROLL_COUNT:
		var pitch_type := brain.pick_pitch_type(BossRules.Boss.NONE, 0, false, randi())
		brain.record_ball(0, pitch_type, TimingJudge.SwingResult.FOUL)
		seen_types[pitch_type] = true
	var has_only_normal := seen_types.keys().all(
		func(pitch_type: PitchPath.PitchType) -> bool: return pitch_type < NORMAL_TYPE_COUNT
	)
	_check(has_only_normal, "終結者 2000 個亂數沒有抽到特殊球")
	_check(seen_types.size() == NORMAL_TYPE_COUNT, "終結者四種普通球都抽得到")


func _calc_break(travel_fraction: float, pitch_type: PitchPath.PitchType) -> Vector2:
	return PitchPath.calc_break_offset_cells(minf(travel_fraction, 1.0), SWEET_SPOT, pitch_type)


func _test_smooth_path(pitch_type: PitchPath.PitchType) -> void:
	var max_jump := 0.0
	for step_index in range(1, STEP_COUNT):
		var here := _calc_break(step_index * STEP, pitch_type)
		var speed_before := (here - _calc_break((step_index - 1) * STEP, pitch_type)) / STEP
		var speed_after := (_calc_break((step_index + 1) * STEP, pitch_type) - here) / STEP
		max_jump = maxf(max_jump, speed_before.distance_to(speed_after))
	_check(max_jump < MAX_SPEED_JUMP_CELLS, "球種 %d 路線平滑沒有折角（最大速度差 %.2f）" % [pitch_type, max_jump])


func _test_knuckleball_and_spiral() -> void:
	var lowest := Vector2.ZERO
	var highest := Vector2.ZERO
	var turned_rad := 0.0
	var previous_spiral := Vector2.ZERO
	for step_index in range(1, floori(SWEET_SPOT * STEP_COUNT)):
		var floating := _calc_break(step_index * STEP, PitchPath.PitchType.KNUCKLEBALL)
		lowest = lowest.min(floating)
		highest = highest.max(floating)
		var spiral := _calc_break(step_index * STEP, PitchPath.PitchType.SPIRAL_BALL)
		turned_rad += previous_spiral.angle_to(spiral) if step_index > 1 else 0.0
		previous_spiral = spiral
	_check(lowest.x < -1.0 and highest.x > 1.0, "蝴蝶球左右都飄超過一格")
	_check(lowest.y < -1.0 and highest.y > 1.0, "蝴蝶球上下都飄超過一格")
	_check(absf(turned_rad / TAU - 3.0) < 0.05, "螺旋球到落點前同一個方向繞三圈（%.2f 圈）" % (turned_rad / TAU))


func _calc_stop_travel(progress: float) -> float:
	var stop_ball := PitchPath.PitchType.STOP_BALL
	var elapsed_sec := PitchPath.calc_elapsed_sec(minf(progress, 1.0), stop_ball)
	return PitchPath.calc_travel_fraction(elapsed_sec, SWEET_SPOT, stop_ball)


func _test_stop_ball() -> void:
	for progress: float in [0.0, SWEET_SPOT, 1.0]:
		_check(
			is_equal_approx(_calc_stop_travel(progress), progress),
			"急停球在時間 %.1f 剛好飛了 %.1f" % [progress, progress]
		)
	var speeds: Array[float] = []
	for step_index in range(STEP_COUNT):
		speeds.append(
			(
				(_calc_stop_travel((step_index + 1) * STEP) - _calc_stop_travel(step_index * STEP))
				/ STEP
			)
		)
	var max_jump := 0.0
	for step_index in range(1, speeds.size()):
		max_jump = maxf(max_jump, absf(speeds[step_index] - speeds[step_index - 1]))
	_check(speeds.min() > 0.0, "急停球全程往前，沒有倒退（最慢 %.3f）" % speeds.min())
	_check(max_jump < MAX_STOP_SPEED_JUMP, "急停球的快慢是慢慢變的（一步最多差 %.4f）" % max_jump)
	var middle_speed := speeds[floori(SWEET_SPOT * 0.5 * STEP_COUNT)]
	var plate_speed := speeds[floori(SWEET_SPOT * STEP_COUNT) - 1]
	_check(middle_speed < 0.2, "急停球飛到一半幾乎停住（平常的 %.2f 倍）" % middle_speed)
	_check(plate_speed > 1.5, "急停球到本壘時在猛衝（平常的 %.2f 倍）" % plate_speed)


func _test_hidden_ball() -> void:
	var hidden_ball := PitchPath.PitchType.HIDDEN_BALL
	var span_count := 0
	var last_hidden := 0.0
	var was_visible := true
	for step_index in range(STEP_COUNT + 1):
		var is_seen := PitchPath.is_ball_visible(step_index * STEP, hidden_ball)
		span_count += 1 if was_visible and not is_seen else 0
		last_hidden = step_index * STEP if not is_seen else last_hidden
		was_visible = is_seen
	_check(PitchPath.is_ball_visible(0.0, hidden_ball), "隱身球出手時看得到")
	_check(span_count == 3, "隱身球先閃兩下再真的消失（消失 %d 次）" % span_count)
	_check(not PitchPath.is_ball_visible(SWEET_SPOT * 0.5, hidden_ball), "隱身球飛到一半看不到")
	var reaction_sec := (SWEET_SPOT - last_hidden) * HIDDEN_BALL_SEC / HIDDEN_FIRST_SPEED_SCALE
	_check(reaction_sec > MIN_REACTION_SEC, "隱身球現身後還有 %.3f 秒才到最佳揮擊點" % reaction_sec)
	for pitch_type: PitchPath.PitchType in ALL_TYPE_COUNT - 1:
		var is_always_seen := true
		for step_index in range(STEP_COUNT + 1):
			is_always_seen = (
				is_always_seen and PitchPath.is_ball_visible(step_index * STEP, pitch_type)
			)
		_check(is_always_seen, "球種 %d 從頭到尾看得到" % pitch_type)


func _is_clone_seen(progress: float, clone_index: int) -> bool:
	return PitchPath.is_clone_visible(
		progress, SWEET_SPOT, PitchPath.PitchType.CLONE_BALL, clone_index
	)


func _test_clone(clone_index: int) -> void:
	var first_seen := -1.0
	var last_travel := 0.0
	var is_forward := true
	var previous_travel := 0.0
	for step_index in range(STEP_COUNT + 1):
		var progress := step_index * STEP
		var travel_fraction := PitchPath.calc_clone_travel(progress, SWEET_SPOT, clone_index)
		is_forward = is_forward and travel_fraction >= previous_travel
		previous_travel = travel_fraction
		if not _is_clone_seen(progress, clone_index):
			continue
		first_seen = progress if first_seen < 0.0 else first_seen
		last_travel = travel_fraction
	_check(first_seen > 0.3 and first_seen < 0.5, "假球 %d 飛到一半才出現（%.2f）" % [clone_index, first_seen])
	_check(
		(
			is_equal_approx(
				PitchPath.calc_clone_travel(first_seen, SWEET_SPOT, clone_index), first_seen
			)
			and PitchPath.calc_clone_offset(first_seen, SWEET_SPOT, clone_index).is_zero_approx()
		),
		"假球 %d 出現那一刻跟真球疊在一起" % clone_index
	)
	_check(is_forward, "假球 %d 全程往前，沒有倒退" % clone_index)
	_check(
		last_travel > 0.7 and last_travel < SWEET_SPOT,
		"假球 %d 進本壘前消失（飛到 %.2f）" % [clone_index, last_travel]
	)
	_check(
		PitchPath.calc_clone_offset(SWEET_SPOT, SWEET_SPOT, clone_index).length() > 1.5,
		"假球 %d 最後離真球超過一格半" % clone_index
	)
	_check(
		not PitchPath.is_clone_visible(0.6, SWEET_SPOT, PitchPath.PitchType.FASTBALL, clone_index),
		"別種球沒有假球 %d" % clone_index
	)


func _test_clone_order() -> void:
	var progress := SWEET_SPOT - 0.05
	var early_travel := PitchPath.calc_clone_travel(progress, SWEET_SPOT, 0)
	var late_travel := PitchPath.calc_clone_travel(progress, SWEET_SPOT, 1)
	_check(early_travel > progress and late_travel < progress, "一顆假球比真的早到，一顆比真的晚到")
	_check(
		not _is_clone_seen(SWEET_SPOT, 0) and _is_clone_seen(SWEET_SPOT, 1), "真球到落點時，早的已經消失、晚的還在飛"
	)
