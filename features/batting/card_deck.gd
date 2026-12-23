class_name CardDeck
extends RefCounted
## 手上的卡（規格在 .vibe/玩法規劃-小丑牌式.md，多米 2026-12-23 同意試作）。
## 一球的得分是「分數 × 倍率」。卡片加分數、加倍率，或把倍率再乘上去。
## 只做計算：打得怎樣由 GameFlow 傳進來，抽牌的亂數由畫面先洗好，錢由 GameFlow 管。卡片上的字在 CardText。

# 卡片做哪一種事，畫面照這個上色。GROW 也是加倍率，只是會越加越多。
enum Kind { POINTS, ADD, GROW, TIMES }
enum Card {
	LEADOFF,
	CONTACT,
	SLUGGER,
	RALLY,
	NEMESIS,
	COACH,
	PATIENCE,
	COLLECTOR,
	CLUTCH,
	HOME_RUN_KING,
	SCORING_POSITION,
	STREAK,
	SOLID,
	EXTRA_BASE,
	TRAFFIC,
	GREETING,
	SOLO,
	COUNTER,
	STRAIGHT,
	EARLY,
	TEAM,
	LONER,
	VETERAN,
	BATTERY,
	FINALE,
	DOUBLE_KING,
	ON_FIRE,
	DECODER,
}

const SLOT_COUNT: int = 5
const OFFER_COUNT: int = 3
const NO_SLOT: int = -1
const CARD_KINDS: Dictionary[Card, Kind] = {
	Card.LEADOFF: Kind.ADD,
	Card.CONTACT: Kind.ADD,
	Card.SLUGGER: Kind.ADD,
	Card.RALLY: Kind.ADD,
	Card.NEMESIS: Kind.ADD,
	Card.COACH: Kind.POINTS,
	Card.PATIENCE: Kind.POINTS,
	Card.COLLECTOR: Kind.GROW,
	Card.CLUTCH: Kind.TIMES,
	Card.HOME_RUN_KING: Kind.TIMES,
	Card.SCORING_POSITION: Kind.TIMES,
	Card.STREAK: Kind.TIMES,
	Card.SOLID: Kind.POINTS,
	Card.EXTRA_BASE: Kind.POINTS,
	Card.TRAFFIC: Kind.POINTS,
	Card.GREETING: Kind.POINTS,
	Card.SOLO: Kind.ADD,
	Card.COUNTER: Kind.ADD,
	Card.STRAIGHT: Kind.ADD,
	Card.EARLY: Kind.ADD,
	Card.TEAM: Kind.ADD,
	Card.LONER: Kind.ADD,
	Card.VETERAN: Kind.GROW,
	Card.BATTERY: Kind.GROW,
	Card.FINALE: Kind.TIMES,
	Card.DOUBLE_KING: Kind.TIMES,
	Card.ON_FIRE: Kind.TIMES,
	Card.DECODER: Kind.TIMES,
}
const CARD_PRICES: Dictionary[Card, int] = {
	Card.LEADOFF: 4,
	Card.CONTACT: 4,
	Card.SLUGGER: 5,
	Card.RALLY: 6,
	Card.NEMESIS: 5,
	Card.COACH: 5,
	Card.PATIENCE: 4,
	Card.COLLECTOR: 7,
	Card.CLUTCH: 6,
	Card.HOME_RUN_KING: 8,
	Card.SCORING_POSITION: 8,
	Card.STREAK: 8,
	Card.SOLID: 4,
	Card.EXTRA_BASE: 4,
	Card.TRAFFIC: 5,
	Card.GREETING: 4,
	Card.SOLO: 4,
	Card.COUNTER: 4,
	Card.STRAIGHT: 4,
	Card.EARLY: 5,
	Card.TEAM: 7,
	Card.LONER: 5,
	Card.VETERAN: 6,
	Card.BATTERY: 7,
	Card.FINALE: 5,
	Card.DOUBLE_KING: 7,
	Card.ON_FIRE: 7,
	Card.DECODER: 7,
}
# 發動一次給多少：加分數的是幾分，加倍率的是加多少，乘的是乘多少。發動幾次看 _calc_trigger_counts。
# 得點圈比別張乘的高，因為要先有兩個人在壘上；一直打全壘打的高手壘上常常沒人。
const CARD_AMOUNTS: Dictionary[Card, float] = {
	Card.LEADOFF: 2.0,
	Card.CONTACT: 6.0,
	Card.SLUGGER: 4.0,
	Card.RALLY: 1.0,
	Card.NEMESIS: 4.0,
	Card.COACH: 20.0,
	Card.PATIENCE: 40.0,
	Card.COLLECTOR: 1.0,
	Card.CLUTCH: 2.0,
	Card.HOME_RUN_KING: 2.0,
	Card.SCORING_POSITION: 3.5,
	Card.STREAK: 2.0,
	Card.SOLID: 20.0,
	Card.EXTRA_BASE: 50.0,
	Card.TRAFFIC: 25.0,
	Card.GREETING: 120.0,
	Card.SOLO: 6.0,
	Card.COUNTER: 8.0,
	Card.STRAIGHT: 6.0,
	Card.EARLY: 7.0,
	Card.TEAM: 1.0,
	Card.LONER: 1.5,
	Card.VETERAN: 0.5,
	Card.BATTERY: 1.5,
	Card.FINALE: 4.0,
	Card.DOUBLE_KING: 3.0,
	Card.ON_FIRE: 1.5,
	Card.DECODER: 1.5,
}
# 連續安打每多一支，倍率加這麼多。這是沒有卡片也有的。
const CHAIN_MULTIPLIER_STEP: float = 0.5
# 最多加到這裡，也就是第 5 支。連續安打換投手也不斷，高手能連二三十支，沒有上限的話買什麼卡都會過。
const CHAIN_MULTIPLIER_MAX: float = 2.0
# 跟連續安打一樣要有上限，不然只有高手的這張卡會一直長大。
const RALLY_COUNT_MAX: int = 4
const PATIENCE_MISS_MAX: int = 3
const CLUTCH_PITCH_COUNT: int = 3
const EARLY_PITCH_COUNT: int = 3
const SCORING_POSITION_RUNNERS: int = 2
const ON_FIRE_STREAK: int = 5

