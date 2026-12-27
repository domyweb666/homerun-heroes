extends SceneTree
## HitFlight 路線的測試：從平常的鏡頭看過去，球飛的樣子對不對。不開視窗就能跑。
##
## 執行：Godot --headless --path . --script res://features/batting/hit_flight_test.gd
## 有任何一條沒過，結束碼是 1。

const BATTING_SCRIPT: GDScript = preload("res://features/batting/batting.gd")
const FRAMES_PER_SEC: float = 60.0
# 打中窗口裡從最早到最晚，一壘、二壘、全壘打都有。
const OFFSETS: Array[float] = [-0.069, -0.05, -0.03, -0.02, 0.0, 0.02, 0.03, 0.05, 0.069]
# 飛一秒是平常的全壘打範圍；0.3 秒是最快的快速球，全壘打放得最寬，早晚差很多的球也會飛成全壘打。
const SLOW_FLIGHT_SEC: float = 1.0
const FASTEST_FLIGHT_SEC: float = 0.3
const CONTACTS_M: Array[Vector3] = [
	Vector3(-0.2, 0.84, 0.0), Vector3(0.0, 0.64, 0.0), Vector3(0.2, 0.44, 0.0)
]
# 弧頂附近一格最多轉這麼多度，再多看起來就是尖的。
const MAX_APEX_TURN_DEG: float = 30.0
const APEX_NEAR_FRAMES: int = 6
const MAX_STEP_RATIO: float = 1.6
const HALF_VIEW_DEG: float = 13.5

var _pass_count: int = 0
var _fail_count: int = 0


