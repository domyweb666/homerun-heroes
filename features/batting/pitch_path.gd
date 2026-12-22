class_name PitchPath
extends RefCounted
## 回答六件事：「這一球是哪一種球、多快」、「這一輪投到第幾球要變多快」、「投出後第幾秒，過了全程時間的幾成」、
## 「投出後第幾秒，球在路上飛了多遠」（兩個都是 0 在投手出手點，1 在打者面前）、
## 「這一球往哪一格飛」和「這裡比直直飛向那一格偏開幾格」、「現在看不看得到球、分身在哪」。
## 判定和時機圓環看時間的幾成，畫球看飛了多遠，兩個由同一個秒數算出來：急停球煞車再猛衝只改畫面上球在哪，
## 不改什麼時候該揮（多米 2026-12-13 定的）。
## 好球帶哪一格只是畫面表現，打不打得中只看時機。

# 每種球只差在飛多久、多快、往哪彎多少。打不打得中一樣只看時機。
# 新的球種加在最後面，舊的編號才不會變。
enum PitchType {
	FASTBALL,
	CURVEBALL,
	CHANGEUP,
	SLIDER,
	KNUCKLEBALL,
	SPIRAL_BALL,
	CLONE_BALL,
	STOP_BALL,
	HIDDEN_BALL
}

const PITCH_TYPE_COUNT: int = 9
# 飛行秒數照參考錄影量的：慢的球從出手到本壘約 0.93 秒，中等的約 0.73 秒，快的取 0.6 秒，滑球取快速球和曲球中間。
# 判定窗口是全程的 14%，球越快，換成時間越短。特殊球都不比快速球快；變速球留著當最慢的那種。
const DURATIONS_SEC: Dictionary[PitchType, float] = {
	PitchType.FASTBALL: 0.6,
	PitchType.CURVEBALL: 0.73,
	PitchType.CHANGEUP: 0.93,
	PitchType.SLIDER: 0.66,
	PitchType.KNUCKLEBALL: 0.9,
	PitchType.SPIRAL_BALL: 0.75,
	PitchType.CLONE_BALL: 0.7,
	PitchType.STOP_BALL: 0.82,
	PitchType.HIDDEN_BALL: 0.8,
}
# 畫面上顯示的球速。每一種球固定一個數字，飛得越久的數字越小。
const SPEEDS_KMH: Dictionary[PitchType, int] = {
	PitchType.FASTBALL: 150,
	PitchType.CURVEBALL: 132,
	PitchType.CHANGEUP: 100,
	PitchType.SLIDER: 141,
	PitchType.KNUCKLEBALL: 104,
	PitchType.SPIRAL_BALL: 129,
	PitchType.CLONE_BALL: 136,
	PitchType.STOP_BALL: 118,
	PitchType.HIDDEN_BALL: 121,
}
# 蝴蝶球開始的五種是特殊球，第二到第六位投手照這個順序各帶一種當招牌球。
const SPECIAL_TYPE_COUNT: int = 5
# 第一位投手的球只有表上的這麼快，第一次玩的人才過得了他、看得到選卡。
const FIRST_PITCHER_SPEED_SHARE: float = 0.75
# 轉彎往哪彎、彎幾格（好球帶一格為單位，往右、往下是正的）。球走一條拋物線：比出手點到落點的直線
# 先往反方向偏開，飛到一半偏最多、剛好這麼多格，再彎回落點。滑球先往右再往打者那邊（畫面左邊）掃過來；
# 曲球往下掉，前段偏在上面，看起來像先往上飄。快速球、變速球不轉彎。
const SLIDER_BREAK_CELLS: Vector2 = Vector2(-1.8, 0)
const CURVEBALL_BREAK_CELLS: Vector2 = Vector2(0, 3)
# 蝴蝶球一路左右、上下各飄幾格，到落點之前各來回幾趟。兩個方向趟數不一樣，路線才不會重複。
const KNUCKLEBALL_FLOAT_CELLS: Vector2 = Vector2(3.0, 2.0)
const KNUCKLEBALL_WAVES: Vector2 = Vector2(2.0, 1.5)
# 螺旋球繞的圈最大半徑幾格，到落點之前繞幾圈。
const SPIRAL_RADIUS_CELLS: float = 2.4
const SPIRAL_TURNS: float = 3.0
# 急停球路走一半時慢掉幾成（1 是整個停住）。前後補快，到最佳揮擊點時最快，接近平常的兩倍。
const STOP_BALL_BRAKE_SHARE: float = 0.92
# 隱身球看不見的時段（時間的幾成，從哪到哪）。前兩段是消失前閃兩下，最後一段才是真的藏起來，
# 第一次遇到時藏約 0.13 秒，現身到最佳揮擊點也約 0.13 秒，還來得及修正一點。
const HIDDEN_SPANS: Array[Vector2] = [Vector2(0.1, 0.14), Vector2(0.18, 0.22), Vector2(0.26, 0.52)]
# 分身球的兩顆假球：時間過這麼多成時從真球身上分出來，之後一顆超前、一顆落後這麼多路，往旁邊岔開這麼多格。
const CLONE_COUNT: int = 2
const CLONE_SPLIT_PROGRESS: float = 0.4
const CLONE_LEAD_FRACTIONS: Array[float] = [0.13, -0.12]
const CLONE_OFFSET_CELLS: Array[Vector2] = [Vector2(-2.0, -1.0), Vector2(2.0, 0.6)]
# 假球自己飛到落點路程的這幾成就消失，不會真的進本壘。
const CLONE_GONE_LANE_FRACTION: float = 0.95
# 好球帶切成 3x3。格子照玩家看到的方向編號：0 在左上、橫著數、8 在右下；正中間那一格是 4。
const STRIKE_ZONE_COLUMN_COUNT: int = 3
const STRIKE_ZONE_CELL_COUNT: int = STRIKE_ZONE_COLUMN_COUNT * STRIKE_ZONE_COLUMN_COUNT
# 投完幾球時快幾倍，中間直線內插。球數照倍數排，不等距：撐 5 球的新手和撐 100 球的高手，各自都感覺得到一路變快。
# 第一球就比原速快三成、前 30 球爬最陡（多米 2026-12-21：「目前感覺起來還是太簡單」），用模擬玩家量過。
# 最後一點放在沒人打得到的地方，玩得到的範圍裡難度才會一直升（方法見 E:/無限難度研究/開局就難的難度調法.md）。
# 最後一點是硬上限，抽到快的球也不超過它：再快，快速球的全壘打窗口就不到 60Hz 的一格，按得再準也可能打不出全壘打。
const MAX_SPEED_SCALE: float = 2.0
const SPEED_SCALE_BY_PITCH_COUNT: Dictionary[int, float] = {
	0: 1.3, 6: 1.53, 15: 1.7, 30: 1.83, 100: 1.95, 250: 1.98, 1000: MAX_SPEED_SCALE
}
const BASE_SPEED_SCALE: float = 1.0
# 每一球的快慢在表上的倍率上下差這麼多。球種名稱投之前就亮出來，同一種球每次一樣快的話，
# 背熟每種球的拍子不看球也能一直打（多米 2026-12-20 同意加）。
const PITCH_SPEED_SPREAD: float = 0.2


