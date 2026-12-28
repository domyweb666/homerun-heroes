extends SceneTree
## 投手反應的測試：漏球得意、被打全壘打或打到過關崩潰，界外球和一般安打不反應。
## 反應完下一球照原本的時間出手，人類和外星人的身體都回到原位，手上不會冒出球。
##
## 執行：Godot --headless --path . --script res://features/batting/pitcher_reaction_test.gd
## 有任何一條沒過，結束碼是 1。

const BATTING_SCENE: PackedScene = preload("res://features/batting/batting.tscn")
const HUMAN_AND_ALIEN: Array[int] = [PitcherBody.NO_ALIEN_INDEX, 0]
const NO_REACTION: StringName = PitcherBody.BATTING_SCRIPT.THROW_ANIMATION
const BEATEN: StringName = BatterSwitch.BEATEN_ANIMATION
const SMUG: StringName = BatterSwitch.SMUG_ANIMATION
# [打出什麼, 這一球之後走到哪一步, 預期投手在播哪一段]，沒有反應就是繼續播投球的收勢。
const SCENARIOS: Array[Array] = [
	[TimingJudge.SwingResult.NO_SWING, GameFlow.RoundStep.BATTING, SMUG],
	[TimingJudge.SwingResult.TOO_EARLY, GameFlow.RoundStep.BATTING, SMUG],
	[TimingJudge.SwingResult.TOO_LATE, GameFlow.RoundStep.BATTING, SMUG],
	[TimingJudge.SwingResult.TOO_LATE, GameFlow.RoundStep.ROUND_OVER, SMUG],
	[TimingJudge.SwingResult.FOUL, GameFlow.RoundStep.BATTING, NO_REACTION],
	[TimingJudge.SwingResult.SINGLE, GameFlow.RoundStep.BATTING, NO_REACTION],
	[TimingJudge.SwingResult.DOUBLE, GameFlow.RoundStep.BATTING, NO_REACTION],
	[TimingJudge.SwingResult.DOUBLE, GameFlow.RoundStep.ROUND_OVER, NO_REACTION],
	[TimingJudge.SwingResult.SINGLE, GameFlow.RoundStep.PITCHER_BEATEN, BEATEN],
	[TimingJudge.SwingResult.DOUBLE, GameFlow.RoundStep.CLEARED, BEATEN],
	[TimingJudge.SwingResult.HOME_RUN, GameFlow.RoundStep.BATTING, BEATEN],
	[TimingJudge.SwingResult.HOME_RUN, GameFlow.RoundStep.PITCHER_BEATEN, BEATEN],
]
const STEP_SEC: float = 1.0 / 60.0
# 全壘打那一球接反應時，收勢大約播到這一秒。
const LATE_THROW_SEC: float = 1.8
# 一格最多移這麼多，再多看起來就是瞬間橫移。單位是模型自己的公尺。
const MAX_STEP_M: float = 0.03
const POSITION_ERROR_M: float = 0.002
const HIDDEN_BALL_SCALE: float = 0.01
# 計時器、動畫、這裡數格子各差一格，加起來最多三格。加反應之前抬腿到出手量到的也是 22 格。
const TIME_ERROR_SEC: float = 0.05
const MAX_WAIT_FRAMES: int = 600
const RELEASE_MOMENT: StringName = &"出手"
const HIDE_MOMENT: StringName = &"收球"
# 投第一球、沒揮、得意、混回待機、投第二球。
const EXPECTED_MOMENTS: Array[StringName] = [
	NO_REACTION,
	RELEASE_MOMENT,
	HIDE_MOMENT,
	SMUG,
	&"idle",
	NO_REACTION,
	RELEASE_MOMENT,
]

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	await _test_reactions()
	await _test_next_pitch()
	print("投手反應測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_failure_count += 1
	print("沒過：" + description)


func _test_reactions() -> void:
	var scene := BATTING_SCENE.instantiate()
	root.add_child(scene)
	await physics_frame
	(scene.get_node("%StartScreen/%StartButton") as Button).pressed.emit()
	var pitcher := scene.get_node("%Pitcher") as Node3D
	var player := FieldView.find_animation_player(pitcher)
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for alien_index in HUMAN_AND_ALIEN:
		PitcherBody.show_pitcher(pitcher, BossRules.Boss.NONE, alien_index)
		var title := "人類" if alien_index == PitcherBody.NO_ALIEN_INDEX else "外星人"
		_check(BatterSwitch.has_reactions(player), title + "兩段反應都在")
		for scenario: Array in SCENARIOS:
			player.play(NO_REACTION)
			BatterSwitch.play_reaction(player, scenario[0], scenario[1])
			var played := player.current_animation
			_check(played == scenario[2], "%s %s 播了 %s" % [title, scenario, played])
		for reaction in BatterSwitch.REACTION_ANIMATIONS:
			_check_body_path(pitcher, reaction, "%s的 %s" % [title, reaction])
	scene.free()


# 收勢、反應、混回待機整段走一遍：不會瞬間橫移，反應時手上沒有球，最後站回原位。
func _check_body_path(pitcher: Node3D, reaction: StringName, title: String) -> void:
	var player := FieldView.find_animation_player(pitcher)
	var body := (
		PitcherBody.get_shown_model(pitcher).get_node(PitcherBody.PITCHER_BODY_NAME) as Node3D
	)
	var skeleton := body.get_node("Skeleton3D") as Skeleton3D
	var ball_bone := skeleton.find_bone("Ball")
	player.stop()
	player.play(NO_REACTION)
	player.advance(LATE_THROW_SEC)
	_check(player.get_animation(reaction).loop_mode == Animation.LOOP_NONE, title + "不循環")
	var last_x := body.position.x
	var biggest_step_m := 0.0
	player.play(reaction, BatterSwitch.REACTION_BLEND_SEC)
	for frame in ceili(Celebration.HOME_RUN_SEC / STEP_SEC):
		player.advance(STEP_SEC)
		biggest_step_m = maxf(biggest_step_m, absf(body.position.x - last_x))
		last_x = body.position.x
		var ball_scale := skeleton.get_bone_pose_scale(ball_bone).x
		_check(ball_scale < HIDDEN_BALL_SCALE, "%s第 %d 格手上有球" % [title, frame])
	player.play(FieldView.IDLE_ANIMATION, PitcherBody.BATTING_SCRIPT.PITCHER_RETURN_BLEND_SEC)
	for frame in floori(PitcherBody.BATTING_SCRIPT.PREPARE_SEC / STEP_SEC):
		player.advance(STEP_SEC)
		biggest_step_m = maxf(biggest_step_m, absf(body.position.x - last_x))
		last_x = body.position.x
	_check(biggest_step_m < MAX_STEP_M, "%s一格橫移 %.3f" % [title, biggest_step_m])
	_check(absf(last_x) < POSITION_ERROR_M, "%s抬腿前還偏 %.3f" % [title, last_x])


# 真的打擊畫面，一球都不揮：得意完，下一球準時抬腿、準時出手。
func _test_next_pitch() -> void:
	var scene := BATTING_SCENE.instantiate()
	root.add_child(scene)
	await physics_frame
	(scene.get_node("%StartScreen/%StartButton") as Button).pressed.emit()
	var arena := scene.get_node("%Arena") as Arena
	var player := FieldView.find_animation_player(scene.get_node("%Pitcher") as Node3D)
	var ball := scene.get_node("%Ball") as Node3D
	(scene.get_node("%Shop") as Shop).visible = false
	arena.introduce(GameFlow.start_new_game())
	# 哪一格換動作、哪一格出手由訊號記下來，電腦忙的時候才不會數漏。
	var moments: Array[Array] = []
	var record := func(moment: StringName) -> void:
		moments.append([moment, Engine.get_physics_frames()])
	player.current_animation_changed.connect(record)
	ball.visibility_changed.connect(
		func() -> void: record.call(RELEASE_MOMENT if ball.visible else HIDE_MOMENT)
	)
	await _wait_for_moments(moments, EXPECTED_MOMENTS.size())
	var names := moments.map(func(moment: Array) -> StringName: return moment[0])
	_check(names == Array(EXPECTED_MOMENTS), "一球不揮的順序是 %s" % [names])
	if names != Array(EXPECTED_MOMENTS):
		scene.free()
		return
	var idle_sec := _calc_gap_sec(moments, 4)
	var throw_sec := _calc_gap_sec(moments, 5)
	var release_sec := _calc_gap_sec(moments, 6)
	var batting := PitcherBody.BATTING_SCRIPT
	var expected_release_sec: float = batting.PITCHER_RELEASE_SEC / batting.THROW_PLAY_SPEED
	_check_time(idle_sec, batting.RESULT_SHOW_SEC, "得意到混回待機")
	_check_time(throw_sec, batting.PREPARE_SEC, "待機到下一球抬腿")
	_check_time(release_sec, expected_release_sec, "抬腿到出手")
	scene.free()


func _check_time(actual_sec: float, expected_sec: float, title: String) -> void:
	_check(
		absf(actual_sec - expected_sec) <= TIME_ERROR_SEC,
		"%s要 %.3f 秒，實際 %.3f 秒" % [title, expected_sec, actual_sec]
	)


# 這一件事離上一件幾秒，照物理格數算。
func _calc_gap_sec(moments: Array[Array], index: int) -> float:
	return (moments[index][1] - moments[index - 1][1]) * STEP_SEC


func _wait_for_moments(moments: Array[Array], count: int) -> void:
	for frame in MAX_WAIT_FRAMES:
		if moments.size() >= count:
			return
		await physics_frame
