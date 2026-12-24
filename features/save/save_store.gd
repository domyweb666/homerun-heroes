class_name SaveStore
extends RefCounted
## 玩家進度的存檔與讀檔：擂台最高分、最遠打到第幾位、拿過哪些成就。手機上讀寫檔案只准在這支，改一邊就兩邊一起改。
## 存檔的時機只有結算頁：通關，還有一輪結束，都呼叫 submit_round()。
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
	BEAT_BOSS,
	BEAT_THREE_BOSSES,
	CLEAR_ARENA,
	REACH_FIFTEEN,
	REACH_TWENTY,
	THOUSAND_HIT,
	FIVE_THOUSAND_HIT,
	SAVER,
}

const SAVE_PATH: String = "user://progress.json"
# 先寫到暫存檔再換名字：寫到一半當機時，舊的存檔還完整，不會留下半個檔案。
const TEMP_SUFFIX: String = ".tmp"
const FORMAT_VERSION: int = 1
const KEY_FORMAT: String = "format"
# 無限模式時代的最高分。那時一分是跑回來一人，跟現在的分數不能比，只原封不動留著。
const KEY_OLD_BEST: String = "best_score"
# 下面兩個是 2026-12-23 加的，更早的存檔沒有，當成 0。
# 分數乘倍率時代的擂台最高分，跟比分制的不能比，一樣只原封不動留著。
const KEY_ARENA_BEST: String = "arena_best_score"
const KEY_FARTHEST: String = "farthest_pitcher"
# 比分制的最高分，2026-12-24 加的，更早的存檔沒有，當成 0。
const KEY_RUNS_BEST: String = "runs_best_score"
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
	Achievement.BEAT_BOSS: "beat_boss",
	Achievement.BEAT_THREE_BOSSES: "beat_three_bosses",
	Achievement.CLEAR_ARENA: "clear_arena",
	Achievement.REACH_FIFTEEN: "reach_fifteen",
	Achievement.REACH_TWENTY: "reach_twenty",
	Achievement.THOUSAND_HIT: "thousand_hit",
	Achievement.FIVE_THOUSAND_HIT: "five_thousand_hit",
	Achievement.SAVER: "saver",
}
# 超過這些數字只可能是檔案被改過。無限模式一球最多 4 分；乘倍率的高手一輪大約五萬分；
# 比分制一位投手幾十分，打到二十位上下，一輪幾百分。
const OLD_BEST_MAX: int = 1000000
const ARENA_BEST_MAX: int = 1000000000
const RUNS_BEST_MAX: int = 100000
const FARTHEST_MAX: int = 1000
const PROBLEM_BROKEN: String = "存檔壞掉了，最高分和成就從頭算"
const PROBLEM_WRITE: String = "存檔寫不進去，關掉遊戲後這次的紀錄會不見"

var _save_path: String = SAVE_PATH
var _old_best_score: int = 0
var _old_arena_best_score: int = 0
var _best_score: int = 0
var _farthest_pitcher: int = 0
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
	# 最遠打到第幾位，1 是第一位。
	var farthest_pitcher: int = 0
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
# reached_pitcher 是這一輪打到第幾位，1 是第一位。
func submit_round(score: int, reached_pitcher: int, reached: Array[Achievement]) -> RoundReport:
	var report := RoundReport.new()
	report.previous_best = _best_score
	report.best_score = _best_score
	report.farthest_pitcher = _farthest_pitcher
	if not _is_count(float(score), RUNS_BEST_MAX):
		push_error("存檔：分數 %d 不合理，這一輪不存" % score)
		return report
	if not _is_count(float(reached_pitcher), FARTHEST_MAX):
		push_error("存檔：打到第 %d 位不合理，這一輪不存" % reached_pitcher)
		return report
	report.is_new_best = score > _best_score
	_best_score = maxi(score, _best_score)
	report.best_score = _best_score
	var is_farther := reached_pitcher > _farthest_pitcher
	_farthest_pitcher = maxi(reached_pitcher, _farthest_pitcher)
	report.farthest_pitcher = _farthest_pitcher
	for achievement in reached:
		if ACHIEVEMENT_KEYS.has(achievement) and not _achievements.has(achievement):
			_achievements.append(achievement)
			report.new_achievements.append(achievement)
	if _is_broken:
		report.problem = PROBLEM_BROKEN
	var has_news := report.is_new_best or is_farther or not report.new_achievements.is_empty()
	if has_news or _needs_write:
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
	_old_best_score = int(saved[KEY_OLD_BEST])
	_old_arena_best_score = int(saved.get(KEY_ARENA_BEST, 0.0))
	_best_score = int(saved.get(KEY_RUNS_BEST, 0.0))
	_farthest_pitcher = int(saved.get(KEY_FARTHEST, 0.0))
	for achievement: Achievement in ACHIEVEMENT_KEYS:
		if saved[KEY_ACHIEVEMENTS].has(ACHIEVEMENT_KEYS[achievement]):
			_achievements.append(achievement)


# 不認得的成就名字不算壞檔，讀的時候自然會略過。
func _is_valid_progress(saved: Dictionary) -> bool:
	# Godot 把 JSON 的數字一律讀成 float。
	if not saved.get(KEY_FORMAT) is float or saved[KEY_FORMAT] != FORMAT_VERSION:
		return false
	return (
		saved.get(KEY_ACHIEVEMENTS) is Array
		and _is_saved_count(saved, KEY_OLD_BEST, OLD_BEST_MAX)
		and _is_optional_count(saved, KEY_ARENA_BEST, ARENA_BEST_MAX)
		and _is_optional_count(saved, KEY_RUNS_BEST, RUNS_BEST_MAX)
		and _is_optional_count(saved, KEY_FARTHEST, FARTHEST_MAX)
	)


func _is_saved_count(saved: Dictionary, key: String, max_count: int) -> bool:
	return saved.get(key) is float and _is_count(saved[key], max_count)


# 後來才加的欄位，舊存檔沒有不算壞。
func _is_optional_count(saved: Dictionary, key: String, max_count: int) -> bool:
	return not saved.has(key) or _is_saved_count(saved, key, max_count)


# 0 到上限之間的整數。
func _is_count(number: float, max_count: int) -> bool:
	return number >= 0.0 and number <= max_count and number == floorf(number)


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
		KEY_OLD_BEST: _old_best_score,
		KEY_ARENA_BEST: _old_arena_best_score,
		KEY_RUNS_BEST: _best_score,
		KEY_FARTHEST: _farthest_pitcher,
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
