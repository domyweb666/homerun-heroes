class_name GameFlow
extends RefCounted
## 一輪的帳：投手、分數、錢、壘包、投了幾球（規格在 .vibe/玩法規劃-小丑牌式.md，多米 2026-12-23 同意試作）。
## 三位投手一局，第三位是王牌，一共四局。每位投的球數有限，拿滿目標分就過關、領錢、進商店；打贏第 12 位就通關，想繼續就打無盡。
## 太早、太晚、沒揮只是浪費一球，沒有三振出局（多米 2026-12-23 同意）。界外球當沒發生（多米 2026-12-20 定）。
## 一支安打得幾分：安打種類和跑回來的人是「分數」，乘上「倍率」。卡片問 CardDeck，王牌問 BossRules，目標分和獎金問 PitcherTargets。
## 這些數字和這一輪走到哪一步只在這裡改，畫面只拿答案去顯示。

# PITCHER_BEATEN 是過關了，在逛商店，等下一位投手上場。CLEARED 是打贏最後一位，通關。
enum RoundStep { BATTING, ROUND_OVER, PITCHER_BEATEN, CLEARED }

const BASE_COUNT: int = 3
const STRIKE_RESULTS: Array[TimingJudge.SwingResult] = [
	TimingJudge.SwingResult.NO_SWING,
	TimingJudge.SwingResult.TOO_EARLY,
	TimingJudge.SwingResult.TOO_LATE,
]
# 安打往前推幾個壘。四個壘就是繞一圈回本壘。
const HIT_BASE_COUNTS: Dictionary[TimingJudge.SwingResult, int] = {
	TimingJudge.SwingResult.SINGLE: 1,
	TimingJudge.SwingResult.DOUBLE: 2,
	TimingJudge.SwingResult.HOME_RUN: 4,
}
const HIT_POINTS: Dictionary[TimingJudge.SwingResult, int] = {
	TimingJudge.SwingResult.SINGLE: 10,
	TimingJudge.SwingResult.DOUBLE: 20,
	TimingJudge.SwingResult.HOME_RUN: 40,
}
const POINTS_PER_RUN: int = 15
# 連續第幾支全壘打開始算連轟，畫面的大字和語音看這個。
const COMBO_START_STREAK: int = 2
# 開局這次買得起大部分便宜的卡，8 元的要再存。只給 4 元的話，四次有三次什麼都買不了。
const START_MONEY: int = 6

# 現在這一輪的帳。以前換版面會重載打擊畫面，放 static 才不會不見；現在不重載了，先照舊留著。
static var current_game: GameFlow = null

var round_step: RoundStep = RoundStep.BATTING
var score: int = 0
var money: int = START_MONEY
# 上一次過關領了多少錢，商店要寫。
var last_earned_money: int = 0
var card_deck: CardDeck = CardDeck.new()
# 決定四局的王牌是誰，畫面開局時抽。
var boss_roll: int = 0
# 第幾位投手，0 是第一位。後面兩個是對這一位拿了幾分、他投了幾球（界外球不算）。
var pitcher_order: int = 0
var pitcher_score: int = 0
var pitcher_pitch_count: int = 0
# 這位投手被打中幾次特殊球、幾支全壘打。
var pitcher_special_hit_count: int = 0
var pitcher_home_run_count: int = 0
# 上一支安打的「分數」和「倍率」，沒打中是 0。
var last_points: int = 0
var last_multiplier: float = 0.0
# 上一支安打之後漏了幾球。
var miss_count: int = 0
# 這一輪打完幾球。球要多快看這個數字（PitchPath.calc_speed_scale）。
var pitch_count: int = 0
# 全壘打也是安打，兩邊都會加。
var hit_count: int = 0
var home_run_count: int = 0
# 跑回本壘幾個人，成就的「分」看這個。
var run_count: int = 0
var home_run_streak: int = 0
var hit_streak: int = 0
# 下面幾個只給結算頁的成就看，不影響怎麼打。
var best_home_run_streak: int = 0
var best_hit_streak: int = 0
var best_hit_score: int = 0
var grand_slam_count: int = 0
var special_hit_count: int = 0
var sky_hit_count: int = 0
# 一壘、二壘、三壘有沒有人。
var is_base_occupied: Array[bool] = [false, false, false]


