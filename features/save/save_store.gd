class_name SaveStore
extends RefCounted
## 玩家進度的存檔與讀檔：最高分、拿過哪些成就。手機上讀寫檔案只准在這支，改一邊就兩邊一起改。
## 存檔的時機只有一個：一輪結算，結算頁呼叫 submit_round()。
## 檔案壞掉、被改成奇怪的數字、讀不到，進度一律回到起始值；寫不進去也不當機。兩種都把要給玩家看的字放在結算單上。

# 要加新的成就就接在最後面，並在 ACHIEVEMENT_KEYS 給它一個名字。
enum Achievement {
	FIRST_HIT,
	FIRST_HOME_RUN,
	THREE_HOME_RUNS,
	EIGHT_HOME_RUNS,
	TEN_HITS,
	TWENTY_RUNS,
	THIRTY_RUNS,
	THIRTY_PITCHES,
	TWO_HOME_RUN_STREAK,
	THREE_HOME_RUN_STREAK,
	FOUR_HOME_RUN_STREAK,
	FIVE_HOME_RUN_STREAK,
	GRAND_SLAM,
	FIFTEEN_HOME_RUNS,
	TWENTY_FIVE_HITS,
	FIFTY_HITS,
	SIXTY_RUNS,
	HUNDRED_RUNS,
	TWO_HUNDRED_RUNS,
	SIXTY_PITCHES,
	HUNDRED_PITCHES,
	FIVE_SPECIAL_HITS,
	TEN_HIT_STREAK,
	FIRST_SKY_HIT,
}

const SAVE_PATH: String = "user://progress.json"
# 先寫到暫存檔再換名字：寫到一半當機時，舊的存檔還完整，不會留下半個檔案。
const TEMP_SUFFIX: String = ".tmp"
const FORMAT_VERSION: int = 1
const KEY_FORMAT: String = "format"
const KEY_BEST: String = "best_score"
const KEY_ACHIEVEMENTS: String = "achievements"
# 存檔裡寫名字，不寫 enum 的號碼：以後調換順序，舊存檔才不會對到別的成就。這些名字定了就不能改。
const ACHIEVEMENT_KEYS: Dictionary[Achievement, String] = {
	Achievement.FIRST_HIT: "first_hit",
	Achievement.FIRST_HOME_RUN: "first_home_run",
	Achievement.THREE_HOME_RUNS: "three_home_runs",
	Achievement.EIGHT_HOME_RUNS: "eight_home_runs",
	Achievement.TEN_HITS: "ten_hits",
	Achievement.TWENTY_RUNS: "twenty_runs",
	Achievement.THIRTY_RUNS: "thirty_runs",
	Achievement.THIRTY_PITCHES: "thirty_pitches",
	Achievement.TWO_HOME_RUN_STREAK: "two_home_run_streak",
	Achievement.THREE_HOME_RUN_STREAK: "three_home_run_streak",
	Achievement.FOUR_HOME_RUN_STREAK: "four_home_run_streak",
	Achievement.FIVE_HOME_RUN_STREAK: "five_home_run_streak",
	Achievement.GRAND_SLAM: "grand_slam",
	Achievement.FIFTEEN_HOME_RUNS: "fifteen_home_runs",
	Achievement.TWENTY_FIVE_HITS: "twenty_five_hits",
	Achievement.FIFTY_HITS: "fifty_hits",
	Achievement.SIXTY_RUNS: "sixty_runs",
	Achievement.HUNDRED_RUNS: "hundred_runs",
	Achievement.TWO_HUNDRED_RUNS: "two_hundred_runs",
	Achievement.SIXTY_PITCHES: "sixty_pitches",
	Achievement.HUNDRED_PITCHES: "hundred_pitches",
	Achievement.FIVE_SPECIAL_HITS: "five_special_hits",
	Achievement.TEN_HIT_STREAK: "ten_hit_streak",
	Achievement.FIRST_SKY_HIT: "first_sky_hit",
}
# 一球最多 4 分、一球好幾秒，一百萬分要連打好幾天，超過只可能是檔案被改過。
const BEST_SCORE_MAX: int = 1000000
const PROBLEM_BROKEN: String = "存檔壞掉了，最高分和成就從頭算"
const PROBLEM_WRITE: String = "存檔寫不進去，關掉遊戲後這次的紀錄會不見"

var _save_path: String = SAVE_PATH
var _best_score: int = 0
var _achievements: Array[Achievement] = []
var _is_broken: bool = false
# 讀到壞檔、或上次寫失敗：就算這一輪沒有新東西，也要再寫一份好的。
var _needs_write: bool = false


