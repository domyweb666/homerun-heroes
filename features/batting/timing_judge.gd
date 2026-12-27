class_name TimingJudge
extends RefCounted
## 只看時機：揮棒那一刻過了全程時間的幾成。球往好球帶哪一格飛不影響判定。
## 從準到不準：全壘打、二壘安打、一壘安打、界外球、太早或太晚。
## 幾成由畫面向 PitchPath 問來，畫球用的也是同一個。
## 畫面上的圓圈要不要變色也是問這裡，看到的和算的才會一致。
## 飛多遠、準度也只在這裡算，結果字和除錯顯示只拿這裡的答案去顯示。

# NO_SWING 是好球整球沒揮，也是輸入壞掉時的安全值：沒有距離。
enum SwingResult { NO_SWING, TOO_EARLY, TOO_LATE, FOUL, SINGLE, DOUBLE, HOME_RUN }

# 換成時間要看球種飛幾秒、第一球就有的 1.3 倍快（都在 PitchPath），最快的球約投出後第 0.37 秒，最慢的約第 0.57 秒。
const SWEET_SPOT_PROGRESS: float = 0.8
# 前後加起來的寬度。第一球換成時間約 0.065 秒（最快的球）到 0.1 秒（最慢的球），球變快就跟著變短。
# 加上界外球那兩圈，訂在球還沒加快時新手就有四成會漏（模擬玩家，沒用真人校準）：開局就難，之後靠變快再一路變難。
const HIT_WIDTH_PROGRESS: float = 0.14
# 打中窗口正中間是全壘打，平常這麼寬。球快到換成時間不到下面那個秒數時，照秒數放寬。
const HOME_RUN_WIDTH_PROGRESS: float = 0.172 / 3.0
# 手機一秒畫 60 格，揮棒最細只分得出一格。全壘打不到兩格的話，打中之後拿幾分就變成看手氣（多米 2026-12-28 同意）。
const HOME_RUN_MIN_SEC: float = 2.0 / 60.0
# 剛好兩格寬時，兩頭的那一格會落在邊界上，小數的誤差不能把它們算到外面去。
const EDGE_TOLERANCE_PROGRESS: float = 0.000001
# 打中窗口外面，早的那側和晚的那側各多這麼寬算界外球，第一球換成時間約 0.012 到 0.018 秒。
# 界外球不算好球，這一圈太寬的話，高手怎麼打都不會結束；窄到 0.02，曲球在 60Hz 上會永遠打不出界外球。
const FOUL_WIDTH_PROGRESS: float = 0.025
# 安打的距離從窗口邊緣的最近，線性長到全壘打範圍邊緣的最遠。全壘打固定比安打最遠還遠，一眼分得出來。
const HIT_MIN_DISTANCE_M: int = 40
const HIT_MAX_DISTANCE_M: int = 100
const HOME_RUN_DISTANCE_M: int = 120
# 飛到這麼遠算二壘安打，不到算一壘安打。
const DOUBLE_MIN_DISTANCE_M: int = 70


# 一次揮棒（或整球沒揮）的答案。畫面只拿這些欄位顯示，不自己再算一次。
class SwingOutcome:
	extends RefCounted
	var result: SwingResult = SwingResult.NO_SWING
	var distance_m: int = 0
	# 0 是在打中窗口邊緣或窗口外，1 是剛好在最佳揮擊點。
	var accuracy: float = 0.0
	# 揮棒那一刻比最佳揮擊點早（負的）或晚（正的）幾成。
	var sweet_spot_offset_progress: float = 0.0
	var has_swung: bool = false


# 圓圈變不變綠也問這裡，畫面不自己算窗口。
static func is_in_hit_window(swing_progress: float) -> bool:
	if not _is_valid_progress(swing_progress):
		push_error("TimingJudge.is_in_hit_window：投球進度不合法（%s），當成不在窗口內" % swing_progress)
		return false
	return absf(swing_progress - SWEET_SPOT_PROGRESS) <= HIT_WIDTH_PROGRESS * 0.5