func _initialize() -> void:
	for contact_m in CONTACTS_M:
		for offset_progress in OFFSETS:
			_test_fair_ball(contact_m, offset_progress, SLOW_FLIGHT_SEC)
			_test_fair_ball(contact_m, offset_progress, FASTEST_FLIGHT_SEC)
		_test_foul(contact_m)
	_test_farther_is_higher()
	_test_timing()
	print("HitFlight：通過 %d 條，沒過 %d 條" % [_pass_count, _fail_count])
	quit(1 if _fail_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_fail_count += 1
	print("沒過：%s" % description)


func _judge(offset_progress: float, flight_sec: float) -> TimingJudge.SwingOutcome:
	return TimingJudge.judge_swing(TimingJudge.SWEET_SPOT_PROGRESS + offset_progress, flight_sec)


# 每一格球在畫面上的位置，單位是度：往右、往上是正的。
func _calc_seen_deg(fly_path: HitFlight.FlyPath) -> PackedVector2Array:
	var seen_deg := PackedVector2Array()
	var frame_count := floori(fly_path.fly_sec * FRAMES_PER_SEC)
	for frame in range(frame_count + 1):
		var ball_m := HitFlight.calc_ball_position_m(fly_path, float(frame) / frame_count)
		var sight_m := ball_m - BattingCamera.REST_POSITION_M
		var seen := Vector2(atan(sight_m.x / -sight_m.z), atan(sight_m.y / -sight_m.z))
		seen_deg.append(seen * rad_to_deg(1.0))
	return seen_deg


func _test_fair_ball(contact_m: Vector3, offset_progress: float, flight_sec: float) -> void:
	var outcome := _judge(offset_progress, flight_sec)
	var label := "擊球點 %s 偏 %.3f 飛 %d 公尺" % [contact_m, offset_progress, outcome.distance_m]
	var fly_path := HitFlight.calc_fair_path(contact_m, outcome)
	var seen_deg := _calc_seen_deg(fly_path)
	var start_m := HitFlight.calc_ball_position_m(fly_path, 0.0)
	_check(start_m.is_equal_approx(contact_m), "%s：從球棒上起飛" % label)
	var landing_m := HitFlight.calc_ball_position_m(fly_path, fly_path.landing_share)
	_check(
		landing_m.distance_to(HitFlight.calc_landing_position_m(outcome)) < 0.05,
		"%s：落在判定算的那一點" % label
	)
	var flat_distance_m := Vector2(landing_m.x, landing_m.z).length()
	_check(absf(flat_distance_m - outcome.distance_m) < 0.05, "%s：距離要對" % label)
	var side_sign := 1.0 if offset_progress > 0.0 else -1.0
	_check(landing_m.x * side_sign > 0.0, "%s：早往左、晚往右" % label)
	var last_x_deg := seen_deg[seen_deg.size() - 1].x
	_check(absf(last_x_deg) < HALF_VIEW_DEG, "%s：留在畫面裡（%.1f 度）" % [label, last_x_deg])
	_check(_calc_max_step_ratio(seen_deg) < MAX_STEP_RATIO, "%s：不能突然跳一大段" % label)
	if outcome.result == TimingJudge.SwingResult.HOME_RUN:
		_test_home_run_climb(seen_deg, label)
		return
	_test_hit_arc(seen_deg, fly_path, label)


func _test_home_run_climb(seen_deg: PackedVector2Array, label: String) -> void:
	for frame in range(1, seen_deg.size()):
		if seen_deg[frame].y < seen_deg[frame - 1].y:
			_check(false, "%s：第 %d 格往下掉" % [label, frame])
			return
	_check(true, label)


func _test_hit_arc(
	seen_deg: PackedVector2Array, fly_path: HitFlight.FlyPath, label: String
) -> void:
	var peak_frames := PackedInt32Array()
	for frame in range(1, seen_deg.size() - 1):
		var is_above_before := seen_deg[frame].y > seen_deg[frame - 1].y
		if is_above_before and seen_deg[frame].y >= seen_deg[frame + 1].y:
			peak_frames.append(frame)
	_check(peak_frames.size() == 1 + HitFlight.BOUNCE_COUNT, "%s：一個弧加彈兩下" % label)
	if peak_frames.is_empty():
		return
	var apex_frame := peak_frames[0]
	var landing_frame := fly_path.landing_share * (seen_deg.size() - 1)
	_check(apex_frame > landing_frame * 0.4, "%s：弧頂太早（第 %d 格）" % [label, apex_frame])
	var max_turn_deg := 0.0
	for frame in range(apex_frame - APEX_NEAR_FRAMES, apex_frame + APEX_NEAR_FRAMES + 1):
		var before := seen_deg[frame] - seen_deg[frame - 1]
		var after := seen_deg[frame + 1] - seen_deg[frame]
		max_turn_deg = maxf(max_turn_deg, absf(rad_to_deg(before.angle_to(after))))
	_check(max_turn_deg < MAX_APEX_TURN_DEG, "%s：弧頂一格轉 %.0f 度" % [label, max_turn_deg])
	for landing_share: float in [fly_path.landing_share, 1.0]:
		var height_m := HitFlight.calc_ball_position_m(fly_path, landing_share).y
		_check(
			absf(height_m - HitFlight.HIT_LANDING_HEIGHT_M) < 0.1,
			"%s：落地和最後都貼著草地（%.2f）" % [label, height_m]
		)


# 從弧頂往下、彈地都會變快，只看往上飛的那一段：後一格不能比前一格突然大很多。
func _calc_max_step_ratio(seen_deg: PackedVector2Array) -> float:
	var max_ratio := 0.0
	for frame in range(2, seen_deg.size()):
		if seen_deg[frame].y <= seen_deg[frame - 1].y:
			return max_ratio
		var before := seen_deg[frame - 1].distance_to(seen_deg[frame - 2])
		max_ratio = maxf(max_ratio, seen_deg[frame].distance_to(seen_deg[frame - 1]) / before)
	return max_ratio


func _test_foul(contact_m: Vector3) -> void:
	for is_late: bool in [false, true]:
		var fly_path := HitFlight.calc_foul_path(contact_m, is_late)
		var seen_deg := _calc_seen_deg(fly_path)
		var last_x_deg := seen_deg[seen_deg.size() - 1].x
		var side_sign := 1.0 if is_late else -1.0
		_check(last_x_deg * side_sign > HALF_VIEW_DEG, "界外球要從自己那一邊飛出畫面")
		var start_m := HitFlight.calc_ball_position_m(fly_path, 0.0)
		_check(start_m.is_equal_approx(contact_m), "界外球從球棒上起飛")


func _test_farther_is_higher() -> void:
	var last_top_deg := 0.0
	for offset_progress: float in [0.069, 0.05, 0.03]:
		var outcome := _judge(offset_progress, SLOW_FLIGHT_SEC)
		var top_deg := 0.0
		for seen in _calc_seen_deg(HitFlight.calc_fair_path(CONTACTS_M[1], outcome)):
			top_deg = maxf(top_deg, seen.y)
		_check(top_deg > last_top_deg, "飛 %d 公尺要比近的高" % outcome.distance_m)
		last_top_deg = top_deg


func _test_timing() -> void:
	var release_sec: float = (
		BATTING_SCRIPT.PREPARE_SEC
		+ BATTING_SCRIPT.PITCHER_RELEASE_SEC / BATTING_SCRIPT.THROW_PLAY_SPEED
	)
	_check(HitFlight.HIT_FLY_SEC < release_sec, "安打的球要在下一球出手前收乾淨")
	var foul_sec := HitFlight.FOUL_FLY_SEC
	_check(foul_sec < release_sec, "界外球要在下一球出手前收乾淨")
