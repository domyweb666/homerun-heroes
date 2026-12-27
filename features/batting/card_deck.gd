class_name CardDeck
extends RefCounted
## 手上的戰術卡（規格在 .vibe/計畫覆誦-比分制.md 第四段，多米 2026-12-24 同意）。
## 三條規則：會多得分或有倍率的卡，一位投手最多發動幾次寫在 CardTable.PITCHER_LIMITS，或拿球數來換；
## 倍率只乘這一球打出來的分，好幾張一起發動用加的不連乘（多米 2026-12-28 放寬）；不准加寬判定。
## 只做計算：打得怎樣由 GameFlow 傳進來，抽牌的亂數由畫面先洗好，壘包、得分、錢、球數由 GameFlow 管。
## 每張卡多少錢、多幾分、乘幾倍、最多幾次在 CardTable，卡片上的字在 CardText。

# 卡片做哪一種事，畫面照這個上色。
enum Kind { SCORE, RUNNER, PITCH, MONEY, MULTIPLIER }
enum Card {
	SOLO,
	GRAND_SLAM,
	LEADOFF,
	NEMESIS,
	COUNTER,
	EXTRA_BASE,
	FAST_LEGS,
	TRIPLE,
	PINCH_RUNNER,
	OVERTIME,
	GOOD_EYE,
	PIGGY_BANK,
	VETERAN,
	BATTERY,
	SCORING_POSITION,
	KEEP_RUNNERS,
	STREAK,
	STEAL,
	GAMBLE,
	FINALE,
	MOBILE_SQUAD,
	FULL_HAND,
	CLEANUP,
	BIG_RALLY,
	LAST_STAND,
}

const SLOT_COUNT: int = 5
const OFFER_COUNT: int = 3
const NO_SLOT: int = -1
const PIGGY_BANK_MONEY: int = 1
const BATTERY_HOME_RUN_COUNT: int = 3
const STREAK_HIT_COUNT: int = 3
const BIG_RALLY_RUNNER_COUNT: int = 2

var held_cards: Array[Card] = []
# 對現在這位投手，每張卡發動過幾次。
var _used_counts: Dictionary[Card, int] = {}


# 一球打完那一刻的狀況，由 GameFlow 填。鐵壁擋掉的一壘安打和界外球不會問到這裡。
class SwingState:
	extends RefCounted
	var result: TimingJudge.SwingResult = TimingJudge.SwingResult.NO_SWING
	var is_special_pitch: bool = false
	# 打之前壘上有幾個人。
	var runner_count: int = 0
	# 上一支安打之後漏了幾球，這一球不算。
	var miss_count: int = 0
	# 連續第幾支安打、對這位投手的第幾支全壘打，這一球也算。
	var hit_streak: int = 0
	var home_run_count: int = 0
	# 還剩幾球，這一球也算。
	var pitches_left: int = 0
	# 手上第幾張被王牌封住，沒有就是 NO_SLOT。
	var sealed_slot: int = NO_SLOT


static func get_sell_price(card: Card) -> int:
	return CardTable.CARD_PRICES[card] / 2


# 這一球卡片多給幾分。ball_score 是沒算卡片之前打出來的分，倍率只乘它，不乘卡片加的分，乘完無條件捨去。
static func calc_bonus_score(fired_cards: Array[Card], ball_score: int) -> int:
	var bonus_score := ball_score * calc_extra_percent(fired_cards) / CardTable.FULL_PERCENT
	for card in fired_cards:
		bonus_score += CardTable.SCORE_BONUSES.get(card, 0)
	return bonus_score


# 倍率比原本多百分之幾。好幾張一起發動，多出來的加起來：×2 和 ×1.5 是多 100 + 50，也就是 ×2.5。
static func calc_extra_percent(fired_cards: Array[Card]) -> int:
	var extra_percent := 0
	for card in fired_cards:
		if CardTable.MULTIPLIER_PERCENTS.has(card):
			extra_percent += CardTable.MULTIPLIER_PERCENTS[card] - CardTable.FULL_PERCENT
	return extra_percent


static func calc_extra_runner_steps(fired_cards: Array[Card]) -> int:
	var extra_steps := 0
	for card in fired_cards:
		extra_steps += CardTable.RUNNER_STEPS.get(card, 0)
	return extra_steps


# 每個人跑到哪個壘，0 是一壘，超過三壘就是回本壘。打者當成站在一壘前一格的跑者，漏球時走 0 個壘，留在原地。
static func calc_runner_stops(
	is_base_occupied: Array[bool], hit_steps: int, fired_cards: Array[Card]
) -> Array[int]:
	var stops: Array[int] = [hit_steps + int(fired_cards.has(Card.TRIPLE)) - 1]
	var runner_steps := hit_steps + calc_extra_runner_steps(fired_cards)
	for base_index in is_base_occupied.size():
		if is_base_occupied[base_index]:
			stops.append(base_index + runner_steps)
	return stops


# 從洗好的卡裡挑要擺的。剛擺過的排最後，別的卡不夠才輪到它們。還是不夠就有幾張給幾張。
static func pick_offers(shuffled_cards: Array[Card], old_offers: Array[Card]) -> Array[Card]:
	var offers := shuffled_cards.filter(func(card: Card) -> bool: return not old_offers.has(card))
	offers.append_array(shuffled_cards.filter(old_offers.has))
	return offers.slice(0, OFFER_COUNT)


