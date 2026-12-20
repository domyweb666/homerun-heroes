class_name HitEffects
extends Node3D
## 打中的表演：擊球點的光球、往四周射的光線、投手頭上的驚嘆號、打出去拖著光尾的球、
## 揮棒的弧形殘影、打者腳下的揚塵。
## 只管演。有沒有打中、是不是完美、擊球點在哪、打者和投手站哪裡都由打擊畫面傳進來，這裡不判定、不記帳。
## 打出去的球是這裡自己的一顆光球，跟投過來那顆（位置只問 PitchPath）是分開的兩個節點。
## 數字照 .vibe/3D改版-技術約定.md 的「打中的表演」那一段，要調先改那一份。

# 參考錄影一格一格數的（一格 1/30 秒）：普通打中畫面停 6 格，全壘打停 37 格。
const HIT_STOP_SEC: float = 0.2
const PERFECT_STOP_SEC: float = 1.2
# 界外球只頓一下，球就往旁邊噴走，沒有光球和光線。
const FOUL_STOP_SEC: float = 0.08
const FOUL_FLY_SEC: float = 0.8
const FOUL_COLOR: Color = Color(1.0, 1.0, 1.0)
# 往邊線外面高高飛出畫面。揮太早往左，太晚往右（右打）。
const FOUL_LANDING_M: Vector3 = Vector3(14.0, 1.0, -14.0)
const FOUL_RISE_M: float = 5.0
const HIT_COLOR: Color = Color(0.15, 0.6, 1.0)
const PERFECT_COLOR: Color = Color(1.0, 0.82, 0.1)
# 光球的直徑。剛出來時跟球差不多大（看起來就是黏在球棒上的那顆球在發光），定格結束長到最大。
# 完美的長到普通的兩倍，1.2 秒裡才看得出它一直在變亮；再大會把球棒和打者的手整個蓋掉。
const ORB_START_SIZE_M: float = 0.3
const ORB_HIT_SIZE_M: float = 0.75
const ORB_PERFECT_SIZE_M: float = 1.5
# 定格結束光球留在擊球點縮掉，不跟著球走：畫面上才分得出「這裡被打到」和「球飛走了」。
const ORB_SHRINK_SEC: float = 0.15
const ORB_END_SIZE_M: float = 0.02
# 飛出去的球走拋物線，落在判定算出來的那個距離。左右看揮早揮晚：早往左、晚往右（右打），
# 打中窗口邊緣偏這麼多度。畫面左右只看得到 13.5 度，再偏球會飛出畫面，看起來像界外。
const FAIR_MAX_TURN_DEG: float = 10.0
# 安打落在草地上，拋物線比直線高出距離的這幾成。
const HIT_LANDING_HEIGHT_M: float = 0.15
const HIT_RISE_SHARE: float = 0.07
# 全壘打飛到看台上方的天空還沒掉下來。
const HOME_RUN_LANDING_HEIGHT_M: float = 20.0
const HOME_RUN_RISE_M: float = 5.0
# 球離鏡頭最近的頭幾格，走一點點畫面上就跳一大段。起飛放慢一點，眼睛才跟得到球從棒子上出去。
const LAUNCH_EASE_POWER: float = 1.5
# 光尾跟在球後面，最長這麼長；剛打出去時只有球走過的那麼長，才不會伸到擊球點後面。長度不能是 0，所以從 START 開始。
const TRAIL_START_LENGTH_M: float = 0.01
const TRAIL_LENGTH_M: float = 8.0
const FOUL_TRAIL_LENGTH_M: float = 1.0
# 驚嘆號放在投手頭的左上方：投手投完會往前彎腰，放正上方會離頭太遠。
const SURPRISE_OFFSET_M: Vector3 = Vector3(-0.8, 2.6, 0.0)
const SURPRISE_POP_START_SCALE: float = 0.1
const SURPRISE_POP_SEC: float = 0.15
# 殘影是球棒收到頭頂、繞到背後那一段留下的弧。參考錄影在定格結束後第 2 格出現，留約 0.1 秒。
const SWING_ARC_DELAY_SEC: float = 0.05
const SWING_ARC_SEC: float = 0.1
# 弧的圓心在打者胸口、往投手那邊退一點，打者才會擋在它前面（身後閃過）。
const SWING_ARC_CENTER_OFFSET_M: Vector3 = Vector3(-0.25, 0.69, -0.35)
const SWING_ARC_RADIUS_M: float = 0.73
const SWING_ARC_WIDTH_M: float = 0.17
# 從鏡頭看：右邊比球棒打到球的高度高一點的地方起，繞過頭頂，到左邊腰的高度。
const SWING_ARC_START_DEG: float = 15.0
const SWING_ARC_END_DEG: float = 195.0
const SWING_ARC_SEGMENT_COUNT: int = 20
# 塵土從鞋子前後揚起來。放在腳底正中間會整團被打者的腿擋住。
const DUST_OFFSET_M: Vector3 = Vector3(-0.25, 0.1, 0.25)