var held_cards: Array[Card] = []


# 打成安打那一刻的狀況，由 GameFlow 填。
class HitState:
	extends RefCounted
	# 還沒算卡片的分數：打哪一種安打，加上跑回來的人。
	var base_points: int = 0
	var is_double: bool = false
	var is_home_run: bool = false
	var is_special_pitch: bool = false
	# 打之前壘上有幾個人、這一球跑回來幾個。
	var runner_count: int = 0
	var run_count: int = 0
	# 連續第幾支安打、第幾支全壘打，這一球也算。
	var hit_streak: int = 0
	var home_run_streak: int = 0
	# 上一支安打之後漏了幾球。
	var miss_count: int = 0
	# 這位投手被打中幾次特殊球、幾支全壘打，這一球也算。
	var special_hit_count: int = 0
	var home_run_count: int = 0
	# 這位投手投過幾球（這一球不算）、還剩幾球（這一球也算）。
	var thrown_count: int = 0
	var pitches_left: int = 0
	# 已經打贏幾位投手。
	var beaten_count: int = 0
	# 手上第幾張被王牌封住，沒有就是 NO_SLOT。
	var sealed_slot: int = NO_SLOT


static func get_sell_price(card: Card) -> int:
	return floori(CARD_PRICES[card] * 0.5)


func get_unheld_cards() -> Array[Card]:
	var unheld_cards: Array[Card] = []
	for card: Card in Card.values():
		if not held_cards.has(card):
			unheld_cards.append(card)
	return unheld_cards


func calc_points(state: HitState) -> int:
	return state.base_points + roundi(_sum_cards(state, [Kind.POINTS]))


# 先把加的全部加完再乘，所以乘的卡要配加的卡才會爆發。
func calc_multiplier(state: HitState) -> float:
	var chain_bonus := (state.hit_streak - 1) * CHAIN_MULTIPLIER_STEP
	var multiplier := 1.0 + minf(chain_bonus, CHAIN_MULTIPLIER_MAX)
	multiplier += _sum_cards(state, [Kind.ADD, Kind.GROW])
	var trigger_counts := _calc_trigger_counts(state)
	for card in _get_working_cards(state):
		if CARD_KINDS[card] == Kind.TIMES and trigger_counts[card] > 0:
			multiplier *= CARD_AMOUNTS[card]
	return multiplier


func _sum_cards(state: HitState, kinds: Array[Kind]) -> float:
	var trigger_counts := _calc_trigger_counts(state)
	var total := 0.0
	for card in _get_working_cards(state):
		if CARD_KINDS[card] in kinds:
			total += CARD_AMOUNTS[card] * trigger_counts[card]
	return total


# 被封住的那張不算。它還佔著格子，所以團隊、獨行數的張數不變。
func _get_working_cards(state: HitState) -> Array[Card]:
	var working_cards := held_cards.duplicate()
	if state.sealed_slot >= 0 and state.sealed_slot < working_cards.size():
		working_cards.remove_at(state.sealed_slot)
	return working_cards


# 每張卡這一球發動幾次。條件沒到是 0，條件到了是 1，數人頭的那幾張是人頭數。
func _calc_trigger_counts(state: HitState) -> Dictionary[Card, int]:
	return {
		Card.LEADOFF: 1,
		Card.CONTACT: int(not state.is_home_run),
		Card.SLUGGER: int(state.is_home_run),
		Card.RALLY: mini(state.hit_streak, RALLY_COUNT_MAX),
		Card.NEMESIS: int(state.is_special_pitch),
		Card.COACH: state.run_count,
		Card.PATIENCE: mini(state.miss_count, PATIENCE_MISS_MAX),
		Card.COLLECTOR: state.special_hit_count,
		Card.CLUTCH: int(state.pitches_left <= CLUTCH_PITCH_COUNT),
		Card.HOME_RUN_KING: int(state.is_home_run),
		Card.SCORING_POSITION: int(state.runner_count >= SCORING_POSITION_RUNNERS),
		Card.STREAK: int(state.home_run_streak > 1),
		Card.SOLID: 1,
		Card.EXTRA_BASE: int(state.is_double),
		Card.TRAFFIC: state.runner_count,
		Card.GREETING: int(state.thrown_count == 0),
		Card.SOLO: int(state.runner_count == 0),
		Card.COUNTER: int(state.miss_count > 0),
		Card.STRAIGHT: int(not state.is_special_pitch),
		Card.EARLY: int(state.thrown_count < EARLY_PITCH_COUNT),
		Card.TEAM: held_cards.size(),
		Card.LONER: SLOT_COUNT - held_cards.size(),
		Card.VETERAN: state.beaten_count,
		Card.BATTERY: state.home_run_count,
		Card.FINALE: int(state.pitches_left == 1),
		Card.DOUBLE_KING: int(state.is_double),
		Card.ON_FIRE: int(state.hit_streak >= ON_FIRE_STREAK),
		Card.DECODER: int(state.is_special_pitch),
	}
