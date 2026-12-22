extends SceneTree
## GameFlow 的測試，不開視窗就能跑。
##
## 執行：Godot --headless --path . --script res://features/batting/game_flow_test.gd
## 有任何一條沒過，結束碼是 1。
## 測不合法輸入時 GameFlow 會照設計印出 ERROR，那幾行是預期的。
##
## 情境寫成一行一個的小劇本，用空白隔開，從新的一輪開始照順序做：
##   一 二 全　＝一壘安打、二壘安打、全壘打　　界＝界外球　　沒 早 晚＝這一球沒揮、太早、太晚
##   空＝沒給判定結果　　怪＝不認得的判定結果
## 「帳」的寫法：步驟 好球數 壘包（一二三壘）分數 投了幾球 安打數 全壘打數 連續幾支全壘打
## 「得分」是劇本裡每一球的回傳值接起來。

# 下面是多米定的規則，測試自己寫一份，不借用被測模組的常數來對答案。
const EXPECTED_STRIKES: int = 3
const STEP_NAMES: Array[String] = ["打擊", "結束"]
const SWING_RESULTS: Dictionary[String, TimingJudge.SwingResult] = {
	"沒": TimingJudge.SwingResult.NO_SWING,
	"早": TimingJudge.SwingResult.TOO_EARLY,
	"晚": TimingJudge.SwingResult.TOO_LATE,
	"界": TimingJudge.SwingResult.FOUL,
	"一": TimingJudge.SwingResult.SINGLE,
	"二": TimingJudge.SwingResult.DOUBLE,
	"全": TimingJudge.SwingResult.HOME_RUN,
}
const UNKNOWN_RESULT: int = 99
const NEW_ROUND: String = "打擊 好0 壘000 分0 球0 安0 全0 連0"
# [劇本, 預期的帳, 預期每一球得分, 說明]
const SCENARIOS: Array[Array] = [
	["", NEW_ROUND, "", "新的一輪"],
	["一", "打擊 好0 壘100 分0 球1 安1 全0 連0", "0", "一壘安打上一壘"],
	["二", "打擊 好0 壘010 分0 球1 安1 全0 連0", "0", "二壘安打上二壘"],
	["全", "打擊 好0 壘000 分1 球1 安1 全1 連1", "1", "空壘全壘打 1 分，也算一支安打"],
	["一 一", "打擊 好0 壘110 分0 球2 安2 全0 連0", "00", "一壘的人往前一個壘"],
	["一 二", "打擊 好0 壘011 分0 球2 安2 全0 連0", "00", "一壘的人往前兩個壘"],
	["二 一", "打擊 好0 壘101 分0 球2 安2 全0 連0", "00", "二壘的人上三壘"],
	["二 二", "打擊 好0 壘010 分1 球2 安2 全0 連0", "01", "二壘的人回本壘"],
	["一 全", "打擊 好0 壘000 分2 球2 安2 全1 連1", "02", "兩分全壘打"],
	["一 一 一", "打擊 好0 壘111 分0 球3 安3 全0 連0", "000", "三支一壘安打打成滿壘"],
	["一 一 一 一", "打擊 好0 壘111 分1 球4 安4 全0 連0", "0001", "滿壘一壘安打擠回 1 分"],
	["一 一 一 二", "打擊 好0 壘011 分2 球4 安4 全0 連0", "0002", "滿壘二壘安打回來 2 分"],
	["一 一 一 全", "打擊 好0 壘000 分4 球4 安4 全1 連1", "0004", "滿壘全壘打 4 分"],
	["一 二 一", "打擊 好0 壘101 分1 球3 安3 全0 連0", "001", "二三壘有人，一壘安打"],
	["一 二 二", "打擊 好0 壘010 分2 球3 安3 全0 連0", "002", "二三壘有人，二壘安打"],
	["全 全 一 一 一 全", "打擊 好0 壘000 分8 球6 安6 全3 連1", "130004", "分數一路累計，滿壘全壘打是新的第 1 支"],
	["全 全", "打擊 好0 壘000 分4 球2 安2 全2 連2", "13", "連續第 2 支全壘打直接算 3 分"],
	["全 全 全 全", "打擊 好0 壘000 分13 球4 安4 全4 連4", "1345", "連發每多一支多 1 分"],
	["一 一 一 全 全 全", "打擊 好0 壘000 分11 球6 安6 全3 連3", "000434", "滿壘全壘打 4 分後接著連發 3 分、4 分"],
	["全 一 全", "打擊 好0 壘000 分3 球3 安3 全2 連1", "102", "中間打一壘安打，連發斷掉"],
	["全 二 全", "打擊 好0 壘000 分3 球3 安3 全2 連1", "102", "中間打二壘安打，連發斷掉"],
	["全 沒 全", "打擊 好1 壘000 分2 球3 安2 全2 連1", "101", "中間沒揮，連發斷掉"],
	["全 早 全", "打擊 好1 壘000 分2 球3 安2 全2 連1", "101", "中間太早，連發斷掉"],
	["全 晚 全", "打擊 好1 壘000 分2 球3 安2 全2 連1", "101", "中間太晚，連發斷掉"],
	["全 界 界 全 界 全", "打擊 好0 壘000 分8 球3 安3 全3 連3", "100304", "界外球當沒發生，連發不斷"],
	["全 全 沒 全 全", "打擊 好1 壘000 分8 球5 安4 全4 連2", "13013", "斷掉後重新連，又從 3 分算起"],
	["全 全 空 怪 全", "打擊 好0 壘000 分8 球3 安3 全3 連3", "13004", "不合法的輸入不算，也不會斷連發"],
	["沒", "打擊 好1 壘000 分0 球1 安0 全0 連0", "0", "沒揮是一個好球"],
	["早", "打擊 好1 壘000 分0 球1 安0 全0 連0", "0", "太早是一個好球"],
	["晚", "打擊 好1 壘000 分0 球1 安0 全0 連0", "0", "太晚是一個好球"],
	["沒 早 晚", "結束 好3 壘000 分0 球3 安0 全0 連0", "000", "混著三個好球三振，這一輪結束，好球燈留三個"],
	["一 二 沒 沒 沒", "結束 好3 壘011 分0 球5 安2 全0 連0", "00000", "三振後壘包和分數留著給畫面"],
	["早 晚 一", "打擊 好2 壘100 分0 球3 安1 全0 連0", "000", "打出安打，好球數照留"],
	["早 一 晚 全 沒", "結束 好3 壘000 分2 球5 安2 全1 連0", "00020", "中間打了安打，整輪漏三球一樣結束"],
	["界", "打擊 好0 壘000 分0 球0 安0 全0 連0", "0", "界外球當沒發生，好球、分數、球數都不動"],
	["早 晚 界 界 界", "打擊 好2 壘000 分0 球2 安0 全0 連0", "00000", "兩好球後界外球不會三振"],
	["一 界", "打擊 好0 壘100 分0 球1 安1 全0 連0", "00", "界外球壘上的人不動"],
	["早 界 晚 界 沒", "結束 好3 壘000 分0 球3 安0 全0 連0", "00000", "界外球不會把好球數清掉"],
	["沒 沒 沒 全 沒 界", "結束 好3 壘000 分0 球3 安0 全0 連0", "000000", "結束後再記什麼都不動"],
	["一 空 怪", "打擊 好0 壘100 分0 球1 安1 全0 連0", "000", "不合法的輸入都不算"],
]

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	_check(GameFlow.STRIKES_PER_STRIKEOUT == EXPECTED_STRIKES, "三個好球三振")
	for row in SCENARIOS:
		_check_scenario(row[0], row[1], row[2], row[3])
	_test_start_new_game()
	_test_goal_counts()
	print("GameFlow 測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_failure_count += 1
	print("沒過：" + description)


# 每個情境重放一次，兩次的帳要一模一樣。
func _check_scenario(play_text: String, state: String, runs: String, description: String) -> void:
	var flow := GameFlow.new()
	var actual_runs := _run(flow, play_text)
	var label := "%s（%s）" % [description, play_text]
	_check(_snapshot(flow) == state, "%s：帳應該是「%s」，實際「%s」" % [label, state, _snapshot(flow)])
	_check(actual_runs == runs, "%s：得分應該是「%s」，實際「%s」" % [label, runs, actual_runs])
	var replay_flow := GameFlow.new()
	var is_same := _run(replay_flow, play_text) == actual_runs
	_check(is_same and _snapshot(replay_flow) == _snapshot(flow), "%s：重放結果一模一樣" % label)


func _run(flow: GameFlow, play_text: String) -> String:
	var runs := ""
	for token in play_text.split(" ", false):
		runs += str(flow.record_swing(_make_swing(token)))
		# 這張表只對跑壘和計分的帳，達標就直接換下一位。過關和選卡另外測。
		if flow.round_step == GameFlow.RoundStep.PITCHER_BEATEN:
			flow.start_next_pitcher()
	return runs


func _make_swing(token: String) -> TimingJudge.SwingOutcome:
	if token == "空":
		return null
	var outcome := TimingJudge.SwingOutcome.new()
	outcome.result = SWING_RESULTS.get(token, UNKNOWN_RESULT) as TimingJudge.SwingResult
	return outcome


func _snapshot(flow: GameFlow) -> String:
	var bases := ""
	for is_occupied in flow.is_base_occupied:
		bases += "1" if is_occupied else "0"
	return (
		"%s 好%d 壘%s 分%d 球%d 安%d 全%d 連%d"
		% [
			STEP_NAMES[flow.round_step],
			flow.strike_count,
			bases,
			flow.score,
			flow.pitch_count,
			flow.hit_count,
			flow.home_run_count,
			flow.home_run_streak
		]
	)


func _test_start_new_game() -> void:
	var first := GameFlow.start_new_game()
	_check(first != null and GameFlow.current_game == first, "開一輪新的，放進 current_game")
	_run(first, "一 一 沒 沒 沒")
	var second := GameFlow.start_new_game()
	_check(second != first and GameFlow.current_game == second, "再來一次拿到的是另一本帳")
	_check(_snapshot(second) == NEW_ROUND, "新的一輪分數、好球數、壘包、球數全部從頭")


# 給成就看的那幾個數字，和天上的東西的獎勵分。
func _test_goal_counts() -> void:
	var flow := GameFlow.new()
	for swing_name: String in ["一", "一", "一", "全", "全", "界", "全", "沒", "全", "二"]:
		var outcome := TimingJudge.SwingOutcome.new()
		outcome.result = SWING_RESULTS[swing_name]
		flow.record_swing(outcome, swing_name == "全" or swing_name == "沒" or swing_name == "界")
		if flow.round_step == GameFlow.RoundStep.PITCHER_BEATEN:
			flow.start_next_pitcher()
	_check(flow.best_home_run_streak == 3, "最多連續 3 支全壘打，斷掉後還記得")
	_check(flow.grand_slam_count == 1, "滿壘全壘打 1 支")
	_check(flow.best_hit_streak == 6 and flow.hit_streak == 2, "最多連續 6 支安打，界外球不斷、漏球才斷")
	_check(flow.special_hit_count == 4, "特殊球打成安打才算，界外球和漏球不算")
	var old_score := flow.score
	var old_pitch_count := flow.pitch_count
	flow.record_sky_hit(5)
	_check(flow.score == old_score + 5 and flow.sky_hit_count == 1, "打中天上的東西加 5 分、記 1 次")
	_check(flow.pitch_count == old_pitch_count and flow.hit_count == 8, "獎勵分不算一球，也不算安打")
	print("（接下來 2 行 ERROR 是故意餵壞的獎勵分和結束後再記，屬於預期）")
	flow.record_sky_hit(0)
	flow.strike_count = EXPECTED_STRIKES
	flow.record_sky_hit(5)
	_check(flow.score == old_score + 5 and flow.sky_hit_count == 1, "0 分和結束後的獎勵分都不算")
