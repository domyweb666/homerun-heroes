extends SceneTree
## 連動卡和倍率卡的測試：機動隊、全到齊看手上別張卡，好幾張倍率一起發動用加的，不乘卡片加的分。不開視窗就能跑。
## 每張卡單獨什麼時候發動、每位投手幾次在 card_effect_test.gd，帶著這些卡中途存檔在 run_save_test.gd。
##
## 執行：Godot --headless --path . --script res://features/batting/card_combo_test.gd
## 有任何一條沒過，結束碼是 1。

const SWING_RESULTS: Dictionary[String, TimingJudge.SwingResult] = {
	"一": TimingJudge.SwingResult.SINGLE,
	"二": TimingJudge.SwingResult.DOUBLE,
	"全": TimingJudge.SwingResult.HOME_RUN,
	"界": TimingJudge.SwingResult.FOUL,
	"漏": TimingJudge.SwingResult.TOO_LATE,
}
# 規格的倍率，自己寫一份，不借用被測模組的常數來對答案。
const MULTIPLIER_TEXTS: Dictionary[String, String] = {"第四棒": "×2", "趁勝追擊": "×1.5", "背水戰": "×1.25"}
# [手上的卡, 劇本, 每一球得幾分, 說明]
const SCORE_CASES: Array[Array] = [
	["第四棒 趁勝追擊", "一 一 全", "10 10 212", "85 分：多 100% 加多 50% 是 2.5 倍，不是 3 倍"],
	["第四棒 背水戰", "全", "123", "55 分的 2.25 倍，123.75 捨去"],
	["第四棒 趁勝追擊 背水戰", "一 一 一 全", "12 12 17 275", "三張一起是 2.75 倍"],
	["趁勝追擊 背水戰", "一 一 一", "12 12 17", "第三支 10 分的 1.75 倍，17.5 捨去"],
	["第四棒 開路", "全", "125", "55 分兩倍，開路的 15 分不乘"],
	["趁勝追擊 滿貫", "一 一 一 全", "10 10 15 190", "滿貫砲 100 分的 1.5 倍，滿貫的 40 分不乘"],
	["第四棒 陽春砲 豪賭", "全 全", "145 85", "兩張加分的都不乘，第二支剩豪賭和連轟"],
	["背水戰 盜壘", "二 漏 漏", "25 0 15", "漏球盜回來的分不乘"],
]
# [手上的卡, 開打先得幾分]
const SQUAD_CASES: Array[Array] = [
	["機動隊", 5],
	["機動隊 開路 加班", 5],
	["快腿 機動隊", 10],
	["代跑 快腿 三壘手 機動隊 盜壘", 25],
	["快腿 三壘手", 0],
	["機動隊 老將 快腿", 25],
]
# [手上的卡, 投幾球]
const FULL_HAND_CASES: Array[Array] = [
	["全到齊", 10],
	["全到齊 開路 快腿 長打", 10],
	["全到齊 開路 快腿 長打 滿貫", 11],
	["全到齊 加班 快腿 長打 滿貫", 12],
	["全到齊 背水戰 快腿 長打 滿貫", 9],
	["全到齊 背水戰 豪賭 長打 滿貫", 7],
	["加班 開路 快腿 長打 滿貫", 11],
]
# 無盡裡目標很高的一位，測卡片時不會中途過關。他和下一位都不是王牌，前一位是。
const FAR_PITCHER_ORDER: int = 39

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	_test_card_text()
	for case in SCORE_CASES:
		var scores := _play(_make_flow(case[0]), case[1])
		_check(scores == case[2], "%s，實際 %s" % [case, scores])
	_test_bonus_account()
	_test_iron_wall()
	_test_mobile_squad()
	_test_full_hand()
	_test_sealed_multiplier()
	print("連動和倍率測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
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


func _start_next(flow: GameFlow) -> void:
	flow.round_step = GameFlow.RoundStep.PITCHER_BEATEN
	flow.start_next_pitcher()


# 從開打那一刻做起，開打時發動的卡才算得到。
func _make_flow(card_names: String) -> GameFlow:
	var flow := GameFlow.new()
	flow.card_deck.held_cards = _find_cards(card_names)
	flow.pitcher_order = FAR_PITCHER_ORDER - 1
	_start_next(flow)
	return flow


func _make_boss_flow(boss: BossRules.Boss, card_names: String) -> GameFlow:
	var flow := GameFlow.new()
	flow.card_deck.held_cards = _find_cards(card_names)
	flow.pitcher_order = FAR_PITCHER_ORDER - 1
	while flow.get_boss() != boss:
		flow.boss_roll += 1
	flow.pitcher_order = FAR_PITCHER_ORDER - 2
	_start_next(flow)
	return flow


# 回傳每一球得幾分，用空白隔開。
func _play(flow: GameFlow, play_text: String) -> String:
	var scores: Array[String] = []
	for token in play_text.split(" ", false):
		var outcome := TimingJudge.SwingOutcome.new()
		outcome.result = SWING_RESULTS[token]
		scores.append(str(flow.record_swing(outcome)))
	return " ".join(scores)


# 卡面大字和效果都要寫對幾倍，數字要跟表一樣。有倍率的卡不是有次數上限，就是少投球。
func _test_card_text() -> void:
	_check(CardTable.MULTIPLIER_PERCENTS.size() == MULTIPLIER_TEXTS.size(), "有倍率的卡一共 3 張")
	for card_name in MULTIPLIER_TEXTS:
		var card := _find_cards(card_name)[0]
		var multiplier_text := MULTIPLIER_TEXTS[card_name]
		var percent := CardTable.MULTIPLIER_PERCENTS[card]
		_check(
			percent == roundi(multiplier_text.trim_prefix("×").to_float() * 100),
			"%s的倍率照規格" % card_name
		)
		_check(CardFace.get_badge_text(card) == multiplier_text, "%s的大字寫幾倍" % card_name)
		_check(CardText.EFFECTS[card].contains(multiplier_text), "%s的效果寫幾倍" % card_name)
		_check(CardTable.CARD_KINDS[card] == CardDeck.Kind.MULTIPLIER, "%s是倍率卡" % card_name)
		var has_limit := CardTable.PITCHER_LIMITS.has(card)
		_check(has_limit or CardTable.PITCH_BONUSES[card] < 0, "%s有上限或少投球" % card_name)


# 畫面要知道哪幾張卡發動了。卡片多給的分包括乘出來的，不算打點。
func _test_bonus_account() -> void:
	var flow := _make_flow("第四棒 開路")
	_play(flow, "全")
	_check(flow.last_fired_cards == _find_cards("第四棒 開路"), "發動的倍率卡列得出來，小牌才會亮")
	_check(flow.last_bonus_score == 70 and flow.run_count == 1, "卡片多給 55 + 15 分，打點還是 1")
	_check(flow.score == 125 and flow.best_hit_score == 125, "總分和單球最高分都是乘完的")
	_play(flow, "界")
	_check(flow.last_fired_cards.is_empty() and flow.last_bonus_score == 0, "界外球沒有卡發動")


# 被鐵壁擋掉的安打不問卡片，也不用掉趁勝追擊的次數。
func _test_iron_wall() -> void:
	var flow := _make_boss_flow(BossRules.Boss.IRON_WALL, "趁勝追擊 背水戰")
	flow.is_base_occupied = [true, true, false]
	_check(_play(flow, "一 一 全") == "0 0 148", "鐵壁擋掉的 0 分，全壘打 85 分的 1.75 倍")


func _test_mobile_squad() -> void:
	for case in SQUAD_CASES:
		var flow := _make_flow(case[0])
		_check(flow.pitcher_score == case[1], "%s，實際 %d" % [case, flow.pitcher_score])
		_check(flow.score == case[1] and flow.run_count == 0, "%s：總分也加，不算打點" % [case])
	var sold_flow := _make_flow("機動隊 快腿 盜壘")
	sold_flow.round_step = GameFlow.RoundStep.PITCHER_BEATEN
	sold_flow.sell_card(CardDeck.Card.STEAL)
	sold_flow.start_next_pitcher()
	_check(sold_flow.pitcher_score == 10, "賣掉一張跑壘卡，下一位少 5 分")
	var sealer := BossRules.Boss.SEALER
	_check(_make_boss_flow(sealer, "機動隊 快腿").pitcher_score == 0, "機動隊開打時被封，沒有分")
	_check(_make_boss_flow(sealer, "快腿 機動隊").pitcher_score == 5, "被封住的跑壘卡不算一張")


func _test_full_hand() -> void:
	for case in FULL_HAND_CASES:
		var pitches_left := _make_flow(case[0]).get_pitches_left()
		_check(pitches_left == case[1], "%s，實際 %d" % [case, pitches_left])
	var flow := _make_flow("全到齊 開路 快腿 長打 滿貫")
	flow.round_step = GameFlow.RoundStep.PITCHER_BEATEN
	flow.sell_card(CardDeck.Card.LEADOFF)
	flow.start_next_pitcher()
	_check(flow.get_pitches_left() == 10, "賣掉一張，下一位就沒有多 1 球")
	var sealer := BossRules.Boss.SEALER
	flow = _make_boss_flow(sealer, "全到齊 開路 快腿 長打 滿貫")
	_check(flow.get_pitches_left() == 10, "全到齊開打時被封，沒有多 1 球")
	flow = _make_boss_flow(sealer, "開路 全到齊 快腿 長打 滿貫")
	_check(flow.get_pitches_left() == 11, "別張被封，手上還是 5 張，照樣多 1 球")


# 封印師先封第一張，投 3 球換封第二張。
func _test_sealed_multiplier() -> void:
	var flow := _make_boss_flow(BossRules.Boss.SEALER, "第四棒 趁勝追擊")
	_check(_play(flow, "一 一 全") == "10 10 127", "第四棒被封，只有趁勝追擊的 1.5 倍")
	_check(_play(flow, "一 一 全") == "10 10 85", "換封趁勝追擊，第四棒只認第一支全壘打，那支已經過了")