static func is_valid_cell(cell: int) -> bool:
	return cell >= 0 and cell < STRIKE_ZONE_CELL_COUNT


# 亂數由打擊畫面擲好傳進來，同樣的數字一定換到同一格，九格機會一樣。只投好球帶（多米 2026-12-20 定）。
static func calc_target_cell(cell_roll: int) -> int:
	return posmod(cell_roll, STRIKE_ZONE_CELL_COUNT)


# 越投越快：這一輪已經投完幾球，換成時間走多快。每種球一起變快，打擊畫面拿它乘每一步的秒數，
# 球、圓環、判定窗口就一起變快。球數壞掉時回 1，照原本的速度投。
# 快慢的亂數由打擊畫面擲好傳進來：0 是最慢、0.5 剛好是表上的倍率、1 是最快。亂數壞掉時照表上的倍率。
static func calc_speed_scale(pitch_count: int, speed_roll: float, pitcher_order: int) -> float:
	if pitch_count < 0:
		push_error("PitchPath.calc_speed_scale：球數不合法（%d），照原本的速度" % pitch_count)
		return BASE_SPEED_SCALE
	var table_scale := _calc_table_speed_scale(pitch_count)
	table_scale *= FIRST_PITCHER_SPEED_SHARE if pitcher_order == 0 else 1.0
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


static func is_special_pitch(pitch_type: PitchType) -> bool:
	return pitch_type >= PitchType.KNUCKLEBALL and is_valid_pitch_type(pitch_type)


# 第幾位投手是六個人裡的哪一個。第一個只在開場投最慢的變速球讓人熱身，第六位之後從第二個重新輪。
static func calc_roster_index(pitcher_order: int) -> int:
	return 0 if pitcher_order <= 0 else 1 + (pitcher_order - 1) % SPECIAL_TYPE_COUNT


