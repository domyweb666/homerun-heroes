class_name SkyTargets
extends Node3D
## 夜空裡一閃而過的彩蛋：小鳥、熱氣球、飛機、UFO、流星。全壘打的球剛好碰到才打得下來，安打和界外球不算。
## 這裡只管飛、看有沒有碰到、演被打中的樣子。加分由打擊畫面接 target_hit 去記帳。
## 全部飛在看台後面的一片直立平面上，被打中掉下去就會被看台擋住。

signal target_hit(bonus_score: int, target_name: String)

# 圖集 sky_targets.png 一列一種，照這個順序往下排，最後一列是爆炸。
enum TargetKind { BIRD, BALLOON, PLANE, UFO, METEOR }
# STOPPED 是被打中那一下定住，FALLING 是往下掉。
enum FlightState { RESTING, FLYING, STOPPED, FALLING }

# 要調就調這一塊。每一行五格，照順序是：小鳥、熱氣球、飛機、UFO、流星。公尺都是在那片平面上量的。
const TARGET_NAMES: Array[String] = ["小鳥", "熱氣球", "飛機", "UFO", "流星"]
const BONUS_SCORES: Array[int] = [2, 3, 5, 10, 15]
# 下一個抽到誰，數字越大越常出現。
const APPEAR_WEIGHTS: Array[float] = [10.0, 4.0, 4.0, 1.5, 1.0]
# 從畫面一邊飛到另一邊幾秒。打得到的機率低，靠的就是快。
const CROSS_SECS: Array[float] = [1.1, 1.2, 1.0, 1.0, 0.85]
# 每往前 1 公尺往上爬幾公尺。流星照圖上火尾的角度往下斜 20 度。
const CLIMB_SLOPES: Array[float] = [0.0, 0.0, 0.05, 0.0, -0.364]
const BOB_HEIGHTS_M: Array[float] = [0.5, 0.4, 0.2, 1.2, 0.0]
# 身體往前傾幾度，負的是抬頭。
const LEAN_DEGS: Array[float] = [0.0, 10.0, -3.0, 6.0, 0.0]
const POSES_PER_SEC: Array[float] = [12.0, 8.0, 24.0, 8.0, 16.0]
# 碰到的範圍是橢圓，照圖上畫出來的大小量：中心偏離格子中心多少、半寬半高。單位是圖集的像素，面向右邊時算的。
const HIT_CENTERS_PX: Array[Vector2] = [
	Vector2(0.0, -1.0), Vector2(0.0, 1.0), Vector2(0.0, 1.0), Vector2(0.0, 0.0), Vector2(5.0, 4.0)
]
const HIT_HALF_SIZES_PX: Array[Vector2] = [
	Vector2(13.0, 10.0),
	Vector2(11.0, 18.0),
	Vector2(15.0, 11.0),
	Vector2(13.0, 12.0),
	Vector2(16.0, 10.0)
]
# 炸出來的碎片，每種三個顏色。
const DEBRIS_COLORS: Array[PackedColorArray] = [
	[Color("4fb4ea"), Color("a5e3fa"), Color("ffe9b4")],
	[Color("ec5540"), Color("f4f1e6"), Color("c98b4b")],
	[Color("ec5540"), Color("fbd23c"), Color("c3cedb")],
	[Color("a76cc4"), Color("a5ebf2"), Color("7fcb38")],
	[Color("94695f"), Color("f5942b"), Color("fbd23c")],
]

const POSE_COUNT: int = 4
# 圖集一列的第五格是被打中的樣子。
const HIT_POSE: int = 4
const ATLAS_COLUMN_COUNT: int = 5
const BURST_POSE_COUNT: int = 5
const BURST_POSES_PER_SEC: float = 18.0
const BOB_RAD_PER_SEC: float = 7.0
const CROSS_SEC_SPREAD: float = 0.1
# 飛到畫面正中間時多高（最低、最高）。
const CENTER_HEIGHT_M: Vector2 = Vector2(36.0, 43.0)
# 一個離場之後隔多久換下一個（最短、最長）。打中機率主要靠這個調，量法見 .vibe/計畫覆誦-手感第二輪.md。
const GAP_SEC: Vector2 = Vector2(3.0, 6.0)
# 拿到「獵人」卡之後，隔的時間剩這麼多、打下來的分數乘這麼多。
const HUNTER_GAP_SHARE: float = 0.33
const HUNTER_BONUS_FACTOR: int = 2
# 打中先定住這麼久，再炸開往下掉。
const HIT_STOP_SEC: float = 0.1
const KNOCK_VELOCITY_M_PER_SEC: Vector2 = Vector2(7.0, 14.0)
const FALL_GRAVITY_M_PER_SEC2: float = 80.0
const FALL_SPIN_DEG_PER_SEC: float = 420.0
# 掉到這麼低已經整個被看台擋住，可以收掉。
const FALL_END_HEIGHT_M: float = 12.0
const SCORE_POP_START_SCALE: float = 0.2
const SCORE_POP_SEC: float = 0.18
const SCORE_RISE_M: float = 3.0
const SCORE_SHOW_SEC: float = 0.9
const SCORE_OFFSET_M: Vector3 = Vector3(0.0, 5.5, 1.0)

