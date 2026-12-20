class_name RoundGoals
extends RefCounted
## 結算頁的成就：8 個成就各看這一輪的哪個數字、要做到多少、叫什麼名字。拿過沒有問 SaveStore。

# 成就看這一輪的哪一個數字。
enum GoalStat { HITS, HOME_RUNS, SCORE, PITCHES }

const GOAL_STATS: Dictionary[SaveStore.Achievement, GoalStat] = {
	SaveStore.Achievement.FIRST_HIT: GoalStat.HITS,
	SaveStore.Achievement.FIRST_HOME_RUN: GoalStat.HOME_RUNS,
	SaveStore.Achievement.THREE_HOME_RUNS: GoalStat.HOME_RUNS,
	SaveStore.Achievement.EIGHT_HOME_RUNS: GoalStat.HOME_RUNS,
	SaveStore.Achievement.TEN_HITS: GoalStat.HITS,
	SaveStore.Achievement.TWENTY_RUNS: GoalStat.SCORE,
	SaveStore.Achievement.THIRTY_RUNS: GoalStat.SCORE,
	SaveStore.Achievement.THIRTY_PITCHES: GoalStat.PITCHES,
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
}
const GOAL_UNITS: Dictionary[GoalStat, String] = {
	GoalStat.HITS: "安打",
	GoalStat.HOME_RUNS: "全壘打",
	GoalStat.SCORE: "分",
	GoalStat.PITCHES: "球",
}


static func calc_goal_value(achievement: SaveStore.Achievement, game_flow: GameFlow) -> int:
	match GOAL_STATS[achievement]:
		GoalStat.HITS:
			return game_flow.hit_count
		GoalStat.HOME_RUNS:
			return game_flow.home_run_count
		GoalStat.SCORE:
			return game_flow.score
	return game_flow.pitch_count


static func find_reached_goals(game_flow: GameFlow) -> Array[SaveStore.Achievement]:
	var reached: Array[SaveStore.Achievement] = []
	for achievement: SaveStore.Achievement in GOAL_TARGETS:
		if calc_goal_value(achievement, game_flow) >= GOAL_TARGETS[achievement]:
			reached.append(achievement)
	return reached
