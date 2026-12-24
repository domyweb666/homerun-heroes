class_name RocketFlame
extends MeshInstance3D
## 火箭球後面的火焰：前段慢慢飄時只有一小撮火苗，點火衝刺時噴成長長一道。別的球種不會有。
## 只管畫。球在哪、從哪邊飛來、時間過了幾成都由球的尾巴傳進來，跟著尾巴一起收掉。

# 噴出來花時間的這麼多成。太久的話衝到一半火還沒長出來，跟點火的感覺對不上。
const BURST_GROW_PROGRESS: float = 0.08
# 火焰從球心算起有幾個球半徑長。火苗要比球的橢圓長出一截才看得到。
const PILOT_LENGTH_RADII: float = 3.6
const BURST_LENGTH_RADII: float = 8.0
const BALL_POSITION_PARAM: StringName = &"ball_position_m"
const TRAIL_END_PARAM: StringName = &"trail_end_m"
const BALL_RADIUS_PARAM: StringName = &"ball_radius_m"
const LENGTH_PARAM: StringName = &"length_radii"
const FLICKER_PARAM: StringName = &"flicker_progress"

@onready var _flame_material: ShaderMaterial = material_override as ShaderMaterial


# 0 是火苗，1 是全噴。點火的時間直接看 PitchPath 那張表，表改了火焰才會跟著改。
static func calc_burst_share(progress: float) -> float:
	var ignition_progress := TimingJudge.SWEET_SPOT_PROGRESS * PitchPath.ROCKET_KNOTS[1].x
	return smoothstep(ignition_progress, ignition_progress + BURST_GROW_PROGRESS, progress)


# trail_end_m 是球飛來的方向上的一點，火焰往那一邊噴。每一步呼叫一次，不是火箭球就收起來。
func burn(
	ball_position_m: Vector3,
	trail_end_m: Vector3,
	ball_radius_m: float,
	pitch_type: PitchPath.PitchType,
	progress: float
) -> void:
	visible = pitch_type == PitchPath.PitchType.ROCKET_BALL
	if not visible:
		return
	if _flame_material == null:
		push_error("火箭球的火焰：沒有掛著色器材質，不畫火焰")
		visible = false
		return
	var length_radii := lerpf(PILOT_LENGTH_RADII, BURST_LENGTH_RADII, calc_burst_share(progress))
	_flame_material.set_shader_parameter(BALL_POSITION_PARAM, ball_position_m)
	_flame_material.set_shader_parameter(TRAIL_END_PARAM, trail_end_m)
	_flame_material.set_shader_parameter(BALL_RADIUS_PARAM, ball_radius_m)
	_flame_material.set_shader_parameter(LENGTH_PARAM, length_radii)
	_flame_material.set_shader_parameter(FLICKER_PARAM, progress)
