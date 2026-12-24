class_name BallTail
extends MeshInstance3D
## 投來的球後面那條光尾：粗的一頭接在球後面，往來路變細變淡，球彎它就跟著彎。
## 只管畫。球在哪裡由球場那一層每一步傳進來，這裡記住走過的路，不自己算球的位置。
## 網格只在一開始建一次，之後每一步只換著色器裡那一組點的座標。

# 尾巴最長這麼多公尺，比投手到鏡頭還長，所以一路連回投手手邊。
# 用距離算，不用格數算，60Hz、120Hz 和越投越快的球看起來才會一樣長。
const TAIL_LENGTH_M: float = 24.0
# 跟 ball_tail.gdshader 的 TAIL_POINT_COUNT 一樣大，要改兩邊一起改。
const TAIL_POINT_COUNT: int = 40
const POINTS_PARAM: StringName = &"tail_points_m"
const HEAD_WIDTH_PARAM: StringName = &"head_half_width_m"

# 球走過的點，舊的在前面，最後一個是球現在的位置。
var _walked_points_m: PackedVector3Array = PackedVector3Array()
# 從球心往回每隔一樣遠取一點，送進著色器的就是這一份。
var _tail_points_m: PackedVector3Array = PackedVector3Array()
var _tail_material: ShaderMaterial = null

@onready var _rocket_flame: RocketFlame = $RocketFlame


func _ready() -> void:
	_tail_material = material_override as ShaderMaterial
	if _tail_material == null:
		push_error("球的尾巴：沒有掛著色器材質，不畫尾巴")
	_tail_points_m.resize(TAIL_POINT_COUNT)
	mesh = _build_ribbon_mesh()
	clear()


# 每一步呼叫一次，球多大尾巴靠球那頭就多寬。clear 之後的第一次只有一個點，尾巴長度是 0，不會拉到上一球的位置。
# 球種和時間的幾成只拿來決定要不要噴火；分身的假球不會是火箭球，不用傳。
func follow_ball(
	ball_position_m: Vector3,
	ball_radius_m: float,
	pitch_type: PitchPath.PitchType = PitchPath.PitchType.FASTBALL,
	progress: float = 0.0
) -> void:
	if _tail_material == null:
		return
	if not ball_position_m.is_finite():
		push_error("球的尾巴：球的位置不合法（%s），尾巴收掉" % ball_position_m)
		clear()
		return
	_walked_points_m.append(ball_position_m)
	var tail_length_m := _drop_far_points()
	visible = tail_length_m > 0.0
	if not visible:
		return
	_fill_tail_points(tail_length_m)
	_tail_material.set_shader_parameter(POINTS_PARAM, _tail_points_m)
	_tail_material.set_shader_parameter(HEAD_WIDTH_PARAM, ball_radius_m)
	_rocket_flame.burn(ball_position_m, _tail_points_m[-1], ball_radius_m, pitch_type, progress)


func clear() -> void:
	_walked_points_m.clear()
	visible = false


# 丟掉比尾巴還遠的點，回傳尾巴現在多長。最遠那一段留著，尾端才能停在剛好的長度。
func _drop_far_points() -> float:
	var length_m := 0.0
	for point_index in range(_walked_points_m.size() - 1, 0, -1):
		length_m += _walked_points_m[point_index].distance_to(_walked_points_m[point_index - 1])
		if length_m >= TAIL_LENGTH_M:
			_walked_points_m = _walked_points_m.slice(point_index - 1)
			return TAIL_LENGTH_M
	return length_m


func _fill_tail_points(tail_length_m: float) -> void:
	var step_m := tail_length_m / (TAIL_POINT_COUNT - 1)
	var walked_index := _walked_points_m.size() - 1
	var segment_start_m := 0.0
	var segment_length_m := _calc_segment_length_m(walked_index)
	for tail_index in range(TAIL_POINT_COUNT):
		var distance_m := step_m * tail_index
		while walked_index > 1 and distance_m > segment_start_m + segment_length_m:
			segment_start_m += segment_length_m
			walked_index -= 1
			segment_length_m = _calc_segment_length_m(walked_index)
		_tail_points_m[tail_index] = _walked_points_m[walked_index].move_toward(
			_walked_points_m[walked_index - 1], distance_m - segment_start_m
		)


func _calc_segment_length_m(point_index: int) -> float:
	return _walked_points_m[point_index].distance_to(_walked_points_m[point_index - 1])


# UV.x 是從球往後的幾成，UV.y 是在哪一邊。頂點的位置由著色器決定，這裡全部放 0。
# 從球那一頭排起：疊到自己的時候先畫離鏡頭近的，遠的才會被擋掉。
func _build_ribbon_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var shares := PackedVector2Array()
	for point_index in range(TAIL_POINT_COUNT):
		for side: float in [-1.0, 1.0]:
			vertices.append(Vector3.ZERO)
			shares.append(Vector2(float(point_index) / (TAIL_POINT_COUNT - 1), side))
	var surface_arrays: Array = []
	surface_arrays.resize(Mesh.ARRAY_MAX)
	surface_arrays[Mesh.ARRAY_VERTEX] = vertices
	surface_arrays[Mesh.ARRAY_TEX_UV] = shares
	var ribbon_mesh := ArrayMesh.new()
	ribbon_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, surface_arrays)
	return ribbon_mesh
