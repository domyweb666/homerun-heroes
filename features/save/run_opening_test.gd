extends SceneTree
## 開局的測試：真的打擊畫面，新的一輪直接打第一位投手，打贏或接著上次打才進商店，還有第一球前的那一句話。
##
## 執行：Godot --headless --path . --script res://features/save/run_opening_test.gd
## 有任何一條沒過，結束碼是 1。
## 餵壞掉的存檔時會照設計印出 ERROR，那是預期的。

const BATTING_SCENE: PackedScene = preload("res://features/batting/batting.tscn")
const TEST_PATH: String = "user://test_run_opening.json"
const HOW_TO_TEXT: String = "圓圈變綠就點"
const MAX_WAIT_FRAMES: int = 900
const SWEET_SPOT: float = 0.8

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	RunSave.new(TEST_PATH).clear_run()
	await _test_new_round()
	await _test_broken_save()
	await _test_resumed_run()
	await _test_hint_text()
	RunSave.new(TEST_PATH).clear_run()
	print("開局測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_failure_count += 1
	print("沒過：" + description)


# 存檔換成測試自己的，不碰真的那一份。開始畫面自己的測試在 start_screen_test.gd，這裡直接按開始。
func _open_scene() -> Node:
	var scene := BATTING_SCENE.instantiate()
	scene._run_save = RunSave.new(TEST_PATH)
	root.add_child(scene)
	await physics_frame
	(scene.get_node("%StartScreen/%StartButton") as Button).pressed.emit()
	return scene


func _wait_until(is_done: Callable, description: String) -> void:
	for frame in MAX_WAIT_FRAMES:
		if is_done.call():
			return
		await physics_frame
	_check(false, "等不到：" + description)


func _get_intro(scene: Node) -> Button:
	return scene.get_node("%Arena").get_node("%Intro") as Button


# 第一位亮卡、開打、揮第一棒、打贏進商店、按上場、輸掉再來一次，一路走完。
func _test_new_round() -> void:
	var scene: Node = await _open_scene()
	var shop := scene.get_node("%Shop") as Shop
	var hint := scene.get_node("%SwingHint") as SwingHint
	var flow: GameFlow = scene._game_flow
	_check(not shop.visible and _get_intro(scene).visible, "按了開始就是第一位投手亮卡，不是商店")
	_check(flow.pitcher_order == 0 and flow.get_pitches_left() == 10, "第一位、10 球")
	_check(flow.money == GameFlow.START_MONEY and flow.pitcher_score == 0, "開局的錢還在，0 分")
	_check(not hint.visible, "亮卡的時候還沒有提示")
	await _wait_until(func() -> bool: return not _get_intro(scene).visible, "亮卡演完")
	var is_first_time: bool = scene._hud.get_best_score() == 0
	_check(hint.visible == is_first_time, "第一球準備時，沒打完過一輪的人看得到提示")
	await _swing_at_sweet_spot(scene)
	_check(not hint.visible, "揮過第一棒提示就收掉")
	_check(flow.home_run_count == 1, "照提示按得到全壘打")
	flow.pitcher_score = flow.get_target_score() - 1
	await _swing_at_sweet_spot(scene)
	_check(not hint.visible, "第二球不再出現提示")
	await _wait_until(func() -> bool: return shop.visible, "打贏第一位進商店")
	_check(flow.money > GameFlow.START_MONEY, "開局的錢加上過關領的錢一起帶進商店")
	shop.visible = false
	shop.closed.emit()
	_check(flow.pitcher_order == 1 and _get_intro(scene).visible, "按上場，第二位投手亮卡")
	scene._hud.retry_pressed.emit()
	_check(scene._game_flow != flow and scene._game_flow.pitcher_order == 0, "再來一次是新的一輪")
	_check(not shop.visible and _get_intro(scene).visible, "再來一次也是直接打第一位")
	scene.free()


func _swing_at_sweet_spot(scene: Node) -> void:
	var is_flying := func() -> bool:
		return scene._phase == scene.BattingPhase.PITCHING and scene._pitch_progress < 0.5
	await _wait_until(is_flying, "球出手")
	var step: float = scene._speed_scale / 60.0 / PitchSpeed.get_duration_sec(scene._pitch_type)
	var is_near := func() -> bool: return scene._pitch_progress >= SWEET_SPOT - step * 0.5
	await _wait_until(is_near, "球到最佳揮擊點")
	(scene.get_node("%TapArea") as Button).button_down.emit()


# 上一局的存檔壞了：開局沒有商店可以說，改在第一球前說，提示讓位。
func _test_broken_save() -> void:
	JsonFile.write_dictionary(TEST_PATH, {"format": 0})
	var scene: Node = await _open_scene()
	var hint := scene.get_node("%SwingHint") as SwingHint
	_check(not (scene.get_node("%Shop") as Shop).visible, "存檔壞了也是直接打第一位")
	await _wait_until(func() -> bool: return not _get_intro(scene).visible, "亮卡演完")
	_check(hint.visible and hint.text == RunSave.NOTICE_BROKEN, "第一球前說上一局壞了")
	scene.free()


func _test_resumed_run() -> void:
	var saved_flow := GameFlow.start_new_game(3)
	saved_flow.round_step = GameFlow.RoundStep.PITCHER_BEATEN
	saved_flow.pitch_count = 8
	RunSave.new(TEST_PATH).keep_run(saved_flow)
	var scene: Node = await _open_scene()
	var shop := scene.get_node("%Shop") as Shop
	_check(shop.visible and not _get_intro(scene).visible, "接著上次打，先回到商店")
	var title_label := shop.get_node("%TitleLabel") as Label
	_check(title_label.text == RunSave.NOTICE_RESUMED, "商店說接著上次打")
	shop.visible = false
	shop.closed.emit()
	_check(scene._game_flow.pitcher_order == 1, "按上場接到第二位")
	await _wait_until(func() -> bool: return not _get_intro(scene).visible, "亮卡演完")
	_check(not (scene.get_node("%SwingHint") as SwingHint).visible, "接著打的人不用教")
	scene.free()


func _test_hint_text() -> void:
	var hint := (
		(load("res://features/batting/swing_hint.tscn") as PackedScene).instantiate() as SwingHint
	)
	root.add_child(hint)
	await process_frame
	for row: Array in [[0, "", HOW_TO_TEXT], [1, "", ""], [0, "壞了", "壞了"], [99, "壞了", "壞了"]]:
		hint.set_up_round(row[0], row[1])
		_check(hint.text == row[2] and not hint.visible, "最高 %d 分、存檔「%s」" % [row[0], row[1]])
		hint.show_before_pitch()
		_check(hint.visible == not(row[2] as String).is_empty(), "有話要說才亮")
	for letter in HOW_TO_TEXT:
		_check(BigWord.FONT.has_char(letter.unicode_at(0)), "海報字型有收「%s」" % letter)
	hint.text = RunSave.NOTICE_BROKEN
	_check(hint.get_minimum_size().x <= hint.custom_minimum_size.x, "最長的那句放得下")
	hint.free()
