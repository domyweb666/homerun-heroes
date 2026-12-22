extends SceneTree
## 結算頁「做到什麼程度給哪個成就」和「橫幅放不放得下」的測試，不開視窗就能跑。不存檔。
##
## 執行：Godot --headless --path . --script res://features/batting/round_over_test.gd
## 有任何一條沒過，結束碼是 1。

# 測試自己寫一份門檻，不借用結算頁的常數來對答案。
# [安打, 全壘打, 分數, 球數, 預期拿到的成就（照 Achievement 的順序，1 是拿到）]
# 這一張只動這四個數字，另外五個數字的成就都是 0。
# 順序：1 安打、1 轟、3 轟、8 轟、10 安打、20 分、30 分、30 球
# 　　　連 2 轟、連 3 轟、連 4 轟、連 5 轟、滿貫、15 轟、25 安打、50 安打
# 　　　60 分、100 分、200 分、60 球、100 球、5 怪球、連 10 安打、打下東西
const SCENARIOS: Array[Array] = [
	[0, 0, 0, 3, "000000000000000000000000"],
	[1, 0, 0, 4, "100000000000000000000000"],
	[1, 1, 1, 4, "110000000000000000000000"],
	[2, 2, 2, 5, "110000000000000000000000"],
	[3, 3, 3, 6, "111000000000000000000000"],
	[9, 7, 19, 12, "111000000000000000000000"],
	[10, 8, 20, 13, "111111000000000000000000"],
	[24, 0, 29, 29, "100011000000000000000000"],
	[25, 0, 30, 30, "100011110000001000000000"],
	[49, 14, 59, 59, "111111110000001000000000"],
	[50, 15, 60, 60, "111111110000011110010000"],
	[51, 15, 99, 99, "111111110000011110010000"],
	[51, 15, 100, 100, "111111110000011111011000"],
	[51, 15, 199, 100, "111111110000011111011000"],
	[51, 15, 200, 100, "111111110000011111111000"],
]
# [最長連轟, 滿貫砲, 怪球安打, 最長連續安打, 打下東西, 預期拿到的成就]
const STREAK_SCENARIOS: Array[Array] = [
	[1, 0, 4, 9, 0, "000000000000000000000000"],
	[2, 0, 0, 0, 0, "000000001000000000000000"],
	[3, 0, 0, 0, 0, "000000001100000000000000"],
	[4, 0, 0, 0, 0, "000000001110000000000000"],
	[5, 0, 0, 0, 0, "000000001111000000000000"],
	[0, 1, 0, 0, 0, "000000000000100000000000"],
	[0, 0, 5, 0, 0, "000000000000000000000100"],
	[0, 0, 0, 10, 0, "000000000000000000000010"],
	[0, 0, 0, 0, 1, "000000000000000000000001"],
]
# [安打, 分數, 球數, 已經拿到的成就, 結算頁要捲到哪一個]
const NEAREST_SCENARIOS: Array[Array] = [
	[0, 0, 0, "", SaveStore.Achievement.FIRST_HIT],
	[1, 0, 4, "1", SaveStore.Achievement.THIRTY_PITCHES],
	[24, 10, 28, "11111", SaveStore.Achievement.TWENTY_FIVE_HITS],
	[40, 190, 70, "11111111111111101101", SaveStore.Achievement.TWO_HUNDRED_RUNS],
	[0, 0, 3, "11111111111111111111111", SaveStore.Achievement.FIRST_HIT],
	[9, 9, 9, "111111111111111111111111", SaveStore.Achievement.FIRST_HIT],
]
# [一次拿幾個, 隔幾秒亮一個]。舊的 8 個全拿是 7 個間隔共 1.4 秒。
const INTERVAL_SCENARIOS: Array[Array] = [
	[1, 0.2], [2, 0.2], [3, 0.14], [8, 0.14], [16, 0.1], [24, 1.5 / 23.0]
]
# 畫面換成 1080 寬之後的 [機型, 畫面多高, 橫幅底邊, 標題要往下讓多少（-1 是放不下）]
# 橫幅底邊 =（瀏海高 + 50）x 1080 / 螢幕寬，單位是 iOS 的點。
const BANNER_SCENARIOS: Array[Array] = [
	["iPhone SE（375x667，上面留 20）", 1920.96, 201.6, -1.0],
	["iPhone 15（393x852，上面留 59）", 2341.37, 299.54, 18.86],
	["iPhone 16 Pro（402x874，上面留 62）", 2348.06, 300.9, 16.87],
	["iPhone 16 Pro Max（440x956，上面留 62）", 2346.55, 274.91, 0.0],
	["iPhone 13 mini（375x812，上面留 50）", 2338.56, 288.0, 8.72],
]

