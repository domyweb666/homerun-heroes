extends SceneTree
## SaveStore 的測試，不開視窗就能跑。只寫測試自己的檔案，不碰真的存檔。
##
## 執行：Godot --headless --path . --script res://features/save/save_store_test.gd
## 有任何一條沒過，結束碼是 1。
## 測壞掉的存檔時會照設計印出 ERROR，那幾行是預期的。

const TEST_PATH: String = "user://save_store_test.json"
const BLOCKED_PATH: String = "user://save_store_test_no_such_folder/progress.json"
# 第一版 App（build 4）存的樣子：8 個舊成就全拿。改版後要一個不少讀回來。
const FIRST_VERSION_TEXT: String = (
	'{"achievements":["first_hit","first_home_run","three_home_runs","eight_home_runs",'
	+ '"ten_hits","twenty_runs","thirty_runs","thirty_pitches"],"best_score":57,"format":1}'
)
const FIRST_VERSION_COUNT: int = 8
const GOOD_TEXT: String = (
	'{"format":1,"best_score":57,"arena_best_score":47384,"runs_best_score":12,"farthest_pitcher":4,'
	+ '"achievements":["first_hit","ten_hits"]}'
)
# 分數乘倍率那版存的樣子：有擂台最高分，沒有比分制的。
const MULTIPLIER_VERSION_TEXT: String = (
	'{"format":1,"best_score":57,"arena_best_score":47384,"farthest_pitcher":14,'
	+ '"achievements":["first_hit","thousand_hit"]}'
)
# 以前打下過天上的東西的人存的樣子。
const RETIRED_TEXT: String = (
	'{"format":1,"best_score":0,"arena_best_score":0,"runs_best_score":12,"farthest_pitcher":4,'
	+ '"achievements":["first_hit","first_sky_hit","beat_boss"]}'
)
# 接在一份正確的存檔後面，把新欄位換成壞的。
const BAD_FIELD_FORMAT: String = '{"format":1,"best_score":12,"achievements":[],%s}'
const BAD_FIELDS: Array[String] = [
	'"arena_best_score":"12"',
	'"arena_best_score":null',
	'"arena_best_score":-1',
	'"arena_best_score":1.5',
	'"arena_best_score":1000000001',
	'"arena_best_score":1e999',
	'"runs_best_score":"12"',
	'"runs_best_score":null',
	'"runs_best_score":[12]',
	'"runs_best_score":true',
	'"runs_best_score":-1',
	'"runs_best_score":1.5',
	'"runs_best_score":100001',
	'"runs_best_score":1e999',
	'"farthest_pitcher":"4"',
	'"farthest_pitcher":[4]',
	'"farthest_pitcher":-1',
	'"farthest_pitcher":2.5',
	'"farthest_pitcher":1001',
]
# [存檔內容, 說明]，每一種都要當成壞檔。
const BROKEN_TEXTS: Array[Array] = [
	["", "空檔案"],
	['{"format":1,"best_sc', "寫到一半"],
	["[1, 2]", "最外層不是對照表"],
	['{"best_score":12,"achievements":[]}', "少了格式版本"],
	['{"format":2,"best_score":12,"achievements":[]}', "不認得的格式版本"],
	['{"format":1,"achievements":[]}', "少了最高分"],
	['{"format":1,"best_score":12}', "少了成就"],
	['{"format":1,"best_score":"12","achievements":[]}', "最高分是文字"],
	['{"format":1,"best_score":-1,"achievements":[]}', "最高分是負的"],
	['{"format":1,"best_score":1.5,"achievements":[]}', "最高分有小數"],
	['{"format":1,"best_score":1000001,"achievements":[]}', "最高分超過上限"],
	['{"format":1,"best_score":1e999,"achievements":[]}', "最高分是無限大"],
	['{"format":1,"best_score":12,"achievements":"first_hit"}', "成就不是清單"],
]

var _passed_count: int = 0
var _failed_count: int = 0


func _initialize() -> void:
	_test_first_play()
	_test_reload()
	_test_first_version_save()
	_test_multiplier_version_save()
	_test_retired_achievement()
	_test_unknown_achievement()
	for broken_case: Array in BROKEN_TEXTS:
		_test_broken(broken_case[0], broken_case[1])
	for bad_field in BAD_FIELDS:
		_test_broken(BAD_FIELD_FORMAT % bad_field, bad_field)
	_test_farthest()
	_test_write_failure()
	_test_bad_score()
	_remove_test_file()
	print("SaveStore 測試：通過 %d 條，沒過 %d 條" % [_passed_count, _failed_count])
	quit(0 if _failed_count == 0 else 1)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_passed_count += 1
		return
	_failed_count += 1
	print("沒過：%s" % description)


