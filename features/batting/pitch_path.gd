class_name PitchPath
extends RefCounted
## 回答四件事：「投出後第幾秒，過了全程時間的幾成」、「投出後第幾秒，球在路上飛了多遠」
## （兩個都是 0 在投手出手點，1 在打者面前）、「這一球往哪一格飛」和「這裡比直直飛向那一格偏開幾格」、
## 「現在看不看得到球、分身在哪」。
## 判定和時機圓環看時間的幾成，畫球看飛了多遠，兩個由同一個秒數算出來：急停球煞車再猛衝只改畫面上球在哪，
## 不改什麼時候該揮（多米 2026-12-13 定的）。
## 好球帶哪一格只是畫面表現，打不打得中只看時機。哪一位投手投哪種球在 BossRules，球多快在 PitchSpeed。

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
	HIDDEN_BALL,
	ROCKET_BALL,
	BOUNCE_BALL,
	LOB_BALL,
	LIGHTNING_BALL,
	BOOMERANG_BALL
}

const PITCH_TYPE_COUNT: int = 14
# 蝴蝶球到隱身球這五種，飄飄到影子照這個順序各帶一種當招牌球（BossRules.ROSTER_SIGNATURES）。
# 火箭球之後的五種也是特殊球，但不在外星人輪流的名單裡，所以不算進來。
const SPECIAL_TYPE_COUNT: int = 5
# 轉彎往哪彎、彎幾格（好球帶一格為單位，往右、往下是正的）。球走一條拋物線：比出手點到落點的直線
# 先往反方向偏開，飛到一半偏最多、剛好這麼多格，再彎回落點。滑球先往右再往打者那邊（畫面左邊）掃過來；
# 曲球往下掉，前段偏在上面，看起來像先往上飄。快速球、變速球不轉彎。
const SLIDER_BREAK_CELLS: Vector2 = Vector2(-1.8, 0)
const CURVEBALL_BREAK_CELLS: Vector2 = Vector2(0, 3)
# 高吊球跟曲球同一種掉法，飛到一半比直線高十四格：六格時白球疊在看板的數字上看不出來，要越過看板。
const LOB_BREAK_CELLS: Vector2 = Vector2(0, 14)
# 蝴蝶球一路左右、上下各飄幾格，到落點之前各來回幾趟。兩個方向趟數不一樣，路線才不會重複。
const KNUCKLEBALL_FLOAT_CELLS: Vector2 = Vector2(3.0, 2.0)
const KNUCKLEBALL_WAVES: Vector2 = Vector2(2.0, 1.5)
# 螺旋球繞的圈最大半徑幾格，到落點之前繞幾圈。
const SPIRAL_RADIUS_CELLS: float = 2.4
const SPIRAL_TURNS: float = 3.0
# 急停球路走一半時慢掉幾成（1 是整個停住）。前後補快，到最佳揮擊點時最快，接近平常的兩倍。
const STOP_BALL_BRAKE_SHARE: float = 0.92
# 下面三種球忽快忽慢，照表飛。每一點是（時間過了幾成, 路飛了幾成, 這一刻多快），時間和路都算到最佳揮擊點為止，
# 快慢以等速飛當 1，負的才是倒退。點跟點之間慢慢變速，過了最佳揮擊點用最後一點的速度接下去。
# 火箭球：前六成時間只飄三成的路，然後點火衝進來。
const ROCKET_KNOTS: Array[Vector3] = [
	Vector3(0.0, 0.0, 0.5), Vector3(0.6, 0.3, 0.7), Vector3(1.0, 1.0, 2.0)
]
# 回馬槍：衝到六成六停一下，倒退到四成，再衝進來。退得比這短，看起來會像急停球。
const BOOMERANG_KNOTS: Array[Vector3] = [
	Vector3(0.0, 0.0, 2.0),
	Vector3(0.36, 0.66, 0.0),
	Vector3(0.62, 0.4, 0.0),
	Vector3(1.0, 1.0, 2.2)
]
# 閃電球：每飛四分之一的路折一次，每一段花的時間都比前一段短。
const LIGHTNING_KNOTS: Array[Vector3] = [
	Vector3(0.0, 0.0, 0.6),
	Vector3(0.36, 0.25, 0.8),
	Vector3(0.64, 0.5, 1.05),
	Vector3(0.85, 0.75, 1.4),
	Vector3(1.0, 1.0, 1.8),
]
# 閃電球在出手點、三個折角、落點各往右偏幾格，中間走直線，這顆的尖角是故意的。路平均分成四段，跟上面的表對齊。
const LIGHTNING_FOLD_CELLS: Array[float] = [0.0, 2.2, -2.2, 2.2, 0.0]
# 一段起點和終點的速度換成貝茲曲線的控制點，要乘這一段的三分之一。
const BEZIER_HANDLE_SHARE: float = 1.0 / 3.0
# 彈跳球在路的這幾成落地，落地時比直線低這麼多格。這裡不知道球要去哪一格，照最高那一排算才每一格都碰得到地：
# 外星人出手點高 2.15 公尺、最上排高 0.78 公尺，直線在六成的地方高 1.33 公尺，減掉球的半徑 0.13 公尺，
# 除以一格 0.14 公尺（FieldView.STRIKE_ZONE_CELL_SIZE_M）是 8.6 格。再多一格，球快到 2 倍時 60Hz 也畫得到貼地那一格。
# 多出來的由畫面那一層擋在地面上，不會鑽進土裡。
const BOUNCE_PATH_SHARE: float = 0.6
const BOUNCE_DROP_CELLS: float = 9.6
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


