class_name HitFlight
extends Node3D
## 打出去的球：定格結束後拖著光尾飛向外野的那一顆，還有往旁邊噴走的界外球。
## 只管演。打出什麼、飛多遠、擊球點在哪都由打擊畫面傳進來，這裡不判定、不記帳。
## 這是自己的一顆光球，跟投過來那顆（位置只問 PitchPath）是分開的兩個節點。
## 按下揮棒那一刻和定格期間的表演在 HitEffects。
## 數字照 .vibe/3D改版-技術約定.md 的「打中的表演」那一段，要調先改那一份。
##
## 路線照「從鏡頭看過去在哪裡」排，不照真的拋物線。鏡頭就在擊球點後面 5 公尺，真的拋物線從這裡看，
## 球在頭十格就衝到最高，之後沿同一條線直直往下掉，畫面上是一個尖勾（多米 2026-12-22：「軌跡很不自然」）。
## 所以先定球在視線上往右、往上偏多少、離多遠，再換回公尺，畫面上的弧才會是圓的。

# 全壘打的球開始往外飛那一刻，天上的彩蛋靠它知道要盯哪一顆球。安打和界外球不發。
signal home_run_flew_out(ball: Node3D)

# 安打從起飛到淡掉。飛的時候下一球已經在準備，這個數字要比投手出手（約 0.776 秒）短，畫面上才不會有兩顆球。
const HIT_FLY_SEC: float = 0.76
# 全壘打最後一刻也可能打中彩蛋，擊落的大字（Celebration.ANNOUNCE_SEC）要在投手動之前演完，所以不能再長。
const HOME_RUN_FLY_SEC: float = 1.1
# 界外球只頓一下，球就往旁邊噴走，沒有光球和光線。
const FOUL_STOP_SEC: float = 0.08
const FOUL_FLY_SEC: float = 0.6
const FOUL_COLOR: Color = Color(1.0, 1.0, 1.0)
# 往邊線外面高高飛出畫面。揮太早往左，太晚往右（右打）。
const FOUL_LANDING_M: Vector3 = Vector3(14.0, 1.0, -14.0)
const FOUL_ARC_SLOPE: float = 0.42
# 飛出去的球落在判定算出來的那個距離。左右看揮早揮晚：早往左、晚往右（右打），
# 正中間也偏一點，打中窗口邊緣偏最多。偏太少的話弧會窄得像尖的，全壘打會變成一條垂直線。
# 畫面左右只看得到 13.5 度，再偏球會飛出畫面，看起來像界外。
const FAIR_MIN_TURN_DEG: float = 5.8
const FAIR_MAX_TURN_DEG: float = 11.0
const HIT_LANDING_HEIGHT_M: float = 0.3
# 全壘打飛到看台上方的夜空，在最高的地方變成小點淡掉，不掉下來。
const HOME_RUN_LANDING_HEIGHT_M: float = 32.0
# 全壘打往上衝：一開始最快，越高越慢。2 以下起飛沒有力，球會在投手身上停很久。
const HOME_RUN_CLIMB_POWER: float = 3.0
# 安打的弧在畫面上多高（往上幾公尺比往前幾公尺）：最少這麼高，每飛 1 公尺再多一點。近的低，遠的高。
# 再低的話整條弧都躲在結果大字後面。
const HIT_ARC_MIN_SLOPE: float = 0.085
const HIT_ARC_SLOPE_PER_M: float = 0.00095
# 安打飛到這幾成的時間落地，剩下的時間彈地、往前滾。
const HIT_LANDING_SHARE: float = 0.65
# 每彈一下，時間剩上一段的這幾成，高度剩這個數的平方。
const BOUNCE_KEEP: float = 0.39
const BOUNCE_COUNT: int = 2
# 落地後再往前滾落地距離的這幾成，往外側再多偏飛行時偏的這幾成。
const ROLL_DISTANCE_SHARE: float = 0.1
const ROLL_SIDE_SHARE: float = 0.12
# 飛遠時先快後慢的程度，1 是球在畫面上每一格都縮小一樣的比例。
const DEPTH_EASE_POWER: float = 2.2
# 飛遠了把球放大一點，不然到外野只剩兩個像素。距離變成幾倍，球就放大「幾倍的這個次方」倍。
const FAR_GROW_POWER: float = 0.2
# 最後這段時間淡掉，不會憑空消失。
const FADE_SEC: float = 0.15
# 光尾是球剛走過的這段時間，跟著弧線彎。
const TRAIL_SEC: float = 0.18
const TRAIL_POINT_COUNT: int = 14
const TRAIL_HALF_WIDTH_M: float = 0.28
const FOUL_TRAIL_HALF_WIDTH_M: float = 0.08
const TRAIL_ALPHA: float = 0.9
# 安打和界外球照遠近疊，飛到打者身後會被擋住。
# 全壘打疊在擊球點的光球、煙火和彩帶上面，不然起飛和到頂都看不清楚。
const HOME_RUN_RENDER_PRIORITY: int = 6
# 光尾比光暈白這麼多，藍色在紫色看台前面才看得到。
const TRAIL_WHITEN_SHARE: float = 0.5