func _remove_test_file() -> void:
	if FileAccess.file_exists(TEST_PATH):
		DirAccess.remove_absolute(TEST_PATH)


func _write_test_file(text: String) -> void:
	var file := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _test_first_play() -> void:
	_remove_test_file()
	var store := SaveStore.new(TEST_PATH)
	var report := store.submit_round(0, 0, [])
	_check(not report.is_new_best, "0 分不算新紀錄")
	_check(report.problem.is_empty(), "第一次玩不該說存檔壞掉")
	_check(not FileAccess.file_exists(TEST_PATH), "沒有新東西不寫檔")
	report = store.submit_round(5, 0, [SaveStore.Achievement.FIRST_HIT])
	_check(report.is_new_best and report.previous_best == 0, "第一次得分是新紀錄")
	_check(report.new_achievements == [SaveStore.Achievement.FIRST_HIT], "拿到第一個成就")


func _test_reload() -> void:
	_write_test_file(GOOD_TEXT)
	var store := SaveStore.new(TEST_PATH)
	_check(store.get_achievement_count() == 2, "讀回兩個成就")
	_check(store.get_best_score() == 12, "還沒打就問得到最高分")
	_check(store.has_achievement(SaveStore.Achievement.TEN_HITS), "讀回 10 支安打")
	var report := store.submit_round(12, 0, [SaveStore.Achievement.FIRST_HIT])
	_check(not report.is_new_best and report.best_score == 12, "追平不算新紀錄")
	_check(report.new_achievements.is_empty(), "拿過的成就不算新的")
	report = store.submit_round(
		13, 0, [SaveStore.Achievement.FIRST_HIT, SaveStore.Achievement.THIRTY_PITCHES]
	)
	_check(report.is_new_best and report.previous_best == 12, "多 1 分就是新紀錄")
	_check(report.new_achievements == [SaveStore.Achievement.THIRTY_PITCHES], "只有新的那一個")
	report = SaveStore.new(TEST_PATH).submit_round(3, 0, [])
	_check(report.best_score == 13, "關掉再開，最高分還在")
	_check(SaveStore.new(TEST_PATH).get_achievement_count() == 3, "關掉再開，成就還在")


func _test_first_version_save() -> void:
	_write_test_file(FIRST_VERSION_TEXT)
	var store := SaveStore.new(TEST_PATH)
	_check(store.get_best_score() == 0, "舊存檔的最高分是無限模式的，不當成擂台的")
	_check(store.get_achievement_count() == FIRST_VERSION_COUNT, "舊存檔只有 8 個，新的不會自己冒出來")
	for achievement in FIRST_VERSION_COUNT:
		_check(store.has_achievement(achievement), "舊存檔的第 %d 個成就還在" % achievement)
	var all_goals: Array[SaveStore.Achievement] = []
	all_goals.assign(SaveStore.ACHIEVEMENT_KEYS.keys())
	var report := store.submit_round(3, 0, all_goals)
	_check(report.problem.is_empty(), "舊存檔不算壞掉")
	_check(report.new_achievements == all_goals.slice(FIRST_VERSION_COUNT), "只有新的算新拿到")
	store = SaveStore.new(TEST_PATH)
	_check(store.get_achievement_count() == all_goals.size(), "全部存進去都讀得回來")
	_check(store.get_best_score() == 3, "擂台的最高分從頭記")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TEST_PATH))
	_check(saved["best_score"] == 57.0, "無限模式的最高分原封不動留在檔案裡")
	_check(saved["format"] == 1.0, "格式版本沒變，舊版 App 也讀得到")


func _test_multiplier_version_save() -> void:
	_write_test_file(MULTIPLIER_VERSION_TEXT)
	var store := SaveStore.new(TEST_PATH)
	_check(store.get_best_score() == 0, "乘倍率時代的最高分不拿來比")
	_check(store.has_achievement(SaveStore.Achievement.THOUSAND_HIT), "以前的一棒千分照樣算拿過")
	var report := store.submit_round(21, 5, [])
	_check(report.is_new_best and report.previous_best == 0, "比分制第一次得分是新紀錄")
	_check(report.problem.is_empty(), "沒有新欄位不算壞掉")
	_check(report.farthest_pitcher == 14, "最遠第幾位沿用")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TEST_PATH))
	_check(saved["arena_best_score"] == 47384.0, "乘倍率時代的最高分原封不動留在檔案裡")
	_check(saved["best_score"] == 57.0, "無限模式的最高分也還在")
	_check(saved["runs_best_score"] == 21.0, "比分制的最高分寫進新欄位")
	report = SaveStore.new(TEST_PATH).submit_round(22, 5, [])
	_check(report.previous_best == 21 and report.farthest_pitcher == 14, "寫完再讀回來一樣")
	saved = JSON.parse_string(FileAccess.get_file_as_string(TEST_PATH))
	_check(saved["arena_best_score"] == 47384.0, "讀寫第二次，舊的最高分還是沒動")