static func is_valid_cell(cell: int) -> bool:
	return cell >= 0 and cell < STRIKE_ZONE_CELL_COUNT


# 亂數由打擊畫面擲好傳進來，同樣的數字一定換到同一格，九格機會一樣。只投好球帶（多米 2026-12-20 定）。
static func calc_target_cell(cell_roll: int) -> int:
	return posmod(cell_roll, STRIKE_ZONE_CELL_COUNT)


static func is_valid_pitch_type(pitch_type: int) -> bool:
	return pitch_type >= 0 and pitch_type < PITCH_TYPE_COUNT


static func is_special_pitch(pitch_type: PitchType) -> bool:
	return pitch_type >= PitchType.KNUCKLEBALL and is_valid_pitch_type(pitch_type)


# 球種壞掉時不轉彎：球直直飛進落點，玩家照樣看得懂。
static func get_break_cells(pitch_type: PitchType) -> Vector2:
	if not is_valid_pitch_type(pitch_type):
		push_error("PitchPath.get_break_cells：不認得的球種（%d），當成不轉彎" % pitch_type)
	match pitch_type:
		PitchType.CURVEBALL:
			return CURVEBALL_BREAK_CELLS
		PitchType.SLIDER:
			return SLIDER_BREAK_CELLS
		PitchType.LOB_BALL:
			return LOB_BREAK_CELLS
	return Vector2.ZERO


static func is_valid_elapsed_sec(elapsed_sec: float) -> bool:
	return not is_nan(elapsed_sec) and elapsed_sec >= 0.0


static func is_pitch_finished(elapsed_sec: float, pitch_type: PitchType) -> bool:
	if not is_valid_elapsed_sec(elapsed_sec):
		# 時間壞掉時當成飛完，畫面才會收尾進下一球，不會卡在這一球裡。
		push_error("PitchPath.is_pitch_finished：投球秒數不合法（%s），當成已經飛完" % elapsed_sec)
		return true
	return elapsed_sec >= PitchSpeed.get_duration_sec(pitch_type)


# 幾成跟時間成正比，判定窗口換成秒數才單純。球種只決定全程飛幾秒。
static func calc_pitch_progress(elapsed_sec: float, pitch_type: PitchType) -> float:
	if not is_valid_elapsed_sec(elapsed_sec):
		push_error("PitchPath.calc_pitch_progress：投球秒數不合法（%s），球留在出手點" % elapsed_sec)
		return 0.0
	return minf(elapsed_sec / PitchSpeed.get_duration_sec(pitch_type), 1.0)


# 急停球和照表飛的三種以外都等速，飛了多遠跟時間的幾成一樣。秒數壞掉時球留在出手點，跟 calc_pitch_progress 同一個方向。
# 最佳揮擊點由畫面傳 TimingJudge 的常數進來，兩個深模組才不會互相引用。
static func calc_travel_fraction(
	elapsed_sec: float, sweet_spot_progress: float, pitch_type: PitchType
) -> float:
	var progress := calc_pitch_progress(elapsed_sec, pitch_type)
	var knots := _get_travel_knots(pitch_type)
	var is_even := knots.is_empty() and pitch_type != PitchType.STOP_BALL
	if is_even or not _is_valid_sweet_spot(sweet_spot_progress):
		return progress
	if pitch_type == PitchType.STOP_BALL:
		return _calc_stop_ball_travel(progress, sweet_spot_progress)
	return _calc_knot_travel(progress, sweet_spot_progress, knots)


# 空的代表不照表飛。
static func _get_travel_knots(pitch_type: PitchType) -> Array[Vector3]:
	match pitch_type:
		PitchType.ROCKET_BALL:
			return ROCKET_KNOTS
		PitchType.LIGHTNING_BALL:
			return LIGHTNING_KNOTS
		PitchType.BOOMERANG_BALL:
			return BOOMERANG_KNOTS
	return []


