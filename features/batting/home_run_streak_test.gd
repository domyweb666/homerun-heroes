extends SceneTree
## 連轟加分的測試：對同一位投手連續全壘打多給幾分、什麼時候從頭算、不吃卡片的倍率、大字底下寫幾分。不開視窗就能跑。
## 連轟大字的級數在 celebration_test.gd，中途存檔在 run_save_test.gd。
##
## 執行：Godot --headless --path . --script res://features/batting/home_run_streak_test.gd
## 有任何一條沒過，結束碼是 1。

const COMBO_SHOW_SCENE: PackedScene = preload("res://features/batting/combo_show.tscn")
const SWING_RESULTS: Dictionary[String, TimingJudge.SwingResult] = {
	"一": TimingJudge.SwingResult.SINGLE,
	"二": TimingJudge.SwingResult.DOUBLE,
	"全": TimingJudge.SwingResult.HOME_RUN,
	"界": TimingJudge.SwingResult.FOUL,
	"早": TimingJudge.SwingResult.TOO_EARLY,
	"晚": TimingJudge.SwingResult.TOO_LATE,
	"沒": TimingJudge.SwingResult.NO_SWING,
}
# 規格的分數，自己寫一份，不借用被測模組的常數來對答案。[連續第幾支, 多幾分]
const STREAK_SCORES: Array[Array] = [[0, 0], [1, 0], [2, 10], [3, 10], [4, 10], [5, 10], [12, 10]]
# [手上的卡, 劇本, 每一球得幾分, 說明]。沒有人在壘上的全壘打是 40 + 15 = 55 分。
const SCORE_CASES: Array[Array] = [
	["", "全 全 全 全 全", "55 65 65 65 65", "第 2 支起每支都多 10 分"],
	["", "全 全 早 全 全", "55 65 0 55 65", "太早就從頭算"],
	["", "全 全 晚 全 全", "55 65 0 55 65", "太晚就從頭算"],
	["", "全 全 沒 全 全", "55 65 0 55 65", "沒揮就從頭算"],
	["", "全 全 一 全 全", "55 65 10 70 65", "一壘安打就從頭算，他跑回來多 15 分"],
	["", "全 全 二 全 全", "55 65 20 70 65", "二壘安打就從頭算，他跑回來多 15 分"],
	["", "全 界 全 界 全", "55 0 65 0 65", "界外球不斷"],
	["背水戰", "全 全 全", "68 78 78", "55 分的 1.25 倍捨去是 68，連轟的分不乘"],
	["背水戰 豪賭", "全 全 全", "88 98 98", "卡片加的 20 分、倍率、連轟各算各的"],
]
# 無盡裡目標很高的一位，不會中途過關。他和下一位都不是王牌。
const FAR_PITCHER_ORDER: int = 39
# 第一局的王牌，用來找鐵壁。
const FIRST_BOSS_ORDER: int = 2

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	for case in STREAK_SCORES:
		var streak_score := PitcherTargets.calc_streak_score(case[0])
		_check(streak_score == case[1], "連續 %d 支多 %d 分，實際 %d" % [case[0], case[1], streak_score])
	for case in SCORE_CASES:
		var scores := _play(_make_flow(case[0]), case[1])
		_check(scores == case[2], "%s，實際 %s" % [case, scores])
	_test_account()
	_test_iron_wall()
	_test_next_pitcher()
	await _test_combo_word()
	print("連轟加分測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(0 if _failure_count == 0 else 1)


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
		var card: CardDeck.Card = CardText.NAMES.find_key(card_name)
		flow.card_deck.held_cards.append(card)
	return flow


func _play(flow: GameFlow, script_text: String) -> String:
	var scores: Array[String] = []
	for token in script_text.split(" "):
		var outcome := TimingJudge.SwingOutcome.new()
		outcome.result = SWING_RESULTS[token]
		scores.append(str(flow.record_swing(outcome)))
	return " ".join(scores)


# 加分要進每一本帳；給畫面看的那個欄位只記上一球，卡片多給的分另外記。
func _test_account() -> void:
	var flow := _make_flow("背水戰")
	_play(flow, "全 全 全")
	_check(flow.last_streak_score == 10, "上一球連轟多 10 分，實際 %d" % flow.last_streak_score)
	_check(flow.last_bonus_score == 13, "卡片多 13 分，實際 %d" % flow.last_bonus_score)
	_check(flow.score == 224 and flow.pitcher_score == 224, "總分和這位投手的分都有加到")
	_check(flow.best_hit_score == 78, "單球最高也算進連轟，實際 %d" % flow.best_hit_score)
	_play(flow, "界")
	_check(flow.last_streak_score == 0, "界外球沒有連轟加分")
	_check(flow.get_combo_count() == 3, "界外球之後還是 3 連轟")
	_play(flow, "晚")
	_check(flow.last_streak_score == 0 and flow.get_combo_count() == 0, "漏球就斷了")


# 鐵壁擋掉的一壘安打當沒發生，連轟接得下去。
func _test_iron_wall() -> void:
	var flow := GameFlow.new()
	flow.pitcher_order = FIRST_BOSS_ORDER
	while flow.get_boss() != BossRules.Boss.IRON_WALL and flow.boss_roll < 100:
		flow.boss_roll += 1
	_check(flow.get_boss() == BossRules.Boss.IRON_WALL, "找得到鐵壁")
	var scores := _play(flow, "全 一 全")
	_check(scores == "55 0 65", "鐵壁擋掉的安打不斷連轟，實際 %s" % scores)


# 換投手加分從頭算，成就看的那一份照舊跨投手累計。
func _test_next_pitcher() -> void:
	var flow := _make_flow("")
	_play(flow, "全 全")
	flow.round_step = GameFlow.RoundStep.PITCHER_BEATEN
	flow.start_next_pitcher()
	_check(flow.get_combo_count() == 0, "換投手就沒有連轟")
	var scores := _play(flow, "全 全 全")
	_check(scores == "55 65 65", "下一位投手從頭算，實際 %s" % scores)
	_check(flow.get_combo_count() == 3, "畫面寫 3 連轟，跟加分同一個數字")
	_check(flow.home_run_streak == 5 and flow.best_home_run_streak == 5, "成就看的還是連 5 支")
	_play(flow, "二")
	_check(flow.home_run_streak == 0 and flow.best_home_run_streak == 5, "成就看的斷掉還記得 5 支")


func _test_combo_word() -> void:
	var combo_show := COMBO_SHOW_SCENE.instantiate() as ComboShow
	root.add_child(combo_show)
	await process_frame
	var score_label := combo_show.get_node("%StreakScoreLabel") as Label
	combo_show.play(3, 10)
	_check(combo_show.visible and score_label.is_visible_in_tree(), "連轟大字出來，底下那行跟著出來")
	_check(score_label.text == "連轟 +10 分", "底下寫「%s」" % score_label.text)
	combo_show.stop()
	_check(not score_label.is_visible_in_tree(), "大字收掉，那行也收掉")
	combo_show.queue_free()
	await process_frame