static func get_signature_type(pitcher_order: int) -> PitchType:
	var special_type := (PitchType.KNUCKLEBALL + calc_roster_index(pitcher_order) - 1) as PitchType
	return PitchType.CHANGEUP if pitcher_order <= 0 else special_type


# 亂數由打擊畫面擲好傳進來，這裡只換成球種。每位投手的第一球一定是招牌球，玩家才知道他會什麼；
# 之後一半是招牌球，另一半從普通球和前面投手的招牌球裡平均抽。
static func calc_pitch_type(pitch_roll: int, pitcher_order: int, is_first: bool) -> PitchType:
	if is_first or posmod(pitch_roll, 2) == 0:
		return get_signature_type(pitcher_order)
	var mixed_count := PitchType.KNUCKLEBALL + clampi(pitcher_order - 1, 0, SPECIAL_TYPE_COUNT)
	return posmod(floori(pitch_roll * 0.5), mixed_count) as PitchType


# 球種壞掉時當成最慢的那種：玩家有最多時間反應，這一球照樣打得完。
static func get_duration_sec(pitch_type: PitchType) -> float:
	if not is_valid_pitch_type(pitch_type):
		push_error("PitchPath.get_duration_sec：不認得的球種（%d），當成最慢的球" % pitch_type)
		return DURATIONS_SEC[PitchType.CHANGEUP]
	return DURATIONS_SEC[pitch_type]


# 畫面上顯示的球速，跟著這一球變快的倍率走。
static func get_speed_kmh(pitch_type: PitchType, speed_scale: float) -> int:
	if not is_valid_pitch_type(pitch_type):
		push_error("PitchPath.get_speed_kmh：不認得的球種（%d），當成最慢的球" % pitch_type)
		return roundi(SPEEDS_KMH[PitchType.CHANGEUP] * speed_scale)
	return roundi(SPEEDS_KMH[pitch_type] * speed_scale)


# 球種壞掉時不轉彎：球直直飛進落點，玩家照樣看得懂。
static func get_break_cells(pitch_type: PitchType) -> Vector2:
	if not is_valid_pitch_type(pitch_type):
		push_error("PitchPath.get_break_cells：不認得的球種（%d），當成不轉彎" % pitch_type)
	match pitch_type:
		PitchType.CURVEBALL:
			return CURVEBALL_BREAK_CELLS
		PitchType.SLIDER:
			return SLIDER_BREAK_CELLS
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


# 急停球以外都等速，飛了多遠跟時間的幾成一樣。秒數壞掉時球留在出手點，跟 calc_pitch_progress 同一個方向。
# 最佳揮擊點由畫面傳 TimingJudge 的常數進來，兩個深模組才不會互相引用。
static func calc_travel_fraction(
	elapsed_sec: float, sweet_spot_progress: float, pitch_type: PitchType
) -> float:
	var progress := calc_pitch_progress(elapsed_sec, pitch_type)
	if pitch_type != PitchType.STOP_BALL or not _is_valid_sweet_spot(sweet_spot_progress):
		return progress
	return _calc_stop_ball_travel(progress, sweet_spot_progress)


# 到最佳揮擊點之前，速度照一整圈餘弦變：出手快、中間幾乎停住、到落點最快，所以剛好準時到落點。
# 過了落點改接一段三次曲線，接點的速度一樣，不會頓一下，最後停在打者面前。
static func _calc_stop_ball_travel(progress: float, sweet_spot_progress: float) -> float:
	if progress <= sweet_spot_progress:
		var path_share := progress / sweet_spot_progress
		var brake_share := sin(TAU * path_share) * STOP_BALL_BRAKE_SHARE / TAU
		return sweet_spot_progress * (path_share + brake_share)
	var rest := 1.0 - sweet_spot_progress
	var rest_share := (progress - sweet_spot_progress) / rest
	# 這段多衝出去的量頭尾都是 0，起頭的斜率剛好是多出來的那份速度。
	var extra_share := STOP_BALL_BRAKE_SHARE * rest_share * (1.0 - rest_share) * (1.0 - rest_share)
	return progress + rest * extra_share


