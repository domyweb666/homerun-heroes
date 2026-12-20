class_name PitchPath
extends RefCounted
## 回答五件事：「這一球是哪一種球、多快」、「這一輪投到第幾球要變多快」、「投出後第幾秒，過了全程時間的幾成」、
## 「投出後第幾秒，球在路上飛了多遠」（兩個都是 0 在投手出手點，1 在打者面前）、
## 「這一球往哪一格飛」，和「這裡比直直飛向那一格偏開幾格」。
## 判定和時機圓環看時間的幾成，畫球看飛了多遠，兩個由同一個秒數算出來。
## 分成兩個，以後球加速減速只改畫面上球在哪，不改什麼時候該揮（多米 2026-12-13 定的）。
## 好球帶哪一格只是畫面表現，打不打得中只看時機。

# 每種球只差在飛多久、多快、往哪彎多少。打不打得中一樣只看時機。
# 新的球種加在最後面，舊的編號才不會變。
enum PitchType { FASTBALL, CURVEBALL, CHANGEUP, SLIDER }

const PITCH_TYPE_COUNT: int = 4
# 飛行秒數照參考錄影量的：慢的球從出手到本壘約 0.93 秒，中等的約 0.73 秒，
# 最快的那種只量到 0.47 到 0.6 秒就被打掉，取 0.6。
# 判定窗口是全程的 17%，球越快，換成時間越短（快速球約 0.10 秒）。
const FASTBALL_DURATION_SEC: float = 0.6
const CURVEBALL_DURATION_SEC: float = 0.73
const CHANGEUP_DURATION_SEC: float = 0.93
# 滑球「中快」，取快速球和曲球中間（多米 2026-12-13 核准）。
const SLIDER_DURATION_SEC: float = 0.66
# 畫面上顯示的球速。每一種球固定一個數字，飛得越久的數字越小。
const FASTBALL_SPEED_KMH: int = 150
const CURVEBALL_SPEED_KMH: int = 132
const CHANGEUP_SPEED_KMH: int = 100
const SLIDER_SPEED_KMH: int = 141
# 轉彎往哪彎、彎幾格（好球帶一格為單位，往右、往下是正的）。球走一條拋物線：比出手點到落點的直線
# 先往反方向偏開，飛到一半偏最多、剛好這麼多格，再彎回落點。滑球先往右再往打者那邊（畫面左邊）掃過來；
# 曲球往下掉，前段偏在上面，看起來像先往上飄。快速球、變速球不轉彎。
const SLIDER_BREAK_CELLS: Vector2 = Vector2(-1.8, 0)
const CURVEBALL_BREAK_CELLS: Vector2 = Vector2(0, 3)
# 好球帶切成 3x3。格子照玩家看到的方向編號：0 在左上、橫著數、8 在右下；正中間那一格是 4。
const STRIKE_ZONE_COLUMN_COUNT: int = 3
const STRIKE_ZONE_CELL_COUNT: int = STRIKE_ZONE_COLUMN_COUNT * STRIKE_ZONE_COLUMN_COUNT
# 投完幾球時快幾倍，中間直線內插。球數照倍數排，不等距：撐 5 球的新手和撐 100 球的高手，各自都感覺得到一路變快。
# 最後一點放在沒人打得到的地方，玩得到的範圍裡難度才會一直升（方法見 E:/無限難度研究/開局就難的難度調法.md）。
# 最後一點是硬上限，抽到快的球也不超過它：再快，快速球的全壘打窗口就不到 60Hz 的一格，按得再準也可能打不出全壘打。
const MAX_SPEED_SCALE: float = 2.0
const SPEED_SCALE_BY_PITCH_COUNT: Dictionary[int, float] = {
	0: 1.0, 6: 1.15, 15: 1.32, 40: 1.62, 100: 1.85, 250: 1.95, 1000: MAX_SPEED_SCALE
}
const BASE_SPEED_SCALE: float = 1.0
# 每一球的快慢在表上的倍率上下差這麼多。球種名稱投之前就亮出來，同一種球每次一樣快的話，
# 背熟四種拍子不看球也能一直打（多米 2026-12-20 同意加）。
const PITCH_SPEED_SPREAD: float = 0.2


static func is_valid_cell(cell: int) -> bool:
	return cell >= 0 and cell < STRIKE_ZONE_CELL_COUNT


