extends SceneTree
## 最後五球倒數的測試：每個數字只砸一次、換投手重新數、投手多等的秒數對、球出手之前字已經收掉。
##
## 執行：Godot --headless --path . --script res://features/batting/last_pitches_test.gd
## 有任何一條沒過，結束碼是 1。

const BATTING_SCRIPT: Script = preload("res://features/batting/batting.gd")
const SCENE: PackedScene = preload("res://features/batting/last_pitches.tscn")
# 剩幾球、要多等幾秒，寫死來對。
const WAITS_SEC: Dictionary[int, float] = {7: 0.0, 6: 0.0, 5: 1.5, 4: 1.0, 3: 1.0, 2: 1.0, 1: 1.5}
const STEP_SEC: float = 1.0 / 60.0

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	var last_pitches := SCENE.instantiate() as LastPitches
	root.add_child(last_pitches)
	for frame in LastPitches.TEXTS.size() + 2:
		await physics_frame
	_check(not last_pitches.visible, "熱身完要藏起來")
	for pitches_left: int in WAITS_SEC:
		var wait_sec := last_pitches.play(pitches_left, 0.0)
		_check(
			is_equal_approx(wait_sec, WAITS_SEC[pitches_left]),
			"剩 %d 球多等 %.1f 秒" % [pitches_left, wait_sec]
		)
		_check(is_zero_approx(last_pitches.play(pitches_left, 0.0)), "剩 %d 球不砸第二次" % pitches_left)
	last_pitches.play(5, 0.0)
	last_pitches.reset()
	_check(is_equal_approx(last_pitches.play(5, 0.0), 1.5), "換投手重新數")
	await _test_word_gone_before_release(last_pitches)
	last_pitches.free()
	print("最後五球測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_failure_count += 1
	print("沒過：" + description)


# 剛打完安打最趕：結果字要先收，倒數才砸下來。
func _test_word_gone_before_release(last_pitches: LastPitches) -> void:
	var release_sec: float = BATTING_SCRIPT.PITCHER_RELEASE_SEC / BATTING_SCRIPT.THROW_PLAY_SPEED
	for pitches_left: int in LastPitches.TEXTS:
		last_pitches.reset()
		var wait_sec := last_pitches.play(pitches_left, BATTING_SCRIPT.HIT_CLEAR_SEC)
		var is_seen := false
		var is_heard := false
		var sound_name := "%BigSound" if pitches_left in LastPitches.BIG_COUNTS else "%SmallSound"
		var sound := last_pitches.get_node(sound_name) as AudioStreamPlayer
		sound.stop()
		var thrown_sec: float = BATTING_SCRIPT.PREPARE_SEC + wait_sec + release_sec
		for frame in floori(thrown_sec / STEP_SEC):
			await physics_frame
			is_seen = is_seen or last_pitches.visible
			is_heard = is_heard or sound.playing
		_check(is_seen, "剩 %d 球看得到字" % pitches_left)
		_check(is_heard, "剩 %d 球有提示音" % pitches_left)
		_check(not last_pitches.visible, "剩 %d 球出手前字收掉" % pitches_left)