var _state: FlightState = FlightState.RESTING
var _kind: TargetKind = TargetKind.BIRD
# 自己的亂數，不動到球路用的那一份。
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
# 打出去、還在飛的全壘打球。打中或飛完就放掉，一球最多打中一個。
var _ball: Node3D = null
var _half_view_width_m: float = 0.0
# 1 是往右飛，-1 是往左飛。
var _side_sign: float = 1.0
var _speed_m_per_sec: float = 0.0
# 飛過畫面正中間之後幾公尺，還沒到中間是負的。
var _along_m: float = 0.0
var _center_height_m: float = 0.0
var _fall_velocity_m_per_sec: Vector2 = Vector2.ZERO
# 起飛或被打中之後過了幾秒。
var _state_sec: float = 0.0
var _gap_sec: float = 0.0
var _is_hunting: bool = false
var _score_tween: Tween = null

@onready var _target: Sprite3D = %Target
@onready var _burst: Sprite3D = %Burst
@onready var _debris: CPUParticles3D = %Debris
@onready var _score_pop: Label3D = %ScorePop


func _ready() -> void:
	if not _is_scene_complete():
		set_physics_process(false)
		return
	_half_view_width_m = (
		(BattingCamera.REST_POSITION_M.z - global_position.z)
		* tan(deg_to_rad(BattingCamera.REST_FOV_DEG) * 0.5)
	)
	_random.randomize()
	clear_targets()


# 少了節點就整場沒有彩蛋，球照打。
func _is_scene_complete() -> bool:
	var required_nodes: Array[Node] = [_target, _burst, _debris, _score_pop]
	# 不能用 has(null)：空的節點變數放進陣列之後，它找不到。
	if required_nodes.any(func(node: Node) -> bool: return node == null):
		push_error("天空彩蛋：場景裡少了節點，這一場沒有彩蛋")
		return false
	return true


func _physics_process(delta: float) -> void:
	# 先看再動：球和目標現在的位置，就是玩家眼前這一格畫出來的位置。
	_check_ball()
	_state_sec += delta
	match _state:
		FlightState.RESTING:
			_gap_sec -= delta
			if _gap_sec <= 0.0:
				_launch(_random.rand_weighted(PackedFloat32Array(APPEAR_WEIGHTS)) as TargetKind)
		FlightState.FLYING:
			_fly(delta)
		FlightState.STOPPED:
			if _state_sec >= HIT_STOP_SEC:
				_state = FlightState.FALLING
				_debris.restart()
		FlightState.FALLING:
			_fall(delta)
	_show_burst()


# 全壘打的球飛出去了，從現在開始看它有沒有碰到。
func watch_ball(ball: Node3D) -> void:
	_ball = ball


func start_hunting() -> void:
	_is_hunting = true


# 新的一輪開始時收乾淨，重新等下一個。
func clear_targets() -> void:
	if not is_physics_processing():
		return
	_ball = null
	_is_hunting = false
	if _score_tween != null:
		_score_tween.kill()
	for hit_node: Node3D in [_burst, _score_pop]:
		hit_node.visible = false
	_debris.emitting = false
	_rest()


# 從鏡頭看過去，球疊在 plane_z_m 那片平面的哪一點。球不在鏡頭前面就沒有這一點，回傳 INF。
static func calc_seen_point_m(eye_m: Vector3, ball_m: Vector3, plane_z_m: float) -> Vector3:
	var sight_m := ball_m - eye_m
	if sight_m.z >= 0.0:
		return Vector3.INF
	return eye_m + sight_m * ((plane_z_m - eye_m.z) / sight_m.z)


# offset_px 是球離目標格子中心幾個圖集像素，往右、往下是正的，已經轉成面向右邊。
static func is_touching(kind: TargetKind, offset_px: Vector2) -> bool:
	if not offset_px.is_finite():
		return false
	return ((offset_px - HIT_CENTERS_PX[kind]) / HIT_HALF_SIZES_PX[kind]).length() <= 1.0


# 飛過正中間 along_m 公尺時離中心高度多少。
static func calc_rise_m(kind: TargetKind, along_m: float, flying_sec: float) -> float:
	return along_m * CLIMB_SLOPES[kind] + BOB_HEIGHTS_M[kind] * sin(flying_sec * BOB_RAD_PER_SEC)