# 亂數由打擊畫面擲好傳進來，同樣的數字一定換到同一格，九格機會一樣。只投好球帶（多米 2026-12-20 定）。
static func calc_target_cell(cell_roll: int) -> int:
	return posmod(cell_roll, STRIKE_ZONE_CELL_COUNT)


# 越投越快：這一輪已經投完幾球，換成時間走多快。四種球一起變快，打擊畫面拿它乘每一步的秒數，
# 球、圓環、判定窗口就一起變快。球數壞掉時回 1，照原本的速度投。
# 快慢的亂數由打擊畫面擲好傳進來：0 是最慢、0.5 剛好是表上的倍率、1 是最快。亂數壞掉時照表上的倍率。
static func calc_speed_scale(pitch_count: int, speed_roll: float) -> float:
	if pitch_count < 0:
		push_error("PitchPath.calc_speed_scale：球數不合法（%d），照原本的速度" % pitch_count)
		return BASE_SPEED_SCALE
	var table_scale := _calc_table_speed_scale(pitch_count)
	if is_nan(speed_roll) or speed_roll < 0.0 or speed_roll > 1.0:
		push_error("PitchPath.calc_speed_scale：快慢的亂數不合法（%s），照表上的倍率" % speed_roll)
		return table_scale
	var spread_scale := lerpf(1.0 - PITCH_SPEED_SPREAD, 1.0 + PITCH_SPEED_SPREAD, speed_roll)
	return minf(table_scale * spread_scale, MAX_SPEED_SCALE)


static func _calc_table_speed_scale(pitch_count: int) -> float:
	var previous_count := 0
	var previous_scale := BASE_SPEED_SCALE
	for next_count in SPEED_SCALE_BY_PITCH_COUNT:
		var next_scale := SPEED_SCALE_BY_PITCH_COUNT[next_count]
		if pitch_count < next_count:
			return remap(pitch_count, previous_count, next_count, previous_scale, next_scale)
		previous_count = next_count
		previous_scale = next_scale
	return previous_scale


static func is_valid_pitch_type(pitch_type: int) -> bool:
	return pitch_type >= 0 and pitch_type < PITCH_TYPE_COUNT


# 亂數由打擊畫面擲好傳進來，這裡只換成球種。每種機會一樣（多米 2026-12-13：先全部隨機）。
static func calc_pitch_type(pitch_roll: int) -> PitchType:
	return posmod(pitch_roll, PITCH_TYPE_COUNT) as PitchType


# 球種壞掉時當成最慢的那種：玩家有最多時間反應，這一球照樣打得完。
static func get_duration_sec(pitch_type: PitchType) -> float:
	match pitch_type:
		PitchType.FASTBALL:
			return FASTBALL_DURATION_SEC
		PitchType.CURVEBALL:
			return CURVEBALL_DURATION_SEC
		PitchType.CHANGEUP:
			return CHANGEUP_DURATION_SEC
		PitchType.SLIDER:
			return SLIDER_DURATION_SEC
	push_error("PitchPath.get_duration_sec：不認得的球種（%d），當成最慢的球" % pitch_type)
	return CHANGEUP_DURATION_SEC


static func _get_base_speed_kmh(pitch_type: PitchType) -> int:
	match pitch_type:
		PitchType.FASTBALL:
			return FASTBALL_SPEED_KMH
		PitchType.CURVEBALL:
			return CURVEBALL_SPEED_KMH
		PitchType.CHANGEUP:
			return CHANGEUP_SPEED_KMH
		PitchType.SLIDER:
			return SLIDER_SPEED_KMH
	push_error("PitchPath._get_base_speed_kmh：不認得的球種（%d），當成最慢的球" % pitch_type)
	return CHANGEUP_SPEED_KMH


# 畫面上顯示的球速，跟著這一球變快的倍率走。
static func get_speed_kmh(pitch_type: PitchType, speed_scale: float) -> int:
	return roundi(_get_base_speed_kmh(pitch_type) * speed_scale)


# 球種壞掉時不轉彎：球直直飛進落點，玩家照樣看得懂。
static func get_break_cells(pitch_type: PitchType) -> Vector2:
	match pitch_type:
		PitchType.FASTBALL, PitchType.CHANGEUP:
			return Vector2.ZERO
		PitchType.CURVEBALL:
			return CURVEBALL_BREAK_CELLS
		PitchType.SLIDER:
			return SLIDER_BREAK_CELLS
	push_error("PitchPath.get_break_cells：不認得的球種（%d），當成不轉彎" % pitch_type)
	return Vector2.ZERO