var _tween: Tween = null
var _glow_material: StandardMaterial3D = null
var _trail_material: StandardMaterial3D = null

@onready var _orb: Node3D = %Orb
@onready var _rays: CPUParticles3D = %Rays
@onready var _surprise: Label3D = %Surprise
@onready var _hit_ball: Node3D = %HitBall
@onready var _hit_ball_trail: Node3D = %HitBallTrail
@onready var _swing_arc: MeshInstance3D = %SwingArc
@onready var _dust: CPUParticles3D = %Dust
@onready var _orb_glow: MeshInstance3D = %OrbGlow
@onready var _trail_mesh: MeshInstance3D = %TrailMesh


func _ready() -> void:
	if _orb_glow != null and _trail_mesh != null:
		_glow_material = _orb_glow.material_override as StandardMaterial3D
		_trail_material = _trail_mesh.material_override as StandardMaterial3D
	if not is_scene_complete():
		return
	_swing_arc.mesh = _build_swing_arc_mesh()


func is_scene_complete() -> bool:
	var required_nodes: Array[Node] = [
		_orb,
		_orb_glow,
		_rays,
		_surprise,
		_hit_ball,
		_hit_ball_trail,
		_trail_mesh,
		_swing_arc,
		_dust,
	]
	if required_nodes.has(null):
		push_error("打中的表演：場景裡少了節點（第 %d 個必要節點找不到）" % required_nodes.find(null))
		return false
	if _glow_material == null or _trail_material == null:
		push_error("打中的表演：光球或光尾沒有掛可以換顏色的材質")
		return false
	return true


static func get_stop_sec(is_perfect: bool) -> float:
	return PERFECT_STOP_SEC if is_perfect else HIT_STOP_SEC


# 球最後飛到哪。鏡頭跟全壘打的球也看這裡。
static func calc_landing_position_m(outcome: TimingJudge.SwingOutcome) -> Vector3:
	var late_share := outcome.sweet_spot_offset_progress / (TimingJudge.HIT_WIDTH_PROGRESS * 0.5)
	var turn_rad := deg_to_rad(FAIR_MAX_TURN_DEG * clampf(late_share, -1.0, 1.0))
	var landing_position_m := Vector3(sin(turn_rad), 0.0, -cos(turn_rad)) * outcome.distance_m
	var is_home_run := outcome.result == TimingJudge.SwingResult.HOME_RUN
	landing_position_m.y = HOME_RUN_LANDING_HEIGHT_M if is_home_run else HIT_LANDING_HEIGHT_M
	return landing_position_m


# 定格這一段：光球從擊球點長出來，剛好在定格結束時長到最大。
# 完美多了往四周射的光線和投手頭上的驚嘆號。
func play_hit_stop(
	is_perfect: bool, contact_position_m: Vector3, pitcher_position_m: Vector3
) -> void:
	var color := PERFECT_COLOR if is_perfect else HIT_COLOR
	_glow_material.albedo_color = color
	_trail_material.albedo_color = color
	_orb.global_position = contact_position_m
	_orb.scale = Vector3.ONE * ORB_START_SIZE_M
	_orb.visible = true
	var end_size_m := ORB_PERFECT_SIZE_M if is_perfect else ORB_HIT_SIZE_M
	var tween := _restart_tween()
	tween.tween_property(_orb, "scale", Vector3.ONE * end_size_m, get_stop_sec(is_perfect))
	if not is_perfect:
		return
	_rays.global_position = contact_position_m
	_rays.emitting = true
	_surprise.global_position = pitcher_position_m + SURPRISE_OFFSET_M
	_surprise.scale = Vector3.ONE * SURPRISE_POP_START_SCALE
	_surprise.visible = true
	(
		tween
		. tween_property(_surprise, "scale", Vector3.ONE, SURPRISE_POP_SEC)
		. set_trans(Tween.TRANS_BACK)
		. set_ease(Tween.EASE_OUT)
	)


