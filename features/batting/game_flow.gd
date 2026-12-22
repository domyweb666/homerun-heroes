class_name GameFlow
extends RefCounted
## 無限模式一輪的帳：好球數、壘包、分數、投了幾球、打了幾支安打。
## 太早、太晚、沒揮都是一個好球。整輪共用三個好球，打出安打也不歸零，漏掉第三球這一輪就結束（多米 2026-12-20 定）。
## 安打照棒球推進壘上的人，回到本壘一個人一分。界外球不加好球也不加分（多米 2026-12-20 定）。
## 連續全壘打是連發：第 2 支直接算 3 分，之後每多一支再多 1 分；中間打出別的安打或漏球就斷，界外球不算斷（多米 2026-12-20 定）。
## 投手擂台（多米 2026-12-22 同意試作）：投手一位一位上場，每位最多投 PITCHES_PER_PITCHER 球，打到目標分就過關、拿一張卡；
## 投完還沒達標，這一輪也結束。卡只改計分，不碰時機，效果留到這一輪結束。
## 這些數字和這一輪走到哪一步只在這裡改，畫面只拿答案去顯示。

# PITCHER_BEATEN 是達標了，等玩家選完卡、下一位投手上場。
enum RoundStep { BATTING, ROUND_OVER, PITCHER_BEATEN }
# 串連：安打不會打斷連轟。清壘：全壘打時壘上每個人多 1 分。小球：一壘、二壘安打多 1 分。
# 絕境：只剩一個好球時得分兩倍。剋星：特殊球打成安打以上多 1 分。獵人：天上的東西變多、分數兩倍（SkyTargets 看這張卡）。
enum Card { CHAIN, CLEAR_BASES, SMALL_BALL, LAST_STAND, NEMESIS, HUNTER }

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
const PITCHES_PER_PITCHER: int = 10
# 每位投手要拿幾分才過關，照上場順序。表用完之後每位再多 TARGET_STEP 分。
const PITCHER_TARGETS: Array[int] = [1, 2, 4, 8, 14, 22]
const TARGET_STEP: int = 10
const CLEAR_BASES_BONUS: int = 1
const SMALL_BALL_BONUS: int = 1
const NEMESIS_BONUS: int = 1
const LAST_STAND_FACTOR: int = 2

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
# 下面幾個只給結算頁的成就看，不影響怎麼打。
var best_home_run_streak: int = 0
var grand_slam_count: int = 0
# 蝴蝶球、隱身球這類特殊球打成安打以上幾次。
var special_hit_count: int = 0
# 連續幾球打成安打、中間沒漏。界外球當沒發生，不算斷。
var hit_streak: int = 0
var best_hit_streak: int = 0
# 全壘打打中天上飛過的東西幾次。
var sky_hit_count: int = 0
# 第幾位投手，0 是第一位。後面兩個是對這一位拿了幾分、他投了幾球（界外球不算）。
var pitcher_order: int = 0
var pitcher_score: int = 0
var pitcher_pitch_count: int = 0
var held_cards: Array[Card] = []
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


func get_target_score() -> int:
	var extra_order := maxi(pitcher_order - PITCHER_TARGETS.size() + 1, 0)
	return PITCHER_TARGETS[pitcher_order - extra_order] + extra_order * TARGET_STEP


func get_pitches_left() -> int:
	return PITCHES_PER_PITCHER - pitcher_pitch_count


func is_struck_out() -> bool:
	return strike_count >= STRIKES_PER_STRIKEOUT


# 還沒拿到的卡。哪三張給玩家選由畫面抽。
func get_unheld_cards() -> Array[Card]:
	var unheld_cards: Array[Card] = []
	for card: Card in Card.values():
		if not held_cards.has(card):
			unheld_cards.append(card)
	return unheld_cards


func take_card(card: Card) -> void:
	if round_step != RoundStep.PITCHER_BEATEN or held_cards.has(card):
		push_error("GameFlow.take_card：現在不能拿這張卡（%d），不算" % card)
		return
	held_cards.append(card)


