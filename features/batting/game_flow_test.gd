extends SceneTree
## GameFlow 的測試：跑壘、得分、過關、領錢、商店、王牌。不開視窗就能跑。每張卡的效果在 card_deck_test.gd。
##
## 執行：Godot --headless --path . --script res://features/batting/game_flow_test.gd
## 有任何一條沒過，結束碼是 1。
## 測不合法輸入時 GameFlow 會照設計印出 ERROR，那幾行是預期的。
##
## 情境寫成一行一個的小劇本，用空白隔開，照順序做：
##   一 二 全　＝一壘安打、二壘安打、全壘打　　界＝界外球　　沒 早 晚＝這一球沒揮、太早、太晚
##   空＝沒給判定結果　　怪＝不認得的判定結果　　前面加「特」是特殊球
## 「帳」的寫法：步驟 壘包（一二三壘）分數 投了幾球 安打數 全壘打數 連續幾支全壘打 連續幾支安打 漏了幾球
## 「得分」是劇本裡每一球的回傳值，用空白隔開。

# 下面是多米定的規則，測試自己寫一份，不借用被測模組的常數來對答案。
const TARGETS: Array[int] = [60, 160, 320, 650, 1050, 1700, 2400, 3200, 3800, 5200, 7500, 12500]
const START_MONEY: int = 6
const STEP_NAMES: Array[String] = ["打擊", "結束", "過關", "通關"]
const BOSS_NAMES: Array[String] = ["無", "鐵壁", "快手", "魔術師", "封印師", "冠軍"]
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
# 第 11 位不是王牌、目標分很高，算分數的劇本放在他身上才不會中途過關。
const FAR_PITCHER_ORDER: int = 10
const NEW_ROUND: String = "打擊 壘000 分0 球0 安0 全0 連全0 連安0 漏0"
# 漏十球，結束後再記兩球。
const TEN_MISSES: String = "沒 早 晚 沒 早 晚 沒 早 晚 沒 界 全"
# [劇本, 預期的帳, 預期每一球得分, 說明]
const SCENARIOS: Array[Array] = [
	["", NEW_ROUND, "", "新的一輪"],
	["一", "打擊 壘100 分10 球1 安1 全0 連全0 連安1 漏0", "10", "一壘安打上一壘"],
	["二", "打擊 壘010 分20 球1 安1 全0 連全0 連安1 漏0", "20", "二壘安打上二壘"],
	["全", "打擊 壘000 分55 球1 安1 全1 連全1 連安1 漏0", "55", "全壘打 40 加自己回來 15"],
	["一 一", "打擊 壘110 分25 球2 安2 全0 連全0 連安2 漏0", "10 15", "第 2 支安打倍率 1.5"],
	["二 二", "打擊 壘010 分73 球2 安2 全0 連全0 連安2 漏0", "20 53", "二壘的人回來，52.5 進位"],
	["一 一 一 一", "打擊 壘111 分108 球4 安4 全0 連全0 連安4 漏0", "10 15 20 63", "滿壘擠回一人"],
	["一 一 一 二", "打擊 壘011 分170 球4 安4 全0 連全0 連安4 漏0", "10 15 20 125", "滿壘回來兩人"],
	["一 一 一 全", "打擊 壘000 分295 球4 安4 全1 連全1 連安4 漏0", "10 15 20 250", "滿壘全壘打"],
	["一 二 二", "打擊 壘010 分140 球3 安3 全0 連全0 連安3 漏0", "10 30 100", "二三壘有人打二安"],
	["全 全", "打擊 壘000 分138 球2 安2 全2 連全2 連安2 漏0", "55 83", "連續兩支全壘打"],
	["全 一 全", "打擊 壘000 分210 球3 安3 全2 連全1 連安3 漏0", "55 15 140", "連全斷掉，連安不斷"],
	["一 沒", "打擊 壘100 分10 球2 安1 全0 連全0 連安0 漏1", "10 0", "沒揮：連安歸零，壘包照留"],
	["全 早", "打擊 壘000 分55 球2 安1 全1 連全0 連安0 漏1", "55 0", "太早：連全、連安都歸零"],
	["一 晚 一", "打擊 壘110 分20 球3 安2 全0 連全0 連安1 漏0", "10 0 10", "太晚：倍率從 1 重來"],
	["沒 早 晚", "打擊 壘000 分0 球3 安0 全0 連全0 連安0 漏3", "0 0 0", "漏三球沒有三振"],
	["界", NEW_ROUND, "0", "界外球當沒發生"],
	["全 界 界 全", "打擊 壘000 分138 球2 安2 全2 連全2 連安2 漏0", "55 0 0 83", "界外球不斷連續"],
	["晚 界 晚", "打擊 壘000 分0 球2 安0 全0 連全0 連安0 漏2", "0 0 0", "界外球不會把漏球清掉"],
	["一 空 怪 一", "打擊 壘110 分25 球2 安2 全0 連全0 連安2 漏0", "10 0 0 15", "不合法的不算，也不斷"],
	[TEN_MISSES, "結束 壘000 分0 球10 安0 全0 連全0 連安0 漏10", "0 0 0 0 0 0 0 0 0 0 0 0", "投完 10 球結束"],
]
# [第幾位（0 是第一位）, 王牌, 還差幾分, 已經投幾球, 劇本, 步驟, 領多少錢, 說明]
const STEP_CASES: Array[Array] = [
	[0, "無", 10, 0, "一", "過關", 4, "剛好 60 分過關，剩 9 球最多只算 2 元"],
	[0, "無", 11, 0, "一", "打擊", 0, "差 1 分還沒過"],
	[0, "無", 10, 6, "一", "過關", 4, "剩 3 球也只多 2 元"],
	[0, "無", 10, 9, "一", "過關", 2, "最後一球剛好過關"],
	[0, "無", 11, 9, "一", "結束", 0, "最後一球還差 1 分"],
	[0, "無", 1, 9, "界", "打擊", 0, "最後一球打界外，還有一球"],
	[2, "魔術師", 10, 0, "一", "過關", 6, "打贏王牌多 2 元"],
	[2, "鐵壁", 10, 9, "一", "結束", 0, "鐵壁：一壘安打 0 分，過不了"],
	[2, "鐵壁", 20, 9, "二", "過關", 4, "鐵壁：二壘安打照算"],
	[2, "快手", 10, 5, "一", "過關", 5, "快手：只剩 1 球，多 1 元"],
	[2, "快手", 10, 6, "晚", "結束", 0, "快手：第 7 球就是最後一球"],
	[2, "快手", 10, 6, "一", "過關", 4, "快手：第 7 球剛好過關"],
	[11, "冠軍", 20, 0, "二", "通關", 0, "打贏第 12 位通關，錢等打無盡才領"],
	[11, "冠軍", 20, 9, "二", "通關", 0, "最後一球剛好通關"],
	[11, "冠軍", 21, 9, "二", "結束", 0, "第 12 位差 1 分沒過"],
]

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	print("（接下來的 ERROR 都是故意餵壞的輸入，屬於預期）")
	for row in SCENARIOS:
		_check_scenario(row[0], row[1], row[2], row[3])
	for row in STEP_CASES:
		_check_step_case(row)
	_test_next_pitcher()
	_test_shop_trades()
	_test_boss_order()
	_test_boss_pitches()
	_test_iron_wall()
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
func _check_scenario(play_text: String, state: String, scores: String, description: String) -> void:
	var flow := _make_flow(FAR_PITCHER_ORDER)
	var actual_scores := _run(flow, play_text)
	var label := "%s（%s）" % [description, play_text]
	_check(_snapshot(flow) == state, "%s：帳應該是「%s」，實際「%s」" % [label, state, _snapshot(flow)])
	_check(actual_scores == scores, "%s：得分應該是「%s」，實際「%s」" % [label, scores, actual_scores])
	var replay_flow := _make_flow(FAR_PITCHER_ORDER)
	var is_same := _run(replay_flow, play_text) == actual_scores
	_check(is_same and _snapshot(replay_flow) == _snapshot(flow), "%s：重放結果一模一樣" % label)


