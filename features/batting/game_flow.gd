class_name GameFlow
extends RefCounted
## 一輪的帳：投手、得分、錢、壘包、投了幾球（規格在 .vibe/計畫覆誦-比分制.md，多米 2026-12-24 同意）。
## 三位投手一局，第三位是王牌，一共四局。每位投的球數有限，拿滿目標分就過關、領錢、進商店；打贏第 12 位就通關，想繼續就打無盡。
## 漏球只浪費一球，沒有三振，界外球當沒發生。分數問 PitcherTargets，卡片問 CardDeck，王牌問 BossRules，球種問 PitchBrain。帳只在這裡改。

# PITCHER_BEATEN 是過關了，在逛商店，等下一位投手上場。CLEARED 是打贏最後一位，通關。
enum RoundStep { BATTING, ROUND_OVER, PITCHER_BEATEN, CLEARED }

const BASE_COUNT: int = 3
const STRIKE_RESULTS: Array[TimingJudge.SwingResult] = [
	TimingJudge.SwingResult.NO_SWING,
	TimingJudge.SwingResult.TOO_EARLY,
	TimingJudge.SwingResult.TOO_LATE,
]
# 連續第幾支全壘打開始算連轟，加分、畫面的大字和語音看這個。
const COMBO_START_STREAK: int = 2
# 開局就有，打贏第一位、第一次進商店時才用得到。
const START_MONEY: int = 12

# 現在這一輪的帳。以前換版面會重載打擊畫面，放 static 才不會不見；現在不重載了，先照舊留著。
static var current_game: GameFlow = null

var round_step: RoundStep = RoundStep.BATTING
var score: int = 0
var money: int = START_MONEY
# 上一次過關領了多少錢，商店要寫。
var last_earned_money: int = 0
# 這次進店換過幾批卡，越換越貴。中途存檔記的是剛進店那一刻，一定是 0，所以不用存。
var shop_refresh_count: int = 0
var card_deck: CardDeck = CardDeck.new()
var pitch_brain: PitchBrain = PitchBrain.new()
# 決定四局的王牌是誰，畫面開局時抽。接著是第幾位投手（0 是第一位），和對這一位拿了幾分、他投了幾球（界外球不算）、卡片讓他多投幾球（負的是少投）、被打幾支全壘打、現在連續幾支（換投手就從頭算）。
var boss_roll: int = 0
var pitcher_order: int = 0
var pitcher_score: int = 0
var pitcher_pitch_count: int = 0
var pitcher_bonus_pitch_count: int = 0
var pitcher_home_run_count: int = 0
var pitcher_home_run_streak: int = 0
# 上一球跑回本壘幾人、卡片多給幾分（加的和乘出來的）、連轟多給幾分、發動了哪幾張卡、有沒有人被牽制王抓走，畫面要秀。
var last_run_count: int = 0
var last_bonus_score: int = 0
var last_streak_score: int = 0
var last_fired_cards: Array[CardDeck.Card] = []
var has_picked_off: bool = false
# 上一支安打之後漏了幾球，和這一輪打完幾球。球要多快看後面這個（PitchSpeed.calc_speed_scale）。
var miss_count: int = 0
var pitch_count: int = 0
# 全壘打也是安打，兩邊都會加。第三個是這一輪的打點：跑回本壘幾個人，跟分數分開記，成就看這個。
var hit_count: int = 0
var home_run_count: int = 0
var run_count: int = 0
var home_run_streak: int = 0
var hit_streak: int = 0
# 下面幾個只給結算頁的成就看，不影響怎麼打。
var best_home_run_streak: int = 0
var best_hit_streak: int = 0
var best_hit_score: int = 0
var grand_slam_count: int = 0
var special_hit_count: int = 0
# 一壘、二壘、三壘有沒有人。
var is_base_occupied: Array[bool] = [false, false, false]


static func start_new_game(new_boss_roll: int = 0) -> GameFlow:
	current_game = GameFlow.new()
	current_game.boss_roll = new_boss_roll
	return current_game


# 對這位投手連轟到第幾支，跟加分看同一個數字。還沒連起來（不到 2 支）回 0。
func get_combo_count() -> int:
	return pitcher_home_run_streak if pitcher_home_run_streak >= COMBO_START_STREAK else 0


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
	return BossRules.get_pitch_limit(get_boss()) + pitcher_bonus_pitch_count - pitcher_pitch_count