# calc_pitch_progress 倒過來：飛到幾成是投出後第幾秒。幾成壞掉時回第 0 秒，跟秒數壞掉時同一個方向。
static func calc_elapsed_sec(progress: float, pitch_type: PitchType) -> float:
	if is_nan(progress) or progress < 0.0 or progress > 1.0:
		push_error("PitchPath.calc_elapsed_sec：幾成不合法（%s），當成第 0 秒" % progress)
		return 0.0
	return progress * get_duration_sec(pitch_type)


# 球比直直飛向落點那條線偏開幾格。等加速度的拋物線，跟真的球受重力和旋轉影響的飛法一樣：從頭到尾同一條式子，
# 中間不換，畫面上才不會有折角（多米 2026-12-20：「球的曲線角度最好符合數學曲線」）。
# 蝴蝶球和螺旋球是同一條拋物線乘上正弦：飄到一半最大，兩頭收乾淨。
# 出手時是 0，飛到最佳揮擊點那個位置又剛好是 0（在落點上），圓環和判定都不受影響；過了之後照同一條線繼續彎。
# 轉彎看球飛了多遠（calc_travel_fraction），不看過了幾秒。回傳格子數，換成公尺由畫面做。輸入壞掉時回 0，球不轉彎。
static func calc_break_offset_cells(
	travel_fraction: float, sweet_spot_progress: float, pitch_type: PitchType
) -> Vector2:
	if is_nan(travel_fraction) or travel_fraction < 0.0 or travel_fraction > 1.0:
		push_error("PitchPath.calc_break_offset_cells：飛了多遠不合法（%s），不轉彎" % travel_fraction)
		return Vector2.ZERO
	if not _is_valid_sweet_spot(sweet_spot_progress):
		return Vector2.ZERO
	var path_share := travel_fraction / sweet_spot_progress
	# 路走一半時 path_share × (1 − path_share) 是四分之一，乘回 2 × 2 才剛好偏那麼多格。
	var bend_share := path_share * (1.0 - path_share) * 2.0 * 2.0
	return _calc_widest_offset_cells(path_share, pitch_type) * bend_share


static func _calc_widest_offset_cells(path_share: float, pitch_type: PitchType) -> Vector2:
	match pitch_type:
		PitchType.KNUCKLEBALL:
			var wave_angles := KNUCKLEBALL_WAVES * TAU * path_share
			return KNUCKLEBALL_FLOAT_CELLS * Vector2(sin(wave_angles.x), sin(wave_angles.y))
		PitchType.SPIRAL_BALL:
			return Vector2.from_angle(TAU * SPIRAL_TURNS * path_share) * SPIRAL_RADIUS_CELLS
	return -get_break_cells(pitch_type)


static func _is_valid_sweet_spot(sweet_spot_progress: float) -> bool:
	if is_nan(sweet_spot_progress) or sweet_spot_progress <= 0.0 or sweet_spot_progress > 1.0:
		push_error("PitchPath：最佳揮擊點不合法（%s），球照等速直直飛" % sweet_spot_progress)
		return false
	return true


# 球、尾巴、圓環、落點標記這一刻看不看得到，只有隱身球會消失。看時間的幾成，球越快藏得越短。
static func is_ball_visible(progress: float, pitch_type: PitchType) -> bool:
	var is_hidden := false
	for hidden_span in HIDDEN_SPANS:
		is_hidden = is_hidden or (progress >= hidden_span.x and progress < hidden_span.y)
	return pitch_type != PitchType.HIDDEN_BALL or not is_hidden


# 假球從真球身上分出來到各自飛到落點前，這段時間看得到。
static func is_clone_visible(
	progress: float, sweet_spot: float, pitch_type: PitchType, clone_index: int
) -> bool:
	if pitch_type != PitchType.CLONE_BALL or progress < CLONE_SPLIT_PROGRESS:
		return false
	var clone_travel := calc_clone_travel(progress, sweet_spot, clone_index)
	return clone_travel < sweet_spot * CLONE_GONE_LANE_FRACTION


# 下面兩個只在 is_clone_visible 是真的時候問。分開的那一刻跟真球疊在一起，慢慢岔開，所以不會跳一下。
static func calc_clone_travel(progress: float, sweet_spot: float, clone_index: int) -> float:
	var split_share := smoothstep(CLONE_SPLIT_PROGRESS, sweet_spot, progress)
	return minf(progress + CLONE_LEAD_FRACTIONS[clone_index] * split_share, 1.0)


static func calc_clone_offset(progress: float, sweet_spot: float, clone_index: int) -> Vector2:
	return CLONE_OFFSET_CELLS[clone_index] * smoothstep(CLONE_SPLIT_PROGRESS, sweet_spot, progress)
