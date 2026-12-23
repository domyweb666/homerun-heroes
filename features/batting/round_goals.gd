class_name RoundGoals
extends RefCounted
## 結算頁的成就：每個成就各看這一輪的哪個數字、要做到多少、叫什麼名字。拿過沒有問 SaveStore。

# 成就看這一輪的哪一個數字。SCORE 是跑回本壘幾人，不是乘過倍率的分數，不然幾千分一下就全破了。
enum GoalStat {
	HITS,
	HOME_RUNS,
	SCORE,
	PITCHES,
	HOME_RUN_STREAK,
	GRAND_SLAMS,
	SPECIAL_HITS,
	HIT_STREAK,
	SKY_HITS,
	BOSSES,
	CLEARS,
	REACHED,
	BEST_HIT,
	MONEY,
}

# 彩蛋：沒拿到之前不說要做什麼，不劇透天上有東西可以打。
const SECRET_GOAL: SaveStore.Achievement = SaveStore.Achievement.FIRST_SKY_HIT
const SECRET_TEXT: String = "？？？"
const SECRET_NUMBER_TEXT: String = "？"
const PROGRESS_FORMAT: String = "%d / %d"
const EARNED_TEXT: String = "達成"
const CARD_EARNED_FORMAT: String = "得到%s"
# 「送拆招 900 / 5000」會疊到隔壁的獎牌，目標數字圓盤上已經有了，所以寫百分比。
const CARD_PROGRESS_FORMAT: String = "送%s %d%%"
const FULL_PERCENT: int = 100
const NEW_MEDAL_FORMAT: String = "拿到 %d 個新成就！"
const NEW_CARD_FORMAT: String = "新成就 %d 個，新卡 %d 張！"
const BEST_FORMAT: String = "最高 %d 分，最遠第 %d 位"
const NEW_BEST_FORMAT: String = "新紀錄！最遠第 %d 位"
# 新獎牌一個接一個亮，隔這麼久。一次拿很多個時亮快一點，從第一個到最後一個不超過 LIGHT_ALL_MAX_SEC。
const LIGHT_INTERVAL_SEC: float = 0.2
const MANY_MEDALS_COUNT: int = 3
const MANY_LIGHT_INTERVAL_SEC: float = 0.14
const LIGHT_ALL_MAX_SEC: float = 1.5
# 從開始亮算起，過這麼久捲回第一個新的。要比 LIGHT_ALL_MAX_SEC 長，最後一個才來得及看清楚。
const SCROLL_BACK_SEC: float = 2.3

