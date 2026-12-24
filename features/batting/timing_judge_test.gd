extends SceneTree
## TimingJudge 的測試，不開視窗就能跑。
##
## 執行：Godot --headless --path . --script res://features/batting/timing_judge_test.gd
## 有任何一條沒過，結束碼是 1。
## 測不合法輸入時 TimingJudge 會照設計印出 ERROR，那幾行是預期的。

const INVALID_NEGATIVE_PROGRESS: float = -0.1
const INVALID_OVER_PROGRESS: float = 1.1
# 測判定邊緣時往裡或往外挪的一小段。量距離用更小的一段，挪 0.001 成就會差 1 公尺。
const EDGE_MARGIN_PROGRESS: float = 0.001
const DISTANCE_EDGE_MARGIN_PROGRESS: float = 0.0001
const WINDOW_START_PROGRESS: float = (
	TimingJudge.SWEET_SPOT_PROGRESS - TimingJudge.HIT_WIDTH_PROGRESS * 0.5
)
const WINDOW_END_PROGRESS: float = (
	TimingJudge.SWEET_SPOT_PROGRESS + TimingJudge.HIT_WIDTH_PROGRESS * 0.5
)
const HOME_RUN_HALF_PROGRESS: float = TimingJudge.HOME_RUN_WIDTH_PROGRESS * 0.5
# 60Hz 下每種球的全壘打窗口實際落在幾拍上，順序是快速球、曲球、變速球、滑球。
# 快速球算起來約 0.034 秒，剛好 2 拍；再快就只剩 1 拍，幾乎按不到。
# 滑球 0.66 秒，全壘打窗口約 0.038 秒，60Hz 落在 2 拍上。
const EXPECTED_HOME_RUN_TICK_COUNTS: Array[int] = [2, 3, 3, 2]
# 掃打中範圍看距離是不是越準越遠，切成幾段。
const DISTANCE_SCAN_STEP_COUNT: int = 200
# 下面是多米核准的數字，測試自己寫一份，不借用被測模組的常數來對答案。
const EXPECTED_HIT_WIDTH_PROGRESS: float = 0.14
const EXPECTED_HOME_RUN_WIDTH_PROGRESS: float = 0.172 / 3.0
const EXPECTED_METERS_PER_COIN: float = 10.0
const EXPECTED_HOME_RUN_DISTANCE_M: int = 120
const EXPECTED_HOME_RUN_COIN_COUNT: int = 12
const EXPECTED_MIN_HIT_DISTANCE_M: int = 40
const EXPECTED_MIN_HIT_COIN_COUNT: int = 4
const EXPECTED_MAX_HIT_DISTANCE_M: int = 100
const EXPECTED_MAX_HIT_COIN_COUNT: int = 10
# 差窗口半寬的八成：準度 0.2，安打佔窗口 0.5905，走了 0.2 ÷ 0.5905 = 0.339，40 + 60 × 0.339 = 60 公尺。
const SAMPLE_OFFSET_TO_HALF_WIDTH: float = 0.8
const SAMPLE_DISTANCE_M: int = 60
const SAMPLE_COIN_COUNT: int = 6
# 用秒數算邊界時，浮點誤差不算越界。
const FLOAT_TOLERANCE_SEC: float = 0.000000001
# 掃一整球會看到太早、界外、一壘安打、二壘安打、全壘打、太晚六種。
const TIMING_RESULT_KIND_COUNT: int = 6
const EXPECTED_FOUL_WIDTH_PROGRESS: float = 0.025
const EXPECTED_DOUBLE_DISTANCE_M: int = 70
const EXPECTED_DOUBLE_EDGE_TO_HALF_WIDTH: float = 0.7048
const DOUBLE_EDGE_MARGIN_TO_HALF_WIDTH: float = 0.03

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	_test_each_result()
	_test_edges()
	_test_distance_and_coins()
	_test_distance_grows_with_accuracy()
	_test_invalid_input()
	_test_foul()
	_test_single_and_double()
	_test_hit_window_query()
	for pitch_type: PitchPath.PitchType in EXPECTED_HOME_RUN_TICK_COUNTS.size():
		_test_tick_scan(pitch_type)
	print("TimingJudge 測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		print("通過：", description)
		return
	_failure_count += 1
	printerr("沒過：", description)


func _expect(progress: float, expected: TimingJudge.SwingResult, description: String) -> void:
	_check(TimingJudge.judge_swing(progress).result == expected, description)


func _expect_payout(
	outcome: TimingJudge.SwingOutcome, distance_m: int, coin_count: int, description: String
) -> void:
	var is_matched := outcome.distance_m == distance_m and outcome.coin_count == coin_count
	_check(is_matched, "%s（%d 公尺、%d 枚）" % [description, outcome.distance_m, outcome.coin_count])


func _expect_empty_no_swing(outcome: TimingJudge.SwingOutcome, description: String) -> void:
	_check(outcome.result == TimingJudge.SwingResult.NO_SWING, description)
	_expect_payout(outcome, 0, 0, description + "，沒有距離和金幣")


func _test_each_result() -> void:
	var sweet := TimingJudge.SWEET_SPOT_PROGRESS
	var hit_progress := sweet + (WINDOW_END_PROGRESS - sweet + HOME_RUN_HALF_PROGRESS) * 0.5
	_expect(sweet, TimingJudge.SwingResult.HOME_RUN, "剛好在最佳揮擊點：全壘打")
	_expect(hit_progress, TimingJudge.SwingResult.DOUBLE, "窗口邊緣和全壘打邊緣的正中間剛好 70 公尺：二壘安打")
	_expect(0.0, TimingJudge.SwingResult.TOO_EARLY, "球才剛出手：太早")
	_expect(1.0, TimingJudge.SwingResult.TOO_LATE, "球已經飛到面前：太晚")
	_expect_payout(TimingJudge.judge_swing(0.0), 0, 0, "太早沒有距離和金幣")
	_expect_payout(TimingJudge.judge_swing(1.0), 0, 0, "太晚沒有距離和金幣")
	_check(TimingJudge.judge_swing(0.0).sweet_spot_offset_progress < 0.0, "太早時差多少是負的（早）")
	_check(TimingJudge.judge_swing(1.0).sweet_spot_offset_progress > 0.0, "太晚時差多少是正的（晚）")
	_check(TimingJudge.judge_swing(sweet).has_swung, "揮了棒的答案記著有揮")
	var no_swing := TimingJudge.judge_no_swing()
	_expect_empty_no_swing(no_swing, "整球沒揮：沒揮")
	_check(not no_swing.has_swung, "整球沒揮的答案記著沒揮")
	var first := TimingJudge.judge_swing(hit_progress)
	var second := TimingJudge.judge_swing(hit_progress)
	var is_same := first.result == second.result and first.accuracy == second.accuracy
	_check(is_same and first.distance_m == second.distance_m, "同樣的揮棒問兩次，答案一模一樣")


func _test_edges() -> void:
	var sweet := TimingJudge.SWEET_SPOT_PROGRESS
	var margin := EDGE_MARGIN_PROGRESS
	_check(WINDOW_START_PROGRESS > 0.0, "判定範圍在球的出手點之後，才有太早的空間")
	_check(WINDOW_END_PROGRESS < 1.0, "判定範圍在球飛到打者面前之前，才有太晚的空間")
	_check(TimingJudge.HIT_WIDTH_PROGRESS == EXPECTED_HIT_WIDTH_PROGRESS, "打中窗口是全程的 14%")
	_check(HOME_RUN_HALF_PROGRESS * 2 == EXPECTED_HOME_RUN_WIDTH_PROGRESS, "全壘打窗口跟收窄前一樣寬")
	_expect(WINDOW_START_PROGRESS + margin, TimingJudge.SwingResult.SINGLE, "剛進窗口：一壘安打")
	_expect(WINDOW_START_PROGRESS - margin, TimingJudge.SwingResult.FOUL, "差一點進窗口：界外球")
	_expect(WINDOW_END_PROGRESS - margin, TimingJudge.SwingResult.SINGLE, "快離開窗口：一壘安打")
	_expect(WINDOW_END_PROGRESS + margin, TimingJudge.SwingResult.FOUL, "剛離開窗口：界外球")
	var home_run_start := sweet - HOME_RUN_HALF_PROGRESS
	var home_run_end := sweet + HOME_RUN_HALF_PROGRESS
	_expect(home_run_start + margin, TimingJudge.SwingResult.HOME_RUN, "全壘打前緣裡：全壘打")
	_expect(home_run_start - margin, TimingJudge.SwingResult.DOUBLE, "全壘打前緣外：二壘安打")
	_expect(home_run_end - margin, TimingJudge.SwingResult.HOME_RUN, "全壘打後緣裡：全壘打")
	_expect(home_run_end + margin, TimingJudge.SwingResult.DOUBLE, "全壘打後緣外：二壘安打")


func _test_distance_and_coins() -> void:
	var sweet := TimingJudge.SWEET_SPOT_PROGRESS
	var margin := DISTANCE_EDGE_MARGIN_PROGRESS
	var home_run := TimingJudge.judge_swing(sweet)
	_expect_payout(
		home_run, EXPECTED_HOME_RUN_DISTANCE_M, EXPECTED_HOME_RUN_COIN_COUNT, "全壘打固定 120 公尺 12 枚"
	)
	_check(is_equal_approx(home_run.accuracy, 1.0), "剛好在最佳揮擊點準度是 1")
	var window_edge := TimingJudge.judge_swing(WINDOW_START_PROGRESS + margin)
	_expect_payout(
		window_edge, EXPECTED_MIN_HIT_DISTANCE_M, EXPECTED_MIN_HIT_COIN_COUNT, "剛進窗口 40 公尺 4 枚"
	)
	var home_run_edge := TimingJudge.judge_swing(sweet - HOME_RUN_HALF_PROGRESS - margin)
	_check(home_run_edge.result == TimingJudge.SwingResult.DOUBLE, "全壘打前緣外一點點是二壘安打")
	_expect_payout(
		home_run_edge, EXPECTED_MAX_HIT_DISTANCE_M, EXPECTED_MAX_HIT_COIN_COUNT, "差一點全壘打 100 公尺"
	)
	var sample_offset := TimingJudge.HIT_WIDTH_PROGRESS * 0.5 * SAMPLE_OFFSET_TO_HALF_WIDTH
	var early_hit := TimingJudge.judge_swing(sweet - sample_offset)
	_expect_payout(early_hit, SAMPLE_DISTANCE_M, SAMPLE_COIN_COUNT, "早了半寬的八成，金幣取整數")
	var late_hit := TimingJudge.judge_swing(sweet + sample_offset)
	_expect_payout(late_hit, SAMPLE_DISTANCE_M, SAMPLE_COIN_COUNT, "晚了同樣多也一樣遠")


# 從窗口前緣一路掃到最佳揮擊點：距離不會變近、金幣不會變少，打中都落在 40 到 100。
func _test_distance_grows_with_accuracy() -> void:
	var previous := TimingJudge.judge_swing(WINDOW_START_PROGRESS)
	var bad_step_count := 0
	for step_index in range(DISTANCE_SCAN_STEP_COUNT + 1):
		var step_fraction := float(step_index) / DISTANCE_SCAN_STEP_COUNT
		var outcome := TimingJudge.judge_swing(
			lerpf(WINDOW_START_PROGRESS, TimingJudge.SWEET_SPOT_PROGRESS, step_fraction)
		)
		var is_hit := (
			outcome.result in [TimingJudge.SwingResult.SINGLE, TimingJudge.SwingResult.DOUBLE]
		)
		var is_bad := (
			outcome.distance_m < previous.distance_m
			or outcome.coin_count < previous.coin_count
			or outcome.coin_count != floori(outcome.distance_m / EXPECTED_METERS_PER_COIN)
			or (is_hit and outcome.distance_m < EXPECTED_MIN_HIT_DISTANCE_M)
			or (is_hit and outcome.distance_m > EXPECTED_MAX_HIT_DISTANCE_M)
		)
		if is_bad:
			bad_step_count += 1
		previous = outcome
	_check(bad_step_count == 0, "越準距離金幣只增不減、打中在 40 到 100 公尺、金幣是公尺除以 10")


func _test_invalid_input() -> void:
	print("（接下來 3 行 ERROR 是故意餵壞的進度，屬於預期）")
	for progress: float in [INVALID_NEGATIVE_PROGRESS, INVALID_OVER_PROGRESS, NAN]:
		var outcome := TimingJudge.judge_swing(progress)
		_expect_empty_no_swing(outcome, "不合法的進度（%s）：當成沒揮" % progress)
		_check(is_zero_approx(outcome.accuracy), "不合法的進度（%s）：準度是 0" % progress)


# 多米 2026-12-20 定：打中窗口外面兩側各一圈是界外球，再外面才是太早、太晚。
func _test_foul() -> void:
	var margin := EDGE_MARGIN_PROGRESS
	var foul := TimingJudge.SwingResult.FOUL
	var foul_start := WINDOW_START_PROGRESS - EXPECTED_FOUL_WIDTH_PROGRESS
	var foul_end := WINDOW_END_PROGRESS + EXPECTED_FOUL_WIDTH_PROGRESS
	_expect(foul_start - margin, TimingJudge.SwingResult.TOO_EARLY, "還沒到界外範圍：太早")
	_expect(foul_start + margin, foul, "剛進早的那側界外範圍：界外球")
	_expect(foul_end - margin, foul, "快離開晚的那側界外範圍：界外球")
	_expect(foul_end + margin, TimingJudge.SwingResult.TOO_LATE, "離開界外範圍：太晚")
	var early_foul := TimingJudge.judge_swing(foul_start + margin)
	_expect_payout(early_foul, 0, 0, "界外球沒有距離和金幣")
	_check(early_foul.has_swung and is_zero_approx(early_foul.accuracy), "界外球記著有揮、準度 0")
	_check(not TimingJudge.is_in_hit_window(foul_start + margin), "界外範圍圓圈不會變綠")


# 70 公尺是準度走了打中範圍的一半：離最佳揮擊點是打中半寬的 1 − 0.5905 ÷ 2 = 0.7048。從外往內掃，換成二壘安打只發生一次。
func _test_single_and_double() -> void:
	var half_width := TimingJudge.HIT_WIDTH_PROGRESS * 0.5
	var boundary_offset := half_width * EXPECTED_DOUBLE_EDGE_TO_HALF_WIDTH
	var step := half_width * DOUBLE_EDGE_MARGIN_TO_HALF_WIDTH
	for side: float in [-1.0, 1.0]:
		var outer := TimingJudge.judge_swing(
			TimingJudge.SWEET_SPOT_PROGRESS + side * (boundary_offset + step)
		)
		var inner := TimingJudge.judge_swing(
			TimingJudge.SWEET_SPOT_PROGRESS + side * (boundary_offset - step)
		)
		_check(outer.result == TimingJudge.SwingResult.SINGLE, "比 70 公尺近一點：一壘安打")
		_check(inner.result == TimingJudge.SwingResult.DOUBLE, "比 70 公尺遠一點：二壘安打")
		_check(
			(
				outer.distance_m < EXPECTED_DOUBLE_DISTANCE_M
				and inner.distance_m >= EXPECTED_DOUBLE_DISTANCE_M
			),
			"分界在 70 公尺（%d、%d）" % [outer.distance_m, inner.distance_m]
		)


func _test_hit_window_query() -> void:
	var margin := EDGE_MARGIN_PROGRESS
	var sweet := TimingJudge.SWEET_SPOT_PROGRESS
	_check(TimingJudge.is_in_hit_window(sweet), "時機查詢：最佳揮擊點在窗口內")
	_check(TimingJudge.is_in_hit_window(WINDOW_START_PROGRESS + margin), "時機查詢：剛進窗口")
	_check(not TimingJudge.is_in_hit_window(WINDOW_START_PROGRESS - margin), "時機查詢：還沒進窗口")
	_check(not TimingJudge.is_in_hit_window(WINDOW_END_PROGRESS + margin), "時機查詢：已經離開窗口")
	print("（接下來 1 行 ERROR 是故意餵壞的進度，屬於預期）")
	_check(not TimingJudge.is_in_hit_window(NAN), "時機查詢：不是數字的進度不在窗口內")


func _calc_expected_result(offset_sec: float, duration_sec: float) -> TimingJudge.SwingResult:
	var hit_half_sec := TimingJudge.HIT_WIDTH_PROGRESS * 0.5 * duration_sec
	var foul_half_sec := hit_half_sec + EXPECTED_FOUL_WIDTH_PROGRESS * duration_sec
	if offset_sec < -foul_half_sec - FLOAT_TOLERANCE_SEC:
		return TimingJudge.SwingResult.TOO_EARLY
	if offset_sec > foul_half_sec + FLOAT_TOLERANCE_SEC:
		return TimingJudge.SwingResult.TOO_LATE
	if absf(offset_sec) > hit_half_sec + FLOAT_TOLERANCE_SEC:
		return TimingJudge.SwingResult.FOUL
	if absf(offset_sec) <= HOME_RUN_HALF_PROGRESS * duration_sec:
		return TimingJudge.SwingResult.HOME_RUN
	# 分界四捨五入到整數公尺，所以用距離算：半寬到全壘打邊緣，40 到 100 公尺照比例。
	var inward_share := (
		(hit_half_sec - absf(offset_sec)) / (hit_half_sec - HOME_RUN_HALF_PROGRESS * duration_sec)
	)
	var distance_m := roundi(
		lerpf(EXPECTED_MIN_HIT_DISTANCE_M, EXPECTED_MAX_HIT_DISTANCE_M, inward_share)
	)
	if distance_m >= EXPECTED_DOUBLE_DISTANCE_M:
		return TimingJudge.SwingResult.DOUBLE
	return TimingJudge.SwingResult.SINGLE


# 用遊戲實際的節拍去掃一整球。測試自己用秒數算窗口，不借用被測的算式來對答案。
func _test_tick_scan(pitch_type: PitchPath.PitchType) -> void:
	var tick_sec := 1.0 / Engine.physics_ticks_per_second
	var duration_sec := PitchSpeed.get_duration_sec(pitch_type)
	var sweet_sec := TimingJudge.SWEET_SPOT_PROGRESS * duration_sec
	var mismatch_count := 0
	var ring_mismatch_count := 0
	var tick_counts := {}
	for tick_index in range(ceili(duration_sec / tick_sec) + 1):
		var elapsed_sec := tick_index * tick_sec
		var offset_sec := minf(elapsed_sec, duration_sec) - sweet_sec
		var progress := PitchPath.calc_pitch_progress(elapsed_sec, pitch_type)
		var result := TimingJudge.judge_swing(progress).result
		tick_counts[result] = tick_counts.get(result, 0) + 1
		if result != _calc_expected_result(offset_sec, duration_sec):
			mismatch_count += 1
		var is_hit := (
			result
			in [
				TimingJudge.SwingResult.SINGLE,
				TimingJudge.SwingResult.DOUBLE,
				TimingJudge.SwingResult.HOME_RUN
			]
		)
		if TimingJudge.is_in_hit_window(progress) != is_hit:
			ring_mismatch_count += 1
	_check(mismatch_count == 0, "每一拍的結果都跟用秒數算的窗口一致")
	_check(ring_mismatch_count == 0, "每一拍圓圈變綠都等於這時揮棒是安打以上")
	_check(tick_counts.size() == TIMING_RESULT_KIND_COUNT, "六種時機結果都出現")
	_check(not tick_counts.has(TimingJudge.SwingResult.NO_SWING), "有揮棒、進度合法，結果不會是沒揮")
	var home_run_tick_count: int = tick_counts.get(TimingJudge.SwingResult.HOME_RUN, 0)
	_check(
		home_run_tick_count == EXPECTED_HOME_RUN_TICK_COUNTS[pitch_type],
		(
			"球種 %d 的全壘打窗口落在 %d 拍上（實際 %d 拍）"
			% [pitch_type, EXPECTED_HOME_RUN_TICK_COUNTS[pitch_type], home_run_tick_count]
		)
	)
