class_name CardDeck
extends RefCounted
## 手上的戰術卡（規格在 .vibe/計畫覆誦-比分制.md 第四段，多米 2026-12-24 同意）。
## 三條規則：只加減整數，沒有倍率；會多得分的卡，一位投手最多發動幾次寫在 PITCHER_LIMITS；不准加寬判定。
## 只做計算：打得怎樣由 GameFlow 傳進來，抽牌的亂數由畫面先洗好，壘包、得分、錢、球數由 GameFlow 管。卡片上的字在 CardText。

# 卡片做哪一種事，畫面照這個上色。
enum Kind { SCORE, RUNNER, PITCH, MONEY }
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
}

const SLOT_COUNT: int = 5
const OFFER_COUNT: int = 3
const NO_SLOT: int = -1
const CARD_KINDS: Dictionary[Card, Kind] = {
	Card.SOLO: Kind.SCORE,
	Card.GRAND_SLAM: Kind.SCORE,
	Card.LEADOFF: Kind.SCORE,
	Card.NEMESIS: Kind.SCORE,
	Card.COUNTER: Kind.SCORE,
	Card.EXTRA_BASE: Kind.SCORE,
	Card.FAST_LEGS: Kind.RUNNER,
	Card.TRIPLE: Kind.RUNNER,
	Card.PINCH_RUNNER: Kind.RUNNER,
	Card.OVERTIME: Kind.PITCH,
	Card.GOOD_EYE: Kind.PITCH,
	Card.PIGGY_BANK: Kind.MONEY,
	Card.VETERAN: Kind.SCORE,
	Card.BATTERY: Kind.SCORE,
	Card.SCORING_POSITION: Kind.RUNNER,
	Card.KEEP_RUNNERS: Kind.RUNNER,
	Card.STREAK: Kind.SCORE,
	Card.STEAL: Kind.RUNNER,
	Card.GAMBLE: Kind.PITCH,
	Card.FINALE: Kind.SCORE,
}
# 用 art/arena/tools/score_rate.gd 調的（2026-12-24 晚，分數制）：剩幾球領幾元之後錢變多，價錢跟著漲，守住平均買得起一兩張。
# 快腿、三壘手、盜壘幫得少，便宜才有人買。最低 2 元，賣掉才拿得回 1 元。
const CARD_PRICES: Dictionary[Card, int] = {
	Card.SOLO: 7,
	Card.GRAND_SLAM: 3,
	Card.LEADOFF: 8,
	Card.NEMESIS: 9,
	Card.COUNTER: 10,
	Card.EXTRA_BASE: 8,
	Card.FAST_LEGS: 2,
	Card.TRIPLE: 2,
	Card.PINCH_RUNNER: 8,
	Card.OVERTIME: 12,
	Card.GOOD_EYE: 10,
	Card.PIGGY_BANK: 6,
	Card.VETERAN: 9,
	Card.BATTERY: 7,
	Card.SCORING_POSITION: 8,
	Card.KEEP_RUNNERS: 4,
	Card.STREAK: 8,
	Card.STEAL: 2,
	Card.GAMBLE: 4,
	Card.FINALE: 7,
}
# 發動一次多幾分。大多是 15 分，跟跑回本壘一個人一樣多。老將是每打贏一位王牌多幾分。
# 下面三張是 2026-12-24 晚用模擬改的。反擊給 20 分，常漏球的人靠它追。豪賭少投 2 球，要 20 分才補得回來。
# 滿貫很少遇得到，所以一次給很多，但超過 40 分，跟留壘、豪賭一起拿就有機會一球過關（守 1% 以下）。
const SCORE_BONUSES: Dictionary[Card, int] = {
	Card.SOLO: 15,
	Card.GRAND_SLAM: 40,
	Card.LEADOFF: 15,
	Card.NEMESIS: 15,
	Card.COUNTER: 20,
	Card.EXTRA_BASE: 15,
	Card.VETERAN: 15,
	Card.BATTERY: 15,
	Card.STREAK: 15,
	Card.GAMBLE: 20,
	Card.FINALE: 15,
}
# 對同一位投手最多發動幾次。會多得分的卡一定要列在這裡，不然高手會越疊越多；沒列的不限次數。
# 護欄：高手五張疊滿，一位投手靠卡片平均不多拿超過 120 分（2026-12-24 晚量到 108 分）。
# 老將一開打就算完，這裡是最多算幾位王牌。得分的卡大多只給 1 次：給 2 次的話，高手約八成都抱著同樣那幾張。
const PITCHER_LIMITS: Dictionary[Card, int] = {
	Card.SOLO: 1,
	Card.GRAND_SLAM: 1,
	Card.LEADOFF: 1,
	Card.NEMESIS: 1,
	Card.COUNTER: 2,
	Card.EXTRA_BASE: 1,
	Card.GOOD_EYE: 2,
	Card.VETERAN: 1,
	Card.BATTERY: 1,
	Card.STREAK: 1,
	Card.STEAL: 4,
	Card.GAMBLE: 4,
	Card.FINALE: 1,
}
# 每位投手多投幾球，負的是少投。
const PITCH_BONUSES: Dictionary[Card, int] = {
	Card.OVERTIME: 1,
	Card.GAMBLE: -2,
}
# 發動時，壘上的人多跑幾個壘。
const RUNNER_STEPS: Dictionary[Card, int] = {
	Card.FAST_LEGS: 1,
	Card.TRIPLE: 1,
	Card.STEAL: 1,
}
# 每位投手開打時哪個壘有人，0 是一壘。
const OPENING_BASES: Dictionary[Card, int] = {
	Card.PINCH_RUNNER: 0,
	Card.SCORING_POSITION: 1,
}
const PIGGY_BANK_MONEY: int = 1
const BATTERY_HOME_RUN_COUNT: int = 3
const STREAK_HIT_COUNT: int = 3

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
	return CARD_PRICES[card] / 2


static func calc_bonus_score(fired_cards: Array[Card]) -> int:
	var bonus_score := 0
	for card in fired_cards:
		bonus_score += SCORE_BONUSES.get(card, 0)
	return bonus_score


static func calc_extra_runner_steps(fired_cards: Array[Card]) -> int:
	var extra_steps := 0
	for card in fired_cards:
		extra_steps += RUNNER_STEPS.get(card, 0)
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
		var is_used_up := PITCHER_LIMITS.has(card) and used_count >= PITCHER_LIMITS[card]
		if is_used_up or not is_working(card, state.sealed_slot):
			continue
		if ready_cards.get(card, false):
			_used_counts[card] = used_count + 1
			fired_cards.append(card)
	return fired_cards


# 開打就先拿幾分。
func calc_opening_score(beaten_boss_count: int, sealed_slot: int) -> int:
	if not is_working(Card.VETERAN, sealed_slot):
		return 0
	return SCORE_BONUSES[Card.VETERAN] * mini(beaten_boss_count, PITCHER_LIMITS[Card.VETERAN])


func find_opening_bases(sealed_slot: int) -> Array[int]:
	var opening_bases: Array[int] = []
	for card: Card in OPENING_BASES:
		if is_working(card, sealed_slot):
			opening_bases.append(OPENING_BASES[card])
	return opening_bases


# 這位投手多投幾球，負的是少投。
func calc_bonus_pitch_count(sealed_slot: int) -> int:
	var bonus_count := 0
	for card: Card in PITCH_BONUSES:
		if is_working(card, sealed_slot):
			bonus_count += PITCH_BONUSES[card]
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
	}
