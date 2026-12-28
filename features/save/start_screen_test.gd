extends SceneTree
## 開始畫面的測試：真的打擊畫面，按了才叫投手、點別的地方沒反應、打擊資訊先藏著、有中途存檔時接著打、只出現一次。
## 還有海報蓋滿畫面、按下去慢慢淡出、海報擋著時不畫後面的球場。
##
## 執行：Godot --headless --path . --script res://features/save/start_screen_test.gd
## 有任何一條沒過，結束碼是 1。
## 餵壞掉的存檔時會照設計印出 ERROR，那是預期的。

const BATTING_SCENE: PackedScene = preload("res://features/batting/batting.tscn")
const START_SCENE: PackedScene = preload("res://features/batting/start_screen.tscn")
const TEST_PATH: String = "user://test_start_screen.json"
# 沒有開始畫面的話，第一位投手這時早就投過好幾球了。
const IDLE_FRAMES: int = 600
const MAX_WAIT_FRAMES: int = 900
# 淡出的秒數換成格數後多等幾格，格子的頭尾才不會差一點點。
const EXTRA_FRAMES: int = 5
# 長螢幕、9:16 舊手機、平板、比海報還瘦長的。
const SCREEN_SIZES: Array[Vector2] = [
	Vector2(1080, 2340), Vector2(1080, 1920), Vector2(1440, 1920), Vector2(1080, 2600)
]
# 畫面中間、上面、下面各點一下，都不在按鈕上。
const EMPTY_SPOTS: Array[Vector2] = [Vector2(0.5, 0.5), Vector2(0.5, 0.05), Vector2(0.05, 0.98)]
const COVERED_PATHS: Array[String] = [
	"%Hud/%TopBoard",
	"%Arena/%ProgressBoard",
	"%Hud/%PitchTypeLabel",
	"%SwingHint",
	"%StrikeZone",
	"%TargetMarker",
	"%Pitcher",
	"%Celebration/Board",
]

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	RunSave.new(TEST_PATH).clear_run()
	await _test_before_start()
	await _test_new_round()
	await _test_broken_save()
	await _test_resumed_run()
	await _test_poster_covers()
	_test_title_letters()
	RunSave.new(TEST_PATH).clear_run()
	print("開始畫面測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_failure_count += 1
	print("沒過：" + description)


# 存檔換成測試自己的，不碰真的那一份。
func _open_scene() -> Node:
	var scene := BATTING_SCENE.instantiate()
	scene._run_save = RunSave.new(TEST_PATH)
	root.add_child(scene)
	await physics_frame
	await process_frame
	return scene


# 用真的點擊，按鈕被別的東西蓋住才查得出來。
func _tap(spot_px: Vector2) -> void:
	for is_pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = is_pressed
		event.position = spot_px
		event.global_position = spot_px
		root.push_input(event, true)


func _get_button(scene: Node) -> Button:
	return scene.get_node("%StartScreen/%StartButton") as Button


func _is_open(scene: Node) -> bool:
	return (scene.get_node("%StartScreen") as Control).is_visible_in_tree()


# 按下去之後海報還在淡出，看得到但已經不擋點擊。
func _is_blocking(scene: Node) -> bool:
	var screen := scene.get_node("%StartScreen") as Control
	return (
		screen.is_visible_in_tree()
		and screen.get_mouse_filter_with_override() == Control.MOUSE_FILTER_STOP
	)


func _wait_sec(wait_sec: float) -> void:
	for frame in ceili(wait_sec * Engine.physics_ticks_per_second) + EXTRA_FRAMES:
		await physics_frame


func _is_intro_shown(scene: Node) -> bool:
	return (scene.get_node("%Arena/%Intro") as Control).is_visible_in_tree()


func _is_shown(scene: Node, node_path: String) -> bool:
	var part := scene.get_node(node_path)
	if part is Node3D:
		return (part as Node3D).is_visible_in_tree()
	return (part as CanvasItem).is_visible_in_tree()


func _is_music_playing(scene: Node) -> bool:
	return (scene.get_node("%Sound") as BattingSound)._music_player.playing


# 放著不管、到處亂點，投手都不會上場。
func _test_before_start() -> void:
	var scene: Node = await _open_scene()
	var button := _get_button(scene)
	var view_size := root.get_visible_rect().size
	_check(_is_open(scene) and button.text == StartScreen.NEW_ROUND_TEXT, "一打開是開始畫面")
	_check(_is_blocking(scene), "開始畫面擋住後面的點擊")
	_check(not root.disable_3d, "剛打開時球場先在後面畫過")
	_check(root.get_visible_rect().encloses(button.get_global_rect()), "整顆按鈕都在畫面裡")
	_check(button.get_global_rect().position.y > view_size.y * 0.5, "按鈕在下半部，拇指按得到")
	for spot in EMPTY_SPOTS:
		_tap(view_size * spot)
	for frame in IDLE_FRAMES:
		await physics_frame
	(scene.get_node("%TapArea") as Button).button_down.emit()
	_check(_is_open(scene) and not _is_intro_shown(scene), "點別的地方，投手沒被叫上場")
	_check(scene._phase == scene.BattingPhase.HALTED, "沒按開始就不投球")
	_check(scene._swing_outcome == null and scene._game_flow.pitch_count == 0, "沒有揮棒，一球都沒投")
	for node_path in COVERED_PATHS:
		_check(not _is_shown(scene, node_path), "按開始之前看不到 %s" % node_path)
	_check(_is_music_playing(scene), "開始畫面就有音樂")
	_check(root.disable_3d, "海報擋著，後面的球場不畫")
	button.pressed.emit()
	_check(not root.disable_3d, "按下去球場馬上開回來")
	await _wait_sec(StartScreen.FIELD_WARM_UP_SEC)
	_check(not root.disable_3d, "開打之後球場不會又被關掉")
	scene.free()


# 連點兩下只開一輪，結算頁的兩顆按鈕都不回開始畫面。
func _test_new_round() -> void:
	var scene: Node = await _open_scene()
	var start_counts: Array[int] = [0]
	(scene.get_node("%StartScreen") as StartScreen).start_pressed.connect(
		func() -> void: start_counts[0] += 1
	)
	var flow: GameFlow = scene._game_flow
	var spot_px := _get_button(scene).get_global_rect().get_center()
	var music_player := (scene.get_node("%Sound") as BattingSound)._music_player
	var playback := music_player.get_stream_playback()
	_tap(spot_px)
	_tap(spot_px)
	_get_button(scene).pressed.emit()
	_check(start_counts[0] == 1 and scene._game_flow == flow, "連點只開一輪")
	_check(not _is_blocking(scene) and _is_intro_shown(scene), "按了開始，第一位投手亮卡")
	_check(_is_open(scene), "按下去海報還在，慢慢淡出")
	_check(flow.pitcher_order == 0, "上場的是第一位")
	for node_path: String in ["%Hud/%TopBoard", "%Arena/%ProgressBoard", "%Pitcher", "%StrikeZone"]:
		_check(_is_shown(scene, node_path), "按了開始看得到 %s" % node_path)
	_check(_is_shown(scene, "%Celebration/Board"), "按了開始看板亮起來")
	_check(music_player.get_stream_playback() == playback, "按了開始，音樂接著放，沒有從頭來")
	_test_music_comes_back(scene)
	await _test_fade_out(scene)
	_get_button(scene).pressed.emit()
	_check(start_counts[0] == 1, "淡完再按也不會再開一輪")
	for frame in MAX_WAIT_FRAMES:
		if scene._phase == scene.BattingPhase.PITCHING:
			break
		await physics_frame
	_check(scene._phase == scene.BattingPhase.PITCHING, "亮完卡就投球")
	scene._hud.retry_pressed.emit()
	_check(scene._game_flow != flow and not _is_open(scene), "再來一次直接開打")
	scene._game_flow.round_step = GameFlow.RoundStep.CLEARED
	scene._hud.endless_pressed.emit()
	_check(not _is_open(scene), "繼續打也不回開始畫面")
	root.disable_3d = false
	scene.free()


# 輸了馬上按再來一次，音樂還在淡掉：要拉回原本的大小，不能一路淡到沒聲音。
func _test_music_comes_back(scene: Node) -> void:
	var sound := scene.get_node("%Sound") as BattingSound
	sound.fade_music_out()
	sound._music_player.volume_db = BattingSound.SILENT_DB
	sound.play_round_start()
	_check(not sound._music_tween.is_valid(), "再來一次，淡掉的動作停住")
	_check(sound._music_player.volume_db == BattingSound.MUSIC_VOLUME_DB, "音樂回到原本的大小")


func _test_fade_out(scene: Node) -> void:
	var screen := scene.get_node("%StartScreen") as Control
	await _wait_sec(StartScreen.FADE_SEC * 0.5)
	_check(screen.modulate.a > 0.0 and screen.modulate.a < 1.0, "淡出到一半是半透明")
	await _wait_sec(StartScreen.FADE_SEC * 0.5)
	_check(not _is_open(scene), "淡完整個收掉")


# 存檔壞掉的那句話照舊留到第一球前才說。
func _test_broken_save() -> void:
	JsonFile.write_dictionary(TEST_PATH, {"format": 0})
	var scene: Node = await _open_scene()
	_check(_get_button(scene).text == StartScreen.NEW_ROUND_TEXT, "存檔壞了，按鈕寫開始")
	_check(scene._run_save.notice == RunSave.NOTICE_BROKEN, "開始畫面沒有把那句話吃掉")
	_get_button(scene).pressed.emit()
	var hint := scene.get_node("%SwingHint") as SwingHint
	_check(hint.text == RunSave.NOTICE_BROKEN, "按了開始，等第一球前說")
	scene.free()


func _test_resumed_run() -> void:
	var saved_flow := GameFlow.start_new_game(3)
	saved_flow.round_step = GameFlow.RoundStep.PITCHER_BEATEN
	saved_flow.pitch_count = 8
	RunSave.new(TEST_PATH).keep_run(saved_flow)
	var scene: Node = await _open_scene()
	var shop := scene.get_node("%Shop") as Shop
	_check(_get_button(scene).text == StartScreen.RESUME_TEXT, "有打到一半的，按鈕寫接著打")
	_check(_is_open(scene) and not shop.visible, "按之前還沒進商店")
	_tap(_get_button(scene).get_global_rect().get_center())
	_check(not _is_blocking(scene) and shop.visible, "按了接著打就進商店")
	var title_label := shop.get_node("%TitleLabel") as Label
	_check(title_label.text == RunSave.NOTICE_RESUMED, "商店說接著上次打")
	await _test_tap_through(scene, shop)
	shop.visible = false
	shop.closed.emit()
	_check(_is_intro_shown(scene) and _is_shown(scene, "%Pitcher"), "按上場，投手看得到")
	scene.free()


# 海報還沒淡完就點商店的「上場」：按得到，但商店自己防連點，不會馬上被關掉。
func _test_tap_through(scene: Node, shop: Shop) -> void:
	var go_button := shop.get_node("%GoButton") as Button
	var tap_counts: Array[int] = [0]
	go_button.pressed.connect(func() -> void: tap_counts[0] += 1)
	await _wait_sec(StartScreen.FADE_SEC * 0.5)
	_check(_is_open(scene), "進了商店海報還在淡出")
	_tap(go_button.get_global_rect().get_center())
	_check(tap_counts[0] == 1, "海報淡出中，按得到商店的按鈕")
	_check(shop.visible, "連點接著打不會把商店點掉")


# 海報蓋滿整個畫面，四邊都不露出後面的球場。
func _test_poster_covers() -> void:
	var screen := START_SCENE.instantiate()
	root.add_child(screen)
	await process_frame
	var poster := screen.get_node("%StartPoster") as TextureRect
	var texture_size := poster.texture.get_size()
	for screen_size in SCREEN_SIZES:
		(screen as Control).size = screen_size
		var poster_rect := poster.get_rect().grow(1.0 / texture_size.y)
		_check(poster_rect.encloses(Rect2(Vector2.ZERO, screen_size)), "%s 海報蓋滿" % screen_size)
		var is_same_shape := is_equal_approx(poster.size.aspect(), texture_size.aspect())
		_check(is_same_shape, "%s 海報沒有被拉歪" % screen_size)
		var button := screen.get_node("%StartButton") as Button
		var gap_px := screen_size.y - button.get_rect().end.y
		_check(gap_px >= StartScreen.BUTTON_BOTTOM_GAP_PX - 0.5, "%s 按鈕離底邊夠遠" % screen_size)
		_check(button.position.y > screen_size.y * 0.5, "%s 按鈕在下半部" % screen_size)
	screen.free()


# 標題用自己的一小份海報字型，改名字時漏了字會變成別種字體。
func _test_title_letters() -> void:
	var screen := START_SCENE.instantiate()
	var top_font := (screen.get_node("%TitleTop") as Label).get_theme_font("font")
	var bottom_font := (screen.get_node("%TitleBottom") as Label).get_theme_font("font")
	for letter in StartScreen.TITLE_TOP_TEXT:
		_check(top_font.has_char(letter.unicode_at(0)), "標題字型有收「%s」" % letter)
	for letter in StartScreen.TITLE_BOTTOM_TEXT:
		_check(bottom_font.has_char(letter.unicode_at(0)), "標題字型有收「%s」" % letter)
	for letter in StartScreen.NEW_ROUND_TEXT + StartScreen.RESUME_TEXT:
		_check(BigWord.FONT.has_char(letter.unicode_at(0)), "海報字型有收「%s」" % letter)
	screen.free()