# 一球的路線。視線座標：x 是往右、y 是往上偏幾成（除以距離），z 是離鏡頭幾公尺。
class FlyPath:
	extends RefCounted
	var start_sight: Vector3 = Vector3.ZERO
	var landing_sight: Vector3 = Vector3.ZERO
	# 弧頂比起點和落點的連線高出多少，視線上的高度。
	var arc_slope: float = 0.0
	# 從起點升到落點的高度要多先快後慢，1 是一樣快。
	var climb_power: float = 1.0
	# 飛到幾成的時間落地。1 是不落地。
	var landing_share: float = 1.0
	var fly_sec: float = 0.0
	var trail_half_width_m: float = TRAIL_HALF_WIDTH_M


var _tween: Tween = null
var _ball_materials: Array[StandardMaterial3D] = []
var _trail_mesh: ImmediateMesh = ImmediateMesh.new()

@onready var _hit_ball: Node3D = %HitBall
@onready var _hit_ball_glow: MeshInstance3D = %HitBallGlow
@onready var _hit_ball_core: MeshInstance3D = %HitBallCore
@onready var _hit_ball_trail: MeshInstance3D = %HitBallTrail


func _ready() -> void:
	for ball_mesh: MeshInstance3D in [_hit_ball_glow, _hit_ball_trail, _hit_ball_core]:
		if ball_mesh != null and ball_mesh.material_override is StandardMaterial3D:
			_ball_materials.append(ball_mesh.material_override as StandardMaterial3D)
	if _hit_ball_trail != null:
		_hit_ball_trail.mesh = _trail_mesh


func is_scene_complete() -> bool:
	var required_nodes: Array[Node] = [_hit_ball, _hit_ball_glow, _hit_ball_core, _hit_ball_trail]
	if required_nodes.any(func(node: Node) -> bool: return node == null):
		push_error("打出去的球：場景裡少了節點（null 的那個）：%s" % [required_nodes])
		return false
	if _ball_materials.size() != required_nodes.size() - 1:
		push_error("打出去的球：球、光暈或光尾沒有掛可以換顏色的材質")
		return false
	return true


# 安打落在哪裡，全壘打飛到哪裡消失。鏡頭跟全壘打的球也看這裡。
static func calc_landing_position_m(outcome: TimingJudge.SwingOutcome) -> Vector3:
	var late_share := outcome.sweet_spot_offset_progress / (TimingJudge.HIT_WIDTH_PROGRESS * 0.5)
	var turn_deg := lerpf(FAIR_MIN_TURN_DEG, FAIR_MAX_TURN_DEG, minf(absf(late_share), 1.0))
	var turn_rad := deg_to_rad(turn_deg if late_share > 0.0 else -turn_deg)
	var landing_position_m := Vector3(sin(turn_rad), 0.0, -cos(turn_rad)) * outcome.distance_m
	var is_home_run := outcome.result == TimingJudge.SwingResult.HOME_RUN
	landing_position_m.y = HOME_RUN_LANDING_HEIGHT_M if is_home_run else HIT_LANDING_HEIGHT_M
	return landing_position_m


static func calc_fair_path(
	contact_position_m: Vector3, outcome: TimingJudge.SwingOutcome
) -> FlyPath:
	var fly_path := FlyPath.new()
	fly_path.start_sight = _calc_sight(contact_position_m)
	fly_path.landing_sight = _calc_sight(calc_landing_position_m(outcome))
	if outcome.result == TimingJudge.SwingResult.HOME_RUN:
		fly_path.fly_sec = HOME_RUN_FLY_SEC
		fly_path.climb_power = HOME_RUN_CLIMB_POWER
		return fly_path
	fly_path.fly_sec = HIT_FLY_SEC
	fly_path.arc_slope = HIT_ARC_MIN_SLOPE + outcome.distance_m * HIT_ARC_SLOPE_PER_M
	fly_path.landing_share = HIT_LANDING_SHARE
	return fly_path


