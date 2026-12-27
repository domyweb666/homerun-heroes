class_name RoundGoals
extends RefCounted
## 結算頁的成就：這一輪和生涯累計各做到多少、哪些剛達標、獎牌上寫什麼字。門檻和名字在 GoalTable，拿過沒有問 SaveStore。

# 這一輪的成就做到過半才算「差一點」，沒過半就把圈讓給有進度的生涯成就。
# 開局的 12 元會讓「守財奴」一直停在 48%，不讓的話，第一位就輸的人每次都看到同一個不會動的。
const NEAR_SHARE: float = 0.5
const PROGRESS_FORMAT: String = "%d / %d"
const EARNED_TEXT: String = "達成"
const CARD_EARNED_FORMAT: String = "得到%s"
# 「送砲台 7 / 8」會疊到隔壁的獎牌，目標數字圓盤上已經有了，所以寫百分比。
const CARD_PROGRESS_FORMAT: String = "送%s %d%%"
const FULL_PERCENT: int = 100
const NEW_MEDAL_FORMAT: String = "拿到 %d 個新成就！"
const NEW_CARD_FORMAT: String = "新成就 %d 個，新卡 %d 張！"
const SCORE_TEXT: String = "%d 分"
const BEST_FORMAT: String = "最高 %d 分，最遠第 %d 位"
const NEW_BEST_FORMAT: String = "新紀錄！最遠第 %d 位"
# 新獎牌一個接一個亮，隔這麼久。一次拿很多個時亮快一點，從第一個到最後一個不超過 LIGHT_ALL_MAX_SEC。
const LIGHT_INTERVAL_SEC: float = 0.2
const MANY_MEDALS_COUNT: int = 3
const MANY_LIGHT_INTERVAL_SEC: float = 0.14
const LIGHT_ALL_MAX_SEC: float = 1.5
# 從開始亮算起，過這麼久捲回第一個新的。要比 LIGHT_ALL_MAX_SEC 長，最後一個才來得及看清楚。
const SCROLL_BACK_SEC: float = 2.3

