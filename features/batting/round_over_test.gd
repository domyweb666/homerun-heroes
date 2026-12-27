extends SceneTree
## 結算頁「做到什麼程度給哪個成就」和「橫幅放不放得下」的測試，不開視窗就能跑。不存檔。
##
## 執行：Godot --headless --path . --script res://features/batting/round_over_test.gd
## 有任何一條沒過，結束碼是 1。

# 測試自己寫一份門檻，不借用結算頁的常數來對答案。
# 「打點」的成就只看跑回本壘幾個人。測的時候分數故意填很高，看錯數字就會多拿成就。
const NOISY_SCORE: int = 9999
# 最後面 6 個成就看生涯累計，在 career_goals_test.gd 測。只看這一輪的表都當成生涯還是 0。
const CAREER_GOAL_COUNT: int = 6
# 天上飛的東西拿掉之後拿不到的成就，只留在存檔裡。
const RETIRED_GOAL: SaveStore.Achievement = SaveStore.Achievement.FIRST_SKY_HIT
const ROUND_OVER_SCENE: PackedScene = preload("res://features/batting/round_over.tscn")
const MEDAL_PARTS: Array[String] = [
	"Number", "Unit", "Name", "Progress", "Icon", "NewTag", "NearRing", "Lit/NewCard", "Locked/Bar"
]
# [安打, 全壘打, 打點, 球數, 預期拿到的成就（照 Achievement 的順序，1 是拿到）]
# 這一張只動這四個數字，另外幾個數字的成就都是 0。
# 順序：1 安打、1 轟、3 轟、8 轟、10 安打、20 打點、30 打點、30 球
# 　　　連 2 轟、連 3 轟、連 4 轟、連 5 轟、滿貫、15 轟、25 安打、50 安打
# 　　　60 打點、100 打點、200 打點、60 球、100 球、5 怪球、連 10 安打、退役的那個（永遠是 0）
const SCENARIOS: Array[Array] = [
	[0, 0, 0, 3, "00000000000000000000000000000000"],
	[1, 0, 0, 4, "10000000000000000000000000000000"],
	[1, 1, 1, 4, "11000000000000000000000000000000"],
	[2, 2, 2, 5, "11000000000000000000000000000000"],
	[3, 3, 3, 6, "11100000000000000000000000000000"],
	[9, 7, 19, 12, "11100000000000000000000000000000"],
	[10, 8, 20, 13, "11111100000000000000000000000000"],
	[24, 0, 29, 29, "10001100000000000000000000000000"],
	[25, 0, 30, 30, "10001111000000100000000000000000"],
	[49, 14, 59, 59, "11111111000000100000000000000000"],
	[50, 15, 60, 60, "11111111000001111001000000000000"],
	[51, 15, 99, 99, "11111111000001111001000000000000"],
	[51, 15, 100, 100, "11111111000001111101100000000000"],
	[51, 15, 199, 100, "11111111000001111101100000000000"],
	[51, 15, 200, 100, "11111111000001111111100000000000"],
]
# [最長連轟, 滿貫砲, 怪球安打, 最長連續安打, 預期拿到的成就]
const STREAK_SCENARIOS: Array[Array] = [
	[1, 0, 4, 9, "00000000000000000000000000000000"],
	[2, 0, 0, 0, "00000000100000000000000000000000"],
	[3, 0, 0, 0, "00000000110000000000000000000000"],
	[4, 0, 0, 0, "00000000111000000000000000000000"],
	[5, 0, 0, 0, "00000000111100000000000000000000"],
	[0, 1, 0, 0, "00000000000010000000000000000000"],
	[0, 0, 5, 0, "00000000000000000000010000000000"],
	[0, 0, 0, 10, "00000000000000000000001000000000"],
]
# [第幾位（0 是第一位）, 是不是剛通關, 單球最高, 剩幾元, 預期拿到的擂台成就（最後 8 個）]
# 順序：王牌 1、王牌 3、通關、第 15 位、第 20 位、單球 150 分、單球 200 分、25 元
const ARENA_SCENARIOS: Array[Array] = [
	[2, false, 149, 24, "00000000"],
	[3, false, 150, 25, "10000101"],
	[8, false, 199, 0, "10000100"],
	[9, false, 200, 0, "11000110"],
	[11, false, 0, 0, "11000000"],
	[11, true, 0, 0, "11100000"],
	[13, false, 0, 0, "11100000"],
	[14, false, 0, 0, "11110000"],
	[19, false, 0, 0, "11111000"],
]
# [安打, 打點, 球數, 已經拿到的成就, 結算頁要捲到哪一個]
const NEAREST_SCENARIOS: Array[Array] = [
	# 什麼都沒打到也算打到第 1 位，離第 15 位最近。
	[0, 0, 0, "", SaveStore.Achievement.REACH_FIFTEEN],
	[1, 0, 4, "1", SaveStore.Achievement.THIRTY_PITCHES],
	[24, 10, 28, "11111", SaveStore.Achievement.TWENTY_FIVE_HITS],
	[40, 190, 70, "11111111111111101101", SaveStore.Achievement.TWO_HUNDRED_RUNS],
	[0, 0, 3, "11111111111111111111111011111111111111", SaveStore.Achievement.FIRST_HIT],
	[9, 9, 9, "11111111111111111111111111111111111111", SaveStore.Achievement.FIRST_HIT],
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
		game_flow.run_count = scenario[2]
		game_flow.score = NOISY_SCORE
		game_flow.pitch_count = scenario[3]
		_check_reached(game_flow, scenario[4], str(scenario))
	for scenario: Array in STREAK_SCENARIOS:
		var game_flow := GameFlow.new()
		game_flow.best_home_run_streak = scenario[0]
		game_flow.grand_slam_count = scenario[1]
		game_flow.special_hit_count = scenario[2]
		game_flow.best_hit_streak = scenario[3]
		_check_reached(game_flow, scenario[4], str(scenario))
	for scenario: Array in ARENA_SCENARIOS:
		var game_flow := GameFlow.new()
		game_flow.pitcher_order = scenario[0]
		if scenario[1]:
			game_flow.round_step = GameFlow.RoundStep.CLEARED
		game_flow.best_hit_score = scenario[2]
		game_flow.money = scenario[3]
		_check_reached(game_flow, "0".repeat(24) + scenario[4], str(scenario))
	_test_best_text()
	_test_tables()
	_test_retired_goal()
	_test_medal_wall()
	_test_medal_cards()
	_test_card_goals()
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
	var reached := RoundGoals.find_reached_goals(game_flow, CareerRecord.new())
	var marks := ""
	for achievement: SaveStore.Achievement in SaveStore.ACHIEVEMENT_KEYS:
		marks += "1" if reached.has(achievement) else "0"
	_check(
		marks == expected_marks + "0".repeat(CAREER_GOAL_COUNT), "%s 拿到 %s" % [description, marks]
	)


# 除了退役的那一個，每個成就都要有名字、門檻、單位，順序跟 enum 一樣（獎牌照順序排），名字不重複。
# 存檔名字連退役的也要在，舊存檔才讀得出來。
func _test_tables() -> void:
	var goals := range(SaveStore.Achievement.size())
	_check(SaveStore.ACHIEVEMENT_KEYS.keys() == goals, "存檔名字要照順序、一個不少")
	goals.erase(RETIRED_GOAL)
	_check(goals.size() == SaveStore.Achievement.size() - 1, "只有一個成就退役")
	_check(GoalTable.GOAL_STATS.keys() == goals, "看哪個數字要照順序、一個不少")
	_check(GoalTable.GOAL_TARGETS.keys() == goals, "門檻要照順序、一個不少")
	_check(GoalTable.GOAL_NAMES.keys() == goals, "名字要照順序、一個不少")
	var names: Array[String] = []
	for goal_name: String in GoalTable.GOAL_NAMES.values():
		_check(not names.has(goal_name), "名字重複：%s" % goal_name)
		names.append(goal_name)
	for stat: GoalTable.GoalStat in GoalTable.GOAL_STATS.values():
		_check(GoalTable.GOAL_UNITS.has(stat), "第 %d 種數字沒有單位" % stat)
	_check(GoalTable.GOAL_UNITS[GoalTable.GoalStat.RUNS] == "打點", "單位寫打點，才不會跟分數搞混")
	for goal: SaveStore.Achievement in GoalTable.GOAL_STATS:
		if GoalTable.GOAL_STATS[goal] == GoalTable.GoalStat.BEST_HIT:
			var target_text := "%d 分" % GoalTable.GOAL_TARGETS[goal]
			_check(GoalTable.GOAL_NAMES[goal].contains(target_text), "名字裡的分數跟門檻一樣")


func _test_best_text() -> void:
	var report := SaveStore.RoundReport.new()
	report.best_score = 47384
	report.farthest_pitcher = 14
	_check(RoundGoals.get_best_text(report) == "最高 47384 分，最遠第 14 位", "沒破紀錄寫最高分")
	report.is_new_best = true
	_check(RoundGoals.get_best_text(report) == "新紀錄！最遠第 14 位", "破紀錄就說破了")


# 以前拿過退役成就的人，拿到的數量不能比牆上的多。
func _test_retired_goal() -> void:
	var wall_count := SaveStore.Achievement.size() - 1
	var earned: Array[SaveStore.Achievement] = [RETIRED_GOAL]
	_check(RoundGoals.count_earned_goals(earned.has) == 0, "只拿過退役的，牆上是 0 個")
	earned.append(SaveStore.Achievement.SAVER)
	_check(RoundGoals.count_earned_goals(earned.has) == 1, "退役的不算，別的照算")
	earned.assign(SaveStore.ACHIEVEMENT_KEYS.keys())
	_check(RoundGoals.count_earned_goals(earned.has) == wall_count, "全拿到就是滿的，不會超過")


# 獎牌的節點名字是成就代號改寫的（FIRST_HIT 是 FirstHit），照著對，才不會亮到隔壁那一格。
func _test_medal_wall() -> void:
	var medal_names: Array[String] = []
	var scene := ROUND_OVER_SCENE.get_state()
	for node_index in scene.get_node_count():
		if str(scene.get_node_path(node_index, true)).ends_with("/Medals"):
			medal_names.append(str(scene.get_node_name(node_index)))
	_check(medal_names.size() == GoalTable.GOAL_TARGETS.size(), "獎牌有 %d 個" % medal_names.size())
	for goal: SaveStore.Achievement in GoalTable.GOAL_TARGETS:
		var goal_name := (SaveStore.Achievement.keys()[goal] as String).to_pascal_case()
		_check(medal_names.find(goal_name) == RoundGoals.get_wall_slot(goal), "%s 的位置" % goal_name)


# 每張獎牌卡都要有結算頁會去找的節點，鎖著的進度條照這一輪做到幾成。場景沒進畫面也查得到。
func _test_medal_cards() -> void:
	var round_over := ROUND_OVER_SCENE.instantiate()
	var stage_player := round_over.get_node("StagePlayer") as AnimationPlayer
	for stage_animation: StringName in [RoundOver.ENTER_ANIMATION, RoundOver.CHEER_ANIMATION]:
		_check(stage_player.has_animation(stage_animation), "少了動畫 %s" % stage_animation)
	for medal in round_over.get_node("Content/MedalScroll/Medals").get_children():
		for part_path: String in MEDAL_PARTS:
			_check(medal.has_node(part_path), "%s 少了 %s" % [medal.name, part_path])
	round_over.free()
	var game_flow := GameFlow.new()
	game_flow.home_run_count = 6
	var goal := SaveStore.Achievement.EIGHT_HOME_RUNS
	_check(
		is_equal_approx(RoundGoals.calc_goal_share(goal, game_flow, CareerRecord.new()), 0.75),
		"8 轟打了 6 支是七成五"
	)


# 每拿到一個有送卡的成就，就剛好少鎖一張；別的成就不送。
func _test_card_goals() -> void:
	var goals := RoundGoals.CARD_GOALS.values()
	for goal: SaveStore.Achievement in goals:
		_check(goals.count(goal) == 1, "%s 只送一張卡" % GoalTable.GOAL_NAMES[goal])
	_check(not goals.has(RETIRED_GOAL), "退役的成就不能送卡，那張卡會永遠拿不到")
	var earned: Array[SaveStore.Achievement] = []
	_check(RoundGoals.find_locked_cards(earned.has).size() == 11, "全新的玩家鎖 11 張")
	var start_count := CardDeck.Card.size() - goals.size()
	_check(start_count >= CardDeck.SLOT_COUNT + CardDeck.OFFER_COUNT, "開局的卡夠擺滿商店")
	for card: CardDeck.Card in RoundGoals.CARD_GOALS:
		var old_count := RoundGoals.find_locked_cards(earned.has).size()
		earned.append(RoundGoals.CARD_GOALS[card])
		var locked_cards := RoundGoals.find_locked_cards(earned.has)
		var is_unlocked := locked_cards.size() == old_count - 1 and not locked_cards.has(card)
		_check(is_unlocked, "%s 解鎖了" % CardText.NAMES[card])
	var game_flow := GameFlow.new()
	game_flow.home_run_count = 3
	var goal := SaveStore.Achievement.EIGHT_HOME_RUNS
	var texts := RoundGoals.get_medal_texts(goal, game_flow, CareerRecord.new(), false)
	_check(texts["Progress"] == "送砲台 37%", "還沒拿到，寫送哪張")
	texts = RoundGoals.get_medal_texts(goal, game_flow, CareerRecord.new(), true)
	_check(texts["Progress"] == "得到砲台", "拿到了，寫得到哪張")
	var report := SaveStore.RoundReport.new()
	report.new_achievements = [SaveStore.Achievement.FIRST_HIT]
	_check(RoundGoals.get_new_medal_text(report) == "拿到 1 個新成就！", "沒有新卡就不提")
	report.new_achievements.append(goal)
	_check(RoundGoals.get_new_medal_text(report) == "新成就 2 個，新卡 1 張！", "有新卡就說幾張")


func _test_nearest() -> void:
	for scenario: Array in NEAREST_SCENARIOS:
		var earned: Array[SaveStore.Achievement] = []
		for goal_index in (scenario[3] as String).length():
			if scenario[3][goal_index] == "1":
				earned.append(goal_index as SaveStore.Achievement)
		var game_flow := GameFlow.new()
		game_flow.hit_count = scenario[0]
		game_flow.run_count = scenario[1]
		game_flow.score = NOISY_SCORE
		game_flow.pitch_count = scenario[2]
		game_flow.money = 0
		var nearest_goal := RoundGoals.find_nearest_goal(game_flow, CareerRecord.new(), earned.has)
		_check(nearest_goal == scenario[4], "%s 捲到第 %d 個" % [scenario, nearest_goal])