# 好球數、壘包、連轟都留著帶去打下一位。
func start_next_pitcher() -> void:
	if round_step != RoundStep.PITCHER_BEATEN:
		push_error("GameFlow.start_next_pitcher：這位投手還沒打過，不換人")
		return
	pitcher_order += 1
	pitcher_score = 0
	pitcher_pitch_count = 0
	round_step = RoundStep.BATTING


# 記一球的結果，回傳這一球得幾分。這一輪已經結束、或結果不認得，都不動帳、回 0 分。
# 是不是特殊球由打擊畫面問 PitchPath 再傳進來，這裡只記數。
func record_swing(outcome: TimingJudge.SwingOutcome, is_special_pitch: bool = false) -> int:
	if not _is_swing_recordable(outcome):
		return 0
	if outcome.result == TimingJudge.SwingResult.FOUL:
		return 0
	pitch_count += 1
	pitcher_pitch_count += 1
	var run_count := 0
	if outcome.result in STRIKE_RESULTS:
		_record_strike()
	else:
		run_count = _record_hit(outcome.result, is_special_pitch)
	_update_round_step()
	return run_count


# 全壘打打中天上飛過的東西：只加分數和打中幾次，壘包、好球、安打數、球數都不動。
# 球飛到天上時這一球已經記完了：最後一球差幾分沒過關，靠這個補到目標也算過。三振之後就不算。
func record_sky_hit(bonus_score: int) -> void:
	if is_struck_out():
		push_error("GameFlow.record_sky_hit：已經三振，獎勵分不算")
		return
	if bonus_score <= 0:
		push_error("GameFlow.record_sky_hit：獎勵分不合法（%d），不算" % bonus_score)
		return
	sky_hit_count += 1
	score += bonus_score
	pitcher_score += bonus_score
	_update_round_step()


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
	hit_streak = 0


# 最後一球剛好達標算過關，所以先看分數再看球數。
func _update_round_step() -> void:
	if is_struck_out():
		round_step = RoundStep.ROUND_OVER
	elif pitcher_score >= get_target_score():
		round_step = RoundStep.PITCHER_BEATEN
	elif get_pitches_left() <= 0:
		round_step = RoundStep.ROUND_OVER


func _record_hit(result: TimingJudge.SwingResult, is_special_pitch: bool) -> int:
	hit_count += 1
	special_hit_count += 1 if is_special_pitch else 0
	hit_streak += 1
	best_hit_streak = maxi(best_hit_streak, hit_streak)
	if result == TimingJudge.SwingResult.HOME_RUN and not is_base_occupied.has(false):
		grand_slam_count += 1
	var runner_count := is_base_occupied.count(true)
	var run_count := _advance_runners(HIT_BASE_COUNTS[result])
	if result == TimingJudge.SwingResult.HOME_RUN:
		home_run_count += 1
		home_run_streak += 1
		best_home_run_streak = maxi(best_home_run_streak, home_run_streak)
		if get_combo_count() > 0:
			# 有「串連」時連轟中壘上可能有人，跑壘分比較高就照跑壘算。
			run_count = maxi(run_count, COMBO_START_RUNS + home_run_streak - COMBO_START_STREAK)
	elif not held_cards.has(Card.CHAIN):
		home_run_streak = 0
	run_count += _calc_card_bonus(result, is_special_pitch, runner_count)
	if held_cards.has(Card.LAST_STAND) and strike_count == STRIKES_PER_STRIKEOUT - 1:
		run_count *= LAST_STAND_FACTOR
	score += run_count
	pitcher_score += run_count
	return run_count


func _calc_card_bonus(
	result: TimingJudge.SwingResult, is_special_pitch: bool, runner_count: int
) -> int:
	var bonus := 0
	var is_home_run := result == TimingJudge.SwingResult.HOME_RUN
	if is_home_run and held_cards.has(Card.CLEAR_BASES):
		bonus += runner_count * CLEAR_BASES_BONUS
	if not is_home_run and held_cards.has(Card.SMALL_BALL):
		bonus += SMALL_BALL_BONUS
	if is_special_pitch and held_cards.has(Card.NEMESIS):
		bonus += NEMESIS_BONUS
	return bonus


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