static func _calc_knot_travel(progress: float, sweet_spot: float, knots: Array[Vector3]) -> float:
	for knot_index in range(1, knots.size()):
		var start := knots[knot_index - 1]
		var end := knots[knot_index]
		if progress > sweet_spot * end.x:
			continue
		var weight := inverse_lerp(start.x, end.x, progress / sweet_spot)
		var start_handle := start.y + start.z * (end.x - start.x) * BEZIER_HANDLE_SHARE
		var end_handle := end.y - end.z * (end.x - start.x) * BEZIER_HANDLE_SHARE
		return sweet_spot * bezier_interpolate(start.y, start_handle, end_handle, end.y, weight)
	return _calc_passing_travel(progress, sweet_spot, knots[-1].z - 1.0)


# 到最佳揮擊點之前，速度照一整圈餘弦變：出手快、中間幾乎停住、到落點最快，所以剛好準時到落點。
static func _calc_stop_ball_travel(progress: float, sweet_spot_progress: float) -> float:
	if progress <= sweet_spot_progress:
		var path_share := progress / sweet_spot_progress
		var brake_share := sin(TAU * path_share) * STOP_BALL_BRAKE_SHARE / TAU
		return sweet_spot_progress * (path_share + brake_share)
	return _calc_passing_travel(progress, sweet_spot_progress, STOP_BALL_BRAKE_SHARE)


# 過了落點改接一段三次曲線，接點的速度一樣，不會頓一下，最後停在打者面前。
# extra_speed 是到落點那一刻比等速快多少，超過 3 的話後半段會倒退。
static func _calc_passing_travel(progress: float, sweet_spot: float, extra_speed: float) -> float:
	var rest := 1.0 - sweet_spot
	var rest_share := (progress - sweet_spot) / rest
	# 這段多衝出去的量頭尾都是 0，起頭的斜率剛好是多出來的那份速度。
	var extra_share := extra_speed * rest_share * (1.0 - rest_share) * (1.0 - rest_share)
	return progress + rest * extra_share


# calc_pitch_progress 倒過來：飛到幾成是投出後第幾秒。幾成壞掉時回第 0 秒，跟秒數壞掉時同一個方向。
static func calc_elapsed_sec(progress: float, pitch_type: PitchType) -> float:
	if is_nan(progress) or progress < 0.0 or progress > 1.0:
		push_error("PitchPath.calc_elapsed_sec：幾成不合法（%s），當成第 0 秒" % progress)
		return 0.0
	return progress * PitchSpeed.get_duration_sec(pitch_type)


# 球比直直飛向落點那條線偏開幾格。等加速度的拋物線，跟真的球受重力和旋轉影響的飛法一樣：從頭到尾同一條式子，
# 中間不換，畫面上才不會有折角（多米 2026-12-20：「球的曲線角度最好符合數學曲線」）。
# 蝴蝶球和螺旋球是同一條拋物線乘上正弦：飄到一半最大，兩頭收乾淨。彈跳球和閃電球故意有角，自己算。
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
	match pitch_type:
		PitchType.BOUNCE_BALL:
			return Vector2.DOWN * _calc_bounce_drop_cells(path_share)
		PitchType.LIGHTNING_BALL:
			return Vector2.RIGHT * _calc_lightning_side_cells(path_share)
	# 路走一半時 path_share × (1 − path_share) 是四分之一，乘回 2 × 2 才剛好偏那麼多格。
	var bend_share := path_share * (1.0 - path_share) * 2.0 * 2.0
	return _calc_widest_offset_cells(path_share, pitch_type) * bend_share


# 落地前越掉越快，彈起來越升越慢，到落點剛好回到直線上，之後照直線飛，才不會在打者面前又落地一次。
static func _calc_bounce_drop_cells(path_share: float) -> float:
	if path_share <= BOUNCE_PATH_SHARE:
		return BOUNCE_DROP_CELLS * pow(path_share / BOUNCE_PATH_SHARE, 2)
	var rise_left := maxf(1.0 - path_share, 0.0) / (1.0 - BOUNCE_PATH_SHARE)
	return BOUNCE_DROP_CELLS * rise_left * rise_left


# 過了落點照最後一段的方向繼續飛，落點那裡才不會多折一次。
static func _calc_lightning_side_cells(path_share: float) -> float:
	var fold_position := path_share * (LIGHTNING_FOLD_CELLS.size() - 1)
	var fold_index := mini(floori(fold_position), LIGHTNING_FOLD_CELLS.size() - 2)
	var next_cells := LIGHTNING_FOLD_CELLS[fold_index + 1]
	return lerpf(LIGHTNING_FOLD_CELLS[fold_index], next_cells, fold_position - fold_index)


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