static func start_new_game(new_boss_roll: int = 0) -> GameFlow:
	current_game = GameFlow.new()
	current_game.boss_roll = new_boss_roll
	return current_game


# 連轟到第幾支。還沒連起來（不到 2 支）回 0。
func get_combo_count() -> int:
	return home_run_streak if home_run_streak >= COMBO_START_STREAK else 0


func get_target_score() -> int:
	return PitcherTargets.calc_target_score(pitcher_order)


# 現在這位投手是不是王牌。不是就回 NONE。
func get_boss() -> BossRules.Boss:
	if not BossRules.is_boss_order(pitcher_order):
		return BossRules.Boss.NONE
	return BossRules.calc_inning_boss(pitcher_order, boss_roll)


# 下一球照哪一條王牌規則。冠軍會中途換。
func get_rule() -> BossRules.Boss:
	return BossRules.calc_rule(get_boss(), pitcher_pitch_count)


func get_sealed_slot() -> int:
	return BossRules.calc_sealed_slot(get_rule(), pitcher_pitch_count, card_deck.held_cards.size())


func get_pitches_left() -> int:
	return BossRules.get_pitch_limit(get_boss()) - pitcher_pitch_count


func is_finished() -> bool:
	return round_step == RoundStep.ROUND_OVER or round_step == RoundStep.CLEARED


# 商店接下來要招呼的是第幾位投手。開局還沒打就是第一位。
func get_next_pitcher_order() -> int:
	return pitcher_order + 1 if round_step == RoundStep.PITCHER_BEATEN else pitcher_order


# 開局還沒投球，或剛過關，才買得了、賣得了。
func is_shop_open() -> bool:
	return round_step == RoundStep.PITCHER_BEATEN or pitch_count == 0


func can_buy(card: CardDeck.Card) -> bool:
	return (
		is_shop_open()
		and money >= CardDeck.CARD_PRICES[card]
		and card_deck.held_cards.size() < CardDeck.SLOT_COUNT
		and not card_deck.held_cards.has(card)
	)


func buy_card(card: CardDeck.Card) -> void:
	if not can_buy(card):
		push_error("GameFlow.buy_card：現在買不了這張卡（%d），不算" % card)
		return
	money -= CardDeck.CARD_PRICES[card]
	card_deck.held_cards.append(card)


func sell_card(card: CardDeck.Card) -> void:
	if not is_shop_open() or not card_deck.held_cards.has(card):
		push_error("GameFlow.sell_card：現在賣不了這張卡（%d），不算" % card)
		return
	card_deck.held_cards.erase(card)
	money += CardDeck.get_sell_price(card)


# 壘包、連續安打都留著帶去打下一位。
func start_next_pitcher() -> void:
	if round_step != RoundStep.PITCHER_BEATEN:
		push_error("GameFlow.start_next_pitcher：這位投手還沒打過，不換人")
		return
	pitcher_order += 1
	pitcher_score = 0
	pitcher_pitch_count = 0
	pitcher_special_hit_count = 0
	pitcher_home_run_count = 0
	round_step = RoundStep.BATTING


# 通關後想繼續：第 12 位的錢這時候才領，然後照平常進商店。回傳同一本帳。
func start_endless() -> GameFlow:
	if round_step == RoundStep.CLEARED:
		_beat_pitcher()
	else:
		push_error("GameFlow.start_endless：還沒通關，不能打無盡")
	return self


# 記一球的結果，回傳這一球得幾分。這一輪已經結束、或結果不認得，都不動帳、回 0 分。
# 是不是特殊球由打擊畫面問 PitchPath 再傳進來，這裡只記數。
func record_swing(outcome: TimingJudge.SwingOutcome, is_special_pitch: bool = false) -> int:
	if not _is_swing_recordable(outcome):
		return 0
	last_points = 0
	last_multiplier = 0.0
	if outcome.result == TimingJudge.SwingResult.FOUL:
		return 0
	var gained_score := 0
	if outcome.result in STRIKE_RESULTS:
		home_run_streak = 0
		hit_streak = 0
		miss_count += 1
	else:
		gained_score = _record_hit(outcome.result, is_special_pitch)
	pitch_count += 1
	pitcher_pitch_count += 1
	score += gained_score
	pitcher_score += gained_score
	best_hit_score = maxi(best_hit_score, gained_score)
	_update_round_step()
	return gained_score