func is_finished() -> bool:
	return round_step == RoundStep.ROUND_OVER or round_step == RoundStep.CLEARED


# 商店要招呼的是第幾位投手。還沒過關就是現在這一位。
func get_next_pitcher_order() -> int:
	return pitcher_order + 1 if round_step == RoundStep.PITCHER_BEATEN else pitcher_order


# 剛過關才買得了、賣得了。
func is_shop_open() -> bool:
	return round_step == RoundStep.PITCHER_BEATEN


func can_buy(card: CardDeck.Card) -> bool:
	return is_shop_open() and money >= CardTable.CARD_PRICES[card] and card_deck.can_add(card)


func buy_card(card: CardDeck.Card) -> void:
	if not can_buy(card):
		push_error("GameFlow.buy_card：現在買不了這張卡（%d），不算" % card)
		return
	money -= CardTable.CARD_PRICES[card]
	card_deck.held_cards.append(card)


func sell_card(card: CardDeck.Card) -> void:
	if not is_shop_open() or not card_deck.held_cards.has(card):
		push_error("GameFlow.sell_card：現在賣不了這張卡（%d），不算" % card)
		return
	card_deck.held_cards.erase(card)
	money += CardDeck.get_sell_price(card)


func get_refresh_money() -> int:
	return PitcherTargets.calc_refresh_money(shop_refresh_count)


func can_refresh_shop() -> bool:
	return is_shop_open() and money >= get_refresh_money()


# 只管扣錢和記下換過幾次，換成哪三張由商店畫面抽。
func refresh_shop() -> void:
	if not can_refresh_shop():
		push_error("GameFlow.refresh_shop：現在不能換一批卡，不算")
		return
	money -= get_refresh_money()
	shop_refresh_count += 1


# 壘包清空，連續安打留著帶去打下一位。
func start_next_pitcher() -> void:
	if round_step != RoundStep.PITCHER_BEATEN:
		push_error("GameFlow.start_next_pitcher：這位投手還沒打過，不換人")
		return
	pitcher_order += 1
	round_step = RoundStep.BATTING
	_open_pitcher()


# 通關後想繼續：第 12 位的錢這時候才領，然後照平常進商店。回傳同一本帳。
func start_endless() -> GameFlow:
	if round_step == RoundStep.CLEARED:
		_beat_pitcher()
	else:
		push_error("GameFlow.start_endless：還沒通關，不能打無盡")
	return self


# 記一球的結果，回傳這一球得幾分。這一輪已經結束、或結果不認得，都不動帳、回 0 分。是不是特殊球由打擊畫面問 PitchPath 再傳進來。
func record_swing(outcome: TimingJudge.SwingOutcome, is_special_pitch: bool = false) -> int:
	if not _is_swing_recordable(outcome):
		return 0
	last_run_count = 0
	last_bonus_score = 0
	last_streak_score = 0
	last_fired_cards = []
	has_picked_off = false
	if outcome.result == TimingJudge.SwingResult.FOUL:
		return 0
	var gained_score := 0
	# 鐵壁擋掉的安打只扣球數：沒有分，不算安打也不算漏球，連續的紀錄不動。
	if not BossRules.is_hit_blocked(get_rule(), outcome.result):
		gained_score = _play_ball(outcome.result, is_special_pitch)
	pitch_count += 1
	var old_thrown_count := pitcher_pitch_count
	pitcher_pitch_count += int(not last_fired_cards.has(CardDeck.Card.GOOD_EYE))
	score += gained_score
	pitcher_score += gained_score
	best_hit_score = maxi(best_hit_score, gained_score)
	_update_round_step()
	# 牽制排在得分和過關後面，才不會動到這一球的分數。過關或投完的那一球不用牽制。
	var is_due := BossRules.is_pickoff_due(get_rule(), old_thrown_count, pitcher_pitch_count)
	has_picked_off = is_due and round_step == RoundStep.BATTING and is_base_occupied.has(true)
	if has_picked_off:
		is_base_occupied[is_base_occupied.rfind(true)] = false
	return gained_score


