class_name RunSave
extends RefCounted
## 打到一半的那一輪：每打贏一位投手、進商店時記一次，遊戲被關掉後從那間商店接著打（多米 2026-12-25 同意）。
## 跟最高分、成就分開放，這份壞掉不會連累 SaveStore。一輪結束就刪掉，輸了不能讀回來重打。
## 檔案壞掉、被改成奇怪的數字，這一輪就不要了，從新的一輪開始，並留一句話給商店顯示。

const SAVE_PATH: String = "user://run.json"
const FORMAT_VERSION: int = 1
const KEY_FORMAT: String = "format"
const KEY_CARDS: String = "cards"
const KEY_BASES: String = "bases"
const KEY_HIT_TYPES: String = "hit_types"
const KEY_MISS_TYPES: String = "miss_types"
const KEY_BOSS_ROLL: String = "boss_roll"
const KEY_PITCH_COUNT: String = "pitch_count"
# randi() 最大的數字。
const BOSS_ROLL_MAX: int = 4294967295
# 一輪再長也到不了這些數字，超過只可能是檔案被改過。
const PITCHER_ORDER_MAX: int = 999
const COUNT_MAX: int = 100000
const NOTICE_RESUMED: String = "接著上次打"
const NOTICE_BROKEN: String = "上一局壞了，從頭開始"
const NOTICE_WRITE: String = "這一局存不進去"

# 給商店標題用的一句話，空字串代表沒事。
var notice: String = ""
var _save_path: String = SAVE_PATH


# 測試會給別的路徑，才不會動到真的存檔。
func _init(save_path: String = SAVE_PATH) -> void:
	_save_path = save_path


# 開遊戲時叫一次。有打到一半的就接著打，沒有或壞掉就給新的一輪，新的一輪用 new_boss_roll 抽王牌。
func take_run(new_boss_roll: int) -> GameFlow:
	var game_flow := GameFlow.start_new_game(new_boss_roll)
	notice = ""
	if not FileAccess.file_exists(_save_path):
		return game_flow
	var saved := JsonFile.read_dictionary(_save_path)
	if not _is_valid_run(saved):
		push_error("中途存檔：內容不對，這一輪不要了")
		clear_run()
		notice = NOTICE_BROKEN
		return game_flow
	_fill_run(game_flow, saved)
	notice = NOTICE_RESUMED
	return game_flow


# 每次開商店叫一次，回傳同一本帳。剛過關才有東西好記，開新的一輪就把舊的刪掉。
# 開新的一輪不清 notice：剛開遊戲那次要拿來說上一局怎麼了。
func keep_run(game_flow: GameFlow) -> GameFlow:
	if game_flow.round_step != GameFlow.RoundStep.PITCHER_BEATEN:
		clear_run()
		return game_flow
	if not JsonFile.write_dictionary(_save_path, _pack_run(game_flow)):
		notice = NOTICE_WRITE
	return game_flow


func clear_run() -> void:
	if not FileAccess.file_exists(_save_path):
		return
	var remove_error := DirAccess.remove_absolute(_save_path)
	if remove_error != OK:
		push_error("中途存檔：刪不掉（錯誤碼 %d）" % remove_error)


# 商店拿走就清掉，下一次開店才不會又說一遍。
func take_notice() -> String:
	var taken_notice := notice
	notice = ""
	return taken_notice


# 卡片和球種寫名字，不寫 enum 的號碼：以後調換順序，才不會讀成別張卡。
func _pack_run(game_flow: GameFlow) -> Dictionary:
	var card_names: Array[String] = []
	for card in game_flow.card_deck.held_cards:
		card_names.append(CardDeck.Card.keys()[card])
	var records := game_flow.pitch_brain.copy_records()
	var saved := {
		KEY_FORMAT: FORMAT_VERSION,
		KEY_BOSS_ROLL: game_flow.boss_roll,
		KEY_CARDS: card_names,
		KEY_BASES: game_flow.is_base_occupied,
		KEY_HIT_TYPES: _pack_types(records[0]),
		KEY_MISS_TYPES: _pack_types(records[1]),
	}
	saved.merge(_pack_counts(game_flow))
	return saved


func _pack_types(counts: Dictionary) -> Dictionary[String, int]:
	var named_counts: Dictionary[String, int] = {}
	for pitch_type: PitchPath.PitchType in counts:
		named_counts[PitchPath.PitchType.keys()[pitch_type]] = counts[pitch_type]
	return named_counts