# 打下天上的東西（first_sky_hit）2026-12-24 起拿不到了，以前拿過的人存檔裡還有。
func _test_retired_achievement() -> void:
	_write_test_file(RETIRED_TEXT)
	var store := SaveStore.new(TEST_PATH)
	var report := store.submit_round(12, 4, [SaveStore.Achievement.SAVER])
	_check(report.problem.is_empty(), "有退役的成就，不算壞檔")
	_check(report.best_score == 12 and report.farthest_pitcher == 4, "有退役的成就，紀錄照樣讀回來")
	_check(report.new_achievements == [SaveStore.Achievement.SAVER], "只有新拿到的算新的")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TEST_PATH))
	var expected_keys := ["first_hit", "first_sky_hit", "beat_boss", "saver"]
	_check(saved["achievements"] == expected_keys, "再存一次，退役的和別的都還在")
	store = SaveStore.new(TEST_PATH)
	for achievement: SaveStore.Achievement in [
		SaveStore.Achievement.FIRST_HIT,
		SaveStore.Achievement.FIRST_SKY_HIT,
		SaveStore.Achievement.BEAT_BOSS,
		SaveStore.Achievement.SAVER,
	]:
		_check(store.has_achievement(achievement), "再讀一次，第 %d 個成就還在" % achievement)


func _test_unknown_achievement() -> void:
	_write_test_file(
		'{"format":1,"best_score":4,"achievements":["nope",7,"first_hit","first_hit"]}'
	)
	var store := SaveStore.new(TEST_PATH)
	_check(store.get_achievement_count() == 1, "不認得的和重複的成就略過")
	_check(store.submit_round(0, 0, []).problem.is_empty(), "有不認得的成就，不算壞檔")


func _test_broken(text: String, description: String) -> void:
	_write_test_file(text)
	var store := SaveStore.new(TEST_PATH)
	_check(store.get_achievement_count() == 0, "%s：成就回到 0 個" % description)
	var report := store.submit_round(0, 0, [])
	_check(report.best_score == 0, "%s：最高分回到 0" % description)
	_check(report.problem == SaveStore.PROBLEM_BROKEN, "%s：要告訴玩家" % description)
	_check(store.submit_round(0, 0, []).problem.is_empty(), "%s：只說一次" % description)
	report = SaveStore.new(TEST_PATH).submit_round(0, 0, [])
	_check(report.problem.is_empty(), "%s：結算後換成好的存檔" % description)


func _test_farthest() -> void:
	_write_test_file(GOOD_TEXT)
	var report := SaveStore.new(TEST_PATH).submit_round(3, 2, [])
	_check(report.farthest_pitcher == 4, "沒有打更遠，最遠還是第 4 位")
	report = SaveStore.new(TEST_PATH).submit_round(3, 9, [])
	_check(report.farthest_pitcher == 9 and not report.is_new_best, "分數沒破也記更遠的")
	report = SaveStore.new(TEST_PATH).submit_round(0, 1, [])
	_check(report.farthest_pitcher == 9 and report.best_score == 12, "關掉再開，最遠和最高分都在")


func _test_write_failure() -> void:
	var store := SaveStore.new(BLOCKED_PATH)
	var report := store.submit_round(9, 0, [])
	_check(report.problem == SaveStore.PROBLEM_WRITE, "寫不進去要告訴玩家")
	_check(report.is_new_best, "寫不進去也算新紀錄")
	report = store.submit_round(2, 0, [])
	_check(report.best_score == 9, "這次開著的期間記得最高分")
	_check(report.problem == SaveStore.PROBLEM_WRITE, "下一輪再試一次，還是不行就再說")


func _test_bad_score() -> void:
	_write_test_file(GOOD_TEXT)
	var store := SaveStore.new(TEST_PATH)
	for bad_score: int in [-1, SaveStore.RUNS_BEST_MAX + 1]:
		var report := store.submit_round(bad_score, 0, [SaveStore.Achievement.THIRTY_PITCHES])
		_check(not report.is_new_best and report.best_score == 12, "分數 %d 不存" % bad_score)
		_check(report.new_achievements.is_empty(), "分數 %d 不給成就" % bad_score)
	for bad_pitcher: int in [-1, SaveStore.FARTHEST_MAX + 1]:
		var report := store.submit_round(99, bad_pitcher, [SaveStore.Achievement.THIRTY_PITCHES])
		var is_kept := report.best_score == 12 and report.farthest_pitcher == 4
		_check(is_kept and report.new_achievements.is_empty(), "第 %d 位不合理，整輪不存" % bad_pitcher)
