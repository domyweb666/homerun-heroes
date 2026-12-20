extends SceneTree
## 結算頁「做到什麼程度給哪個成就」和「橫幅放不放得下」的測試，不開視窗就能跑。不存檔。
##
## 執行：Godot --headless --path . --script res://features/batting/round_over_test.gd
## 有任何一條沒過，結束碼是 1。

# 測試自己寫一份門檻，不借用結算頁的常數來對答案。
# [安打, 全壘打, 分數, 球數, 預期拿到的成就（照 Achievement 的順序，1 是拿到）]
# 順序：1 安打、1 轟、3 轟、8 轟、10 安打、20 分、30 分、30 球
const SCENARIOS: Array[Array] = [
	[0, 0, 0, 3, "00000000"],
	[1, 0, 0, 4, "10000000"],
	[1, 1, 1, 4, "11000000"],
	[2, 2, 2, 5, "11000000"],
	[3, 3, 3, 6, "11100000"],
	[9, 7, 19, 12, "11100000"],
	[10, 8, 20, 13, "11111100"],
	[26, 0, 29, 29, "10001100"],
	[27, 0, 30, 30, "10001111"],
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


func _initialize() -> void:
	var failed_count := 0
	for scenario: Array in SCENARIOS:
		var game_flow := GameFlow.new()
		game_flow.hit_count = scenario[0]
		game_flow.home_run_count = scenario[1]
		game_flow.score = scenario[2]
		game_flow.pitch_count = scenario[3]
		var reached := RoundGoals.find_reached_goals(game_flow)
		var marks := ""
		for achievement: SaveStore.Achievement in SaveStore.ACHIEVEMENT_KEYS:
			marks += "1" if reached.has(achievement) else "0"
		if marks != scenario[4]:
			failed_count += 1
			print("沒過：%s 拿到 %s" % [scenario, marks])
	for scenario: Array in BANNER_SCENARIOS:
		var push_px := RoundOver.calc_banner_push_px(scenario[1], scenario[2])
		if absf(push_px - scenario[3]) > 0.1:
			failed_count += 1
			print("沒過：%s 算出 %s" % [scenario, push_px])
	var passed_count := SCENARIOS.size() + BANNER_SCENARIOS.size() - failed_count
	print("結算頁測試：通過 %d 條，沒過 %d 條" % [passed_count, failed_count])
	quit(0 if failed_count == 0 else 1)
