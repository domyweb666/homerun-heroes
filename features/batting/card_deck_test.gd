extends SceneTree
## 小丑牌式規則的測試：分數 × 倍率、28 張卡、五種王牌、錢、過關、通關和無盡。不開視窗就能跑。
##
## 執行：Godot --headless --path . --script res://features/batting/card_deck_test.gd
## 有任何一條沒過，結束碼是 1。
##
## 情境寫成一行一個：手上的卡、照順序打的每一球、最後一球該得幾分。
##   一 二 全　＝安打　　界＝界外球　　漏＝漏一球　　前面加「特」是特殊球

const SWING_RESULTS: Dictionary[String, TimingJudge.SwingResult] = {
	"一": TimingJudge.SwingResult.SINGLE,
	"二": TimingJudge.SwingResult.DOUBLE,
	"全": TimingJudge.SwingResult.HOME_RUN,
	"界": TimingJudge.SwingResult.FOUL,
	"漏": TimingJudge.SwingResult.TOO_LATE,
}
# [手上的卡, 劇本, 最後一球得分, 說明]
const SCORE_CASES: Array[Array] = [
	["", "一", 10, "一壘安打 10 分"],
	["", "二", 20, "二壘安打 20 分"],
	["", "全", 55, "全壘打 40 分，打者自己回來 15 分"],
	["", "漏", 0, "漏球沒有分"],
	["", "一 界 一", 15, "第 2 支安打倍率 1.5，界外球不斷"],
	["", "一 漏 一", 10, "漏球後倍率回到 1"],
	["", "一 一 一 全", 250, "滿壘全壘打 100 分 × 2.5"],
	["", "一 一 一 一 一", 75, "第 5 支倍率 3，擠回一人 (10 + 15) × 3"],
	["", "一 一 一 一 一 一 一", 75, "第 5 支之後倍率不再往上加"],
	["開路棒", "一", 30, "開路棒：倍率 +2"],
	["短打", "一", 70, "短打：安打倍率 +6"],
	["短打", "全", 55, "短打：全壘打沒有加"],
	["重砲手", "全", 275, "重砲手：全壘打倍率 +4"],
	["重砲手", "一", 10, "重砲手：安打沒有加"],
	["連線", "一 一", 35, "連線：第 2 支 1.5 + 2"],
	["連線", "一 一 一 一", 163, "連線：第 4 支 25 × (2.5 + 4)，162.5 進位"],
	["連線", "一 一 一 一 一 一", 175, "連線：最多 +4，25 × (3 + 4)"],
	["剋星", "特一", 50, "剋星：特殊球倍率 +4"],
	["剋星", "一", 10, "剋星：普通球沒有加"],
	["教練", "二 二", 83, "教練：跑回一人多 20 分，(20 + 15 + 20) × 1.5"],
	["耐心", "漏 漏 一", 90, "耐心：漏兩球存 80 分"],
	["耐心", "漏 漏 漏 漏 一", 130, "耐心：最多存 120 分"],
	["耐心", "漏 一 一", 15, "耐心：領走就沒了"],
	["收藏", "特一 一", 25, "收藏：打中一次之後每支都 +1"],
	["收藏", "特一 特一", 35, "收藏：第 2 次 +2"],
	["絕地", "一", 10, "絕地：前面的球沒有加"],
	["絕地", "漏 漏 漏 漏 漏 漏 漏 一", 20, "絕地：第 8 球開始 ×2"],
	["絕地", "漏 漏 漏 漏 漏 漏 一", 10, "絕地：第 7 球還沒有"],
	["轟王", "全", 110, "轟王：全壘打 ×2"],
	["得點圈", "一 一 一", 70, "得點圈：壘上兩人 ×3.5"],
	["連轟", "全", 55, "連轟：第一支沒有加"],
	["連轟", "全 全", 165, "連轟：第 2 支 ×2"],
	["轟王 重砲手", "全", 550, "先加再乘，(1 + 4) × 2"],
	["基本功", "一", 30, "基本功：每次打中多 20 分"],
	["基本功", "全", 75, "基本功：全壘打也算"],
	["長打", "二", 70, "長打：二壘安打多 50 分"],
	["長打", "全", 55, "長打：全壘打沒有加"],
	["人海", "一 一 一", 120, "人海：壘上兩人多 50 分，60 × 2"],
	["見面禮", "一", 130, "見面禮：第一球打中多 120 分"],
	["見面禮", "漏 一", 10, "見面禮：第一球漏掉就沒了"],
	["空城", "二", 140, "空城：壘上沒人倍率 +6"],
	["空城", "一 一", 15, "空城：壘上有人沒有加"],
	["反擊", "漏 一", 90, "反擊：漏球之後倍率 +8"],
	["反擊", "漏 一 一", 15, "反擊：只有下一支"],
	["直球派", "一", 70, "直球派：普通球倍率 +6"],
	["直球派", "特一", 10, "直球派：特殊球沒有加"],
	["搶攻", "漏 漏 一", 80, "搶攻：第 3 球還有倍率 +7"],
	["搶攻", "漏 漏 漏 一", 10, "搶攻：第 4 球沒有"],
	["團隊", "一", 20, "團隊：一張卡 +1"],
	["團隊 連轟 轟王", "一", 40, "團隊：三張卡 +3，自己也算"],
	["獨行", "一", 70, "獨行：空四格 +6"],
	["獨行 連轟 轟王", "一", 40, "獨行：空兩格 +3"],
	["老將", "一", 60, "老將：打贏十位 +5"],
	["砲台", "全", 138, "砲台：第一支全壘打自己也算 +1.5，137.5 進位"],
	["砲台", "全 漏 一", 25, "砲台：之後打安打也有加"],
	["壓軸", "漏 漏 漏 漏 漏 漏 漏 漏 漏 一", 40, "壓軸：第 10 球 ×4"],
	["壓軸", "漏 漏 漏 漏 漏 漏 漏 漏 一", 10, "壓軸：第 9 球沒有"],
	["二壘王", "二", 60, "二壘王：二壘安打 ×3"],
	["二壘王", "全", 55, "二壘王：全壘打沒有乘"],
	["手感", "一 一 一 一 一", 113, "手感：第 5 支起 ×1.5，112.5 進位"],
	["手感", "一 一 一 一", 63, "手感：第 4 支還沒有"],
	["拆招", "特一", 15, "拆招：特殊球 ×1.5"],
	["拆招", "一", 10, "拆招：普通球沒有乘"],
]
const TARGETS: Array[int] = [60, 160, 320, 650, 1050, 1700, 2400, 3200, 3800, 5200, 7500, 12500]
# 目標最高的投手，測計分時不會中途過關。第 11 位不是王牌。
const FAR_PITCHER_ORDER: int = 10

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	for card: CardDeck.Card in CardDeck.Card.values():
		var has_text := CardText.NAMES.has(card) and CardText.EFFECTS.has(card)
		_check(has_text and CardDeck.CARD_KINDS.has(card), "卡片 %d 有名字、說明、種類" % card)
		_check(CardDeck.get_sell_price(card) < CardDeck.CARD_PRICES[card], "卡片 %d 賣掉會虧" % card)
	for case in SCORE_CASES:
		var flow := _make_flow(case[0])
		var gained := _play(flow, case[1])
		_check(gained == case[2], "%s（實際 %d 分）" % [case[3], gained])
	_test_card_numbers()
	_test_bosses()
	_test_sealer()
	_test_champion()
	_test_endless()
	_test_shop()
	_test_interest()
	_test_steps()
	print("小丑牌式規則測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_failure_count += 1
	print("沒過：" + description)


func _make_flow(card_names: String) -> GameFlow:
	var flow := GameFlow.new()
	flow.pitcher_order = FAR_PITCHER_ORDER
	for card_name in card_names.split(" ", false):
		flow.card_deck.held_cards.append(CardText.NAMES.find_key(card_name) as CardDeck.Card)
	return flow


# 回傳最後一球得幾分。
func _play(flow: GameFlow, play_text: String) -> int:
	var gained := 0
	for token in play_text.split(" ", false):
		var outcome := TimingJudge.SwingOutcome.new()
		outcome.result = SWING_RESULTS[token.right(1)]
		gained = flow.record_swing(outcome, token.begins_with("特"))
	return gained


func _test_bosses() -> void:
	for boss_roll in 8:
		var bosses: Array[BossRules.Boss] = []
		for pitcher_order: int in [2, 5, 8, 11]:
			bosses.append(BossRules.calc_inning_boss(pitcher_order, boss_roll))
			_check(
				BossRules.NAMES.has(bosses[-1]),
				"第 %d 種抽法，第 %d 位有王牌" % [boss_roll, pitcher_order + 1]
			)
		_check(bosses[3] == BossRules.Boss.CHAMPION, "第四局固定是冠軍")
		_check(BossRules.calc_inning_boss(0, boss_roll) == bosses[0], "這一局第一位就問得到王牌是誰")
	for boss_roll in 4:
		var flow := GameFlow.start_new_game(boss_roll)
		flow.pitcher_order = 8
		var is_quick := flow.get_boss() == BossRules.Boss.QUICK
		_check(flow.get_pitches_left() == (7 if is_quick else 10), "快手只投 7 球，別人 10 球")
		if flow.get_boss() == BossRules.Boss.IRON_WALL:
			_check(_play(flow, "一") == 0, "鐵壁：一壘安打 0 分")
			_check(_play(flow, "二") == 30, "鐵壁：二壘安打照算，連續安打也照算")
	for pitch_roll in 10:
		var pitch_type := BossRules.calc_pitch_type(BossRules.Boss.MAGICIAN, pitch_roll, 2, false)
		_check(PitchPath.is_special_pitch(pitch_type), "魔術師每一球都是特殊球")


# 卡面寫的數字要跟真的算的一樣。
func _test_card_numbers() -> void:
	for card: CardDeck.Card in CardDeck.Card.values():
		var amount := CardDeck.CARD_AMOUNTS[card]
		var printed := CardFace.get_number_text(card).substr(1).to_float()
		if card == CardDeck.Card.RALLY:
			printed = amount
		_check(is_equal_approx(printed, amount), "「%s」寫的數字是 %s" % [CardText.NAMES[card], amount])


# 封印師從左到右，每 3 球換一張。被封的那張還佔格子。
func _test_sealer() -> void:
	var flow := _make_boss_flow(BossRules.Boss.SEALER, "開路棒 基本功")
	_check(flow.get_sealed_slot() == 0, "一上場就封第一張")
	_check(_play(flow, "二") == 40, "開路棒被封：(20 + 20) × 1")
	_check(_play(flow, "漏 漏 二") == 105, "第 4 球換封基本功：(20 + 15) × 3")
	_check(_play(flow, "漏 漏") == 0 and flow.get_sealed_slot() == 0, "第 7 球輪回第一張")
	_check(_make_boss_flow(BossRules.Boss.SEALER, "").get_sealed_slot() < 0, "沒有卡就沒得封")
	flow = _make_boss_flow(BossRules.Boss.SEALER, "開路棒 團隊")
	_check(_play(flow, "二") == 60, "開路棒被封，團隊還是數兩張：20 × (1 + 2)")
	_check(_make_boss_flow(BossRules.Boss.QUICK, "開路棒").get_sealed_slot() < 0, "別的王牌不封卡")


# 冠軍每 3 球換一種：鐵壁、魔術師、封印師，第 10 球又回到鐵壁。
func _test_champion() -> void:
	var flow := GameFlow.new()
	flow.pitcher_order = 11
	flow.card_deck.held_cards.append(CardDeck.Card.LEADOFF)
	_check(flow.get_pitches_left() == 10, "冠軍投 10 球")
	for thrown_count in 10:
		var rules := [BossRules.Boss.IRON_WALL, BossRules.Boss.MAGICIAN, BossRules.Boss.SEALER]
		var rule: BossRules.Boss = rules[(thrown_count / 3) % 3]
		_check(flow.get_rule() == rule, "冠軍第 %d 球的規則" % (thrown_count + 1))
		var gained := _play(flow, "一")
		_check(
			(gained == 0) == (rule == BossRules.Boss.IRON_WALL), "第 %d 球的分數" % (thrown_count + 1)
		)


func _test_endless() -> void:
	var flow := GameFlow.new()
	print("（接下來 1 行 ERROR 是還沒通關就想打無盡，屬於預期）")
	flow.start_endless()
	_check(flow.round_step == GameFlow.RoundStep.BATTING, "還沒通關不能打無盡")
	flow.pitcher_order = 11
	flow.pitcher_score = 12499
	_play(flow, "二")
	_check(flow.start_endless() == flow and flow.is_shop_open(), "通關後選繼續打，先進商店")
	_check(flow.last_earned_money == 7 and flow.money == 13, "這時才領第 12 位的錢，6 元有 1 元利息")
	var old_target := 12500
	for pitcher_order in range(12, 40):
		flow.start_next_pitcher()
		_check(flow.pitcher_order == pitcher_order, "無盡第 %d 位上場" % (pitcher_order + 1))
		_check(flow.get_target_score() > old_target, "目標分一位比一位高")
		old_target = flow.get_target_score()
		flow.pitcher_score = old_target
		_play(flow, "漏")
		_check(flow.round_step == GameFlow.RoundStep.PITCHER_BEATEN, "無盡過關照樣進商店，不會再通關")
	flow.start_next_pitcher()
	_play(flow, "漏 漏 漏 漏 漏 漏 漏 漏 漏 漏")
	_check(flow.round_step == GameFlow.RoundStep.ROUND_OVER, "無盡沒達標就結束")


func _make_boss_flow(boss: BossRules.Boss, card_names: String) -> GameFlow:
	var flow := _make_flow(card_names)
	flow.pitcher_order = 8
	while flow.get_boss() != boss:
		flow.boss_roll += 1
	return flow


# [過關前手上幾元, 利息幾元]
func _test_interest() -> void:
	for row: Array in [[0, 0], [4, 0], [5, 1], [9, 1], [10, 2], [14, 2], [15, 2], [99, 2]]:
		var flow := GameFlow.new()
		flow.money = row[0]
		_play(flow, "全 全")
		var label := "手上 %d 元過關，利息 %d 元" % row
		_check(flow.last_earned_money == 4 + row[1], label)
		_check(flow.money == row[0] + 4 + row[1], label + "，錢有進來")


func _test_shop() -> void:
	var flow := GameFlow.new()
	_check(flow.is_shop_open() and flow.money == 6, "開局有 6 元可以買卡")
	flow.buy_card(CardDeck.Card.LEADOFF)
	_check(flow.money == 2 and flow.card_deck.held_cards.size() == 1, "買卡扣錢")
	_check(not flow.can_buy(CardDeck.Card.CONTACT), "錢不夠不能買")
	print("（接下來 1 行 ERROR 是錢不夠硬買，屬於預期）")
	flow.buy_card(CardDeck.Card.CONTACT)
	flow.money = 100
	for card: CardDeck.Card in [1, 2, 3, 4]:
		flow.buy_card(card)
	_check(flow.card_deck.held_cards.size() == 5, "最多拿 5 張")
	_check(not flow.can_buy(CardDeck.Card.STREAK), "滿了不能買")
	var old_money := flow.money
	flow.sell_card(CardDeck.Card.CONTACT)
	_check(flow.money == old_money + 2, "4 元的卡賣掉拿回 2 元")
	_check(flow.can_buy(CardDeck.Card.STREAK), "賣掉一張就能再買")
	_play(flow, "漏")
	_check(not flow.can_buy(CardDeck.Card.STREAK), "開打之後不能買")
	print("（接下來 1 行 ERROR 是開打後硬賣，屬於預期）")
	flow.sell_card(CardDeck.Card.LEADOFF)
	_check(flow.card_deck.held_cards.has(CardDeck.Card.LEADOFF), "開打之後不能賣")


func _test_steps() -> void:
	var flow := GameFlow.new()
	for pitcher_order in TARGETS.size():
		flow.pitcher_order = pitcher_order
		_check(
			flow.get_target_score() == TARGETS[pitcher_order], "第 %d 位的目標分" % (pitcher_order + 1)
		)
	flow = GameFlow.new()
	_play(flow, "漏 漏 漏 漏 漏 漏 漏 漏 漏")
	_check(flow.round_step == GameFlow.RoundStep.BATTING, "漏九球還沒結束，沒有三振")
	_play(flow, "漏")
	_check(flow.round_step == GameFlow.RoundStep.ROUND_OVER, "10 球投完沒達標就結束")
	flow = GameFlow.new()
	_play(flow, "全 全")
	_check(flow.round_step == GameFlow.RoundStep.PITCHER_BEATEN, "拿滿目標分就過關")
	_check(flow.last_earned_money == 5 and flow.money == 11, "剩 8 球過關，領 2 + 2 元，利息 1 元")
	_check(flow.get_next_pitcher_order() == 1, "商店招呼的是下一位")
	flow.start_next_pitcher()
	_check(flow.pitcher_order == 1 and flow.get_pitches_left() == 10, "下一位從頭投 10 球")
	flow.pitcher_order = 2
	flow.pitcher_pitch_count = 6
	flow.pitcher_score = TARGETS[2] - 1
	flow.boss_roll = 0
	_play(flow, "全")
	_check(flow.last_earned_money == 8, "打贏王牌多 2 元，11 元有 2 元利息")
	flow = GameFlow.new()
	flow.pitcher_order = 11
	flow.pitcher_score = 12499
	_play(flow, "全")
	_check(flow.round_step == GameFlow.RoundStep.CLEARED and flow.is_finished(), "打贏第 12 位就通關")
	flow.record_sky_hit(5)
	_check(flow.money == 11 and flow.sky_hit_count == 1, "打下天上的東西撿到錢")
