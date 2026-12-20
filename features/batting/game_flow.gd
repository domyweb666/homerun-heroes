class_name GameFlow
extends RefCounted
## 無限模式一輪的帳：好球數、壘包、分數、投了幾球、打了幾支安打。
## 太早、太晚、沒揮都是一個好球。整輪共用三個好球，打出安打也不歸零，漏掉第三球這一輪就結束（多米 2026-12-20 定）。
## 安打照棒球推進壘上的人，回到本壘一個人一分。界外球不加好球也不加分（多米 2026-12-20 定）。
## 連續全壘打是連發：第 2 支直接算 3 分，之後每多一支再多 1 分；中間打出別的安打或漏球就斷，界外球不算斷（多米 2026-12-20 定）。
## 這些數字和這一輪走到哪一步只在這裡改，畫面只拿答案去顯示。

enum RoundStep { BATTING, ROUND_OVER }

const STRIKES_PER_STRIKEOUT: int = 3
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
# 連續第幾支全壘打開始算連發，那一支算幾分。連發的那幾支壘上一定沒人，照跑壘算只有 1 分，多米覺得太少。
const COMBO_START_STREAK: int = 2
const COMBO_START_RUNS: int = 3

# 現在這一輪的帳。以前換版面會重載打擊畫面，放 static 才不會不見；現在不重載了，先照舊留著。
static var current_game: GameFlow = null

var round_step: RoundStep = RoundStep.BATTING
var strike_count: int = 0
var score: int = 0
# 這一輪打完幾球。界外球當沒發生（多米 2026-12-20），不算在裡面，也就不會讓球變快。球要多快看這個數字（PitchPath.calc_speed_scale）。
var pitch_count: int = 0
# 全壘打也是安打，兩邊都會加。
var hit_count: int = 0
var home_run_count: int = 0
# 現在連續打了幾支全壘打。
var home_run_streak: int = 0
# 一壘、二壘、三壘有沒有人。
var is_base_occupied: Array[bool] = [false, false, false]


static func start_new_game() -> GameFlow:
	current_game = GameFlow.new()
	return current_game


# 連發到第幾支。還沒連起來（不到 2 支）回 0。
func get_combo_count() -> int:
	if home_run_streak < COMBO_START_STREAK:
		return 0
	return home_run_streak


# 記一球的結果，回傳這一球得幾分。這一輪已經結束、或結果不認得，都不動帳、回 0 分。
func record_swing(outcome: TimingJudge.SwingOutcome) -> int:
	if not _is_swing_recordable(outcome):
		return 0
	if outcome.result == TimingJudge.SwingResult.FOUL:
		return 0
	pitch_count += 1
	if outcome.result in STRIKE_RESULTS:
		_record_strike()
		return 0
	return _record_hit(outcome.result)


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


# 三振那一刻好球數留在 3，畫面要亮著三個圓點。
func _record_strike() -> void:
	strike_count += 1
	home_run_streak = 0
	if strike_count >= STRIKES_PER_STRIKEOUT:
		round_step = RoundStep.ROUND_OVER


func _record_hit(result: TimingJudge.SwingResult) -> int:
	hit_count += 1
	var run_count := _advance_runners(HIT_BASE_COUNTS[result])
	if result == TimingJudge.SwingResult.HOME_RUN:
		home_run_count += 1
		home_run_streak += 1
	else:
		home_run_streak = 0
	if get_combo_count() > 0:
		run_count = COMBO_START_RUNS + home_run_streak - COMBO_START_STREAK
	score += run_count
	return run_count


# 打者當成站在一壘前一格的跑者，跟壘上的人一起往前 base_count 個壘。回傳有幾個人回到本壘。
func _advance_runners(base_count: int) -> int:
	var run_count := 0
	var next_bases: Array[bool] = []
	next_bases.resize(BASE_COUNT)
	for base_index in range(-1, BASE_COUNT):
		if base_index >= 0 and not is_base_occupied[base_index]:
			continue
		if base_index + base_count >= BASE_COUNT:
			run_count += 1
		else:
			next_bases[base_index + base_count] = true
	is_base_occupied = next_bases
	return run_count