# 全壘打打中天上飛過的東西：撿到錢。分數、壘包、球數都不動。
func record_sky_hit(bonus_money: int) -> void:
	if bonus_money <= 0:
		push_error("GameFlow.record_sky_hit：獎金不合法（%d），不算" % bonus_money)
		return
	sky_hit_count += 1
	money += bonus_money


func _is_swing_recordable(outcome: TimingJudge.SwingOutcome) -> bool:
	if round_step != RoundStep.BATTING:
		push_error("GameFlow.record_swing：這一輪已經結束，這一球不算")
		return false
	if outcome == null:
		push_error("GameFlow.record_swing：沒有拿到判定結果，這一球不算")
		return false
	var is_known := (
		outcome.result in STRIKE_RESULTS
		or outcome.result == TimingJudge.SwingResult.FOUL
		or HIT_BASE_COUNTS.has(outcome.result)
	)
	if not is_known:
		push_error("GameFlow.record_swing：不認得的判定結果（%d），這一球不算" % outcome.result)
	return is_known


# 最後一球剛好達標算過關，所以先看分數再看球數。
func _update_round_step() -> void:
	if pitcher_score >= get_target_score():
		if pitcher_order == PitcherTargets.TARGETS.size() - 1:
			round_step = RoundStep.CLEARED
		else:
			_beat_pitcher()
	elif get_pitches_left() <= 0:
		round_step = RoundStep.ROUND_OVER


func _beat_pitcher() -> void:
	round_step = RoundStep.PITCHER_BEATEN
	last_earned_money = PitcherTargets.calc_win_money(get_pitches_left(), pitcher_order, money)
	money += last_earned_money


func _record_hit(result: TimingJudge.SwingResult, is_special_pitch: bool) -> int:
	var state := CardDeck.HitState.new()
	state.is_home_run = result == TimingJudge.SwingResult.HOME_RUN
	state.is_double = result == TimingJudge.SwingResult.DOUBLE
	state.is_special_pitch = is_special_pitch
	state.runner_count = is_base_occupied.count(true)
	state.run_count = _advance_runners(HIT_BASE_COUNTS[result])
	state.base_points = HIT_POINTS[result] + state.run_count * POINTS_PER_RUN
	state.miss_count = miss_count
	state.thrown_count = pitcher_pitch_count
	state.pitches_left = get_pitches_left()
	state.beaten_count = pitcher_order
	state.sealed_slot = get_sealed_slot()
	_count_hit(state)
	state.hit_streak = hit_streak
	state.home_run_streak = home_run_streak
	state.special_hit_count = pitcher_special_hit_count
	state.home_run_count = pitcher_home_run_count
	if BossRules.is_hit_blocked(get_rule(), result):
		return 0
	last_points = card_deck.calc_points(state)
	last_multiplier = card_deck.calc_multiplier(state)
	return roundi(last_points * last_multiplier)


func _count_hit(state: CardDeck.HitState) -> void:
	hit_count += 1
	hit_streak += 1
	best_hit_streak = maxi(best_hit_streak, hit_streak)
	run_count += state.run_count
	miss_count = 0
	if state.is_special_pitch:
		special_hit_count += 1
		pitcher_special_hit_count += 1
	if not state.is_home_run:
		home_run_streak = 0
		return
	home_run_count += 1
	pitcher_home_run_count += 1
	home_run_streak += 1
	best_home_run_streak = maxi(best_home_run_streak, home_run_streak)
	if state.runner_count == BASE_COUNT:
		grand_slam_count += 1


# 打者當成站在一壘前一格的跑者，跟壘上的人一起往前 base_count 個壘。回傳有幾個人回到本壘。
func _advance_runners(base_count: int) -> int:
	var home_count := 0
	var next_bases: Array[bool] = []
	next_bases.resize(BASE_COUNT)
	for base_index in range(-1, BASE_COUNT):
		if base_index >= 0 and not is_base_occupied[base_index]:
			continue
		if base_index + base_count >= BASE_COUNT:
			home_count += 1
		else:
			next_bases[base_index + base_count] = true
	is_base_occupied = next_bases
	return home_count