# 這幾張卡要拿到成就，商店才會擺，打完一輪才有東西帶到下一輪（多米 2026-12-23：「直接往下做」）。
# 三張倍率卡掛在生涯累計上，打不好的那幾輪也在往新卡前進（多米 2026-12-28 同意）。
# 沒列在這裡的卡一開始就有。解鎖沒有另外存，看拿過的成就就知道，所以存檔格式不用改。
const CARD_GOALS: Dictionary[CardDeck.Card, SaveStore.Achievement] = {
	CardDeck.Card.VETERAN: SaveStore.Achievement.BEAT_BOSS,
	CardDeck.Card.BATTERY: SaveStore.Achievement.EIGHT_HOME_RUNS,
	CardDeck.Card.SCORING_POSITION: SaveStore.Achievement.GRAND_SLAM,
	CardDeck.Card.KEEP_RUNNERS: SaveStore.Achievement.THIRTY_RUNS,
	CardDeck.Card.STREAK: SaveStore.Achievement.TEN_HIT_STREAK,
	CardDeck.Card.STEAL: SaveStore.Achievement.BEAT_THREE_BOSSES,
	CardDeck.Card.GAMBLE: SaveStore.Achievement.SAVER,
	CardDeck.Card.FINALE: SaveStore.Achievement.CLEAR_ARENA,
	CardDeck.Card.CLEANUP: SaveStore.Achievement.CAREER_HOME_RUNS,
	CardDeck.Card.BIG_RALLY: SaveStore.Achievement.CAREER_PITCHERS,
	CardDeck.Card.LAST_STAND: SaveStore.Achievement.CAREER_ROUNDS,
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


# 這一輪打贏幾位投手。通關那一刻最後一位也打贏了，但是還沒換人。
static func calc_beaten_count(game_flow: GameFlow) -> int:
	return game_flow.pitcher_order + int(game_flow.round_step == GameFlow.RoundStep.CLEARED)


# 這一輪要加進生涯的數字，從這一輪開頭算到現在。
static func count_round(game_flow: GameFlow) -> Dictionary[CareerRecord.Stat, int]:
	return {
		CareerRecord.Stat.HOME_RUNS: game_flow.home_run_count,
		CareerRecord.Stat.HITS: game_flow.hit_count,
		CareerRecord.Stat.BEATEN_PITCHERS: calc_beaten_count(game_flow),
		CareerRecord.Stat.ROUNDS: 1,
	}


# career 是已經加上這一輪的生涯數字。
static func calc_goal_value(
	achievement: SaveStore.Achievement, game_flow: GameFlow, career: CareerRecord
) -> int:
	var beaten_count := calc_beaten_count(game_flow)
	var stat_values: Dictionary[GoalTable.GoalStat, int] = {
		GoalTable.GoalStat.HITS: game_flow.hit_count,
		GoalTable.GoalStat.HOME_RUNS: game_flow.home_run_count,
		GoalTable.GoalStat.RUNS: game_flow.run_count,
		GoalTable.GoalStat.PITCHES: game_flow.pitch_count,
		GoalTable.GoalStat.HOME_RUN_STREAK: game_flow.best_home_run_streak,
		GoalTable.GoalStat.GRAND_SLAMS: game_flow.grand_slam_count,
		GoalTable.GoalStat.SPECIAL_HITS: game_flow.special_hit_count,
		GoalTable.GoalStat.HIT_STREAK: game_flow.best_hit_streak,
		GoalTable.GoalStat.BOSSES: BossRules.calc_inning(beaten_count),
		GoalTable.GoalStat.CLEARS: int(PitcherTargets.is_endless(beaten_count)),
		GoalTable.GoalStat.REACHED: game_flow.pitcher_order + 1,
		GoalTable.GoalStat.BEST_HIT: game_flow.best_hit_score,
		GoalTable.GoalStat.MONEY: game_flow.money,
		GoalTable.GoalStat.CAREER_HOME_RUNS: career.get_total(CareerRecord.Stat.HOME_RUNS),
		GoalTable.GoalStat.CAREER_HITS: career.get_total(CareerRecord.Stat.HITS),
		GoalTable.GoalStat.CAREER_BEATEN_PITCHERS:
		career.get_total(CareerRecord.Stat.BEATEN_PITCHERS),
		GoalTable.GoalStat.CAREER_ROUNDS: career.get_total(CareerRecord.Stat.ROUNDS),
	}
	return stat_values[GoalTable.GOAL_STATS[achievement]]


# 做到幾成，1 是剛好做到。
static func calc_goal_share(
	achievement: SaveStore.Achievement, game_flow: GameFlow, career: CareerRecord
) -> float:
	return (
		float(calc_goal_value(achievement, game_flow, career)) / GoalTable.GOAL_TARGETS[achievement]
	)


static func find_reached_goals(
	game_flow: GameFlow, career: CareerRecord
) -> Array[SaveStore.Achievement]:
	var reached: Array[SaveStore.Achievement] = []
	for achievement: SaveStore.Achievement in GoalTable.GOAL_TARGETS:
		if calc_goal_value(achievement, game_flow, career) >= GoalTable.GOAL_TARGETS[achievement]:
			reached.append(achievement)
	return reached


# 成就牆上拿過幾個。不能直接數存檔：以前拿過退役成就的人會變成 32 / 31。has_earned 給一個成就、回答拿過沒有。
static func count_earned_goals(has_earned: Callable) -> int:
	return GoalTable.GOAL_TARGETS.keys().filter(has_earned).size()


# 這個成就掛在成就牆上第幾格，0 是第一格。中間少了退役的，不能拿 Achievement 的號碼當位置。
static func get_wall_slot(achievement: SaveStore.Achievement) -> int:
	return GoalTable.GOAL_TARGETS.keys().find(achievement)


# 還沒拿到的裡面最接近的那一個。has_earned 給一個成就、回答拿過沒有。全拿到了就回第一個。
static func find_nearest_goal(
	game_flow: GameFlow, career: CareerRecord, has_earned: Callable
) -> SaveStore.Achievement:
	var nearest_goal := SaveStore.Achievement.FIRST_HIT
	var best_rank := -1.0
	for achievement: SaveStore.Achievement in GoalTable.GOAL_TARGETS:
		if has_earned.call(achievement):
			continue
		var goal_rank := calc_goal_share(achievement, game_flow, career)
		var is_career := GoalTable.GOAL_STATS[achievement] >= GoalTable.GoalStat.CAREER_HOME_RUNS
		# 夠格的加 1，一定排在不夠格的前面，同一組裡面再比誰做得多。
		if goal_rank > NEAR_SHARE or (is_career and goal_rank > 0.0):
			goal_rank += 1.0
		if goal_rank > best_rank:
			best_rank = goal_rank
			nearest_goal = achievement
	return nearest_goal


# 一個獎牌要寫的字，鍵是場景裡那個 Label 的名字。
static func get_medal_texts(
	achievement: SaveStore.Achievement, game_flow: GameFlow, career: CareerRecord, is_lit: bool
) -> Dictionary[String, String]:
	var target := GoalTable.GOAL_TARGETS[achievement]
	var goal_value := calc_goal_value(achievement, game_flow, career)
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
		"Unit": GoalTable.GOAL_UNITS[GoalTable.GOAL_STATS[achievement]],
		"Name": GoalTable.GOAL_NAMES[achievement],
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
