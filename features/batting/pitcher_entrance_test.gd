extends SceneTree
## 新投手進場的測試：每位演自己的那一段，十三段都不同，兩副身體該有的動作都在。
## 節拍表每一段都有人演、寫的特效和聲音都存在、投手卡留得夠久。演完或演到一半被點掉，下一球抬腿前人站回原位、
## 大小還原、特效收乾淨、聲音停掉、鏡頭回到平常，出手照原本的時間。
##
## 執行：Godot --headless --path . --script res://features/batting/pitcher_entrance_test.gd
## 有任何一條沒過，結束碼是 1。

const BATTING_SCENE: PackedScene = preload("res://features/batting/batting.tscn")
const BATTING_SCRIPT: GDScript = PitcherBody.BATTING_SCRIPT
const THROW: StringName = BATTING_SCRIPT.THROW_ANIMATION
const PITCHER_COUNT: int = 12
const BOSS_ROLL_COUNT: int = 40
const ENTRANCE_COUNT: int = 13
const STEP_SEC: float = 1.0 / 60.0
# 計時器、動畫、這裡數格子各差一格，跟 pitcher_reaction_test.gd 一樣留三格。
const TIME_ERROR_SEC: float = 0.05
# 多米定的：一般投手最多 1.9 秒，冠軍最多 2.4 秒，投手卡的字至少停 0.8 秒。
const MAX_TOTAL_SEC: float = 1.9
const MAX_CHAMPION_SEC: float = 2.4
const MIN_CARD_SEC: float = 0.8
const CHAMPION_ENTRANCE: StringName = &"enter_quake"
# 落雷會照亮背景，一秒最多兩道。
const MAX_BOLTS: int = 2
const EXPLANATION_KEY: String = "說明"
const POSITION_ERROR_M: float = 0.01
# 待機跟投球的第一格，骨盆本來就差 2.2 公分。
const HIPS_ERROR_M: float = 0.03
const HIPS_BONE: String = "mixamorig_Hips"
const HAND_BONE: String = "mixamorig_LeftHand"
const HEAD_BONE: String = "mixamorig_Head"
const MAX_WAIT_FRAMES: int = 300
# 從第幾秒點掉，零是不點、等它演完。最早點得掉的時候飄飄還在半空中。
const SKIP_SECS: Array[float] = [0.0, Arena.TAP_GUARD_SEC + STEP_SEC * 2.0]

var _pass_count: int = 0
var _failure_count: int = 0
var _pitcher_scale: Vector3 = Vector3.ZERO


