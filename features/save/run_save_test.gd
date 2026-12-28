extends SceneTree
## RunSave、SoundSetting 的測試：打到一半的那一輪存了讀回來要一模一樣，壞檔要丟掉並說一聲，結束的一輪不能讀回來。
##
## 執行：Godot --headless --path . --script res://features/save/run_save_test.gd
## 有任何一條沒過，結束碼是 1。只寫測試自己的檔案。測壞檔時會照設計印出 ERROR，那幾行是預期的。

const TEST_PATH: String = "user://run_save_test.json"
const SOUND_PATH: String = "user://sound_setting_test.json"
const BLOCKED_PATH: String = "user://run_save_test_no_such_folder/run.json"
const ROLL: int = 4000000001
const NEW_ROLL: int = 7
# [欄位, 換成什麼]，從一份好的存檔改一格，每一種都要當成壞檔。
const BAD_FIELDS: Array[Array] = [
	["format", 2],
	["format", "1"],
	["money", -1],
	["money", 1.5],
	["money", "12"],
	["money", 100001],
	["score", null],
	["pitch_count", 0],
	["pitcher_order", 1000],
	["pitcher_order", -1],
	["boss_roll", 4294967296],
	["cards", "SOLO"],
	["cards", ["SOLO", "SOLO"]],
	["cards", ["NO_SUCH_CARD"]],
	["cards", [3]],
	["cards", ["SOLO", "TRIPLE", "STEAL", "FINALE", "COUNTER", "STREAK"]],
	["bases", [true, false]],
	["bases", [1, 0, 0]],
	["hit_types", []],
	["hit_types", {"NO_SUCH_BALL": 1}],
	["miss_types", {"SLIDER": -1}],
]
const BROKEN_TEXTS: Array[String] = ["", "{", "[1]", "{}", '{"format":1}']

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	_test_round_trip()
	_test_combo_cards()
	_test_bad_files()
	_test_finished_run()
	_test_write_failure()
	_test_sound_setting()
	await _test_shop_title()
	for test_path: String in [TEST_PATH, SOUND_PATH]:
		DirAccess.remove_absolute(test_path)
	print("中途存檔測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_failure_count += 1
	print("沒過：" + description)


# 每個欄位給不同的數字，讀錯格才看得出來。
func _make_beaten_run() -> GameFlow:
	var flow := GameFlow.start_new_game(ROLL)
	var counts: Array[StringName] = _find_count_names()
	for count_index in counts.size():
		flow.set(counts[count_index], 11 + count_index)
	flow.round_step = GameFlow.RoundStep.PITCHER_BEATEN
	flow.is_base_occupied = [true, false, true]
	flow.card_deck.held_cards = [CardDeck.Card.KEEP_RUNNERS, CardDeck.Card.SOLO]
	flow.pitch_brain.restore_records(
		{PitchPath.PitchType.SLIDER: 3}, {PitchPath.PitchType.STOP_BALL: 5}
	)
	return flow


# GameFlow 上所有的整數欄位，以後多加一個忘了存，這裡就會抓到。對這位投手的帳和給商店看的不用存。
func _find_count_names() -> Array[StringName]:
	var names: Array[StringName] = []
	var skipped_names: Array[String] = ["boss_roll", "round_step", "pitcher_score"]
	skipped_names += ["pitcher_pitch_count", "pitcher_bonus_pitch_count", "pitcher_home_run_count"]
	skipped_names += ["pitcher_home_run_streak", "last_streak_score"]
	skipped_names += ["last_earned_money", "last_run_count", "last_bonus_score"]
	skipped_names += ["shop_refresh_count"]
	for property in GameFlow.new().get_property_list():
		var is_own: bool = property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE
		if is_own and property["type"] == TYPE_INT and not skipped_names.has(property["name"]):
			names.append(property["name"])
	return names


func _test_round_trip() -> void:
	var saver := RunSave.new(TEST_PATH)
	saver.clear_run()
	var fresh := saver.take_run(NEW_ROLL)
	_check(fresh.boss_roll == NEW_ROLL and fresh.pitch_count == 0, "沒有存檔就開新的一輪")
	_check(saver.take_notice().is_empty(), "第一次玩不用說什麼")
	var flow := _make_beaten_run()
	saver.keep_run(flow)
	_check(saver.take_notice().is_empty(), "存成功不用說什麼")
	var loader := RunSave.new(TEST_PATH)
	var loaded := loader.take_run(NEW_ROLL)
	_check(loader.take_notice() == RunSave.NOTICE_RESUMED, "讀回來說「接著上次打」")
	_check(loader.take_notice().is_empty(), "同一句話只說一次")
	_check(GameFlow.current_game == loaded, "接著打的就是現在這一輪")
	_check(loaded.round_step == GameFlow.RoundStep.PITCHER_BEATEN, "回到剛過關的商店")
	_check(loaded.boss_roll == ROLL and loaded.get_boss() == flow.get_boss(), "王牌還是同一批")
	for count_name in _find_count_names():
		_check(loaded.get(count_name) == flow.get(count_name), "%s 讀回來一樣" % count_name)
	_check(loaded.is_base_occupied == flow.is_base_occupied, "壘包一樣")
	_check(loaded.card_deck.held_cards == flow.card_deck.held_cards, "手上的卡和順序一樣")
	var is_same_brain := loaded.pitch_brain.copy_records() == flow.pitch_brain.copy_records()
	_check(is_same_brain, "投手記得你打過什麼")
	_check(loaded.get_refresh_money() == 2, "接回商店，換一批從 2 元算起")
	loaded.start_next_pitcher()
	_check(loaded.pitcher_order == flow.pitcher_order + 1, "可以接著打下一位")
	_check(loaded.is_base_occupied == ([true, false, true] as Array[bool]), "留壘的人還在")


# 連動卡和倍率卡讀回來之後，下一位開打效果都要在。
func _test_combo_cards() -> void:
	var flow := _make_beaten_run()
	flow.card_deck.held_cards = [
		CardDeck.Card.MOBILE_SQUAD,
		CardDeck.Card.FAST_LEGS,
		CardDeck.Card.FULL_HAND,
		CardDeck.Card.CLEANUP,
		CardDeck.Card.LAST_STAND
	]
	flow.pitcher_order = 0
	var saver := RunSave.new(TEST_PATH)
	saver.keep_run(flow)
	var loaded := saver.take_run(NEW_ROLL)
	_check(loaded.card_deck.held_cards == flow.card_deck.held_cards, "新卡讀回來一樣")
	loaded.start_next_pitcher()
	_check(loaded.pitcher_score == 10, "讀回來機動隊有算兩張跑壘卡")
	_check(loaded.get_pitches_left() == 9, "讀回來全到齊多 1 球、背水戰少 2 球")
	var outcome := TimingJudge.SwingOutcome.new()
	outcome.result = TimingJudge.SwingResult.HOME_RUN
	_check(loaded.record_swing(outcome) == 123, "讀回來倍率有乘，55 分的 2.25 倍")


func _test_bad_files() -> void:
	var saver := RunSave.new(TEST_PATH)
	for bad_field in BAD_FIELDS:
		saver.keep_run(_make_beaten_run())
		var saved := JsonFile.read_dictionary(TEST_PATH)
		saved[bad_field[0]] = bad_field[1]
		JsonFile.write_dictionary(TEST_PATH, saved)
		_check_thrown_away(saver, "%s 是 %s" % bad_field)
	for text in BROKEN_TEXTS:
		var file := FileAccess.open(TEST_PATH, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		_check_thrown_away(saver, "內容是「%s」" % text)


func _check_thrown_away(saver: RunSave, title: String) -> void:
	var flow := saver.take_run(NEW_ROLL)
	var is_fresh := flow.pitch_count == 0 and flow.money == GameFlow.START_MONEY
	_check(is_fresh and flow.card_deck.held_cards.is_empty(), title + "：開新的一輪")
	_check(saver.take_notice() == RunSave.NOTICE_BROKEN, title + "：有跟玩家說")
	_check(not FileAccess.file_exists(TEST_PATH), title + "：壞檔刪掉了")


func _test_finished_run() -> void:
	var saver := RunSave.new(TEST_PATH)
	saver.keep_run(_make_beaten_run())
	saver.clear_run()
	_check(saver.take_run(NEW_ROLL).pitch_count == 0, "一輪結束就讀不回來")
	saver.keep_run(_make_beaten_run())
	saver.keep_run(GameFlow.start_new_game(NEW_ROLL))
	_check(not FileAccess.file_exists(TEST_PATH), "開新的一輪，舊的就刪掉")


func _test_write_failure() -> void:
	var saver := RunSave.new(BLOCKED_PATH)
	var flow := _make_beaten_run()
	_check(saver.keep_run(flow) == flow, "寫不進去也照樣能玩")
	_check(saver.take_notice() == RunSave.NOTICE_WRITE, "寫不進去要跟玩家說")


func _test_sound_setting() -> void:
	DirAccess.remove_absolute(SOUND_PATH)
	_check(not SoundSetting.new(SOUND_PATH).is_muted(), "一開始有聲音")
	for is_muted: bool in [true, false]:
		SoundSetting.new(SOUND_PATH).keep_muted(is_muted)
		_check(SoundSetting.new(SOUND_PATH).is_muted() == is_muted, "靜音 %s 記得住" % is_muted)
	JsonFile.write_dictionary(SOUND_PATH, {"is_muted": "true"})
	_check(not SoundSetting.new(SOUND_PATH).is_muted(), "設定壞掉就當成有聲音")


# 商店標題放得下每一句話、字型都有收，靜音鈕按下去真的沒聲音。
func _test_shop_title() -> void:
	var shop := (load("res://features/batting/shop.tscn") as PackedScene).instantiate() as Shop
	root.add_child(shop)
	await process_frame
	var title_label := shop.get_node("%TitleLabel") as Label
	for notice: String in [RunSave.NOTICE_RESUMED, RunSave.NOTICE_BROKEN, RunSave.NOTICE_WRITE]:
		shop.open(_make_beaten_run(), [], notice)
		_check(title_label.text == notice, "商店標題寫「%s」" % notice)
		var room_px := title_label.custom_minimum_size.x
		_check(title_label.get_minimum_size().x <= room_px, "「%s」放得下" % notice)
		for letter in notice:
			_check(BigWord.FONT.has_char(letter.unicode_at(0)), "海報字型有收「%s」" % letter)
	shop.open(_make_beaten_run(), [])
	_check(title_label.text.begins_with("過關"), "平常照舊寫過關領多少")
	var mute_button := shop.get_node("Content/MuteButton") as MuteButton
	var was_muted := mute_button.button_pressed
	for is_muted: bool in [not was_muted, was_muted]:
		mute_button.button_pressed = is_muted
		_check(AudioServer.is_bus_mute(MuteButton.MASTER_BUS_INDEX) == is_muted, "靜音 %s" % is_muted)
	shop.free()