func _check_step_case(row: Array) -> void:
	var flow := _make_flow(row[0], row[1])
	flow.money = 0
	flow.pitcher_score = TARGETS[row[0]] - row[2]
	flow.pitcher_pitch_count = row[3]
	_run(flow, row[4])
	var step_name := STEP_NAMES[flow.round_step]
	_check(step_name == row[5], "%s：應該是%s，實際%s" % [row[7], row[5], step_name])
	var money_pair := [flow.money, flow.last_earned_money]
	_check(money_pair == [row[6], row[6]], "%s：應該領 %d 元" % [row[7], row[6]])
	_check(flow.is_finished() == (row[5] in ["結束", "通關"]), "%s：is_finished" % row[7])
	var next_order: int = row[0] + 1 if row[5] == "過關" else row[0]
	_check(flow.get_next_pitcher_order() == next_order, "%s：商店招呼第幾位" % row[7])


# 王牌是誰看亂數，所以試到抽中指定的那一位為止。
func _make_flow(pitcher_order: int, boss_name: String = "無") -> GameFlow:
	var flow := GameFlow.new()
	flow.pitcher_order = pitcher_order
	for boss_roll in 6:
		flow.boss_roll = boss_roll
		if BOSS_NAMES[flow.get_boss()] == boss_name:
			return flow
	_check(false, "第 %d 位抽不到「%s」" % [pitcher_order + 1, boss_name])
	return flow