func _initialize() -> void:
	var flows := _find_flows()
	_test_tables(flows)
	var scene := BATTING_SCENE.instantiate()
	root.add_child(scene)
	_test_scene_animations(scene, flows.keys())
	_pitcher_scale = (scene.get_node("%Pitcher") as Node3D).scale
	await physics_frame
	(scene.get_node("%StartScreen/%StartButton") as Button).pressed.emit()
	for entrance: StringName in flows:
		for skip_sec in SKIP_SECS:
			await _test_entrance(scene, flows[entrance], entrance, skip_sec)
	scene.free()
	print("投手進場測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_failure_count += 1
	print("沒過：" + description)


# 把十二位投手和每一種王牌抽法走一遍，每一段進場留一個會演到它的局面。
func _find_flows() -> Dictionary[StringName, GameFlow]:
	var flows: Dictionary[StringName, GameFlow] = {}
	var performers: Dictionary[StringName, String] = {}
	for pitcher_order in PITCHER_COUNT:
		for boss_roll in BOSS_ROLL_COUNT:
			var flow := GameFlow.new()
			flow.pitcher_order = pitcher_order
			flow.boss_roll = boss_roll
			var entrance := BatterSwitch.get_entrance(flow)
			var performer := Arena.get_pitcher_name(flow)
			var first_performer: String = performers.get_or_add(entrance, performer)
			if first_performer != performer:
				_check(false, "%s 跟 %s 演同一段" % [performer, first_performer])
			flows[entrance] = flow
	return flows


func _test_tables(flows: Dictionary[StringName, GameFlow]) -> void:
	_check(flows.size() == ENTRANCE_COUNT, "十三位各演一段，實際 %d 段" % flows.size())
	var boss_flow := flows[&"enter_quake"]
	_check(boss_flow.get_boss() == BossRules.Boss.CHAMPION, "冠軍演雙拳砸地，王牌先於名單")
	_check(BatterSwitch.get_entrance(GameFlow.new()) == &"enter_slam", "第一位終結者演從天而降")
	var sheet := EntranceShow.SHEET.data as Dictionary
	for key: String in sheet:
		var is_known := key in [EXPLANATION_KEY, "default"] or flows.has(key)
		_check(is_known, "節拍表的 %s 有人演" % key)
	for entrance: StringName in flows:
		_check(sheet.has(entrance), "節拍表有 %s" % entrance)
		_test_entry(entrance, EntranceShow.get_entry(entrance))


func _test_entry(entrance: StringName, entry: Dictionary) -> void:
	var total_sec := entry["total_sec"] as float
	var card_sec := entry["card_sec"] as float
	var max_sec := MAX_CHAMPION_SEC if entrance == CHAMPION_ENTRANCE else MAX_TOTAL_SEC
	_check(total_sec <= max_sec, "%s 不能超過 %.1f 秒" % [entrance, max_sec])
	_check(total_sec - card_sec >= MIN_CARD_SEC, "%s 投手卡停得夠久" % entrance)
	_check(((entry["shots"] as Array)[0] as Array)[0] == 0.0, "%s 第一個鏡頭從 0 秒開始" % entrance)
	var bolt_count := 0
	for beat: Dictionary in entry["beats"]:
		_check((beat["sec"] as float) < total_sec, "%s 的每一拍都在演完之前" % entrance)
		for fx_name: String in beat.get("fx", {}):
			_check(EntranceShow.Fx.has(fx_name), "%s 的特效 %s 有這一種" % [entrance, fx_name])
			bolt_count += 1 if fx_name == "BOLT" else 0
	_check(bolt_count <= MAX_BOLTS, "%s 落雷最多 %d 道" % [entrance, MAX_BOLTS])


# 節拍表叫的場景動畫都在，沒打錯名字；雙胞胎的分身會演他自己那一段。
func _test_scene_animations(scene: Node, entrances: Array[StringName]) -> void:
	var show := scene.get_node("%EntranceShow")
	var player := show.get_node("%SceneAnimations") as AnimationPlayer
	for entrance in entrances:
		for beat: Dictionary in EntranceShow.get_entry(entrance)["beats"]:
			var animation_name: String = beat.get("scene_animation", "")
			var is_known := animation_name.is_empty() or player.has_animation(animation_name)
			_check(is_known, "%s 的場景動畫 %s 有這一段" % [entrance, animation_name])
	var twin_player := show.get_node("Effects/Twin/Body/AnimationPlayer") as AnimationPlayer
	_check(twin_player.has_animation(&"enter_double"), "分身會演雙胞胎的進場")


# 走真的流程：商店關掉、進場、（點掉）、準備第一球、抬腿、出手。
func _test_entrance(scene: Node, flow: GameFlow, entrance: StringName, skip_sec: float) -> void:
	var title := "%s（%s）" % [entrance, "點掉" if skip_sec > 0.0 else "演完"]
	var player := FieldView.find_animation_player(scene.get_node("%Pitcher") as Node3D)
	var camera := scene.get_node("%Camera") as BattingCamera
	var intro := scene.get_node("%Arena").get_node("%Intro") as Button
	var shop := scene.get_node("%Shop") as Shop
	scene.set("_game_flow", flow)
	shop.visible = false
	shop.closed.emit()
	_check(player.current_animation == entrance, title + "一開始就在演")
	var show := scene.get_node("%EntranceShow") as EntranceShow
	var total_sec := EntranceShow.get_entry(entrance)["total_sec"] as float
	_check(player.get_animation(entrance).length <= total_sec + STEP_SEC, title + "在亮卡時間內演得完")
	_check(camera.position.z < BattingCamera.REST_POSITION_M.z * -1.0, title + "鏡頭走到投手面前")
	var intro_frames := 0
	while intro.visible and intro_frames < MAX_WAIT_FRAMES:
		if skip_sec > 0.0 and intro_frames * STEP_SEC >= skip_sec:
			intro.button_down.emit()
		intro_frames += 1
		await physics_frame
	var expected_sec := skip_sec if skip_sec > 0.0 else total_sec
	_check_time(intro_frames, expected_sec, title + "亮卡")
	for effect: Node3D in show.get_node("%Effects").get_children():
		_check(not effect.visible, "%s收掉 %s" % [title, effect.name])
	_check_time(await _count_frames_to(player, THROW), BATTING_SCRIPT.PREPARE_SEC, title + "到抬腿")
	_check_ready_to_throw(scene, player, title)
	for sound: AudioStreamPlayer in show.get_node("%Sounds").get_children():
		_check(not sound.playing, "%s的聲音 %s 停掉" % [title, sound.name])
	var ball := scene.get_node("%Ball") as Node3D
	var release_frames := 0
	while not ball.visible and release_frames < MAX_WAIT_FRAMES:
		release_frames += 1
		await physics_frame
	var release_sec: float = BATTING_SCRIPT.PITCHER_RELEASE_SEC / BATTING_SCRIPT.THROW_PLAY_SPEED
	_check_time(release_frames, release_sec, title + "抬腿到出手")
	# 停在這裡，下一位才不會接到這一球的結果。
	scene.set("_phase", BATTING_SCRIPT.BattingPhase.HALTED)
	(scene.get_node("%FieldView") as FieldView).hide_ball()


# 抬腿那一刻：身體的位移歸零、骨盆跟投球動作的第一格同一個地方、鏡頭在平常的位置。
func _check_ready_to_throw(scene: Node, player: AnimationPlayer, title: String) -> void:
	var model := PitcherBody.get_shown_model(scene.get_node("%Pitcher") as Node3D)
	var body := model.get_node(PitcherBody.PITCHER_BODY_NAME) as Node3D
	var skeleton := body.get_node("Skeleton3D") as Skeleton3D
	_check(body.position.length() < POSITION_ERROR_M, title + "身體回到原位")
	var pitcher := scene.get_node("%Pitcher") as Node3D
	_check(pitcher.scale.is_equal_approx(_pitcher_scale), title + "人的大小還原")
	var hand_scale := skeleton.get_bone_pose_scale(skeleton.find_bone(HAND_BONE))
	_check(hand_scale.is_equal_approx(Vector3.ONE), "%s拳頭回到原本大小 %s" % [title, hand_scale])
	var head_scale := skeleton.get_bone_pose_scale(skeleton.find_bone(HEAD_BONE))
	_check(head_scale.is_equal_approx(Vector3.ONE), "%s頭回到原本大小 %s" % [title, head_scale])
	var hips_m := skeleton.get_bone_pose_position(skeleton.find_bone(HIPS_BONE))
	player.seek(0.0, true)
	var throw_hips_m := skeleton.get_bone_pose_position(skeleton.find_bone(HIPS_BONE))
	var gap_m := hips_m.distance_to(throw_hips_m)
	_check(gap_m < HIPS_ERROR_M, "%s抬腿時骨盆偏 %.3f" % [title, gap_m])
	var camera := scene.get_node("%Camera") as BattingCamera
	_check(camera.position.is_equal_approx(BattingCamera.REST_POSITION_M), title + "鏡頭回到平常的位置")
	_check(is_equal_approx(camera.fov, BattingCamera.REST_FOV_DEG), title + "視角回到平常")


func _count_frames_to(player: AnimationPlayer, animation_name: StringName) -> int:
	var frames := 0
	while player.current_animation != animation_name and frames < MAX_WAIT_FRAMES:
		frames += 1
		await physics_frame
	return frames


func _check_time(frames: int, expected_sec: float, title: String) -> void:
	var actual_sec := frames * STEP_SEC
	_check(
		absf(actual_sec - expected_sec) <= TIME_ERROR_SEC,
		"%s要 %.3f 秒，實際 %.3f 秒" % [title, expected_sec, actual_sec]
	)