# 定格結束：球從擊球點拖著光尾飛向外野。打者身後閃一下弧形殘影，腳下揚一次塵。
func play_fly_out(
	batter_position_m: Vector3, outcome: TimingJudge.SwingOutcome, fly_sec: float
) -> void:
	_rays.emitting = false
	_surprise.visible = false
	_swing_arc.global_position = batter_position_m + SWING_ARC_CENTER_OFFSET_M
	_dust.global_position = batter_position_m + DUST_OFFSET_M
	_dust.restart()
	var tween := _restart_tween()
	tween.tween_property(_orb, "scale", Vector3.ONE * ORB_END_SIZE_M, ORB_SHRINK_SEC)
	tween.tween_property(_orb, "visible", false, 0.0).set_delay(ORB_SHRINK_SEC)
	var is_home_run := outcome.result == TimingJudge.SwingResult.HOME_RUN
	var rise_m := HOME_RUN_RISE_M if is_home_run else outcome.distance_m * HIT_RISE_SHARE
	var move_ball := _prepare_flight(
		_orb.global_position, calc_landing_position_m(outcome), rise_m, TRAIL_LENGTH_M
	)
	tween.tween_method(move_ball, 0.0, 1.0, fly_sec)
	tween.tween_property(_swing_arc, "visible", true, 0.0).set_delay(SWING_ARC_DELAY_SEC)
	tween.tween_property(_swing_arc, "visible", false, 0.0).set_delay(
		SWING_ARC_DELAY_SEC + SWING_ARC_SEC
	)


# 球從擊球點頓一下再往旁邊飛走。
func play_foul(contact_position_m: Vector3, is_late: bool) -> void:
	_glow_material.albedo_color = FOUL_COLOR
	_trail_material.albedo_color = FOUL_COLOR
	var side_sign := 1.0 if is_late else -1.0
	var landing_position_m := FOUL_LANDING_M * Vector3(side_sign, 1.0, 1.0)
	var move_ball := _prepare_flight(
		contact_position_m, landing_position_m, FOUL_RISE_M, FOUL_TRAIL_LENGTH_M
	)
	_restart_tween().tween_method(move_ball, 0.0, 1.0, FOUL_FLY_SEC).set_delay(FOUL_STOP_SEC)


# 把球擺到擊球點，回傳「飛到幾成就擺到哪」的函式給補間用。
func _prepare_flight(
	start_position_m: Vector3, landing_position_m: Vector3, rise_m: float, trail_length_m: float
) -> Callable:
	_hit_ball.global_position = start_position_m
	_hit_ball_trail.scale = Vector3(1.0, 1.0, TRAIL_START_LENGTH_M)
	_hit_ball.visible = true
	return _move_hit_ball.bind(start_position_m, landing_position_m, rise_m, trail_length_m)


# 拋物線：直線往落點走，中間多抬高 rise_m。光尾順著這一刻飛的方向。
func _move_hit_ball(
	fly_share: float,
	start_position_m: Vector3,
	landing_position_m: Vector3,
	rise_m: float,
	trail_length_m: float
) -> void:
	var distance_share := pow(fly_share, LAUNCH_EASE_POWER)
	var arc_height_m := rise_m * distance_share * (1.0 - distance_share) * 2.0 * 2.0
	var next_position_m := (
		start_position_m.lerp(landing_position_m, distance_share) + Vector3.UP * arc_height_m
	)
	var moved_m := next_position_m - _hit_ball.global_position
	if moved_m.is_zero_approx():
		return
	_hit_ball.look_at_from_position(next_position_m, next_position_m + moved_m)
	_hit_ball_trail.scale.z = clampf(
		next_position_m.distance_to(start_position_m), TRAIL_START_LENGTH_M, trail_length_m
	)


# 結果字收掉時一起收乾淨。
func hide_all() -> void:
	if _tween != null:
		_tween.kill()
	_rays.emitting = false
	for effect_node: Node3D in [_orb, _surprise, _hit_ball, _swing_arc]:
		effect_node.visible = false


# 打擊的時間都在 physics 往前推，表演的補間也一樣，跟定格的計時器同一個步調。
# 同一段表演的補間一起跑；換下一段時上一段還沒跑完的直接停掉。
func _restart_tween() -> Tween:
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_parallel().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	return _tween


# 兩頭尖、中間寬的彎月形，畫在面向鏡頭的平面上。Godot 沒有現成的弧形網格，所以用三角形帶排出來。
func _build_swing_arc_mesh() -> ImmediateMesh:
	var arc_mesh := ImmediateMesh.new()
	arc_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for segment_index in range(SWING_ARC_SEGMENT_COUNT + 1):
		var arc_share := float(segment_index) / SWING_ARC_SEGMENT_COUNT
		var angle_rad := deg_to_rad(lerpf(SWING_ARC_START_DEG, SWING_ARC_END_DEG, arc_share))
		var direction := Vector3.RIGHT.rotated(Vector3.BACK, angle_rad)
		var half_width_m := SWING_ARC_WIDTH_M * sin(arc_share * PI) * 0.5
		arc_mesh.surface_add_vertex(direction * (SWING_ARC_RADIUS_M - half_width_m))
		arc_mesh.surface_add_vertex(direction * (SWING_ARC_RADIUS_M + half_width_m))
	arc_mesh.surface_end()
	return arc_mesh
