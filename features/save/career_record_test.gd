extends SceneTree
## 生涯累計數字存進去、讀回來的測試。只寫測試自己的檔案，不碰真的存檔。測壞掉的存檔時會照設計印出 ERROR，那幾行是預期的。
##
## 執行：Godot --headless --path . --script res://features/save/career_record_test.gd
## 有任何一條沒過，結束碼是 1。

const TEST_PATH: String = "user://career_record_test.json"
const GOOD_TEXT: String = (
	'{"format":1,"best_score":57,"runs_best_score":12,"farthest_pitcher":4,'
	+ '"achievements":["first_hit","ten_hits"]}'
)
# 接在一份正確的存檔後面，把生涯的欄位換成壞的。
const BAD_FIELD_FORMAT: String = '{"format":1,"best_score":12,"achievements":[],%s}'
# 生涯的八個欄位，每一個都要擋得住這些怪數字。
const BAD_COUNTS: Array[String] = ['"12"', "null", "[12]", "true", "-1", "1.5", "1000001", "1e999"]

var _passed_count: int = 0
var _failed_count: int = 0


func _initialize() -> void:
	for key: String in CareerRecord.TOTAL_KEYS.values() + CareerRecord.LAST_ROUND_KEYS.values():
		for bad_count in BAD_COUNTS:
			var bad_field := '"%s":%s' % [key, bad_count]
			_test_broken(BAD_FIELD_FORMAT % bad_field, bad_field)
	_test_career_old_save()
	_test_career_endless()
	_test_career_max()
	_remove_test_file()
	print("生涯紀錄測試：通過 %d 條，沒過 %d 條" % [_passed_count, _failed_count])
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


func _create_counts(count: int, beaten: int) -> Dictionary[CareerRecord.Stat, int]:
	return {
		CareerRecord.Stat.HOME_RUNS: count,
		CareerRecord.Stat.HITS: count * 2,
		CareerRecord.Stat.BEATEN_PITCHERS: beaten,
		CareerRecord.Stat.ROUNDS: 1,
	}


func _check_career(career: CareerRecord, totals: Array[int], description: String) -> void:
	for stat: CareerRecord.Stat in CareerRecord.TOTAL_KEYS:
		var total := career.get_total(stat)
		_check(total == totals[stat], "%s：第 %d 項是 %d" % [description, stat, total])


# 加生涯欄位之前的存檔：最高分、最遠、成就都在，生涯從 0 開始。
func _test_career_old_save() -> void:
	_write_test_file(GOOD_TEXT)
	var store := SaveStore.new(TEST_PATH)
	_check_career(store.get_career(), [0, 0, 0, 0], "舊存檔")
	var career := store.get_career().calc_after_round(_create_counts(3, 2), false)
	_check_career(store.get_career(), [0, 0, 0, 0], "還沒結算不能先加")
	var report := store.submit_round(1, 1, [], career)
	_check(report.problem.is_empty(), "舊存檔沒有生涯欄位不算壞掉")
	store = SaveStore.new(TEST_PATH)
	_check_career(store.get_career(), [3, 6, 2, 1], "沒破紀錄也要存生涯")
	_check(store.get_best_score() == 12, "加了生涯，最高分還在")
	_check(store.has_achievement(SaveStore.Achievement.TEN_HITS), "加了生涯，成就還在")
	career = store.get_career().calc_after_round(_create_counts(1, 0), false)
	store.submit_round(1, 1, [], career)
	_check_career(SaveStore.new(TEST_PATH).get_career(), [4, 8, 2, 2], "下一輪接著加")


# 通關結算後把遊戲關掉再打開，打完無盡第二次結算，只加多出來的。
func _test_career_endless() -> void:
	_remove_test_file()
	var store := SaveStore.new(TEST_PATH)
	store.submit_round(
		1, 12, [], store.get_career().calc_after_round(_create_counts(30, 12), false)
	)
	store = SaveStore.new(TEST_PATH)
	store.submit_round(1, 15, [], store.get_career().calc_after_round(_create_counts(36, 14), true))
	store = SaveStore.new(TEST_PATH)
	_check_career(store.get_career(), [36, 72, 14, 1], "無盡第二次結算")
	store.submit_round(1, 1, [], store.get_career().calc_after_round(_create_counts(5, 1), false))
	_check_career(SaveStore.new(TEST_PATH).get_career(), [41, 82, 15, 2], "新的一輪從頭加")


# 加到上限就停住，寫出去的檔下次還讀得回來。
func _test_career_max() -> void:
	_write_test_file(BAD_FIELD_FORMAT % '"career_hits":1000000')
	var store := SaveStore.new(TEST_PATH)
	store.submit_round(1, 1, [], store.get_career().calc_after_round(_create_counts(9, 1), false))
	store = SaveStore.new(TEST_PATH)
	_check_career(store.get_career(), [9, CareerRecord.COUNT_MAX, 1, 1], "加到上限")
	_check(store.submit_round(0, 0, []).problem.is_empty(), "加到上限不算壞檔")
