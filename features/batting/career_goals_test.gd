extends SceneTree
## 生涯累計成就的測試：做到多少給哪個、圈起來的是哪一個、無盡第二次結算不重複加。不存檔。
##
## 執行：Godot --headless --path . --script res://features/batting/career_goals_test.gd
## 有任何一條沒過，結束碼是 1。

const CAREER_GOAL_COUNT: int = 6
# [生涯全壘打, 安打, 打贏幾位, 打完幾輪, 預期拿到的生涯成就]
# 順序：20 輪、100 轟、500 轟、300 安打、打贏 50 位、打贏 200 位
const CAREER_SCENARIOS: Array[Array] = [
	[0, 0, 0, 0, "000000"],
	[99, 299, 49, 19, "000000"],
	[100, 300, 50, 20, "110110"],
	[499, 300, 199, 20, "110110"],
	[500, 9999, 200, 999, "111111"],
]
var _passed_count: int = 0
var _failed_count: int = 0


func _initialize() -> void:
	_test_career_goals()
	_test_career_round()
	_test_near_ring()
	print("生涯成就測試：通過 %d 條，沒過 %d 條" % [_passed_count, _failed_count])
	quit(0 if _failed_count == 0 else 1)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_passed_count += 1
		return
	_failed_count += 1
	print("沒過：%s" % description)


func _create_career(home_runs: int, hits: int, beaten: int, rounds: int) -> CareerRecord:
	var counts: Dictionary[CareerRecord.Stat, int] = {
		CareerRecord.Stat.HOME_RUNS: home_runs,
		CareerRecord.Stat.HITS: hits,
		CareerRecord.Stat.BEATEN_PITCHERS: beaten,
		CareerRecord.Stat.ROUNDS: rounds,
	}
	return CareerRecord.new().calc_after_round(counts, false)


func _test_career_goals() -> void:
	# 剩的錢照開局的 12 元，「守財奴」是 48%。
	var game_flow := GameFlow.new()
	for scenario: Array in CAREER_SCENARIOS:
		var career := _create_career(scenario[0], scenario[1], scenario[2], scenario[3])
		var reached := RoundGoals.find_reached_goals(game_flow, career)
		var marks := ""
		for achievement: SaveStore.Achievement in SaveStore.ACHIEVEMENT_KEYS:
			marks += "1" if reached.has(achievement) else "0"
		_check(marks.right(CAREER_GOAL_COUNT) == scenario[4], "生涯 %s 拿到 %s" % [scenario, marks])
	# 第一位就輸、一支都沒打到，圈也要能指到生涯成就。
	var career := _create_career(37, 80, 4, 6)
	var earned: Array[SaveStore.Achievement] = []
	var goal := RoundGoals.find_nearest_goal(game_flow, career, earned.has)
	_check(goal == SaveStore.Achievement.CAREER_HOME_RUNS, "圈起來的是生涯全壘打，不是第 %d 個" % goal)
	var texts := RoundGoals.get_medal_texts(goal, game_flow, career, false)
	_check(texts["Unit"] == "累計轟數", "生涯的單位要看得出是累計")
	_check(texts["Progress"] == "送第四棒 37%", "生涯進度寫 %s" % texts["Progress"])


# 通關那次算一輪、12 位；接著打無盡再結算，只加後來多的。
func _test_career_round() -> void:
	var game_flow := GameFlow.new()
	game_flow.pitcher_order = 11
	game_flow.hit_count = 60
	game_flow.home_run_count = 30
	game_flow.round_step = GameFlow.RoundStep.CLEARED
	var counts := RoundGoals.count_round(game_flow)
	var career := CareerRecord.new().calc_after_round(counts, false)
	_check(career.get_total(CareerRecord.Stat.BEATEN_PITCHERS) == 12, "通關是打贏 12 位")
	game_flow.pitcher_order = 14
	game_flow.hit_count = 75
	game_flow.home_run_count = 36
	game_flow.round_step = GameFlow.RoundStep.ROUND_OVER
	career = career.calc_after_round(RoundGoals.count_round(game_flow), true)
	_check(career.get_total(CareerRecord.Stat.HITS) == 75, "無盡結算，安打不重複加")
	_check(career.get_total(CareerRecord.Stat.HOME_RUNS) == 36, "無盡結算，全壘打不重複加")
	_check(career.get_total(CareerRecord.Stat.BEATEN_PITCHERS) == 14, "無盡結算，打贏幾位不重複加")
	_check(career.get_total(CareerRecord.Stat.ROUNDS) == 1, "通關加無盡只算一輪")


func _test_near_ring() -> void:
	var game_flow := GameFlow.new()
	var earned: Array[SaveStore.Achievement] = []
	var career := _create_career(0, 0, 0, 1)
	var goal := RoundGoals.find_nearest_goal(game_flow, career, earned.has)
	_check(goal == SaveStore.Achievement.CAREER_ROUNDS, "第一輪什麼都沒打到，圈在累計輪數")
	game_flow.hit_count = 9
	goal = RoundGoals.find_nearest_goal(game_flow, _create_career(37, 80, 4, 6), earned.has)
	_check(goal == SaveStore.Achievement.FIRST_HIT, "這一輪快做到的還是排前面")