var _passed_count: int = 0
var _failed_count: int = 0


func _initialize() -> void:
	for scenario: Array in SCENARIOS:
		var game_flow := GameFlow.new()
		game_flow.hit_count = scenario[0]
		game_flow.home_run_count = scenario[1]
		game_flow.score = scenario[2]
		game_flow.pitch_count = scenario[3]
		_check_reached(game_flow, scenario[4], str(scenario))
	for scenario: Array in STREAK_SCENARIOS:
		var game_flow := GameFlow.new()
		game_flow.best_home_run_streak = scenario[0]
		game_flow.grand_slam_count = scenario[1]
		game_flow.special_hit_count = scenario[2]
		game_flow.best_hit_streak = scenario[3]
		game_flow.sky_hit_count = scenario[4]
		_check_reached(game_flow, scenario[5], str(scenario))
	_test_tables()
	_test_secret()
	_test_nearest()
	for scenario: Array in INTERVAL_SCENARIOS:
		var interval_sec := RoundGoals.calc_light_interval_sec(scenario[0])
		_check(is_equal_approx(interval_sec, scenario[1]), "%s 算出 %s" % [scenario, interval_sec])
	for scenario: Array in BANNER_SCENARIOS:
		var push_px := RoundOver.calc_banner_push_px(scenario[1], scenario[2])
		_check(absf(push_px - scenario[3]) <= 0.1, "%s 算出 %s" % [scenario, push_px])
	print("結算頁測試：通過 %d 條，沒過 %d 條" % [_passed_count, _failed_count])
	quit(0 if _failed_count == 0 else 1)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_passed_count += 1
		return
	_failed_count += 1
	print("沒過：%s" % description)


func _check_reached(game_flow: GameFlow, expected_marks: String, description: String) -> void:
	var reached := RoundGoals.find_reached_goals(game_flow)
	var marks := ""
	for achievement: SaveStore.Achievement in SaveStore.ACHIEVEMENT_KEYS:
		marks += "1" if reached.has(achievement) else "0"
	_check(marks == expected_marks, "%s 拿到 %s" % [description, marks])


# 每個成就都要有名字、門檻、單位，順序跟 enum 一樣（獎牌照順序排），名字不重複。
func _test_tables() -> void:
	var goals := range(SaveStore.Achievement.size())
	_check(SaveStore.ACHIEVEMENT_KEYS.keys() == goals, "存檔名字要照順序、一個不少")
	_check(RoundGoals.GOAL_STATS.keys() == goals, "看哪個數字要照順序、一個不少")
	_check(RoundGoals.GOAL_TARGETS.keys() == goals, "門檻要照順序、一個不少")
	_check(RoundGoals.GOAL_NAMES.keys() == goals, "名字要照順序、一個不少")
	var names: Array[String] = []
	for goal_name: String in RoundGoals.GOAL_NAMES.values():
		_check(not names.has(goal_name), "名字重複：%s" % goal_name)
		names.append(goal_name)
	for stat: RoundGoals.GoalStat in RoundGoals.GOAL_STATS.values():
		_check(RoundGoals.GOAL_UNITS.has(stat), "第 %d 種數字沒有單位" % stat)


func _test_secret() -> void:
	var game_flow := GameFlow.new()
	game_flow.sky_hit_count = 1
	var sky_hit := SaveStore.Achievement.FIRST_SKY_HIT
	var hidden_texts := RoundGoals.get_medal_texts(sky_hit, game_flow, false)
	_check(hidden_texts["Name"] == "？？？", "彩蛋沒拿到之前名字要藏起來")
	_check(hidden_texts["Progress"] == "？？？", "彩蛋沒拿到之前進度要藏起來")
	_check(hidden_texts["Unit"].is_empty(), "彩蛋沒拿到之前單位也會劇透")
	var lit_texts := RoundGoals.get_medal_texts(sky_hit, game_flow, true)
	_check(lit_texts["Name"] == "高射砲" and lit_texts["Progress"] == "達成", "彩蛋拿到就揭曉")


func _test_nearest() -> void:
	for scenario: Array in NEAREST_SCENARIOS:
		var earned: Array[SaveStore.Achievement] = []
		for goal_index in (scenario[3] as String).length():
			if scenario[3][goal_index] == "1":
				earned.append(goal_index as SaveStore.Achievement)
		var game_flow := GameFlow.new()
		game_flow.hit_count = scenario[0]
		game_flow.score = scenario[1]
		game_flow.pitch_count = scenario[2]
		var nearest_goal := RoundGoals.find_nearest_goal(game_flow, earned.has)
		_check(nearest_goal == scenario[4], "%s 捲到第 %d 個" % [scenario, nearest_goal])
