extends SceneTree
## 打者全壘打舉棒的測試：只有全壘打會舉，揮擊那一段跟平常一模一樣，舉起來時棒子朝上、右手放開。
## 舉完在下一球抬腿之前就站回預備，抬腿的時間沒有變。
##
## 執行：Godot --headless --path . --script res://features/batting/batter_cheer_test.gd
## 有任何一條沒過，結束碼是 1。不開畫面時煙火的 shader 讀不到數字，會印 fireworks.gd 的錯，跟這裡測的無關。

const BATTING_SCENE: PackedScene = preload("res://features/batting/batting.tscn")
const BATTER_SCENE: PackedScene = preload("res://features/batting/batter_model.tscn")
const BATTING_SCRIPT: GDScript = PitcherBody.BATTING_SCRIPT
const CHEER: StringName = BATTING_SCRIPT.CHEER_ANIMATION
const SWING: StringName = BATTING_SCRIPT.SWING_ANIMATION
const READY: StringName = BATTING_SCRIPT.READY_ANIMATION
const LOAD: StringName = BATTING_SCRIPT.LOAD_ANIMATION
const STEP_SEC: float = 1.0 / 60.0
# 這段時間裡舉棒跟揮棒每根骨頭都要一樣，揮擊的力道才沒有被打斷。
const SAME_AS_SWING_SEC: float = 0.28
# 重點姿勢停在畫面上的這段時間。
const HOLD_START_SEC: float = 0.65
const HOLD_END_SEC: float = 1.08
const MIN_BAT_UP: float = 0.95
# 右手放開之後離左手至少這麼遠，單位是模型自己的公尺。
const MIN_HANDS_APART_M: float = 0.4
const MAX_FOOT_SLIDE_M: float = 0.005
const POSE_ERROR_M: float = 0.003
const TIME_ERROR_SEC: float = 0.05
const MAX_WAIT_FRAMES: int = 900
const BODY_BONES: Array[String] = [
	"mixamorig_Hips",
	"mixamorig_Head",
	"mixamorig_LeftHand",
	"mixamorig_RightHand",
	"mixamorig_LeftToeBase",
	"mixamorig_RightToeBase",
	"SweetSpot",
]
# [揮棒時球飛完幾成, 是不是全壘打, 打者該播哪一段]。
const SWINGS: Array[Array] = [
	[TimingJudge.SWEET_SPOT_PROGRESS, true, CHEER],
	[TimingJudge.SWEET_SPOT_PROGRESS + TimingJudge.HOME_RUN_WIDTH_PROGRESS, false, SWING],
]

var _pass_count: int = 0
var _failure_count: int = 0
var _batter: Node3D = null
var _commands: AnimationPlayer = null
var _tree: AnimationTree = null
var _skeleton: Skeleton3D = null


