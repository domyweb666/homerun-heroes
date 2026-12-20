class_name BatterSprite
extends Node3D
## 打者的平面圖。擊球那一格的球棒是另外一張圖，以手套為軸心轉，棒子才對得到球。
## 只管畫：球在哪、落點在哪由球場那一層傳進來，有沒有打中這裡不知道。

# 原圖的球棒從手套往棒頭略微往下斜這麼多度。
const BAT_REST_ANGLE_DEG: float = -3.8
# 揮早揮晚時球還沒到或已經過了落點。球棒最多離落點這麼遠去追，再多會打到地上或舉過頭。
const REACH_FROM_CELL_M: float = 0.06

@onready var _contact_bat_pivot: Node3D = %ContactBatPivot


# 把球棒轉向球，回傳球棒跟球碰在一起的位置（在好球帶平面上）。光球和打出去的球都從那裡開始。
func aim_bat(ball_position_m: Vector3, cell_center_m: Vector3) -> Vector3:
	var seen_position_m := _calc_seen_position_m(ball_position_m, cell_center_m.z)
	var reach_m := Vector3(REACH_FROM_CELL_M, REACH_FROM_CELL_M, 0.0)
	var contact_position_m := seen_position_m.clamp(
		cell_center_m - reach_m, cell_center_m + reach_m
	)
	var pivot_position_m := _contact_bat_pivot.global_position
	var bat_direction := (
		_calc_seen_position_m(contact_position_m, pivot_position_m.z) - pivot_position_m
	)
	_contact_bat_pivot.rotation.z = (
		atan2(bat_direction.y, bat_direction.x) - deg_to_rad(BAT_REST_ANGLE_DEG)
	)
	return contact_position_m


# 球和球棒離鏡頭不一樣遠，要比畫面上看起來的位置：從鏡頭穿過那一點，看它落在 plane_z_m 那個平面的哪裡。
func _calc_seen_position_m(position_m: Vector3, plane_z_m: float) -> Vector3:
	var camera_position_m := get_viewport().get_camera_3d().global_position
	var depth_m := camera_position_m.z - position_m.z
	if depth_m <= 0.0:
		return Vector3(position_m.x, position_m.y, plane_z_m)
	return camera_position_m.lerp(position_m, (camera_position_m.z - plane_z_m) / depth_m)