static func is_valid_elapsed_sec(elapsed_sec: float) -> bool:
	return not is_nan(elapsed_sec) and elapsed_sec >= 0.0


static func is_pitch_finished(elapsed_sec: float, pitch_type: PitchType) -> bool:
	if not is_valid_elapsed_sec(elapsed_sec):
		# 時間壞掉時當成飛完，畫面才會收尾進下一球，不會卡在這一球裡。
		push_error("PitchPath.is_pitch_finished：投球秒數不合法（%s），當成已經飛完" % elapsed_sec)
		return true
	return elapsed_sec >= get_duration_sec(pitch_type)


# 幾成跟時間成正比，判定窗口換成秒數才單純。球種只決定全程飛幾秒。
static func calc_pitch_progress(elapsed_sec: float, pitch_type: PitchType) -> float:
	if not is_valid_elapsed_sec(elapsed_sec):
		push_error("PitchPath.calc_pitch_progress：投球秒數不合法（%s），球留在出手點" % elapsed_sec)
		return 0.0
	return minf(elapsed_sec / get_duration_sec(pitch_type), 1.0)


# 三種球現在都等速，飛了多遠跟時間的幾成一樣；之後加減速只改這裡。
# 秒數壞掉時球留在出手點，跟 calc_pitch_progress 同一個方向。
static func calc_travel_fraction(elapsed_sec: float, pitch_type: PitchType) -> float:
	if not is_valid_elapsed_sec(elapsed_sec):
		push_error("PitchPath.calc_travel_fraction：投球秒數不合法（%s），球留在出手點" % elapsed_sec)
		return 0.0
	return minf(elapsed_sec / get_duration_sec(pitch_type), 1.0)


# calc_pitch_progress 倒過來：飛到幾成是投出後第幾秒。
# 幾成壞掉時回第 0 秒，跟秒數壞掉時球留在出手點同一個方向。
static func calc_elapsed_sec(progress: float, pitch_type: PitchType) -> float:
	if is_nan(progress) or progress < 0.0 or progress > 1.0:
		push_error("PitchPath.calc_elapsed_sec：幾成不合法（%s），當成第 0 秒" % progress)
		return 0.0
	return progress * get_duration_sec(pitch_type)


# 球比直直飛向落點那條線偏開幾格。等加速度的拋物線，跟真的球受重力和旋轉影響的飛法一樣：從頭到尾同一條式子，
# 中間不換，畫面上才不會有折角（多米 2026-12-20：「球的曲線角度最好符合數學曲線」）。
# 出手時是 0，飛到最佳揮擊點那個位置又剛好是 0（在落點上），圓環和判定都不受影響；過了之後照同一條線繼續彎。
# 轉彎是路上的事，所以看球飛了多遠（calc_travel_fraction），不看過了幾秒。
# 最佳揮擊點由畫面傳 TimingJudge 的常數進來，兩個深模組才不會互相引用。
# 回傳格子數，換成公尺由畫面做。輸入壞掉時回 0，球不轉彎、照樣打得完。
static func calc_break_offset_cells(
	travel_fraction: float, sweet_spot_progress: float, pitch_type: PitchType
) -> Vector2:
	if is_nan(travel_fraction) or travel_fraction < 0.0 or travel_fraction > 1.0:
		push_error("PitchPath.calc_break_offset_cells：飛了多遠不合法（%s），不轉彎" % travel_fraction)
		return Vector2.ZERO
	if is_nan(sweet_spot_progress) or sweet_spot_progress <= 0.0 or sweet_spot_progress > 1.0:
		push_error("PitchPath.calc_break_offset_cells：最佳揮擊點不合法（%s），不轉彎" % sweet_spot_progress)
		return Vector2.ZERO
	var path_share := travel_fraction / sweet_spot_progress
	# 路走一半時 path_share × (1 − path_share) 是四分之一，乘回 2 × 2 才剛好偏那麼多格。
	return -get_break_cells(pitch_type) * path_share * (1.0 - path_share) * 2.0 * 2.0