static func calc_foul_path(contact_position_m: Vector3, is_late: bool) -> FlyPath:
	var side_sign := 1.0 if is_late else -1.0
	var fly_path := FlyPath.new()
	fly_path.start_sight = _calc_sight(contact_position_m)
	fly_path.landing_sight = _calc_sight(FOUL_LANDING_M * Vector3(side_sign, 1.0, 1.0))
	fly_path.arc_slope = FOUL_ARC_SLOPE
	fly_path.fly_sec = FOUL_FLY_SEC
	fly_path.trail_half_width_m = FOUL_TRAIL_HALF_WIDTH_M
	return fly_path


# 飛到幾成的時間，球在哪裡。
static func calc_ball_position_m(fly_path: FlyPath, fly_share: float) -> Vector3:
	var sight := _calc_ball_sight(fly_path, fly_share)
	return BattingCamera.REST_POSITION_M + Vector3(sight.x, sight.y, -1.0) * sight.z


static func _calc_sight(position_m: Vector3) -> Vector3:
	var offset_m := position_m - BattingCamera.REST_POSITION_M
	return Vector3(offset_m.x / -offset_m.z, offset_m.y / -offset_m.z, -offset_m.z)


static func _calc_ball_sight(fly_path: FlyPath, fly_share: float) -> Vector3:
	var start_sight := fly_path.start_sight
	var landing_sight := fly_path.landing_sight
	var air_share := fly_share / fly_path.landing_share
	if air_share <= 1.0:
		var depth_share := 1.0 - pow(1.0 - air_share, DEPTH_EASE_POWER)
		var climb_share := 1.0 - pow(1.0 - air_share, fly_path.climb_power)
		# 往上慢下來，往旁邊也要跟著慢，不然全壘打到頂之後會橫著飄走。
		var side_share := (air_share + climb_share) * 0.5
		var air_sight := start_sight.lerp(landing_sight, side_share)
		air_sight.y = lerpf(start_sight.y, landing_sight.y, climb_share)
		air_sight.y += fly_path.arc_slope * _calc_arc(air_share)
		air_sight.z = start_sight.z * pow(landing_sight.z / start_sight.z, depth_share)
		return air_sight
	var rolled := (fly_share - fly_path.landing_share) / (1.0 - fly_path.landing_share)
	var roll_share := rolled * (2.0 - rolled)
	var roll_sight := landing_sight
	roll_sight.x += (landing_sight.x - start_sight.x) * ROLL_SIDE_SHARE * roll_share
	roll_sight.z *= 1.0 + ROLL_DISTANCE_SHARE * roll_share
	# 往前滾還是貼著地面，在畫面上就會往地平線靠一點。
	roll_sight.y *= landing_sight.z / roll_sight.z
	roll_sight.y += fly_path.arc_slope * _calc_bounce_height(air_share - 1.0)
	return roll_sight


# 落地之後過了幾個「飛行時間」，彈到弧高的幾成。一下比一下矮、短，彈完就貼著地面。
static func _calc_bounce_height(after_landing: float) -> float:
	var bounce_start := 0.0
	var bounce_length := 1.0
	for _bounce_index in range(BOUNCE_COUNT):
		bounce_length *= BOUNCE_KEEP
		if after_landing < bounce_start + bounce_length:
			var bounce_share := (after_landing - bounce_start) / bounce_length
			return bounce_length * bounce_length * _calc_arc(bounce_share)
		bounce_start += bounce_length
	return 0.0


# 頭尾是 0、正中間是 1 的圓弧。
static func _calc_arc(share: float) -> float:
	return share * (1.0 - share) * 2.0 * 2.0


# 定格結束：球從擊球點拖著光尾飛向外野，飛完自己淡掉。
func play_fly_out(contact_position_m: Vector3, outcome: TimingJudge.SwingOutcome) -> void:
	var is_home_run := outcome.result == TimingJudge.SwingResult.HOME_RUN
	_paint(
		HitEffects.PERFECT_COLOR if is_home_run else HitEffects.HIT_COLOR,
		HOME_RUN_RENDER_PRIORITY if is_home_run else 0
	)
	_fly(calc_fair_path(contact_position_m, outcome), 0.0)
	if is_home_run:
		home_run_flew_out.emit(_hit_ball)


