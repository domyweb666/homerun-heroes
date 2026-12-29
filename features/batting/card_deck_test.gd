extends SceneTree
## 分數制規則的測試：卡片清單、五種王牌、錢、商店、過關、通關和無盡。不開視窗就能跑。
## 跑壘和沒有卡的得分在 game_flow_test.gd，每張卡的效果在 card_effect_test.gd，連動和倍率在 card_combo_test.gd。
##
## 執行：Godot --headless --path . --script res://features/batting/card_deck_test.gd
## 有任何一條沒過，結束碼是 1。
##
## 劇本照順序打：一 二 全　＝安打　　界＝界外球　　漏＝漏一球　　前面加「特」是特殊球

const SWING_RESULTS: Dictionary[String, TimingJudge.SwingResult] = {
	"一": TimingJudge.SwingResult.SINGLE,
	"二": TimingJudge.SwingResult.DOUBLE,
	"全": TimingJudge.SwingResult.HOME_RUN,
	"界": TimingJudge.SwingResult.FOUL,
	"漏": TimingJudge.SwingResult.TOO_LATE,
}
# 規格表的種類和價錢，自己寫一份，不借用被測模組的常數來對答案。
const KIND_NAMES: Array[String] = ["得分", "跑壘", "球數", "錢", "倍率"]
const CARD_LIST: Array[Array] = [
	["陽春砲", "得分", 7],
	["滿貫", "得分", 3],
	["開路", "得分", 8],
	["剋星", "得分", 9],
	["反擊", "得分", 8],
	["長打", "得分", 8],
	["快腿", "跑壘", 2],
	["三壘手", "跑壘", 2],
	["代跑", "跑壘", 8],
	["加班", "球數", 20],
	["好眼力", "球數", 8],
	["存錢筒", "錢", 6],
	["老將", "得分", 9],
	["砲台", "得分", 7],
	["得點圈", "跑壘", 8],
	["留壘", "跑壘", 4],
	["連線", "得分", 8],
	["盜壘", "跑壘", 2],
	["豪賭", "球數", 4],
	["壓軸", "得分", 7],
	["機動隊", "跑壘", 6],
	["全到齊", "球數", 18],
	["第四棒", "倍率", 22],
	["趁勝追擊", "倍率", 10],
	["背水戰", "倍率", 10],
]
const TARGETS: Array[int] = [135, 175, 280, 215, 230, 240, 255, 275, 300, 310, 325, 545]

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	_test_card_list()
	_test_first_shop()
	_test_bosses()
	_test_sealer()
	_test_champion()
	_test_endless()
	_test_interest()
	_test_shop()
	_test_steps()
	print("分數制規則測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_failure_count += 1
	print("沒過：" + description)


func _find_cards(card_names: String) -> Array[CardDeck.Card]:
	var cards: Array[CardDeck.Card] = []
	for card_name in card_names.split(" ", false):
		cards.append(CardText.NAMES.find_key(card_name) as CardDeck.Card)
	return cards


func _get_bases(flow: GameFlow) -> String:
	return "".join(flow.is_base_occupied.map(func(is_on: bool) -> String: return str(int(is_on))))


# 回傳每一球得幾分。
func _play(flow: GameFlow, play_text: String) -> Array[int]:
	var scores: Array[int] = []
	for token in play_text.split(" ", false):
		var outcome := TimingJudge.SwingOutcome.new()
		outcome.result = SWING_RESULTS[token.right(1)]
		scores.append(flow.record_swing(outcome, token.begins_with("特")))
	return scores


func _start_next(flow: GameFlow) -> void:
	flow.round_step = GameFlow.RoundStep.PITCHER_BEATEN
	flow.start_next_pitcher()


func _make_boss_flow(boss: BossRules.Boss, card_names: String) -> GameFlow:
	var flow := GameFlow.new()
	flow.card_deck.held_cards = _find_cards(card_names)
	flow.pitcher_order = 8
	while flow.get_boss() != boss:
		flow.boss_roll += 1
	flow.pitcher_order = 7
	_start_next(flow)
	return flow


# 種類、價錢照規格表；會多得分的卡，卡面要寫多幾分、每位投手最多幾次。
func _test_card_list() -> void:
	_check(CardDeck.Card.size() == CARD_LIST.size(), "一共 25 張")
	for card: CardDeck.Card in CardDeck.Card.values():
		var card_name := CardText.NAMES[card]
		var kind_name := KIND_NAMES[CardTable.CARD_KINDS[card]]
		var row := [card_name, kind_name, CardTable.CARD_PRICES[card]]
		_check(row == CARD_LIST[card], "名字、種類、價錢照表：%s" % [row])
		_check(CardDeck.get_sell_price(card) < CardTable.CARD_PRICES[card], "%s賣掉會虧" % card_name)
	for card: CardDeck.Card in CardTable.SCORE_BONUSES:
		var bonus_text := "+%d" % CardTable.SCORE_BONUSES[card]
		var card_name := CardText.NAMES[card]
		_check(CardFace.get_badge_text(card) == bonus_text, "%s寫 %s 分" % [card_name, bonus_text])
		_check(CardText.EFFECTS[card].contains(bonus_text + " 分"), "%s的效果寫對幾分" % card_name)
		_check(CardTable.PITCHER_LIMITS.has(card), "%s有次數上限" % card_name)
	for card: CardDeck.Card in CardTable.PITCHER_LIMITS:
		var limit_text := "每位投手 %d 次" % CardTable.PITCHER_LIMITS[card]
		if card == CardDeck.Card.GOOD_EYE:
			limit_text = "前 %d 次漏球" % CardTable.PITCHER_LIMITS[card]
		_check(CardText.EFFECTS[card].contains(limit_text), "%s寫了上限" % CardText.NAMES[card])


# 打贏第一位才買得到卡，買賣完，第二位開打時壘包和球數照手上的卡。
func _test_first_shop() -> void:
	var flow := _make_shop_flow()
	flow.money = 100
	flow.buy_card(CardDeck.Card.PINCH_RUNNER)
	flow.buy_card(CardDeck.Card.OVERTIME)
	flow.buy_card(CardDeck.Card.KEEP_RUNNERS)
	flow.start_next_pitcher()
	_check(_get_bases(flow) == "100" and flow.get_pitches_left() == 11, "買了算給第二位")
	flow = _make_shop_flow()
	flow.money = 100
	flow.buy_card(CardDeck.Card.PINCH_RUNNER)
	flow.buy_card(CardDeck.Card.OVERTIME)
	flow.sell_card(CardDeck.Card.PINCH_RUNNER)
	flow.sell_card(CardDeck.Card.OVERTIME)
	flow.start_next_pitcher()
	_check(_get_bases(flow) == "000" and flow.get_pitches_left() == 10, "上場前賣掉就沒有")


# 剛打贏第一位、站在商店裡的一輪。
func _make_shop_flow() -> GameFlow:
	var flow := GameFlow.new()
	flow.round_step = GameFlow.RoundStep.PITCHER_BEATEN
	return flow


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
	for pitch_type in BossRules.find_known_types(BossRules.Boss.MAGICIAN, 2):
		_check(PitchPath.is_special_pitch(pitch_type), "魔術師每一球都是特殊球")


# 封印師從左到右，每 3 球換一張。被封的那張還佔格子。
func _test_sealer() -> void:
	var flow := _make_boss_flow(BossRules.Boss.SEALER, "長打 剋星")
	_check(flow.get_sealed_slot() == 0, "一上場就封第一張")
	_check(str(_play(flow, "特二 漏 漏")) == "[35, 0, 0]", "長打被封，剋星照算")
	_check(flow.get_sealed_slot() == 1, "第 4 球換封第二張")
	_check(str(_play(flow, "特二 漏 漏")) == "[50, 0, 0]", "剋星被封，長打照算：20 分、回來 1 人、卡片 15 分")
	_check(flow.get_sealed_slot() == 0, "第 7 球輪回第一張")
	_check(_make_boss_flow(BossRules.Boss.SEALER, "").get_sealed_slot() < 0, "沒有卡就沒得封")
	_check(_make_boss_flow(BossRules.Boss.QUICK, "開路").get_sealed_slot() < 0, "別的王牌不封卡")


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
		var old_count := flow.hit_count
		_play(flow, "一")
		var is_blocked := flow.hit_count == old_count
		_check(is_blocked == (rule == BossRules.Boss.IRON_WALL), "第 %d 球算不算" % (thrown_count + 1))


func _test_endless() -> void:
	var flow := GameFlow.new()
	print("（接下來 1 行 ERROR 是還沒通關就想打無盡，屬於預期）")
	flow.start_endless()
	_check(flow.round_step == GameFlow.RoundStep.BATTING, "還沒通關不能打無盡")
	flow.pitcher_order = 11
	flow.pitcher_score = 545
	_play(flow, "全")
	_check(flow.start_endless() == flow and flow.is_shop_open(), "通關後選繼續打，先進商店")
	_check(flow.last_earned_money == 8 and flow.money == 20, "這時才領第 12 位的錢，剩 9 球 3 元、全壘打 1 元")
	# 無盡從 440 分重新往上爬，比冠軍的 545 分低。
	var old_target := 430
	for pitcher_order in range(12, 40):
		flow.start_next_pitcher()
		_check(flow.pitcher_order == pitcher_order, "無盡第 %d 位上場" % (pitcher_order + 1))
		_check(flow.get_target_score() > old_target, "目標分一位比一位高")
		old_target = flow.get_target_score()
		_check(old_target == 440 + (pitcher_order - 12) * 30, "第 13 位 440 分，之後一位多 30 分")
		flow.pitcher_score = old_target
		_play(flow, "漏")
		_check(flow.round_step == GameFlow.RoundStep.PITCHER_BEATEN, "無盡過關照樣進商店，不會再通關")
	flow.start_next_pitcher()
	_play(flow, "漏 漏 漏 漏 漏 漏 漏 漏 漏 漏")
	_check(flow.round_step == GameFlow.RoundStep.ROUND_OVER, "無盡沒達標就結束")


# [過關前手上幾元, 利息幾元]
func _test_interest() -> void:
	for row: Array in [[0, 0], [4, 0], [5, 1], [9, 1], [10, 1], [99, 1]]:
		var flow := GameFlow.new()
		flow.money = row[0]
		_play(flow, "全 全 全")
		var label := "手上 %d 元過關，利息 %d 元" % row
		_check(flow.last_earned_money == 5 + row[1], label)
		_check(flow.money == row[0] + 5 + row[1], label + "，錢有進來")


func _test_shop() -> void:
	var flow := GameFlow.new()
	_check(not flow.is_shop_open() and flow.money == 12, "開局有 12 元，但商店還沒開")
	flow = _make_shop_flow()
	flow.buy_card(CardDeck.Card.LEADOFF)
	_check(flow.money == 4 and flow.card_deck.held_cards.size() == 1, "買卡扣錢")
	_check(not flow.can_buy(CardDeck.Card.COUNTER), "錢不夠不能買")
	print("（接下來 1 行 ERROR 是錢不夠硬買，屬於預期）")
	flow.buy_card(CardDeck.Card.COUNTER)
	flow.money = 100
	for card in _find_cards("反擊 陽春砲 剋星 長打"):
		flow.buy_card(card)
	_check(flow.card_deck.held_cards.size() == 5, "最多拿 5 張")
	_check(not flow.can_buy(CardDeck.Card.FINALE), "滿了不能買")
	var old_money := flow.money
	flow.sell_card(CardDeck.Card.COUNTER)
	_check(flow.money == old_money + 4, "8 元的卡賣掉拿回 4 元")
	_check(flow.can_buy(CardDeck.Card.FINALE), "賣掉一張就能再買")
	flow.start_next_pitcher()
	_check(not flow.can_buy(CardDeck.Card.FINALE), "開打之後不能買")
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
	_play(flow, "全 全 全")
	_check(flow.round_step == GameFlow.RoundStep.PITCHER_BEATEN, "拿滿目標分就過關")
	_check(flow.last_earned_money == 6 and flow.money == 18, "剩 7 球、3 支全壘打，領 1 + 3 + 1 元，利息 1 元")
	_check(flow.get_next_pitcher_order() == 1, "商店招呼的是下一位")
	flow.start_next_pitcher()
	_check(flow.pitcher_order == 1 and flow.get_pitches_left() == 10, "下一位從頭投 10 球")
	flow.pitcher_order = 2
	flow.pitcher_pitch_count = 6
	flow.pitcher_score = TARGETS[2] - 1
	flow.boss_roll = 0
	_play(flow, "全")
	_check(flow.last_earned_money == 6, "王牌 2 元、剩 3 球 1 元、全壘打只算這位的 1 元，18 元也只有 1 元利息")
	flow = GameFlow.new()
	flow.pitcher_order = 11
	flow.pitcher_score = 545
	_play(flow, "全")
	_check(flow.round_step == GameFlow.RoundStep.CLEARED and flow.is_finished(), "打贏第 12 位就通關")
