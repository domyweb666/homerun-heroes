class_name BatterModel
extends Node3D
## 立體打者：3D 骨架模型加動捕。
## 打擊畫面照舊叫底下的 AnimationPlayer 播 ready、load、swing、cheer。那四段不直接動骨頭，
## 只推 AnimationTree 的數字（哪一段、播到第幾秒、九格姿勢佔幾成、IK 出幾成力），
## 這樣打擊畫面的定格（seek 到 0 再 pause）不用改就能用。
## cheer 是全壘打用的：從擊球那一格演起，揮完接著單手舉棒。動作由 art/3d/characters/batter_cheer/make_cheer.py 產生。
## 只管畫：球在哪、落點在哪由球場那一層傳進來，有沒有打中這裡不知道。

# 好球帶中心在模型自己的座標哪裡：九格擊球姿勢是照這個位置做的。數字是 Blender 腳本印出來的，
# 重匯模型要跟著改（art/3d/characters/build_batter_rig.py 最後印的「好球帶中心」）。
const ZONE_CENTER_IN_MODEL_M: Vector3 = Vector3(0.6123, 0.64, -0.3401)
# 揮早揮晚時球還沒到或已經過了落點。球棒最多離落點這麼遠去追，再多會打到地上或舉過頭。
const REACH_FROM_CELL_M: float = 0.06
const SWING_COMMAND: StringName = &"swing"
const IDLE_POSE: StringName = &"ready"
const AIM_TRACK_PATH: NodePath = ^"AnimationTree:parameters/Contact/blend_position"

var _swing_command: Animation = null
var _aim_track_index: int = -1

@onready var _commands: AnimationPlayer = %AnimationPlayer
@onready var _poses: AnimationPlayer = $Model/AnimationPlayer
@onready var _aim_target: Node3D = %AimTarget
@onready var _stand_marker: Node3D = %ContactPoint


func _ready() -> void:
	if _commands == null or _aim_target == null or _stand_marker == null:
		push_error("立體打者：場景裡少了指令播放器、瞄準點或站位標記，球棒不會對球")
		return
	# 球場那一層照這個標記把人擺到位，擺完還會往本壘板多挪一段（那是替舊模型調的）。
	# 這裡先把那一段加回去，站好之後九格姿勢的好球帶中心才會剛好疊在球場的好球帶中心上。
	_stand_marker.position = (
		ZONE_CENTER_IN_MODEL_M + Vector3(FieldView.BATTER_SHIFT_TOWARD_PLATE_M, 0.0, 0.0)
	)
	_loop_idle_pose()
	if not _commands.has_animation(SWING_COMMAND):
		push_error("立體打者：指令播放器裡沒有 swing")
		return
	_swing_command = _commands.get_animation(SWING_COMMAND)
	_aim_track_index = _swing_command.find_track(AIM_TRACK_PATH, Animation.TYPE_VALUE)
	if _aim_track_index < 0:
		push_error("立體打者：swing 指令裡找不到九格混合的軌道，身體不會跟著球調")


# 預備那一段在模型檔裡是會動的待機（頭尾同一格）。模型檔匯進來的動作預設只播一次、播完就定住，
# 所以在這裡設成循環。不寫在匯入設定裡：Godot 會把那個檔展開成兩千多行用不到的預設值。
# 抬腳和揮棒佔滿的時候待機還在底下繼續走，回預備時從走到的地方接，不會跳回第一格。
func _loop_idle_pose() -> void:
	if _poses == null or not _poses.has_animation(IDLE_POSE):
		push_error("立體打者：模型檔裡沒有 ready 這段動作，預備時不會動")
		return
	_poses.get_animation(IDLE_POSE).loop_mode = Animation.LOOP_LINEAR


# 回傳球棒跟球碰在一起的位置（在好球帶平面上）。光球和打出去的球都從那裡開始。
# 身體：把這一球在九格裡的位置寫進 swing 指令，混合空間照它混出姿勢。
# 球棒：瞄準點擺到擊球點，IK 把甜蜜點拉過去。
func aim_bat(ball_position_m: Vector3, cell_center_m: Vector3) -> Vector3:
	var seen_position_m := _calc_seen_position_m(ball_position_m, cell_center_m.z)
	var reach_m := Vector3(REACH_FROM_CELL_M, REACH_FROM_CELL_M, 0.0)
	var contact_position_m := seen_position_m.clamp(
		cell_center_m - reach_m, cell_center_m + reach_m
	)
	if _aim_track_index < 0:
		return contact_position_m
	_aim_target.global_position = contact_position_m
	var from_center_m := contact_position_m - global_transform * ZONE_CENTER_IN_MODEL_M
	var blend_position := (
		Vector2(from_center_m.x, from_center_m.y) / FieldView.STRIKE_ZONE_CELL_SIZE_M
	)
	_swing_command.track_set_key_value(_aim_track_index, 0, blend_position)
	return contact_position_m


# 球離鏡頭比好球帶遠或近時，要比的是畫面上看起來的位置：從鏡頭穿過那一點，看它落在 plane_z_m 那個平面的哪裡。
func _calc_seen_position_m(position_m: Vector3, plane_z_m: float) -> Vector3:
	var camera_position_m := get_viewport().get_camera_3d().global_position
	var depth_m := camera_position_m.z - position_m.z
	if depth_m <= 0.0:
		return Vector3(position_m.x, position_m.y, plane_z_m)
	return camera_position_m.lerp(position_m, (camera_position_m.z - plane_z_m) / depth_m)