# 球從擊球點頓一下再往旁邊飛走。
func play_foul(contact_position_m: Vector3, is_late: bool) -> void:
	_paint(FOUL_COLOR, 0)
	_fly(calc_foul_path(contact_position_m, is_late), FOUL_STOP_SEC)


func _paint(color: Color, render_priority: int) -> void:
	for ball_material in _ball_materials:
		ball_material.render_priority = render_priority
		ball_material.albedo_color = color
	(_hit_ball_core.material_override as StandardMaterial3D).albedo_color = Color.WHITE
	var trail_color := color.lerp(Color.WHITE, TRAIL_WHITEN_SHARE)
	(_hit_ball_trail.material_override as StandardMaterial3D).albedo_color = trail_color


# 打擊的時間都在 physics 往前推，球的補間也一樣，跟定格的計時器同一個步調。
# 上一顆還沒飛完的直接停掉。
func _fly(fly_path: FlyPath, wait_sec: float) -> void:
	if _tween != null:
		_tween.kill()
	_move_hit_ball(0.0, fly_path)
	_hit_ball.visible = true
	_hit_ball_trail.visible = true
	_tween = create_tween().set_parallel().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_tween.tween_method(_move_hit_ball.bind(fly_path), 0.0, 1.0, fly_path.fly_sec).set_delay(
		wait_sec
	)
	var end_sec := wait_sec + fly_path.fly_sec
	for ball_material in _ball_materials:
		_tween.tween_property(ball_material, "albedo_color:a", 0.0, FADE_SEC).set_delay(
			end_sec - FADE_SEC
		)
	for ball_node: Node3D in [_hit_ball, _hit_ball_trail]:
		_tween.tween_property(ball_node, "visible", false, 0.0).set_delay(end_sec)


func _move_hit_ball(fly_share: float, fly_path: FlyPath) -> void:
	var sight := _calc_ball_sight(fly_path, fly_share)
	var ball_scale := pow(sight.z / fly_path.start_sight.z, FAR_GROW_POWER)
	_hit_ball.global_position = calc_ball_position_m(fly_path, fly_share)
	_hit_ball.scale = Vector3.ONE * ball_scale
	# 光尾跟人物誰擋誰，是看節點離鏡頭多遠，所以節點要跟著球走。
	_hit_ball_trail.global_position = _hit_ball.global_position
	_draw_trail(fly_path, fly_share, fly_path.trail_half_width_m * ball_scale / sight.z)


# 沿著球剛走過的路畫一條帶子，球那頭跟球一樣寬，尾端收尖、淡掉。寬度在視線座標上算，所以永遠正對鏡頭。
func _draw_trail(fly_path: FlyPath, fly_share: float, half_width: float) -> void:
	_trail_mesh.clear_surfaces()
	var trail_share := minf(TRAIL_SEC / fly_path.fly_sec, fly_share)
	if is_zero_approx(trail_share):
		return
	var step_share := trail_share / (TRAIL_POINT_COUNT - 1)
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for point_index in range(TRAIL_POINT_COUNT):
		var point_share := maxf(fly_share - step_share * point_index, 0.0)
		var sight := _calc_ball_sight(fly_path, point_share)
		var ahead := _calc_ball_sight(fly_path, minf(point_share + step_share, 1.0))
		var behind := _calc_ball_sight(fly_path, maxf(point_share - step_share, 0.0))
		var toward := Vector2(ahead.x - behind.x, ahead.y - behind.y).normalized()
		var keep := 1.0 - float(point_index) / (TRAIL_POINT_COUNT - 1)
		_trail_mesh.surface_set_color(Color(1.0, 1.0, 1.0, TRAIL_ALPHA * keep))
		for side: float in [-1.0, 1.0]:
			var edge := toward.orthogonal() * half_width * keep * side
			var edge_m := Vector3(sight.x + edge.x, sight.y + edge.y, -1.0) * sight.z
			_trail_mesh.surface_add_vertex(
				_hit_ball_trail.to_local(BattingCamera.REST_POSITION_M + edge_m)
			)
	_trail_mesh.surface_end()
