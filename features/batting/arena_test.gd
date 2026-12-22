extends SceneTree
## 投手擂台的規則測試：目標分、過關、沒過關、六張卡各自怎麼加分。不開視窗就能跑。
##
## 執行：Godot --headless --path . --script res://features/batting/arena_test.gd
## 有任何一條沒過，結束碼是 1。

const HOME_RUN: TimingJudge.SwingResult = TimingJudge.SwingResult.HOME_RUN
const SINGLE: TimingJudge.SwingResult = TimingJudge.SwingResult.SINGLE
const DOUBLE: TimingJudge.SwingResult = TimingJudge.SwingResult.DOUBLE
const FOUL: TimingJudge.SwingResult = TimingJudge.SwingResult.FOUL
const MISS: TimingJudge.SwingResult = TimingJudge.SwingResult.TOO_LATE
const BATTING: GameFlow.RoundStep = GameFlow.RoundStep.BATTING
const BEATEN: GameFlow.RoundStep = GameFlow.RoundStep.PITCHER_BEATEN
const OVER: GameFlow.RoundStep = GameFlow.RoundStep.ROUND_OVER
const EXPECTED_TARGETS: Array[int] = [1, 2, 4, 8, 14, 22, 32, 42]
const EXPECTED_PITCHES: int = 10
# 測卡片時把投手排到很後面，目標高到不會中途過關。
const FAR_PITCHER_ORDER: int = 20

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	_test_targets()
	_test_beating_pitcher()
	_test_running_out()
	_test_sky_rescue()
	_test_picking_cards()
	_test_card_scores()
	_test_ending_text()
	print("投手擂台測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_failure_count += 1
	print("沒過：" + description)


func _swing(flow: GameFlow, result: TimingJudge.SwingResult, is_special: bool = false) -> int:
	var outcome := TimingJudge.SwingOutcome.new()
	outcome.result = result
	return flow.record_swing(outcome, is_special)


func _swing_all(flow: GameFlow, results: Array[TimingJudge.SwingResult]) -> int:
	var last_runs := 0
	for result in results:
		last_runs = _swing(flow, result)
	return last_runs


func _make_card_flow(cards: Array[GameFlow.Card]) -> GameFlow:
	var flow := GameFlow.new()
	flow.pitcher_order = FAR_PITCHER_ORDER
	flow.held_cards = cards
	return flow


func _test_targets() -> void:
	var flow := GameFlow.new()
	for pitcher_order in EXPECTED_TARGETS.size():
		flow.pitcher_order = pitcher_order
		var target_score := EXPECTED_TARGETS[pitcher_order]
		_check(
			flow.get_target_score() == target_score,
			"第 %d 位要 %d 分" % [pitcher_order + 1, target_score]
		)


func _test_beating_pitcher() -> void:
	var flow := GameFlow.new()
	_swing_all(flow, [MISS, SINGLE, HOME_RUN])
	_check(flow.round_step == BEATEN, "拿滿目標分當場過關")
	print("（接下來 1 行 ERROR 是過關後故意再記一球，屬於預期）")
	_swing(flow, HOME_RUN)
	_check(flow.score == 2 and flow.pitcher_pitch_count == 3, "過關後再記一球不算")
	flow.start_next_pitcher()
	_check(flow.round_step == BATTING and flow.pitcher_order == 1, "換第二位投手上場")
	_check(flow.pitcher_score == 0 and flow.get_pitches_left() == EXPECTED_PITCHES, "新投手的分數和球數從頭")
	_check(flow.score == 2 and flow.strike_count == 1, "總分和好球數留著")
	_check(flow.home_run_streak == 1, "連轟留著帶去打下一位")
	print("（接下來 1 行 ERROR 是還沒過關就想換人，屬於預期）")
	flow.start_next_pitcher()
	_check(flow.pitcher_order == 1, "還沒過關不能換人")


func _test_running_out() -> void:
	var flow := _make_card_flow([])
	for pitch_index in EXPECTED_PITCHES - 1:
		_swing(flow, SINGLE)
		_swing(flow, FOUL)
	_check(flow.round_step == BATTING and flow.get_pitches_left() == 1, "界外球不吃球數，九球後還剩一球")
	_swing(flow, SINGLE)
	_check(flow.round_step == OVER and not flow.is_struck_out(), "十球投完沒達標，結束但不是三振")
	var last_ball_flow := GameFlow.new()
	last_ball_flow.pitcher_pitch_count = EXPECTED_PITCHES - 1
	_swing(last_ball_flow, HOME_RUN)
	_check(last_ball_flow.round_step == BEATEN, "最後一球剛好達標算過關")
	var struck_flow := GameFlow.new()
	_swing_all(struck_flow, [MISS, MISS, MISS])
	_check(struck_flow.round_step == OVER and struck_flow.is_struck_out(), "三個好球三振")


func _test_sky_rescue() -> void:
	var flow := GameFlow.new()
	flow.pitcher_order = 2
	flow.pitcher_pitch_count = EXPECTED_PITCHES - 1
	_swing(flow, HOME_RUN)
	_check(flow.round_step == OVER, "最後一球只拿 1 分，差 3 分沒過關")
	flow.record_sky_hit(3)
	_check(flow.round_step == BEATEN and flow.score == 4, "同一球打中天上的東西補到目標，算過關")
	flow.record_sky_hit(3)
	_check(flow.round_step == BEATEN and flow.score == 7, "過關後的獎勵分照加")


func _test_picking_cards() -> void:
	var flow := GameFlow.new()
	print("（接下來 1 行 ERROR 是還沒過關就想拿卡，屬於預期）")
	flow.take_card(GameFlow.Card.CHAIN)
	_check(flow.held_cards.is_empty(), "還沒過關不能拿卡")
	_check(flow.get_unheld_cards().size() == 6, "一開始六張都可以選")
	_swing(flow, HOME_RUN)
	flow.take_card(GameFlow.Card.CHAIN)
	print("（接下來 1 行 ERROR 是同一張卡拿兩次，屬於預期）")
	flow.take_card(GameFlow.Card.CHAIN)
	_check(flow.held_cards.size() == 1, "同一張卡只能拿一次")
	_check(not flow.get_unheld_cards().has(GameFlow.Card.CHAIN), "拿過的卡不會再出現")
	flow.start_next_pitcher()
	_check(flow.held_cards.has(GameFlow.Card.CHAIN), "卡片帶到下一位投手")


func _test_card_scores() -> void:
	var chain_flow := _make_card_flow([GameFlow.Card.CHAIN])
	_check(_swing_all(chain_flow, [HOME_RUN, SINGLE, HOME_RUN]) == 3, "串連：中間夾安打，連轟照算第 2 支")
	_check(
		_swing_all(chain_flow, [SINGLE, SINGLE, SINGLE, HOME_RUN]) == 4, "串連：第 3 支連轟和滿壘都是 4 分，不重複加"
	)
	_swing_all(chain_flow, [MISS])
	_check(chain_flow.home_run_streak == 0, "串連：漏球還是會斷")
	var clear_flow := _make_card_flow([GameFlow.Card.CLEAR_BASES])
	_check(_swing_all(clear_flow, [SINGLE, SINGLE, HOME_RUN]) == 5, "清壘：兩人在壘的全壘打 3 分變 5 分")
	_check(_swing(_make_card_flow([GameFlow.Card.CLEAR_BASES]), HOME_RUN) == 1, "清壘：空壘全壘打沒有加分")
	var small_flow := _make_card_flow([GameFlow.Card.SMALL_BALL])
	_check(_swing(small_flow, SINGLE) == 1 and _swing(small_flow, DOUBLE) == 1, "小球：安打各多 1 分")
	_check(_swing(_make_card_flow([GameFlow.Card.SMALL_BALL]), HOME_RUN) == 1, "小球：全壘打沒有加分")
	var stand_flow := _make_card_flow([GameFlow.Card.LAST_STAND])
	_check(_swing_all(stand_flow, [MISS, SINGLE, HOME_RUN]) == 2, "絕境：還有兩個好球時照原本的分數")
	_check(_swing_all(stand_flow, [MISS, SINGLE, HOME_RUN]) == 4, "絕境：只剩一個好球時兩倍")
	var nemesis_flow := _make_card_flow([GameFlow.Card.NEMESIS])
	_check(_swing(nemesis_flow, SINGLE, true) == 1, "剋星：特殊球安打多 1 分")
	_check(_swing(nemesis_flow, SINGLE) == 0, "剋星：普通球沒有加分")
	_check(_swing(nemesis_flow, MISS, true) == 0, "剋星：特殊球漏掉沒有分")


func _test_ending_text() -> void:
	var flow := GameFlow.new()
	flow.pitcher_order = 3
	_check(Arena.get_reached_text(flow) == "打到第 4 位投手", "結算頁寫打到第幾位")
	_check(Arena.get_ending_text(flow) == "沒過關", "球投完沒達標的標題")
	flow.strike_count = 3
	_check(Arena.get_ending_text(flow) == "三振出局", "三振的標題")
	for card: GameFlow.Card in GameFlow.Card.values():
		_check(Arena.CARD_NAMES.has(card) and Arena.CARD_EFFECTS.has(card), "卡片 %d 有名字和說明" % card)
	_check(Arena.PITCHER_NAMES.size() == Arena.PITCHER_TINTS.size(), "每位投手都有名字和顏色")