const GOAL_STATS: Dictionary[SaveStore.Achievement, GoalStat] = {
	SaveStore.Achievement.FIRST_HIT: GoalStat.HITS,
	SaveStore.Achievement.FIRST_HOME_RUN: GoalStat.HOME_RUNS,
	SaveStore.Achievement.THREE_HOME_RUNS: GoalStat.HOME_RUNS,
	SaveStore.Achievement.EIGHT_HOME_RUNS: GoalStat.HOME_RUNS,
	SaveStore.Achievement.TEN_HITS: GoalStat.HITS,
	SaveStore.Achievement.TWENTY_RUNS: GoalStat.SCORE,
	SaveStore.Achievement.THIRTY_RUNS: GoalStat.SCORE,
	SaveStore.Achievement.THIRTY_PITCHES: GoalStat.PITCHES,
	SaveStore.Achievement.TWO_HOME_RUN_STREAK: GoalStat.HOME_RUN_STREAK,
	SaveStore.Achievement.THREE_HOME_RUN_STREAK: GoalStat.HOME_RUN_STREAK,
	SaveStore.Achievement.FOUR_HOME_RUN_STREAK: GoalStat.HOME_RUN_STREAK,
	SaveStore.Achievement.FIVE_HOME_RUN_STREAK: GoalStat.HOME_RUN_STREAK,
	SaveStore.Achievement.GRAND_SLAM: GoalStat.GRAND_SLAMS,
	SaveStore.Achievement.FIFTEEN_HOME_RUNS: GoalStat.HOME_RUNS,
	SaveStore.Achievement.TWENTY_FIVE_HITS: GoalStat.HITS,
	SaveStore.Achievement.FIFTY_HITS: GoalStat.HITS,
	SaveStore.Achievement.SIXTY_RUNS: GoalStat.SCORE,
	SaveStore.Achievement.HUNDRED_RUNS: GoalStat.SCORE,
	SaveStore.Achievement.TWO_HUNDRED_RUNS: GoalStat.SCORE,
	SaveStore.Achievement.SIXTY_PITCHES: GoalStat.PITCHES,
	SaveStore.Achievement.HUNDRED_PITCHES: GoalStat.PITCHES,
	SaveStore.Achievement.FIVE_SPECIAL_HITS: GoalStat.SPECIAL_HITS,
	SaveStore.Achievement.TEN_HIT_STREAK: GoalStat.HIT_STREAK,
	SaveStore.Achievement.FIRST_SKY_HIT: GoalStat.SKY_HITS,
	SaveStore.Achievement.BEAT_BOSS: GoalStat.BOSSES,
	SaveStore.Achievement.BEAT_THREE_BOSSES: GoalStat.BOSSES,
	SaveStore.Achievement.CLEAR_ARENA: GoalStat.CLEARS,
	SaveStore.Achievement.REACH_FIFTEEN: GoalStat.REACHED,
	SaveStore.Achievement.REACH_TWENTY: GoalStat.REACHED,
	SaveStore.Achievement.THOUSAND_HIT: GoalStat.BEST_HIT,
	SaveStore.Achievement.FIVE_THOUSAND_HIT: GoalStat.BEST_HIT,
	SaveStore.Achievement.SAVER: GoalStat.MONEY,
}
# 都是一輪之內要做到，不累計。
const GOAL_TARGETS: Dictionary[SaveStore.Achievement, int] = {
	SaveStore.Achievement.FIRST_HIT: 1,
	SaveStore.Achievement.FIRST_HOME_RUN: 1,
	SaveStore.Achievement.THREE_HOME_RUNS: 3,
	SaveStore.Achievement.EIGHT_HOME_RUNS: 8,
	SaveStore.Achievement.TEN_HITS: 10,
	SaveStore.Achievement.TWENTY_RUNS: 20,
	SaveStore.Achievement.THIRTY_RUNS: 30,
	SaveStore.Achievement.THIRTY_PITCHES: 30,
	SaveStore.Achievement.TWO_HOME_RUN_STREAK: 2,
	SaveStore.Achievement.THREE_HOME_RUN_STREAK: 3,
	SaveStore.Achievement.FOUR_HOME_RUN_STREAK: 4,
	SaveStore.Achievement.FIVE_HOME_RUN_STREAK: 5,
	SaveStore.Achievement.GRAND_SLAM: 1,
	SaveStore.Achievement.FIFTEEN_HOME_RUNS: 15,
	SaveStore.Achievement.TWENTY_FIVE_HITS: 25,
	SaveStore.Achievement.FIFTY_HITS: 50,
	SaveStore.Achievement.SIXTY_RUNS: 60,
	SaveStore.Achievement.HUNDRED_RUNS: 100,
	SaveStore.Achievement.TWO_HUNDRED_RUNS: 200,
	SaveStore.Achievement.SIXTY_PITCHES: 60,
	SaveStore.Achievement.HUNDRED_PITCHES: 100,
	SaveStore.Achievement.FIVE_SPECIAL_HITS: 5,
	SaveStore.Achievement.TEN_HIT_STREAK: 10,
	SaveStore.Achievement.FIRST_SKY_HIT: 1,
	SaveStore.Achievement.BEAT_BOSS: 1,
	SaveStore.Achievement.BEAT_THREE_BOSSES: 3,
	SaveStore.Achievement.CLEAR_ARENA: 1,
	SaveStore.Achievement.REACH_FIFTEEN: 15,
	SaveStore.Achievement.REACH_TWENTY: 20,
	SaveStore.Achievement.THOUSAND_HIT: 1000,
	SaveStore.Achievement.FIVE_THOUSAND_HIT: 5000,
	SaveStore.Achievement.SAVER: 25,
}
const GOAL_NAMES: Dictionary[SaveStore.Achievement, String] = {
	SaveStore.Achievement.FIRST_HIT: "開張",
	SaveStore.Achievement.FIRST_HOME_RUN: "開轟",
	SaveStore.Achievement.THREE_HOME_RUNS: "三響砲",
	SaveStore.Achievement.EIGHT_HOME_RUNS: "重砲手",
	SaveStore.Achievement.TEN_HITS: "安打製造機",
	SaveStore.Achievement.TWENTY_RUNS: "大局",
	SaveStore.Achievement.THIRTY_RUNS: "火力全開",
	SaveStore.Achievement.THIRTY_PITCHES: "鐵人",
	SaveStore.Achievement.TWO_HOME_RUN_STREAK: "背靠背",
	SaveStore.Achievement.THREE_HOME_RUN_STREAK: "轟不停",
	SaveStore.Achievement.FOUR_HOME_RUN_STREAK: "打爆牛棚",
	SaveStore.Achievement.FIVE_HOME_RUN_STREAK: "全場起立",
	SaveStore.Achievement.GRAND_SLAM: "清空壘包",
	SaveStore.Achievement.FIFTEEN_HOME_RUNS: "全壘打王",
	SaveStore.Achievement.TWENTY_FIVE_HITS: "手感火燙",
	SaveStore.Achievement.FIFTY_HITS: "打擊王",
	SaveStore.Achievement.SIXTY_RUNS: "扣倒對手",
	SaveStore.Achievement.HUNDRED_RUNS: "破百俱樂部",
	SaveStore.Achievement.TWO_HUNDRED_RUNS: "計分板爆表",
	SaveStore.Achievement.SIXTY_PITCHES: "老神在在",
	SaveStore.Achievement.HUNDRED_PITCHES: "百球不倒",
	SaveStore.Achievement.FIVE_SPECIAL_HITS: "怪球剋星",
	SaveStore.Achievement.TEN_HIT_STREAK: "棒棒安打",
	SaveStore.Achievement.FIRST_SKY_HIT: "高射砲",
	SaveStore.Achievement.BEAT_BOSS: "踢館成功",
	SaveStore.Achievement.BEAT_THREE_BOSSES: "踢館達人",
	SaveStore.Achievement.CLEAR_ARENA: "冠軍終結者",
	SaveStore.Achievement.REACH_FIFTEEN: "停不下來",
	SaveStore.Achievement.REACH_TWENTY: "無盡傳說",
	SaveStore.Achievement.THOUSAND_HIT: "一棒千分",
	SaveStore.Achievement.FIVE_THOUSAND_HIT: "一棒翻盤",
	SaveStore.Achievement.SAVER: "守財奴",
}
const GOAL_UNITS: Dictionary[GoalStat, String] = {
	GoalStat.HITS: "安打",
	GoalStat.HOME_RUNS: "全壘打",
	GoalStat.SCORE: "分",
	GoalStat.PITCHES: "球",
	GoalStat.HOME_RUN_STREAK: "連轟",
	GoalStat.GRAND_SLAMS: "滿貫砲",
	GoalStat.SPECIAL_HITS: "怪球",
	GoalStat.HIT_STREAK: "連安",
	GoalStat.SKY_HITS: "擊落",
	GoalStat.BOSSES: "王牌",
	GoalStat.CLEARS: "通關",
	GoalStat.REACHED: "位",
	GoalStat.BEST_HIT: "單球",
	GoalStat.MONEY: "元",
}