# 還有空格，而且手上沒有同一張。
func can_add(card: Card) -> bool:
	return held_cards.size() < SLOT_COUNT and not held_cards.has(card)


func get_unheld_cards() -> Array[Card]:
	var unheld_cards: Array[Card] = []
	for card: Card in Card.values():
		if not held_cards.has(card):
			unheld_cards.append(card)
	return unheld_cards


# 在手上，而且沒被封住。
func is_working(card: Card, sealed_slot: int) -> bool:
	var slot := held_cards.find(card)
	return slot != NO_SLOT and slot != sealed_slot


# 換一位投手，每張卡的次數重新算。
func reset_used_counts() -> void:
	_used_counts.clear()


# 這一球發動了哪幾張，照手上的順序。發動的都記一次。
func fire_cards(state: SwingState) -> Array[Card]:
	var fired_cards: Array[Card] = []
	var ready_cards := _calc_ready_cards(state)
	for card in held_cards:
		var used_count: int = _used_counts.get(card, 0)
		var is_used_up := (
			CardTable.PITCHER_LIMITS.has(card) and used_count >= CardTable.PITCHER_LIMITS[card]
		)
		if is_used_up or not is_working(card, state.sealed_slot):
			continue
		if ready_cards.get(card, false):
			_used_counts[card] = used_count + 1
			fired_cards.append(card)
	return fired_cards


# 開打就先拿幾分。
func calc_opening_score(beaten_boss_count: int, sealed_slot: int) -> int:
	var opening_score := 0
	if is_working(Card.VETERAN, sealed_slot):
		var counted_boss_count := mini(beaten_boss_count, CardTable.PITCHER_LIMITS[Card.VETERAN])
		opening_score += CardTable.SCORE_BONUSES[Card.VETERAN] * counted_boss_count
	if is_working(Card.MOBILE_SQUAD, sealed_slot):
		var runner_card_count := _count_working_cards(Kind.RUNNER, sealed_slot)
		opening_score += CardTable.SCORE_BONUSES[Card.MOBILE_SQUAD] * runner_card_count
	return opening_score


func find_opening_bases(sealed_slot: int) -> Array[int]:
	var opening_bases: Array[int] = []
	for card: Card in CardTable.OPENING_BASES:
		if is_working(card, sealed_slot):
			opening_bases.append(CardTable.OPENING_BASES[card])
	return opening_bases


# 這位投手多投幾球，負的是少投。
func calc_bonus_pitch_count(sealed_slot: int) -> int:
	var bonus_count := 0
	for card: Card in CardTable.PITCH_BONUSES:
		# 全到齊要手上滿了才算。別張被封住的卡還佔著格子，照樣算到齊。
		if card == Card.FULL_HAND and held_cards.size() < SLOT_COUNT:
			continue
		if is_working(card, sealed_slot):
			bonus_count += CardTable.PITCH_BONUSES[card]
	return bonus_count


# 過關多領幾元。
func calc_bonus_money(sealed_slot: int) -> int:
	return PIGGY_BANK_MONEY if is_working(Card.PIGGY_BANK, sealed_slot) else 0


# 哪些卡的條件到了。沒列到的是沒到，或跟揮棒無關。
func _calc_ready_cards(state: SwingState) -> Dictionary[Card, bool]:
	var has_runner := state.runner_count > 0
	if state.result in GameFlow.STRIKE_RESULTS:
		return {Card.GOOD_EYE: true, Card.STEAL: has_runner}
	var is_double := state.result == TimingJudge.SwingResult.DOUBLE
	var is_home_run := state.result == TimingJudge.SwingResult.HOME_RUN
	return {
		Card.SOLO: is_home_run and not has_runner,
		Card.GRAND_SLAM: is_home_run and state.runner_count == GameFlow.BASE_COUNT,
		Card.LEADOFF: true,
		Card.NEMESIS: state.is_special_pitch,
		Card.COUNTER: state.miss_count > 0,
		Card.EXTRA_BASE: is_double,
		Card.FAST_LEGS: state.result == TimingJudge.SwingResult.SINGLE and has_runner,
		Card.TRIPLE: is_double,
		Card.BATTERY: is_home_run and state.home_run_count >= BATTERY_HOME_RUN_COUNT,
		Card.STREAK: state.hit_streak >= STREAK_HIT_COUNT,
		Card.GAMBLE: is_home_run,
		Card.FINALE: state.pitches_left == 1,
		Card.CLEANUP: is_home_run and state.home_run_count == 1,
		Card.BIG_RALLY: state.runner_count >= BIG_RALLY_RUNNER_COUNT,
		Card.LAST_STAND: true,
	}


# 手上有幾張這一種的卡，被封住的不算。
func _count_working_cards(kind: Kind, sealed_slot: int) -> int:
	var card_count := 0
	for card in held_cards:
		card_count += int(CardTable.CARD_KINDS[card] == kind and is_working(card, sealed_slot))
	return card_count