# flight_sec 是這一球實際從出手飛到打者面前要幾秒，變快的倍率已經算進去，全壘打有多寬看這個。
# 進度壞掉時倒向「沒揮」：寧可這一球白打，也不給算不出來的距離。
static func judge_swing(swing_progress: float, flight_sec: float) -> SwingOutcome:
	var outcome := SwingOutcome.new()
	outcome.has_swung = true
	if not _is_valid_progress(swing_progress):
		push_error("TimingJudge.judge_swing：投球進度不合法（%s），當成沒揮" % swing_progress)
		return outcome
	outcome.sweet_spot_offset_progress = swing_progress - SWEET_SPOT_PROGRESS
	outcome.accuracy = _calc_accuracy(outcome.sweet_spot_offset_progress)
	var home_run_width := calc_home_run_width_progress(flight_sec)
	var offset_progress := outcome.sweet_spot_offset_progress
	outcome.distance_m = _calc_distance_m(offset_progress, outcome.accuracy, home_run_width)
	outcome.result = _calc_timing_result(offset_progress, outcome.distance_m, home_run_width)
	return outcome


static func judge_no_swing() -> SwingOutcome:
	return SwingOutcome.new()


# 全壘打的範圍佔全程幾成：平常的寬度和兩格時間取寬的，最寬到整個打中窗口。秒數壞掉時不放寬。
static func calc_home_run_width_progress(flight_sec: float) -> float:
	if is_nan(flight_sec) or flight_sec <= 0.0:
		push_error("TimingJudge：球飛的秒數不合法（%s），全壘打照平常的寬度" % flight_sec)
		return HOME_RUN_WIDTH_PROGRESS
	return clampf(HOME_RUN_MIN_SEC / flight_sec, HOME_RUN_WIDTH_PROGRESS, HIT_WIDTH_PROGRESS)


static func _is_valid_progress(swing_progress: float) -> bool:
	return not is_nan(swing_progress) and swing_progress >= 0.0 and swing_progress <= 1.0


# 由外往內看：太早太晚、界外、安打，最中間是全壘打。安打是一壘還是二壘看飛多遠。
# 打中窗口的邊界跟 is_in_hit_window 同一條，圓圈變綠時揮一定是安打以上。
static func _calc_timing_result(
	offset_progress: float, distance_m: int, home_run_width: float
) -> SwingResult:
	if absf(offset_progress) > HIT_WIDTH_PROGRESS * 0.5 + FOUL_WIDTH_PROGRESS:
		return SwingResult.TOO_EARLY if offset_progress < 0.0 else SwingResult.TOO_LATE
	if absf(offset_progress) > HIT_WIDTH_PROGRESS * 0.5:
		return SwingResult.FOUL
	if _is_home_run_timing(offset_progress, home_run_width):
		return SwingResult.HOME_RUN
	return SwingResult.DOUBLE if distance_m >= DOUBLE_MIN_DISTANCE_M else SwingResult.SINGLE


static func _is_home_run_timing(offset_progress: float, home_run_width: float) -> bool:
	return absf(offset_progress) <= home_run_width * 0.5 + EDGE_TOLERANCE_PROGRESS


static func _calc_accuracy(sweet_spot_offset_progress: float) -> float:
	return maxf(1.0 - absf(sweet_spot_offset_progress) / (HIT_WIDTH_PROGRESS * 0.5), 0.0)


# 安打的準度從 0（窗口邊緣）到全壘打範圍邊緣那個準度，線性換成最近到最遠。窗口外（界外、太早、太晚）是 0。
# 全壘打放寬時安打只剩外圈，一壘和二壘照樣各分一半。
static func _calc_distance_m(offset_progress: float, accuracy: float, home_run_width: float) -> int:
	if absf(offset_progress) > HIT_WIDTH_PROGRESS * 0.5:
		return 0
	if _is_home_run_timing(offset_progress, home_run_width):
		return HOME_RUN_DISTANCE_M
	var home_run_edge_accuracy := 1.0 - home_run_width / HIT_WIDTH_PROGRESS
	var hit_band_fraction := minf(accuracy / home_run_edge_accuracy, 1.0)
	return roundi(lerpf(HIT_MIN_DISTANCE_M, HIT_MAX_DISTANCE_M, hit_band_fraction))