# 這幾張卡要拿到成就，商店才會擺，打完一輪才有東西帶到下一輪（多米 2026-12-23：「直接往下做」）。
# 從好拿的排到難拿的：前三張新手一兩輪就有，最後一張要通關。
# 沒列在這裡的卡一開始就有。解鎖沒有另外存，看拿過的成就就知道，所以存檔格式不用改。
const CARD_GOALS: Dictionary[CardDeck.Card, SaveStore.Achievement] = {
	CardDeck.Card.COLLECTOR: SaveStore.Achievement.FIVE_SPECIAL_HITS,
	CardDeck.Card.VETERAN: SaveStore.Achievement.BEAT_BOSS,
	CardDeck.Card.COUNTER: SaveStore.Achievement.THOUSAND_HIT,
	CardDeck.Card.BATTERY: SaveStore.Achievement.EIGHT_HOME_RUNS,
	CardDeck.Card.STREAK: SaveStore.Achievement.THREE_HOME_RUN_STREAK,
	CardDeck.Card.SOLO: SaveStore.Achievement.GRAND_SLAM,
	CardDeck.Card.DOUBLE_KING: SaveStore.Achievement.THIRTY_RUNS,
	CardDeck.Card.TEAM: SaveStore.Achievement.BEAT_THREE_BOSSES,
	CardDeck.Card.ON_FIRE: SaveStore.Achievement.TEN_HIT_STREAK,
	CardDeck.Card.LONER: SaveStore.Achievement.SAVER,
	CardDeck.Card.DECODER: SaveStore.Achievement.FIVE_THOUSAND_HIT,
	CardDeck.Card.FINALE: SaveStore.Achievement.CLEAR_ARENA,
}


# has_earned 給一個成就、回答拿過沒有。
static func find_locked_cards(has_earned: Callable) -> Array[CardDeck.Card]:
	var locked_cards: Array[CardDeck.Card] = []
	for card: CardDeck.Card in CARD_GOALS:
		if not has_earned.call(CARD_GOALS[card]):
			locked_cards.append(card)
	return locked_cards