# 跟下面的 _fill_counts 是同一份，改一邊就兩邊一起改。對這位投手的帳不用記，下一位上場會重算。
func _pack_counts(game_flow: GameFlow) -> Dictionary[String, int]:
	return {
		"pitcher_order": game_flow.pitcher_order,
		"score": game_flow.score,
		"money": game_flow.money,
		"miss_count": game_flow.miss_count,
		KEY_PITCH_COUNT: game_flow.pitch_count,
		"hit_count": game_flow.hit_count,
		"home_run_count": game_flow.home_run_count,
		"run_count": game_flow.run_count,
		"home_run_streak": game_flow.home_run_streak,
		"hit_streak": game_flow.hit_streak,
		"best_home_run_streak": game_flow.best_home_run_streak,
		"best_hit_streak": game_flow.best_hit_streak,
		"best_hit_score": game_flow.best_hit_score,
		"grand_slam_count": game_flow.grand_slam_count,
		"special_hit_count": game_flow.special_hit_count,
	}


func _fill_counts(game_flow: GameFlow, saved: Dictionary) -> void:
	game_flow.pitcher_order = int(saved["pitcher_order"])
	game_flow.score = int(saved["score"])
	game_flow.money = int(saved["money"])
	game_flow.miss_count = int(saved["miss_count"])
	game_flow.pitch_count = int(saved[KEY_PITCH_COUNT])
	game_flow.hit_count = int(saved["hit_count"])
	game_flow.home_run_count = int(saved["home_run_count"])
	game_flow.run_count = int(saved["run_count"])
	game_flow.home_run_streak = int(saved["home_run_streak"])
	game_flow.hit_streak = int(saved["hit_streak"])
	game_flow.best_home_run_streak = int(saved["best_home_run_streak"])
	game_flow.best_hit_streak = int(saved["best_hit_streak"])
	game_flow.best_hit_score = int(saved["best_hit_score"])
	game_flow.grand_slam_count = int(saved["grand_slam_count"])
	game_flow.special_hit_count = int(saved["special_hit_count"])


func _fill_run(game_flow: GameFlow, saved: Dictionary) -> void:
	game_flow.round_step = GameFlow.RoundStep.PITCHER_BEATEN
	game_flow.boss_roll = int(saved[KEY_BOSS_ROLL])
	_fill_counts(game_flow, saved)
	game_flow.is_base_occupied.assign(saved[KEY_BASES])
	for card_name: String in saved[KEY_CARDS]:
		game_flow.card_deck.held_cards.append(CardDeck.Card[card_name])
	var hit_types := _read_types(saved[KEY_HIT_TYPES])
	game_flow.pitch_brain.restore_records(hit_types, _read_types(saved[KEY_MISS_TYPES]))


func _read_types(named_counts: Dictionary) -> Dictionary[PitchPath.PitchType, int]:
	var counts: Dictionary[PitchPath.PitchType, int] = {}
	for type_name: String in named_counts:
		counts[PitchPath.PitchType[type_name]] = int(named_counts[type_name])
	return counts


func _is_valid_run(saved: Dictionary) -> bool:
	if not saved.get(KEY_FORMAT) is float or saved[KEY_FORMAT] != FORMAT_VERSION:
		return false
	for key in _pack_counts(GameFlow.new()):
		if not JsonFile.has_count(saved, key, COUNT_MAX):
			return false
	return (
		JsonFile.has_count(saved, KEY_BOSS_ROLL, BOSS_ROLL_MAX)
		and saved["pitcher_order"] <= PITCHER_ORDER_MAX
		# 沒投過球的一輪不會存，讀到 0 商店會以為還沒開打。
		and saved[KEY_PITCH_COUNT] >= 1.0
		and _has_valid_cards(saved)
		and _has_valid_bases(saved)
		and _has_valid_types(saved, KEY_HIT_TYPES)
		and _has_valid_types(saved, KEY_MISS_TYPES)
	)


# 最多五張、每張都認得、沒有重複。
func _has_valid_cards(saved: Dictionary) -> bool:
	if not saved.get(KEY_CARDS) is Array or saved[KEY_CARDS].size() > CardDeck.SLOT_COUNT:
		return false
	var seen_names: Array[String] = []
	for card_index: int in saved[KEY_CARDS].size():
		if not saved[KEY_CARDS][card_index] is String:
			return false
		var card_name: String = saved[KEY_CARDS][card_index]
		if not CardDeck.Card.has(card_name) or seen_names.has(card_name):
			return false
		seen_names.append(card_name)
	return true


func _has_valid_bases(saved: Dictionary) -> bool:
	if not saved.get(KEY_BASES) is Array or saved[KEY_BASES].size() != GameFlow.BASE_COUNT:
		return false
	for base_index in GameFlow.BASE_COUNT:
		if not saved[KEY_BASES][base_index] is bool:
			return false
	return true


func _has_valid_types(saved: Dictionary, key: String) -> bool:
	if not saved.get(key) is Dictionary:
		return false
	var named_counts: Dictionary = saved[key]
	for type_name: String in named_counts:
		if not PitchPath.PitchType.has(type_name):
			return false
		if not JsonFile.has_count(named_counts, type_name, COUNT_MAX):
			return false
	return true
