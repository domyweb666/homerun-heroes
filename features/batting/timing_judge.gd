class_name TimingJudge
extends RefCounted
## 只看時機：揮棒那一刻過了全程時間的幾成。球往好球帶哪一格飛不影響判定。
## 從準到不準：全壘打、二壘安打、一壘安打、界外球、太早或太晚。
## 幾成由畫面向 PitchPath 問來，畫球用的也是同一個。
## 畫面上的圓圈要不要變色也是問這裡，看到的和算的才會一致。
## 飛多遠、幾枚金幣、準度也只在這裡算，結果字和除錯顯示只拿這裡的答案去顯示。

# NO_SWING 是好球整球沒揮，也是輸入壞掉時的安全值：沒有距離、沒有金幣。
enum SwingResult { NO_SWING, TOO_EARLY, TOO_LATE, FOUL, SINGLE, DOUBLE, HOME_RUN }

# 換成時間要看球種飛幾秒、第一球就有的 1.3 倍快（都在 PitchPath），最快的球約投出後第 0.37 秒，最慢的約第 0.57 秒。
const SWEET_SPOT_PROGRESS: float = 0.8
# 前後加起來的寬度。第一球換成時間約 0.065 秒（最快的球）到 0.1 秒（最慢的球），球變快就跟著變短。
# 加上界外球那兩圈，訂在球還沒加快時新手就有四成會漏（模擬玩家，沒用真人校準）：開局就難，之後靠變快再一路變難。
const HIT_WIDTH_PROGRESS: float = 0.14
# 打中窗口正中間是全壘打，第一球換成時間約 0.026 秒（最快的球）到 0.041 秒（最慢的球）。
# 打中窗口收窄時這個寬度沒有跟著縮：快速球第一球只剩 60Hz 的一格半，再窄手機上幾乎按不到。
const HOME_RUN_WIDTH_PROGRESS: float = 0.172 / 3.0
# 打中窗口外面，早的那側和晚的那側各多這麼寬算界外球，第一球換成時間約 0.012 到 0.018 秒。
# 界外球不算好球，這一圈太寬的話，高手怎麼打都不會結束；窄到 0.02，曲球在 60Hz 上會永遠打不出界外球。
const FOUL_WIDTH_PROGRESS: float = 0.025
# 安打的距離從窗口邊緣的最近，線性長到全壘打範圍邊緣的最遠。全壘打固定比安打最遠還遠，一眼分得出來。
const HIT_MIN_DISTANCE_M: int = 40
const HIT_MAX_DISTANCE_M: int = 100
const HOME_RUN_DISTANCE_M: int = 120
# 飛到這麼遠算二壘安打，不到算一壘安打。
const DOUBLE_MIN_DISTANCE_M: int = 70
# 金幣是公尺數除以這個數取整數。
const METERS_PER_COIN: int = 10


# 一次揮棒（或整球沒揮）的答案。畫面只拿這些欄位顯示，不自己再算一次。
class SwingOutcome:
	extends RefCounted
	var result: SwingResult = SwingResult.NO_SWING
	var distance_m: int = 0
	var coin_count: int = 0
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


# 進度壞掉時倒向「沒揮」：寧可這一球白打，也不給算不出來的距離和金幣。
static func judge_swing(swing_progress: float) -> SwingOutcome:
	var outcome := SwingOutcome.new()
	outcome.has_swung = true
	if not _is_valid_progress(swing_progress):
		push_error("TimingJudge.judge_swing：投球進度不合法（%s），當成沒揮" % swing_progress)
		return outcome
	outcome.sweet_spot_offset_progress = swing_progress - SWEET_SPOT_PROGRESS
	outcome.accuracy = _calc_accuracy(outcome.sweet_spot_offset_progress)
	outcome.distance_m = _calc_distance_m(outcome.sweet_spot_offset_progress, outcome.accuracy)
	outcome.result = _calc_timing_result(outcome.sweet_spot_offset_progress, outcome.distance_m)
	outcome.coin_count = floori(float(outcome.distance_m) / METERS_PER_COIN)
	return outcome


static func judge_no_swing() -> SwingOutcome:
	return SwingOutcome.new()


static func _is_valid_progress(swing_progress: float) -> bool:
	return not is_nan(swing_progress) and swing_progress >= 0.0 and swing_progress <= 1.0


# 由外往內看：太早太晚、界外、安打，最中間是全壘打。安打是一壘還是二壘看飛多遠。
# 打中窗口的邊界跟 is_in_hit_window 同一條，圓圈變綠時揮一定是安打以上。
static func _calc_timing_result(offset_progress: float, distance_m: int) -> SwingResult:
	if absf(offset_progress) > HIT_WIDTH_PROGRESS * 0.5 + FOUL_WIDTH_PROGRESS:
		return SwingResult.TOO_EARLY if offset_progress < 0.0 else SwingResult.TOO_LATE
	if absf(offset_progress) > HIT_WIDTH_PROGRESS * 0.5:
		return SwingResult.FOUL
	if _is_home_run_timing(offset_progress):
		return SwingResult.HOME_RUN
	return SwingResult.DOUBLE if distance_m >= DOUBLE_MIN_DISTANCE_M else SwingResult.SINGLE


static func _is_home_run_timing(offset_progress: float) -> bool:
	return absf(offset_progress) <= HOME_RUN_WIDTH_PROGRESS * 0.5


static func _calc_accuracy(sweet_spot_offset_progress: float) -> float:
	return maxf(1.0 - absf(sweet_spot_offset_progress) / (HIT_WIDTH_PROGRESS * 0.5), 0.0)


# 安打的準度從 0（窗口邊緣）到全壘打範圍邊緣那個準度，線性換成最近到最遠。窗口外（界外、太早、太晚）是 0。
static func _calc_distance_m(offset_progress: float, accuracy: float) -> int:
	if absf(offset_progress) > HIT_WIDTH_PROGRESS * 0.5:
		return 0
	if _is_home_run_timing(offset_progress):
		return HOME_RUN_DISTANCE_M
	var home_run_edge_accuracy := 1.0 - HOME_RUN_WIDTH_PROGRESS / HIT_WIDTH_PROGRESS
	var hit_band_fraction := minf(accuracy / home_run_edge_accuracy, 1.0)
	return roundi(lerpf(HIT_MIN_DISTANCE_M, HIT_MAX_DISTANCE_M, hit_band_fraction))
