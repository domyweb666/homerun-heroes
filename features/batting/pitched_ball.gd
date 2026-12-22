class_name PitchedBall
extends Node3D
## 投來的球看起來多大、往哪邊拉長。球掛在這個節點底下，球自己只管轉。
## 只管畫：球心在哪、飛到幾成都由球場那一層傳進來，這裡不動球心，不影響判定。

# 出手時跟投手手上畫的那顆一樣大。投手在場景裡放大 1.5 倍，這裡跟著放大；換投手大小要一起調。
const RELEASE_SCALE: float = 1.65
# 到好球帶的大小，照參考錄影量的：球寬是好球帶邊長的 0.7 倍左右。過了好球帶不再長，靠近鏡頭自己會變大。
const PLATE_SCALE: float = 2.0
# 越大越是最後一刻才長大，球才像突然撲過來。
const GROWTH_POWER: float = 8.0
# 整段飛行都是橢圓，長的那一邊順著飛的方向。參考錄影量到的是 1.1 到 1.27 倍。
const FLIGHT_STRETCH: float = 1.25
# 出手那一刻跟手上的圓球接起來，飛過這幾成就變成橢圓。
const STRETCH_FULL_LANE_FRACTION: float = 0.15
# 球放大後照角色那樣描邊會變成一圈粗框，所以用自己的細邊。
const OUTLINE_WIDTH_M: float = 0.011
const OUTLINE_WIDTH_PARAM: StringName = &"outline_width_m"
const OUTLINE_SHADER: Shader = preload("res://features/batting/ball_outline.gdshader")

# 真球和分身的兩顆假球都用這支腳本，所以照自己底下的位置找，不用整個場景唯一的名稱。
@onready var _ball: MeshInstance3D = $Ball


# 球的材質由球場那一層換成卡通上色，換完才呼叫這個，把大家共用的描邊換成球自己的。
func use_thin_outline() -> void:
	var toon_material := _ball.get_surface_override_material(0)
	if toon_material == null:
		push_error("投來的球：還沒換成卡通上色，黑邊維持原本的粗細")
		return
	var outline_material := ShaderMaterial.new()
	outline_material.shader = OUTLINE_SHADER
	outline_material.set_shader_parameter(OUTLINE_WIDTH_PARAM, OUTLINE_WIDTH_M)
	toon_material.next_pass = outline_material


# 分身的假球用：網格和材質（連同黑邊）跟真球共用同一份。
func copy_look(real_ball: MeshInstance3D) -> void:
	_ball.mesh = real_ball.mesh
	_ball.set_surface_override_material(0, real_ball.get_surface_override_material(0))


# 含黑邊。尾巴照這個決定多寬。
func get_radius_m() -> float:
	return _calc_radius_m(global_basis.x.length())


# 圓環縮到最小時跟這個一樣大。
func calc_plate_radius_m() -> float:
	return _calc_radius_m(PLATE_SCALE)


# lane_fraction：0 是出手，1 是到好球帶平面。
func fly_to(position_m: Vector3, lane_fraction: float) -> void:
	var growth := pow(clampf(lane_fraction, 0.0, 1.0), GROWTH_POWER)
	var width_scale := lerpf(RELEASE_SCALE, PLATE_SCALE, growth)
	var stretch := lerpf(
		1.0, FLIGHT_STRETCH, smoothstep(0.0, STRETCH_FULL_LANE_FRACTION, lane_fraction)
	)
	var turn_rad := _calc_flight_turn_rad(position_m) if lane_fraction > 0.0 else 0.0
	global_transform = Transform3D(
		(
			Basis(Vector3.BACK, turn_rad)
			* Basis.from_scale(Vector3(width_scale, width_scale * stretch, width_scale))
		),
		position_m
	)


func _calc_radius_m(width_scale: float) -> float:
	return (_ball.mesh as SphereMesh).radius * width_scale + OUTLINE_WIDTH_M


# 球在畫面上正往哪邊飛：往正下方是 0，偏左偏右就轉那麼多。
func _calc_flight_turn_rad(next_position_m: Vector3) -> float:
	var camera := get_viewport().get_camera_3d()
	if camera.is_position_behind(next_position_m) or camera.is_position_behind(global_position):
		return 0.0
	var moved_px := (
		camera.unproject_position(next_position_m) - camera.unproject_position(global_position)
	)
	return atan2(moved_px.x, moved_px.y)