func _initialize() -> void:
	await _test_pose()
	await _test_in_game()
	print("打者舉棒測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_failure_count += 1
	print("沒過：" + description)


func _test_pose() -> void:
	_batter = BATTER_SCENE.instantiate() as Node3D
	root.add_child(_batter)
	await physics_frame
	_commands = _batter.get_node("%AnimationPlayer") as AnimationPlayer
	_tree = _batter.get_node("AnimationTree") as AnimationTree
	_skeleton = _batter.get_node("Model/Armature/Skeleton3D") as Skeleton3D
	_commands.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var cheer_sec := _commands.get_animation(CHEER).length
	_check(is_equal_approx(cheer_sec, Celebration.HOME_RUN_SEC), "舉棒 %.2f 秒跟慶祝不一樣長" % cheer_sec)
	_check_swing_untouched()
	_check_hold()
	_check_return()
	_batter.free()


func _check_swing_untouched() -> void:
	var swing_path := _record_path(SWING, SAME_AS_SWING_SEC)
	var cheer_path := _record_path(CHEER, SAME_AS_SWING_SEC)
	for frame in swing_path.size():
		var error_m := _calc_pose_error_m(swing_path[frame], cheer_path[frame])
		_check(error_m < POSE_ERROR_M, "第 %d 格舉棒跟揮棒差 %.3f" % [frame, error_m])


func _check_hold() -> void:
	var path := _record_path(CHEER, HOLD_END_SEC)
	var first_frame := ceili(HOLD_START_SEC / STEP_SEC)
	var planted: Dictionary[String, Vector3] = path[first_frame]
	for frame in range(first_frame, path.size()):
		var pose: Dictionary[String, Vector3] = path[frame]
		var bat_up := (pose["SweetSpot"] - pose["mixamorig_LeftHand"]).normalized().y
		_check(bat_up > MIN_BAT_UP, "第 %d 格棒子沒有朝上：%.2f" % [frame, bat_up])
		var apart_m := pose["mixamorig_LeftHand"].distance_to(pose["mixamorig_RightHand"])
		_check(apart_m > MIN_HANDS_APART_M, "第 %d 格右手沒放開：%.2f" % [frame, apart_m])
		for toe: String in ["mixamorig_LeftToeBase", "mixamorig_RightToeBase"]:
			var slide_m := pose[toe].distance_to(planted[toe])
			_check(slide_m < MAX_FOOT_SLIDE_M, "第 %d 格 %s 滑了 %.3f" % [frame, toe, slide_m])
	var ball_pull := _batter.get_node("Model/Armature/Skeleton3D/BatToBall") as SkeletonModifier3D
	_check(is_zero_approx(ball_pull.influence), "舉棒時棒子還被拉去追球：%.2f" % ball_pull.influence)


# 舉完混回預備：抬腿之前就跟一直站著預備的樣子一樣。
func _check_return() -> void:
	_record_path(CHEER, Celebration.HOME_RUN_SEC)
	_commands.play(READY)
	_advance(BATTING_SCRIPT.PREPARE_SEC)
	var mixes: Array[StringName] = [&"LoadMix", &"SwingMix", &"ContactMix", &"CheerMix"]
	for mix in mixes:
		var amount: float = _tree["parameters/%s/blend_amount" % mix]
		_check(is_zero_approx(amount), "抬腿前 %s 還剩 %.2f" % [mix, amount])
	_check(_commands.current_animation == READY, "抬腿前不是在預備")


# 從擊球那一格播起，每一格記下每根骨頭在哪。
func _record_path(command: StringName, length_sec: float) -> Array[Dictionary]:
	var path: Array[Dictionary] = []
	_commands.stop()
	_commands.play(command)
	_commands.seek(0.0, true)
	_tree.advance(0.0)
	for frame in floori(length_sec / STEP_SEC):
		_advance(STEP_SEC)
		var pose: Dictionary[String, Vector3] = {}
		for bone in BODY_BONES:
			pose[bone] = _skeleton.get_bone_global_pose(_skeleton.find_bone(bone)).origin
		path.append(pose)
	return path


func _advance(length_sec: float) -> void:
	for frame in roundi(length_sec / STEP_SEC):
		_commands.advance(STEP_SEC)
		_tree.advance(STEP_SEC)


func _calc_pose_error_m(expected: Dictionary, actual: Dictionary) -> float:
	var biggest_error_m := 0.0
	for bone: String in expected:
		biggest_error_m = maxf(biggest_error_m, expected[bone].distance_to(actual[bone]))
	return biggest_error_m


# 真的打擊畫面，一球全壘打、一球普通安打：只有全壘打舉棒，下一球準時抬腿。
func _test_in_game() -> void:
	for swing: Array in SWINGS:
		var scene := BATTING_SCENE.instantiate()
		root.add_child(scene)
		await physics_frame
		(scene.get_node("%StartScreen/%StartButton") as Button).pressed.emit()
		(scene.get_node("%Shop") as Shop).visible = false
		(scene.get_node("%Arena") as Arena).introduce(GameFlow.start_new_game())
		var player := FieldView.find_animation_player(scene.get_node("%Batter") as Node3D)
		var pitcher := FieldView.find_animation_player(scene.get_node("%Pitcher") as Node3D)
		await _hit_ball(scene, swing[0])
		var outcome: TimingJudge.SwingOutcome = scene._swing_outcome
		var is_home_run := outcome.result == TimingJudge.SwingResult.HOME_RUN
		_check(is_home_run == swing[1], "%.2f 揮出 %d" % [swing[0], outcome.result])
		await _wait_until(func() -> bool: return player.is_playing())
		_check(player.current_animation == swing[2], "打者播了 %s" % player.current_animation)
		if is_home_run:
			await _check_next_pitch(player, pitcher)
		scene.free()


func _hit_ball(scene: Node, swing_progress: float) -> void:
	await _wait_until(func() -> bool: return scene._pitch_progress >= swing_progress - STEP_SEC)
	(scene.get_node("%TapArea") as Button).button_down.emit()


func _check_next_pitch(player: AnimationPlayer, pitcher: AnimationPlayer) -> void:
	var cheer_frame := Engine.get_physics_frames()
	await _wait_until(func() -> bool: return player.current_animation == READY)
	var ready_frame := Engine.get_physics_frames()
	var throwing: StringName = BATTING_SCRIPT.THROW_ANIMATION
	await _wait_until(func() -> bool: return pitcher.current_animation == throwing)
	var throw_frame := Engine.get_physics_frames()
	_check_time(ready_frame - cheer_frame, Celebration.HOME_RUN_SEC, "舉棒到回預備")
	_check_time(throw_frame - ready_frame, BATTING_SCRIPT.PREPARE_SEC, "回預備到下一球抬腿")
	await _wait_until(func() -> bool: return player.current_animation != READY)
	_check(player.current_animation == LOAD, "下一球出手時打者播 %s" % player.current_animation)


func _check_time(frame_count: int, expected_sec: float, title: String) -> void:
	var actual_sec := frame_count * STEP_SEC
	var is_on_time := absf(actual_sec - expected_sec) <= TIME_ERROR_SEC
	_check(is_on_time, "%s要 %.3f 秒，實際 %.3f 秒" % [title, expected_sec, actual_sec])


func _wait_until(is_done: Callable) -> void:
	for frame in MAX_WAIT_FRAMES:
		if is_done.call():
			return
		await physics_frame
	_check(false, "等不到")
