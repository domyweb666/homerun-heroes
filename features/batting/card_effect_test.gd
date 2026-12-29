extends SceneTree
## 戰術卡的測試：什麼時候發動、每位投手幾次、換投手重來、被封印師封住不算。不開視窗就能跑。
## 連動卡、好幾張倍率卡一起發動在 card_combo_test.gd。
##
## 執行：Godot --headless --path . --script res://features/batting/card_effect_test.gd
## 有任何一條沒過，結束碼是 1。
##
## 情境寫成一行一個：手上的卡、照順序打的每一球、每一球比沒有這張卡時多幾分。
##   一 二 全　＝安打　　界＝界外球　　漏＝漏一球　　前面加「特」是特殊球

const SWING_RESULTS: Dictionary[String, TimingJudge.SwingResult] = {
	"一": TimingJudge.SwingResult.SINGLE,
	"二": TimingJudge.SwingResult.DOUBLE,
	"全": TimingJudge.SwingResult.HOME_RUN,
	"界": TimingJudge.SwingResult.FOUL,
	"漏": TimingJudge.SwingResult.TOO_LATE,
}
# [手上的卡, 劇本, 每一球多幾分, 說明]。每一條還會再驗兩件事：換投手後重打一次多一樣的分，被封住時一分都不多。
const SCORE_CASES: Array[Array] = [
	["陽春砲", "全 全 全", "15 0 0", "壘上沒人的全壘打，1 次"],
	["陽春砲", "二 全", "0 0", "壘上有人不算"],
	["滿貫", "一 一 一 全 一 一 一 全", "0 0 0 40 0 0 0 0", "滿壘的全壘打，1 次"],
	["滿貫", "一 一 全", "0 0 0", "壘上只有兩人不算"],
	["開路", "漏 一 全", "0 15 0", "第一支安打，1 次"],
	["剋星", "一 特一 一 特全", "0 15 0 0", "特殊球打成安打，1 次"],
	["剋星", "特漏 特界", "0 0", "特殊球沒打成安打不算"],
	["反擊", "漏 一 一 漏 漏 全 漏 二", "0 30 0 0 0 30 0 0", "漏球後的下一支安打，2 次"],
	["反擊", "漏 界 一", "0 0 30", "界外球當沒發生"],
	["長打", "二 二 二", "15 0 0", "二壘安打，1 次"],
	["長打", "一 全", "0 0", "別種安打不算"],
	["砲台", "全 全 全 全", "0 0 15 0", "第 3 支全壘打起，1 次"],
	["砲台", "全 全 二 一", "0 0 0 0", "安打不算"],
	["連線", "一 二 一 全", "0 0 15 0", "連續第 3 支安打起，1 次"],
	["連線", "一 一 漏 一 一", "0 0 0 0 0", "漏球就斷"],
	["豪賭", "全 全 全 全 全", "20 20 20 20 0", "全壘打，4 次"],
	["豪賭", "二", "0", "安打不算"],
	["壓軸", "漏 漏 漏 漏 漏 漏 漏 漏 漏 一", "0 0 0 0 0 0 0 0 0 15", "第 10 球打成安打"],
	["壓軸", "漏 漏 漏 漏 漏 漏 漏 漏 一 漏", "0 0 0 0 0 0 0 0 0 0", "第 9 球不算，最後一球漏掉也不算"],
	["盜壘", "一 一 一 漏 漏 漏", "0 0 0 15 15 15", "漏球時三壘的人回來"],
	["盜壘", "漏 漏 漏 漏 二 漏 漏", "0 0 0 0 0 0 15", "壘上沒人的漏球不用掉次數"],
	["快腿", "二 一", "0 15", "一壘安打時二壘的人回來"],
	["快腿", "一 二", "0 0", "二壘安打不算"],
	["三壘手", "一 一 一 二", "0 0 0 15", "二壘安打時一壘的人也回來"],
	["三壘手", "一 一", "0 0", "一壘安打不算"],
	["第四棒", "一 全 全", "0 70 0", "第一支全壘打 40 + 30 分變兩倍，1 次"],
	["第四棒", "二 界 漏", "0 0 0", "別種安打不算"],
	["趁勝追擊", "一 一 一 一 一", "0 0 5 12 0", "壘上 2 人以上的安打 1.5 倍，2 次，12.5 捨去"],
	["趁勝追擊", "二 全 一 全", "0 0 0 0", "壘上只有 1 人不算"],
	["趁勝追擊", "一 一 漏 全", "0 0 0 42", "漏球不用掉次數"],
	["背水戰", "一 二 全 全 漏", "2 5 21 13 0", "每支安打 1.25 倍，捨去小數，不限次數"],
]
# [手上的卡, 劇本, 打完的壘包]
const BASE_CASES: Array[Array] = [
	["", "", "000"],
	["代跑", "", "100"],
	["得點圈", "", "010"],
	["代跑 得點圈", "", "110"],
	["快腿", "一", "100"],
	["快腿", "一 一", "101"],
	["三壘手", "二", "001"],
	["三壘手", "一 一 二", "001"],
	["盜壘", "一 漏", "010"],
	["盜壘", "一 一 漏", "011"],
	["盜壘", "一 漏 漏", "001"],
	["盜壘", "一 漏 漏 漏 一 漏 漏", "010"],
]
# [手上的卡, 普通投手投幾球, 快手投幾球]
const PITCH_CASES: Array[Array] = [
	["", 10, 7],
	["加班", 11, 8],
	["豪賭", 8, 5],
	["加班 豪賭", 9, 6],
	["好眼力", 10, 7],
	["背水戰", 8, 5],
	["背水戰 豪賭", 6, 3],
	["加班 背水戰", 9, 6]
]
# 無盡裡目標很高的一位，測卡片時不會中途過關。他和下一位都不是王牌，前一位是。
const FAR_PITCHER_ORDER: int = 39

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	for case in SCORE_CASES:
		_check_score_case(case)
	_test_bases()
	_test_pitch_counts()
	_test_veteran()
	_test_piggy_bank()
	_test_bonus_money()
	_test_fired_cards()
	_test_last_ball_steal()
	print("戰術卡測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_failure_count += 1
	print("沒過：" + description)


# 從開打那一刻做起，開打時發動的卡才算得到。
func _make_flow(card_names: String, pitcher_order: int = FAR_PITCHER_ORDER) -> GameFlow:
	var flow := GameFlow.new()
	flow.card_deck.held_cards = _find_cards(card_names)
	flow.pitcher_order = pitcher_order - 1
	_start_next(flow)
	return flow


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
	flow.pitcher_order = FAR_PITCHER_ORDER - 1
	while flow.get_boss() != boss:
		flow.boss_roll += 1
	flow.pitcher_order = FAR_PITCHER_ORDER - 2
	_start_next(flow)
	return flow


# 同一個劇本，有卡和沒卡各打一次，回傳每一球差幾分。
func _calc_gains(flow: GameFlow, plain_flow: GameFlow, play_text: String) -> String:
	var scores := _play(flow, play_text)
	var plain_scores := _play(plain_flow, play_text)
	var gains: Array[String] = []
	for ball_index in scores.size():
		gains.append(str(scores[ball_index] - plain_scores[ball_index]))
	return " ".join(gains)


func _check_score_case(case: Array) -> void:
	var label := "%s（%s）：%s" % [case[0], case[1], case[3]]
	var flow := _make_flow(case[0])
	var plain_flow := _make_flow("")
	var gains := _calc_gains(flow, plain_flow, case[1])
	_check(gains == case[2], "%s，實際多 %s" % [label, gains])
	for played_flow: GameFlow in [flow, plain_flow]:
		# 連續安打和漏球會跨投手，歸零才是只驗次數。
		played_flow.hit_streak = 0
		played_flow.miss_count = 0
		_start_next(played_flow)
	gains = _calc_gains(flow, plain_flow, case[1])
	_check(gains == case[2], "%s，換投手次數重來，實際多 %s" % [label, gains])
	var sealer := BossRules.Boss.SEALER
	gains = _calc_gains(_make_boss_flow(sealer, case[0]), _make_boss_flow(sealer, ""), case[1])
	_check(gains.replace("0", "").strip_edges().is_empty(), "%s，被封住不算" % label)


func _test_bases() -> void:
	for case in BASE_CASES:
		var flow := _make_flow(case[0])
		_play(flow, case[1])
		_check(_get_bases(flow) == case[2], "%s 打完壘包是 %s" % [case, _get_bases(flow)])
	for row: Array in [["", "000"], ["留壘", "011"], ["留壘 代跑", "111"], ["留壘 得點圈", "011"]]:
		var flow := _make_flow("")
		flow.card_deck.held_cards = _find_cards(row[0])
		_play(flow, "二 二")
		flow.is_base_occupied[2] = true
		_start_next(flow)
		_check(_get_bases(flow) == row[1], "二三壘有人換投手 %s，實際 %s" % [row, _get_bases(flow)])
	for card_name: String in ["代跑", "得點圈", "留壘"]:
		var flow := _make_boss_flow(BossRules.Boss.SEALER, card_name)
		_check(_get_bases(flow) == "000", "%s開打時被封，壘上沒人" % card_name)


# 球數在開打那一刻定下來：那時被封就整位沒有，之後才輪到封它也不收回。
func _test_pitch_counts() -> void:
	for case in PITCH_CASES:
		_check(_make_flow(case[0]).get_pitches_left() == case[1], "%s：普通投手" % [case])
		var quick_flow := _make_boss_flow(BossRules.Boss.QUICK, case[0])
		_check(quick_flow.get_pitches_left() == case[2], "%s：快手" % [case])
	for row: Array in [["加班 開路", 10], ["開路 加班", 11], ["豪賭 開路", 10], ["開路 豪賭", 8]]:
		var flow := _make_boss_flow(BossRules.Boss.SEALER, row[0])
		_check(flow.get_pitches_left() == row[1], "封印師開打時封第一張：%s" % [row])
		_play(flow, "漏 漏 漏")
		_check(flow.get_pitches_left() == row[1] - 3, "換封另一張，球數不變：%s" % [row])
	var eye_flow := _make_flow("好眼力")
	_play(eye_flow, "一 漏")
	_check(eye_flow.get_pitches_left() == 9 and eye_flow.hit_streak == 0, "第一次漏球不扣球，連安照斷")
	_play(eye_flow, "漏 漏")
	_check(eye_flow.get_pitches_left() == 8 and eye_flow.pitch_count == 4, "第二次也不扣，第三次照扣")
	_start_next(eye_flow)
	_play(eye_flow, "漏 漏")
	_check(eye_flow.get_pitches_left() == 10, "換投手又有兩次")
	eye_flow = _make_boss_flow(BossRules.Boss.SEALER, "好眼力")
	_play(eye_flow, "漏")
	_check(eye_flow.get_pitches_left() == 9, "好眼力被封住，漏球照扣")
	_check(str(_play(_make_flow("好眼力 反擊 盜壘"), "二 漏 漏 一")) == "[20, 0, 15, 40]", "不扣球的漏球照樣盜壘、反擊")


# [第幾位, 開打先得幾分]
func _test_veteran() -> void:
	for row: Array in [[1, 0], [3, 15], [6, 15], [12, 15], [39, 15]]:
		var flow := _make_flow("老將", row[0])
		_check(flow.pitcher_score == row[1] and flow.score == row[1], "老將：[第幾位, 先得幾分] %s" % [row])
		_check(flow.run_count == 0, "老將先得的分不算打點")
	var sealed_flow := _make_boss_flow(BossRules.Boss.SEALER, "老將")
	_check(sealed_flow.pitcher_score == 0, "老將開打時被封，沒有分")


# 多米 2026-12-29 定的級距：1 到 3 一元、4 到 6 兩元，照這樣往上。
func _test_bonus_money() -> void:
	var expected: Array[int] = [0, 1, 1, 1, 2, 2, 2, 3, 3, 3, 4]
	for earned_count in expected.size():
		var bonus_money := PitcherTargets.calc_bonus_money(earned_count)
		_check(
			bonus_money == expected[earned_count], "%d 球或 %d 支多領幾元" % [earned_count, earned_count]
		)


func _test_piggy_bank() -> void:
	for row: Array in [["存錢筒", 6], ["", 5]]:
		var flow := _make_flow(row[0], 1)
		flow.money = 0
		_play(flow, "全 全 全")
		_check(flow.last_earned_money == row[1] and flow.money == row[1], "過關領多少：%s" % [row])
	var sealed_flow := _make_boss_flow(BossRules.Boss.SEALER, "存錢筒")
	sealed_flow.money = 0
	sealed_flow.pitcher_score = sealed_flow.get_target_score() - 1
	_play(sealed_flow, "全")
	_check(sealed_flow.money == 7, "存錢筒被封，只領 1 + 3 元、全壘打 1 元和王牌的 2 元")


# 畫面要知道上一球發動了哪幾張、多給幾分。
func _test_fired_cards() -> void:
	var flow := _make_flow("剋星 快腿 開路")
	_check(_play(flow, "特全") == ([85] as Array[int]), "兩張卡一起發動，55 + 15 + 15 分")
	_check(flow.last_fired_cards == _find_cards("剋星 開路"), "沒發動的不列")
	_check(flow.last_run_count == 1 and flow.last_bonus_score == 30, "跑回 1 人，卡片多 30 分")
	_check(flow.run_count == 1, "卡片多給的分不算打點")
	_play(flow, "界")
	_check(flow.last_fired_cards.is_empty() and flow.last_bonus_score == 0, "界外球沒有卡發動")


# [還差幾分, 走到哪一步]。最後一球漏掉，靠盜壘拿到的分也算，所以先看分數再看球數。
func _test_last_ball_steal() -> void:
	var beaten := GameFlow.RoundStep.PITCHER_BEATEN
	for row: Array in [[15, beaten], [20, GameFlow.RoundStep.ROUND_OVER]]:
		var flow := _make_flow("盜壘")
		flow.is_base_occupied[2] = true
		flow.pitcher_pitch_count = 9
		flow.pitcher_score = flow.get_target_score() - row[0]
		_check(_play(flow, "漏") == ([15] as Array[int]), "最後一球漏掉，三壘的人盜回來")
		_check(flow.run_count == 1, "盜回來的人算打點")
		_check(flow.round_step == row[1], "最後一球盜壘，原本差 %d 分" % row[0])