# 一輪結算的答案。畫面只拿這些欄位顯示，不自己再比一次。
class RoundReport:
	extends RefCounted
	var previous_best: int = 0
	var best_score: int = 0
	var is_new_best: bool = false
	# 以前沒拿過、這一輪才拿到的。
	var new_achievements: Array[Achievement] = []
	# 空字串代表一切正常；有字就要顯示在畫面上。
	var problem: String = ""


# 測試會給別的路徑，才不會動到真的存檔。
func _init(save_path: String = SAVE_PATH) -> void:
	_save_path = save_path
	_load_progress()


func has_achievement(achievement: Achievement) -> bool:
	return _achievements.has(achievement)


func get_achievement_count() -> int:
	return _achievements.size()


func get_best_score() -> int:
	return _best_score


# 寫不進去時，這次開著的期間還是記得新的紀錄，畫面才不會一邊說新紀錄、一邊顯示舊分數。
func submit_round(score: int, reached: Array[Achievement]) -> RoundReport:
	var report := RoundReport.new()
	report.previous_best = _best_score
	report.best_score = _best_score
	if score < 0 or score > BEST_SCORE_MAX:
		push_error("存檔：分數 %d 不合理，這一輪不存" % score)
		return report
	report.is_new_best = score > _best_score
	_best_score = maxi(score, _best_score)
	report.best_score = _best_score
	for achievement in reached:
		if ACHIEVEMENT_KEYS.has(achievement) and not _achievements.has(achievement):
			_achievements.append(achievement)
			report.new_achievements.append(achievement)
	if _is_broken:
		report.problem = PROBLEM_BROKEN
	if report.is_new_best or not report.new_achievements.is_empty() or _needs_write:
		_needs_write = not _write_progress()
		if _needs_write:
			report.problem = PROBLEM_WRITE
	_is_broken = false
	return report


# 第一次玩沒有存檔，從起始值開始，不算壞掉。
func _load_progress() -> void:
	if not FileAccess.file_exists(_save_path):
		return
	var file := FileAccess.open(_save_path, FileAccess.READ)
	if file == null:
		_mark_broken("打不開（錯誤碼 %d）" % FileAccess.get_open_error())
		return
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		_mark_broken("不是正確的 JSON")
		return
	var saved: Dictionary = json.data
	if not _is_valid_progress(saved):
		_mark_broken("內容不對")
		return
	_best_score = int(saved[KEY_BEST])
	for achievement: Achievement in ACHIEVEMENT_KEYS:
		if saved[KEY_ACHIEVEMENTS].has(ACHIEVEMENT_KEYS[achievement]):
			_achievements.append(achievement)


# 不認得的成就名字不算壞檔，讀的時候自然會略過。
func _is_valid_progress(saved: Dictionary) -> bool:
	# Godot 把 JSON 的數字一律讀成 float。
	if not saved.get(KEY_FORMAT) is float or saved[KEY_FORMAT] != FORMAT_VERSION:
		return false
	if not saved.get(KEY_ACHIEVEMENTS) is Array or not saved.get(KEY_BEST) is float:
		return false
	var best_number: float = saved[KEY_BEST]
	if best_number < 0.0 or best_number > BEST_SCORE_MAX:
		return false
	return best_number == floorf(best_number)


func _mark_broken(reason: String) -> void:
	push_error("存檔：%s，進度回到起始值" % reason)
	_is_broken = true
	_needs_write = true


func _write_progress() -> bool:
	var temp_path := _save_path + TEMP_SUFFIX
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		push_error("存檔：開不了暫存檔（錯誤碼 %d）" % FileAccess.get_open_error())
		return false
	var achievement_keys: Array[String] = []
	for achievement in _achievements:
		achievement_keys.append(ACHIEVEMENT_KEYS[achievement])
	var saved := {
		KEY_FORMAT: FORMAT_VERSION,
		KEY_BEST: _best_score,
		KEY_ACHIEVEMENTS: achievement_keys,
	}
	file.store_string(JSON.stringify(saved))
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		push_error("存檔：寫暫存檔失敗（錯誤碼 %d）" % write_error)
		return false
	var rename_error := DirAccess.rename_absolute(temp_path, _save_path)
	if rename_error != OK:
		push_error("存檔：暫存檔換成正式存檔失敗（錯誤碼 %d）" % rename_error)
		return false
	return true