func _run(flow: GameFlow, play_text: String) -> String:
	var scores: Array[String] = []
	for token in play_text.split(" ", false):
		scores.append(str(flow.record_swing(_make_swing(token.right(1)), token.begins_with("特"))))
	return " ".join(scores)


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
	var step_text := "%s 壘%s 分%d" % [STEP_NAMES[flow.round_step], bases, flow.score]
	var hit_text := "球%d 安%d 全%d" % [flow.pitch_count, flow.hit_count, flow.home_run_count]
	var streaks := [flow.home_run_streak, flow.hit_streak, flow.miss_count]
	return "%s %s 連全%d 連安%d 漏%d" % ([step_text, hit_text] + streaks)


# 換投手：這位投手的帳歸零，整輪的帳、壘包、連續安打、錢、卡片都帶走。
func _test_next_pitcher() -> void:
	var flow := GameFlow.new()
	flow.start_next_pitcher()
	_check(flow.pitcher_order == 0, "還沒過關不能換投手")
	flow.money = 6
	flow.buy_card(CardDeck.Card.RALLY)
	_check(_run(flow, "特二 特一") == "40 35", "連線讓兩支安打拿 75 分過關")
	flow.start_next_pitcher()
	_check(flow.pitcher_score + flow.pitcher_special_hit_count == 0, "對這位投手的帳歸零")
	_check(flow.pitcher_order == 1 and flow.get_pitches_left() == 10, "下一位從頭投 10 球")
	_check(_snapshot(flow) == "打擊 壘101 分75 球2 安2 全0 連全0 連安2 漏0", "整輪的帳帶走")
	_check(flow.special_hit_count == 2 and flow.money == 4, "特殊球總數和錢帶走")
	_check(_run(flow, "一") == "125", "壘包、連續安打、卡片帶走：(10 + 15) × (2 + 3)")
	flow = _make_flow(11, "冠軍")
	flow.pitcher_score = TARGETS[11] - 1
	_run(flow, "二")
	flow.start_next_pitcher()
	_check(flow.pitcher_order == 11 and flow.is_finished(), "通關後沒選繼續打，就沒有下一位")


# 每一種買不了、賣不了的原因各測一次，錢和卡都不能動。
func _test_shop_trades() -> void:
	var flow := GameFlow.new()
	flow.money = 6
	_check_trade(flow, "買", CardDeck.Card.COLLECTOR, 6, 0, "差 1 元買不了")
	_check_trade(flow, "買", CardDeck.Card.RALLY, 0, 1, "錢剛好夠就買得了")
	flow.money = 100
	_check_trade(flow, "買", CardDeck.Card.RALLY, 100, 1, "同一張不能買兩次")
	_check_trade(flow, "賣", CardDeck.Card.STREAK, 100, 1, "手上沒有的不能賣")
	_check_trade(flow, "買", CardDeck.Card.LEADOFF, 96, 2, "4 元的卡")
	_check_trade(flow, "買", CardDeck.Card.COLLECTOR, 89, 3, "7 元的卡")
	_check_trade(flow, "買", CardDeck.Card.COACH, 84, 4, "5 元的卡")
	_check_trade(flow, "買", CardDeck.Card.HOME_RUN_KING, 76, 5, "8 元的卡，第 5 格")
	_check_trade(flow, "買", CardDeck.Card.STREAK, 76, 5, "滿 5 格不能再買")
	_check_trade(flow, "賣", CardDeck.Card.COLLECTOR, 79, 4, "7 元的卡賣 3 元")
	_check_trade(flow, "買", CardDeck.Card.STREAK, 71, 5, "賣掉一張就空出一格")
	flow = GameFlow.new()
	flow.money = 50
	flow.buy_card(CardDeck.Card.LEADOFF)
	_run(flow, "晚")
	_check_trade(flow, "買", CardDeck.Card.COACH, 46, 1, "開打之後不能買")
	_check_trade(flow, "賣", CardDeck.Card.LEADOFF, 46, 1, "開打之後不能賣")
	_run(flow, "全")
	_check_trade(flow, "買", CardDeck.Card.COACH, 47, 2, "過關領 4 元加利息 2 元，花 5 元")
	flow.start_next_pitcher()
	_check(not flow.is_shop_open(), "下一位上場商店就關門")
	_run(flow, TEN_MISSES)
	_check(flow.is_finished() and not flow.is_shop_open(), "這一輪結束後商店不開")