# 把球沿著鏡頭的視線投到這片平面上再比，畫面上看起來碰到才算，鏡頭推近、轉動都不影響。
func _check_ball() -> void:
	if _ball == null or not _ball.visible:
		_ball = null
		return
	if _state != FlightState.FLYING:
		return
	var eye_m := get_viewport().get_camera_3d().get_camera_transform().origin
	var seen_m := calc_seen_point_m(eye_m, _ball.global_position, global_position.z)
	if not seen_m.is_finite():
		return
	var offset_m := _target.to_local(seen_m)
	var offset_px := Vector2(offset_m.x * _side_sign, -offset_m.y) / _target.pixel_size
	if is_touching(_kind, offset_px):
		_ball = null
		_knock()


func _launch(kind: TargetKind) -> void:
	_kind = kind
	_state = FlightState.FLYING
	_state_sec = 0.0
	_side_sign = 1.0 if _random.randf() < 0.5 else -1.0
	_center_height_m = _random.randf_range(CENTER_HEIGHT_M.x, CENTER_HEIGHT_M.y)
	var cross_sec := CROSS_SECS[kind]
	cross_sec *= _random.randf_range(1.0 - CROSS_SEC_SPREAD, 1.0 + CROSS_SEC_SPREAD)
	_speed_m_per_sec = _half_view_width_m * 2.0 / cross_sec
	_along_m = -_calc_half_path_m()
	_target.flip_h = _side_sign < 0.0
	_target.rotation_degrees.z = -LEAN_DEGS[kind] * _side_sign
	_target.visible = true
	# 先擺到畫面外的起點，不然第一格會停在上次消失的地方。
	_fly(0.0)


# 一半的路程多留半格圖，整隻都在畫面外才進場、離場。
func _calc_half_path_m() -> float:
	var frame_width_px := float(_target.texture.get_width()) / ATLAS_COLUMN_COUNT
	return _half_view_width_m + frame_width_px * _target.pixel_size * 0.5


func _fly(delta: float) -> void:
	_along_m += _speed_m_per_sec * delta
	if _along_m > _calc_half_path_m():
		_rest()
		return
	_target.position.x = _along_m * _side_sign
	_target.position.y = _center_height_m + calc_rise_m(_kind, _along_m, _state_sec)
	var pose := floori(_state_sec * POSES_PER_SEC[_kind]) % POSE_COUNT
	_target.frame = _kind * ATLAS_COLUMN_COUNT + pose


func _knock() -> void:
	_state = FlightState.STOPPED
	_state_sec = 0.0
	_fall_velocity_m_per_sec = KNOCK_VELOCITY_M_PER_SEC * Vector2(_side_sign, 1.0)
	_target.frame = _kind * ATLAS_COLUMN_COUNT + HIT_POSE
	_burst.position = _target.position + Vector3.BACK
	_debris.position = _burst.position
	_debris.color_initial_ramp.colors = DEBRIS_COLORS[_kind]
	_pop_score()
	target_hit.emit(_get_bonus_score(), TARGET_NAMES[_kind])


func _fall(delta: float) -> void:
	_fall_velocity_m_per_sec.y -= FALL_GRAVITY_M_PER_SEC2 * delta
	_target.position += Vector3(_fall_velocity_m_per_sec.x, _fall_velocity_m_per_sec.y, 0.0) * delta
	_target.rotation_degrees.z -= FALL_SPIN_DEG_PER_SEC * _side_sign * delta
	if _target.position.y < FALL_END_HEIGHT_M:
		_rest()


func _rest() -> void:
	_state = FlightState.RESTING
	_target.visible = false
	_gap_sec = _random.randf_range(GAP_SEC.x, GAP_SEC.y)
	if _is_hunting:
		_gap_sec *= HUNTER_GAP_SHARE


func _get_bonus_score() -> int:
	return BONUS_SCORES[_kind] * (HUNTER_BONUS_FACTOR if _is_hunting else 1)


# 爆炸一格一格照被打中之後的秒數換。
func _show_burst() -> void:
	var burst_pose := floori(_state_sec * BURST_POSES_PER_SEC)
	var is_hit := _state == FlightState.STOPPED or _state == FlightState.FALLING
	_burst.visible = is_hit and burst_pose < BURST_POSE_COUNT
	if _burst.visible:
		_burst.frame = TargetKind.size() * ATLAS_COLUMN_COUNT + burst_pose


func _pop_score() -> void:
	if _score_tween != null:
		_score_tween.kill()
	_score_pop.text = "+%d" % _get_bonus_score()
	_score_pop.position = _target.position + SCORE_OFFSET_M
	_score_pop.scale = Vector3.ONE * SCORE_POP_START_SCALE
	_score_pop.visible = true
	_score_tween = create_tween().set_parallel().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	(
		_score_tween
		. tween_property(_score_pop, "scale", Vector3.ONE, SCORE_POP_SEC)
		. set_trans(Tween.TRANS_BACK)
		. set_ease(Tween.EASE_OUT)
	)
	_score_tween.tween_property(
		_score_pop, "position:y", _score_pop.position.y + SCORE_RISE_M, SCORE_SHOW_SEC
	)
	_score_tween.tween_property(_score_pop, "visible", false, 0.0).set_delay(SCORE_SHOW_SEC)