static func get_new_medal_text(report: SaveStore.RoundReport) -> String:
	var new_goals := report.new_achievements
	var card_count := new_goals.filter(CARD_GOALS.values().has).size()
	if card_count == 0:
		return NEW_MEDAL_FORMAT % new_goals.size()
	return NEW_CARD_FORMAT % [new_goals.size(), card_count]


static func calc_goal_value(achievement: SaveStore.Achievement, game_flow: GameFlow) -> int:
	var is_cleared := game_flow.round_step == GameFlow.RoundStep.CLEARED
	var beaten_count := game_flow.pitcher_order + int(is_cleared)
	var stat_values: Dictionary[GoalStat, int] = {
		GoalStat.HITS: game_flow.hit_count,
		GoalStat.HOME_RUNS: game_flow.home_run_count,
		GoalStat.SCORE: game_flow.run_count,
		GoalStat.PITCHES: game_flow.pitch_count,
		GoalStat.HOME_RUN_STREAK: game_flow.best_home_run_streak,
		GoalStat.GRAND_SLAMS: game_flow.grand_slam_count,
		GoalStat.SPECIAL_HITS: game_flow.special_hit_count,
		GoalStat.HIT_STREAK: game_flow.best_hit_streak,
		GoalStat.SKY_HITS: game_flow.sky_hit_count,
		GoalStat.BOSSES: BossRules.calc_inning(beaten_count),
		GoalStat.CLEARS: int(PitcherTargets.is_endless(beaten_count)),
		GoalStat.REACHED: game_flow.pitcher_order + 1,
		GoalStat.BEST_HIT: game_flow.best_hit_score,
		GoalStat.MONEY: game_flow.money,
	}
	return stat_values[GOAL_STATS[achievement]]


static func find_reached_goals(game_flow: GameFlow) -> Array[SaveStore.Achievement]:
	var reached: Array[SaveStore.Achievement] = []
	for achievement: SaveStore.Achievement in GOAL_TARGETS:
		if calc_goal_value(achievement, game_flow) >= GOAL_TARGETS[achievement]:
			reached.append(achievement)
	return reached


# 還沒拿到的裡面，這一輪做到最多成的那一個。has_earned 給一個成就、回答拿過沒有。彩蛋不算，捲過去等於在提示。全拿到了就回第一個。
static func find_nearest_goal(game_flow: GameFlow, has_earned: Callable) -> SaveStore.Achievement:
	var nearest_goal := SaveStore.Achievement.FIRST_HIT
	var best_share := -1.0
	for achievement: SaveStore.Achievement in GOAL_TARGETS:
		if achievement == SECRET_GOAL or has_earned.call(achievement):
			continue
		var reached_share := (
			float(calc_goal_value(achievement, game_flow)) / GOAL_TARGETS[achievement]
		)
		if reached_share > best_share:
			best_share = reached_share
			nearest_goal = achievement
	return nearest_goal


# 一個獎牌要寫的字，鍵是場景裡那個 Label 的名字。
static func get_medal_texts(
	achievement: SaveStore.Achievement, game_flow: GameFlow, is_lit: bool
) -> Dictionary[String, String]:
	if achievement == SECRET_GOAL and not is_lit:
		return {
			"Number": SECRET_NUMBER_TEXT, "Unit": "", "Name": SECRET_TEXT, "Progress": SECRET_TEXT
		}
	var target := GOAL_TARGETS[achievement]
	var goal_value := calc_goal_value(achievement, game_flow)
	var progress_text := PROGRESS_FORMAT % [goal_value, target]
	if is_lit:
		progress_text = EARNED_TEXT
	if CARD_GOALS.values().has(achievement):
		var card_name := CardText.NAMES[CARD_GOALS.find_key(achievement)]
		progress_text = (
			CARD_EARNED_FORMAT % card_name
			if is_lit
			else (
				CARD_PROGRESS_FORMAT % [card_name, mini(goal_value, target) * FULL_PERCENT / target]
			)
		)
	return {
		"Number": str(target),
		"Unit": GOAL_UNITS[GOAL_STATS[achievement]],
		"Name": GOAL_NAMES[achievement],
		"Progress": progress_text,
	}


# 分數底下那一行：平常寫最高分，破了就說破了。
static func get_best_text(report: SaveStore.RoundReport) -> String:
	if report.is_new_best:
		return NEW_BEST_FORMAT % report.farthest_pitcher
	return BEST_FORMAT % [report.best_score, report.farthest_pitcher]


static func calc_light_interval_sec(medal_count: int) -> float:
	if medal_count < MANY_MEDALS_COUNT:
		return LIGHT_INTERVAL_SEC
	return minf(MANY_LIGHT_INTERVAL_SEC, LIGHT_ALL_MAX_SEC / (medal_count - 1))