func _check_trade(
	flow: GameFlow, action: String, card: CardDeck.Card, money: int, card_count: int, label: String
) -> void:
	if action == "買":
		var is_buyable := flow.can_buy(card)
		var old_money := flow.money
		flow.buy_card(card)
		_check(is_buyable == (flow.money < old_money), "%s：can_buy 跟實際買不買得到一致" % label)
	else:
		flow.sell_card(card)
	_check(flow.money == money, "%s：應該剩 %d 元，實際 %d 元" % [label, money, flow.money])
	_check(flow.card_deck.held_cards.size() == card_count, "%s：手上應該 %d 張" % [label, card_count])


func _test_boss_order() -> void:
	for boss_roll in 12:
		var bosses: Array[BossRules.Boss] = []
		for pitcher_order in TARGETS.size():
			var flow := GameFlow.start_new_game(boss_roll)
			flow.pitcher_order = pitcher_order
			var is_third := pitcher_order in [2, 5, 8, 11]
			_check((flow.get_boss() != BossRules.Boss.NONE) == is_third, "每三位才有一個王牌")
			if is_third:
				bosses.append(flow.get_boss())
		var is_unique := bosses.all(func(boss: int) -> bool: return bosses.count(boss) == 1)
		_check(is_unique and bosses[3] == BossRules.Boss.CHAMPION, "前三局王牌不重複，第四局是冠軍")


func _test_boss_pitches() -> void:
	for boss: BossRules.Boss in BossRules.Boss.values():
		var pitch_types: Array[PitchPath.PitchType] = []
		for pitch_roll in 40:
			pitch_types.append(BossRules.calc_pitch_type(boss, pitch_roll, 5, pitch_roll == 0))
		var is_all_special := pitch_types.all(PitchPath.is_special_pitch)
		var is_magician := boss == BossRules.Boss.MAGICIAN
		_check(is_all_special == is_magician, "只有魔術師全投特殊球（%s）" % BOSS_NAMES[boss])
		var has_all_kinds := range(4, 9).all(pitch_types.has)
		_check(has_all_kinds, "五種特殊球都會投（%s）" % BOSS_NAMES[boss])


# 0 分的一壘安打還是安打：人上壘、連續安打照算，下一支才有倍率。
func _test_iron_wall() -> void:
	var flow := _make_flow(2, "鐵壁")
	_check(_run(flow, "一 一") == "0 0", "鐵壁：一壘安打都 0 分")
	_check(_snapshot(flow) == "打擊 壘110 分0 球2 安2 全0 連全0 連安2 漏0", "鐵壁：壘包和連安照動")
	_check(_run(flow, "二") == "70", "鐵壁：下一支二壘安打 (20 + 15) × 2")


func _test_start_new_game() -> void:
	var first := GameFlow.start_new_game(1)
	_check(first != null and GameFlow.current_game == first, "開一輪新的，放進 current_game")
	first.buy_card(CardDeck.Card.LEADOFF)
	_run(first, "特一 全 晚")
	var second := GameFlow.start_new_game(2)
	_check(second != first and GameFlow.current_game == second, "再來一次拿到的是另一本帳")
	_check(_snapshot(second) == NEW_ROUND, "新的一輪分數、壘包、球數全部從頭")
	_check(second.money == START_MONEY and second.card_deck.held_cards.is_empty(), "錢 6 元、沒有卡")
	_check(second.boss_roll == 2 and second.pitcher_order == 0, "從第一位開始，王牌照傳進來的抽")


# 給成就看的那幾個數字、畫面要寫的分數和倍率，還有打中天上的東西撿到錢。
func _test_goal_counts() -> void:
	var flow := _make_flow(FAR_PITCHER_ORDER)
	_run(flow, "一 一")
	_check(flow.last_points == 10 and is_equal_approx(flow.last_multiplier, 1.5), "寫 10 × 1.5")
	_run(flow, "一 特全")
	_run(flow, "特全 特界 特全")
	_check(flow.get_combo_count() == 3, "三支全壘打是 3 連轟")
	_run(flow, "特晚")
	_check(flow.last_points == 0 and is_zero_approx(flow.last_multiplier), "漏球寫 0")
	_run(flow, "特全 二")
	_check(flow.best_home_run_streak == 3 and flow.home_run_streak == 0, "最多連 3 支全壘打，斷掉還記得")
	_check(flow.best_hit_streak == 6 and flow.hit_streak == 2, "最多連 6 支安打")
	_check(flow.grand_slam_count == 1 and flow.run_count == 7, "滿壘全壘打 1 支，一共回來 7 人")
	_check(flow.special_hit_count == 4, "特殊球打成安打才算，界外球和漏球不算")
	var old_snapshot := _snapshot(flow)
	for bonus_money: int in [5, 0, -3]:
		flow.record_sky_hit(bonus_money)
	_check(flow.money == START_MONEY + 5 and flow.sky_hit_count == 1, "撿到 5 元，0 元和負的不算")
	_check(_snapshot(flow) == old_snapshot, "撿到錢不動分數、壘包、球數")