func _is_swing_recordable(outcome: TimingJudge.SwingOutcome) -> bool:
	if round_step != RoundStep.BATTING:
		push_error("GameFlow.record_swing：這一輪已經結束，這一球不算")
		return false
	if outcome == null:
		push_error("GameFlow.record_swing：沒有拿到判定結果，這一球不算")
		return false
	var is_hit := PitcherTargets.HIT_BASE_COUNTS.has(outcome.result)
	var is_ball_played := is_hit or outcome.result in STRIKE_RESULTS
	if not is_ball_played and outcome.result != TimingJudge.SwingResult.FOUL:
		push_error("GameFlow.record_swing：不認得的判定結果（%d），這一球不算" % outcome.result)
		return false
	return true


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
	shop_refresh_count = 0
	last_earned_money = PitcherTargets.calc_win_money(
		get_pitches_left(), pitcher_order, money, pitcher_home_run_count
	)
	last_earned_money += card_deck.calc_bonus_money(get_sealed_slot())
	money += last_earned_money


# 第二位起，一位投手開打那一刻的帳。第一位手上還沒有卡，照最上面的起始值開打。這時被封住的卡，開打的效果整位都沒有；開打之後才輪到封它，也不收回。
func _open_pitcher() -> void:
	pitcher_pitch_count = 0
	pitcher_home_run_count = 0
	pitcher_home_run_streak = 0
	card_deck.reset_used_counts()
	var sealed_slot := get_sealed_slot()
	pitcher_bonus_pitch_count = card_deck.calc_bonus_pitch_count(sealed_slot)
	pitcher_score = card_deck.calc_opening_score(BossRules.calc_inning(pitcher_order), sealed_slot)
	score += pitcher_score
	if not card_deck.is_working(CardDeck.Card.KEEP_RUNNERS, sealed_slot):
		is_base_occupied.fill(false)
	for base_index in card_deck.find_opening_bases(sealed_slot):
		is_base_occupied[base_index] = true


# 回傳得幾分。卡片看的是跑壘之前的壘包，所以先填好狀況再跑。
func _play_ball(result: TimingJudge.SwingResult, is_special_pitch: bool) -> int:
	var state := CardDeck.SwingState.new()
	state.result = result
	state.is_special_pitch = is_special_pitch
	state.runner_count = is_base_occupied.count(true)
	state.miss_count = miss_count
	state.pitches_left = get_pitches_left()
	state.sealed_slot = get_sealed_slot()
	if result in STRIKE_RESULTS:
		home_run_streak = 0
		pitcher_home_run_streak = 0
		hit_streak = 0
		miss_count += 1
	else:
		_count_hit(state)
	state.hit_streak = hit_streak
	state.home_run_count = pitcher_home_run_count
	last_fired_cards = card_deck.fire_cards(state)
	last_run_count = _advance_runners(PitcherTargets.HIT_BASE_COUNTS.get(result, 0))
	run_count += last_run_count
	var ball_score := PitcherTargets.calc_swing_score(result, last_run_count)
	last_bonus_score = CardDeck.calc_bonus_score(last_fired_cards, ball_score)
	last_streak_score = PitcherTargets.calc_streak_score(pitcher_home_run_streak)
	return ball_score + last_bonus_score + last_streak_score


func _count_hit(state: CardDeck.SwingState) -> void:
	var is_home_run := state.result == TimingJudge.SwingResult.HOME_RUN
	hit_count += 1
	hit_streak += 1
	best_hit_streak = maxi(best_hit_streak, hit_streak)
	miss_count = 0
	special_hit_count += int(state.is_special_pitch)
	home_run_count += int(is_home_run)
	pitcher_home_run_count += int(is_home_run)
	home_run_streak = home_run_streak + 1 if is_home_run else 0
	pitcher_home_run_streak = pitcher_home_run_streak + 1 if is_home_run else 0
	best_home_run_streak = maxi(best_home_run_streak, home_run_streak)
	grand_slam_count += int(is_home_run and state.runner_count == BASE_COUNT)


# 回傳有幾個人回到本壘。
func _advance_runners(hit_steps: int) -> int:
	var stops := CardDeck.calc_runner_stops(is_base_occupied, hit_steps, last_fired_cards)
	for base_index in BASE_COUNT:
		is_base_occupied[base_index] = stops.has(base_index)
	return stops.filter(func(stop: int) -> bool: return stop >= BASE_COUNT).size()
