class_name FieldView
extends Node3D
## 打擊畫面的 3D 球場那一層：投出去的球、地上的影子、落點標記、時機圓環放在哪裡，
## 打者站在哪裡，還有把模型換成卡通上色加描邊。
## 只管擺。投出後第幾秒、往哪一格、哪一種球由打擊畫面傳進來，球和分身飛到哪問 PitchPath，這裡只照固定換算放到球場上。
## 遠小近大交給鏡頭。最佳揮擊點那一刻（圓環縮到最小）球心剛好在好球帶框的平面上、落在目標格中心，
## 之後照同一條線穿過去。

# 好球帶一格的邊長，場景裡 StrikeZone 的格線照這個排。
const STRIKE_ZONE_CELL_SIZE_M: float = 0.14
# 影子貼在地上。本壘板厚 3 公分、白線浮在地面上 1.5 公分，影子比它們低的話球過本壘那一段會被蓋住。
const SHADOW_HEIGHT_M: float = 0.04
# 圓環照參考錄影：出手時就套在落點上，半徑跟好球帶邊長一樣；前段幾乎不動，越接近越縮得快。
const RING_SHRINK_POWER: float = 3.0
const RING_WIDTH_M: float = 0.045
const RING_HIT_WIDTH_M: float = 0.05
const RING_WAIT_COLOR: Color = Color(0.25, 1, 0.85, 0.65)
const RING_HIT_COLOR: Color = Color(0.2, 1, 0.3, 0.85)
# 球過了好球帶之後圓環很快淡掉，不留在尾巴上面；還打得到的那一小段仍看得到綠色。
const RING_GONE_LANE_FRACTION: float = 1.12
const RING_COLOR_PARAM: StringName = &"ring_color"
const RING_RADIUS_PARAM: StringName = &"radius_uv"
const RING_WIDTH_PARAM: StringName = &"width_uv"
const TOON_SHADER: Shader = preload("res://features/batting/toon.gdshader")
const OUTLINE_SHADER: Shader = preload("res://features/batting/outline.gdshader")
const GRASS_SHADER: Shader = preload("res://features/batting/grass_stripes.gdshader")
const GRASS_TUFTS: Texture2D = preload("res://features/batting/grass_tufts.png")
const TOON_COLOR_PARAM: StringName = &"albedo_color"
const TOON_TEXTURE_PARAM: StringName = &"albedo_texture"
const GRASS_COLOR_PARAMS: Dictionary[String, StringName] = {
	"grass": &"light_grass_color",
	"grass_dark": &"dark_grass_color",
}
# 標記的位置不抄數字，執行時讀節點，模型重出也不用改這裡。
const CONTACT_POINT_NAME: String = "ContactPoint"
const RELEASE_POINT_NAME: String = "ReleasePoint"
const ANIMATION_PLAYER_NAME: String = "AnimationPlayer"
const IDLE_ANIMATION: StringName = &"idle"
# 照擊球點對位後打者有半個人在畫面外，所以往本壘板那邊多站一點。再多頭會擋到好球帶；光球會跟著偏右這麼多。
const BATTER_SHIFT_TOWARD_PLATE_M: float = 0.19

var _contact_attachment: BoneAttachment3D = null
var _release_position_m: Vector3 = Vector3.ZERO
var _ball_radius_m: float = 0.0
var _ring_quad_size_m: float = 0.0
var _ring_material: ShaderMaterial = null

@onready var _camera: Camera3D = %Camera
@onready var _stadium: Node3D = %Stadium
@onready var _pitcher: Node3D = BatterSwitch.set_up_pitcher(%Pitcher)
@onready var _batter: Node3D = %Batter
@onready var _fielders: Node3D = BatterSwitch.set_up_fielders(%Fielders)
@onready var _strike_zone: Node3D = %StrikeZone
@onready var _ball_frame: PitchedBall = %BallFrame
@onready var _ball: MeshInstance3D = %Ball
@onready var _ball_shadow: MeshInstance3D = %BallShadow
@onready var _timing_ring: MeshInstance3D = %TimingRing
@onready var _ball_tail: BallTail = %BallTail
@onready var _clone_balls: CloneBalls = %CloneBalls


func _ready() -> void:
	if not _has_scene_nodes():
		return
	_contact_attachment = _find_marker_attachment(_batter, CONTACT_POINT_NAME)
	_ring_material = _timing_ring.material_override as ShaderMaterial
	if not is_scene_complete():
		return
	_ball_radius_m = _ball_frame.calc_plate_radius_m()
	_ring_quad_size_m = (_timing_ring.mesh as QuadMesh).size.x
	_apply_grass_material()
	var outline_material := ShaderMaterial.new()
	outline_material.shader = OUTLINE_SHADER
	for model: Node3D in [_batter, _pitcher, _fielders, _ball]:
		_apply_toon_materials(model, outline_material)
	_ball_frame.use_thin_outline()
	_clone_balls.copy_look(_ball)
	for fielder in _fielders.get_children():
		find_animation_player(fielder).play(IDLE_ANIMATION)


# 0 是出手點，1 是最佳揮擊點；超過 1 是球過了好球帶繼續往鏡頭飛。
# 球拿飛了多遠來換，圓環拿時間的幾成來換：圓環是時機提示，跟判定看同一個數字。
static func calc_lane_fraction(fraction: float) -> float:
	return fraction / TimingJudge.SWEET_SPOT_PROGRESS


static func find_animation_player(model: Node) -> AnimationPlayer:
	if model == null:
		return null
	return model.get_node_or_null(ANIMATION_PLAYER_NAME) as AnimationPlayer


func is_scene_complete() -> bool:
	if not _has_scene_nodes():
		return false
	if _contact_attachment == null or _find_marker_attachment(_pitcher, RELEASE_POINT_NAME) == null:
		push_error("打擊畫面的球場：模型裡的擊球點（ContactPoint）或出手點（ReleasePoint）標記找不到，或沒有掛在骨頭上")
		return false
	if not (_ball.mesh is SphereMesh and _timing_ring.mesh is QuadMesh and _ring_material != null):
		push_error("打擊畫面的球場：球要是圓球、圓環要是一片正方形加著色器材質，場景裡的不是")
		return false
	for fielder in _fielders.get_children():
		if find_animation_player(fielder) == null:
			push_error("打擊畫面的球場：野手 %s 沒有動畫" % fielder.name)
			return false
	return _clone_balls.is_scene_complete()


# 打者站哪裡照擊球那一格球棒伸到哪決定：球棒上的擊球點標記要落在好球帶中心的正上下方。
# 呼叫前打擊畫面要先把打者擺成擊球那一格。只挪前後左右，腳照樣踩在地上。對好再往本壘板多站一點，見 BATTER_SHIFT_TOWARD_PLATE_M。
func stand_batter_at_contact() -> void:
	var contact_offset_m := (
		_strike_zone.global_position
		- _calc_marker_position_m(_contact_attachment, CONTACT_POINT_NAME)
	)
	_batter.position += Vector3(
		contact_offset_m.x + BATTER_SHIFT_TOWARD_PLATE_M, 0.0, contact_offset_m.z
	)


# 每換一位投手叫一次。出手點不寫死：先把投手擺成出手那一格，讀手上的標記。讀完停掉，開場才不會從出手的姿勢慢慢站回來。
func mark_release(throw_animation: StringName, release_sec: float) -> void:
	var pitcher_animation := find_animation_player(_pitcher)
	pitcher_animation.play(throw_animation)
	pitcher_animation.seek(release_sec, true)
	var release_attachment := _find_marker_attachment(_pitcher, RELEASE_POINT_NAME)
	_release_position_m = _calc_marker_position_m(release_attachment, RELEASE_POINT_NAME)
	pitcher_animation.stop()


# 隱身球看不見的時候，球、尾巴、圓環一起收掉，影子留在地上讓人猜。
func show_ball_at(elapsed_sec: float, pitch_type: PitchPath.PitchType, target_cell: int) -> void:
	var sweet_spot := TimingJudge.SWEET_SPOT_PROGRESS
	var progress := PitchPath.calc_pitch_progress(elapsed_sec, pitch_type)
	var travel_fraction := PitchPath.calc_travel_fraction(elapsed_sec, sweet_spot, pitch_type)
	var break_cells := PitchPath.calc_break_offset_cells(travel_fraction, sweet_spot, pitch_type)
	var ball_position_m := _calc_ball_position_m(travel_fraction, break_cells, target_cell)
	_ball_frame.fly_to(ball_position_m, calc_lane_fraction(travel_fraction))
	_ball_shadow.global_position = Vector3(ball_position_m.x, SHADOW_HEIGHT_M, ball_position_m.z)
	var is_seen := PitchPath.is_ball_visible(progress, pitch_type)
	_ball_shadow.visible = not _camera.is_position_behind(_ball.global_position)
	_ball.visible = _ball_shadow.visible and is_seen
	_timing_ring.visible = is_seen
	if is_seen:
		_ball_tail.follow_ball(ball_position_m, _ball_frame.get_radius_m(), pitch_type, progress)
	else:
		_ball_tail.clear()
	_clone_balls.show_at(progress, pitch_type, _calc_ball_position_m.bind(target_cell))


func hide_ball() -> void:
	_ball.visible = false
	_ball_shadow.visible = false
	_timing_ring.visible = false
	_ball_tail.clear()
	_clone_balls.hide_all()


# 要在收掉投來的球之前呼叫。回傳球棒碰到球的位置。
func aim_bat_at_ball(target_cell: int) -> Vector3:
	return BatterSwitch.aim_bat(
		_batter, _ball.global_position, calc_target_cell_center_m(target_cell)
	)


func get_batter_position_m() -> Vector3:
	return _batter.global_position


func get_pitcher_position_m() -> Vector3:
	return _pitcher.global_position


func calc_target_cell_center_m(cell: int) -> Vector3:
	return _strike_zone.global_position + _calc_cell_offset_m(cell)


# 圓環貼在好球帶平面上、套著落點。lane_fraction 是時間走到最佳揮擊點的幾成，到 1 剛好縮到跟球一樣大。
# 要不要變色由打擊畫面問判定模組再傳進來，這裡不自己算窗口。看不看得到跟著球，見 show_ball_at。
func show_timing_ring(target_cell: int, lane_fraction: float, is_in_hit_window: bool) -> void:
	var shrink_left := 1.0 - pow(clampf(lane_fraction, 0.0, 1.0), RING_SHRINK_POWER)
	var start_radius_m := STRIKE_ZONE_CELL_SIZE_M * PitchPath.STRIKE_ZONE_COLUMN_COUNT
	var radius_m := lerpf(_ball_radius_m, start_radius_m, shrink_left)
	var width_m := RING_HIT_WIDTH_M if is_in_hit_window else RING_WIDTH_M
	_timing_ring.global_position = calc_target_cell_center_m(target_cell)
	_ring_material.set_shader_parameter(RING_RADIUS_PARAM, radius_m / _ring_quad_size_m)
	_ring_material.set_shader_parameter(RING_WIDTH_PARAM, width_m / _ring_quad_size_m)
	var ring_color := RING_HIT_COLOR if is_in_hit_window else RING_WAIT_COLOR
	ring_color.a *= clampf(inverse_lerp(RING_GONE_LANE_FRACTION, 1.0, lane_fraction), 0.0, 1.0)
	_ring_material.set_shader_parameter(RING_COLOR_PARAM, ring_color)


func _has_scene_nodes() -> bool:
	var required_nodes: Array[Node] = [_camera, _stadium, _pitcher, _batter, _fielders]
	required_nodes += [_ball_frame, _ball, _ball_shadow, _ball_tail, _clone_balls] as Array[Node]
	required_nodes += [_strike_zone, _timing_ring] as Array[Node]
	if required_nodes.any(func(node: Node) -> bool: return node == null):
		push_error("打擊畫面的球場：場景裡少了節點（null 的那個）：%s" % [required_nodes])
		return false
	return true


# 球從出手點飛向落點，比直線偏開幾格由 PitchPath 算。到最佳揮擊點那一刻剛好在好球帶平面上、落在目標格，之後照同一條線穿過去。
func _calc_ball_position_m(
	travel_fraction: float, offset_cells: Vector2, target_cell: int
) -> Vector3:
	var ball_position_m := _release_position_m.lerp(
		calc_target_cell_center_m(target_cell), calc_lane_fraction(travel_fraction)
	)
	ball_position_m += _calc_plane_offset_m(offset_cells)
	# 低的曲球過了本壘還在往下掉，最低只到貼著地面，不鑽進土裡。
	ball_position_m.y = maxf(ball_position_m.y, _ball_radius_m)
	return ball_position_m


# 格子中心離好球帶中心多遠。球要去的地方、落點標記、時機圓環的圓心都問這裡，三個才會疊在同一格上。
func _calc_cell_offset_m(cell: int) -> Vector3:
	if not PitchPath.is_valid_cell(cell):
		push_error("打擊畫面的球場：格子編號不合法（%d），當成正中間那一格" % cell)
		return Vector3.ZERO
	var column_count := PitchPath.STRIKE_ZONE_COLUMN_COUNT
	var grid_position := Vector2(posmod(cell, column_count), floori(float(cell) / column_count))
	var center_grid_position := Vector2.ONE * (column_count - 1) * 0.5
	return _calc_plane_offset_m(grid_position - center_grid_position)


# PitchPath 的格子照玩家看到的方向算，往右、往下是正的；球場裡往上才是正的，所以上下要反過來。
func _calc_plane_offset_m(cells: Vector2) -> Vector3:
	return Vector3(cells.x, -cells.y, 0.0) * STRIKE_ZONE_CELL_SIZE_M


# 剛擺好姿勢時標記還在上一格的位置，所以直接問骨架那根骨頭現在在哪，再接上標記在骨頭上的位置。
func _calc_marker_position_m(attachment: BoneAttachment3D, marker_name: String) -> Vector3:
	var skeleton := attachment.get_skeleton()
	var bone_transform := (
		skeleton.global_transform * skeleton.get_bone_global_pose(attachment.bone_idx)
	)
	return bone_transform * (attachment.get_node(marker_name) as Node3D).position


# 標記要直接掛在接著骨架的那個節點底下，才問得到骨頭。找不到就回空值，由 is_scene_complete 擋下整個畫面。
func _find_marker_attachment(model: Node3D, marker_name: String) -> BoneAttachment3D:
	var shown_model := BatterSwitch.get_shown_model(model)
	for attachment_node in shown_model.find_children("*", "BoneAttachment3D", true, false):
		var attachment := attachment_node as BoneAttachment3D
		if attachment.get_skeleton() != null and attachment.get_node_or_null(marker_name) is Node3D:
			return attachment
	return null


# 模型原本的材質是寫實打光。換成卡通上色加描邊，顏色和貼圖照原本的。
func _apply_toon_materials(model: Node3D, outline_material: ShaderMaterial) -> void:
	var mesh_nodes := model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D:
		mesh_nodes.append(model)
	for mesh_node in mesh_nodes:
		var mesh_instance := mesh_node as MeshInstance3D
		if mesh_instance.mesh == null:
			push_error("打擊畫面的球場：%s 沒有網格，不換卡通上色" % mesh_instance.name)
			continue
		for surface_index in range(mesh_instance.mesh.get_surface_count()):
			var source_material := (
				mesh_instance.mesh.surface_get_material(surface_index) as BaseMaterial3D
			)
			if source_material == null:
				push_error("打擊畫面的球場：%s 有一塊沒有材質，那一塊不換卡通上色" % mesh_instance.name)
				continue
			var toon_material := ShaderMaterial.new()
			toon_material.shader = TOON_SHADER
			toon_material.set_shader_parameter(TOON_COLOR_PARAM, source_material.albedo_color)
			toon_material.set_shader_parameter(TOON_TEXTURE_PARAM, source_material.albedo_texture)
			toon_material.next_pass = outline_material
			mesh_instance.set_surface_override_material(surface_index, toon_material)


# 球場的亮草、暗草兩塊都換成同一個草地著色器，條紋由著色器照位置畫；兩種草色照模型原本的。
func _apply_grass_material() -> void:
	var grass_material := ShaderMaterial.new()
	grass_material.shader = GRASS_SHADER
	grass_material.set_shader_parameter(&"tuft_texture", GRASS_TUFTS)
	var grass_surface_count := 0
	for mesh_node in _stadium.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mesh_node as MeshInstance3D
		if mesh_instance.mesh == null:
			push_error("打擊畫面的球場：球場模型的 %s 沒有網格，跳過" % mesh_instance.name)
			continue
		for surface_index in range(mesh_instance.mesh.get_surface_count()):
			var source_material := (
				mesh_instance.mesh.surface_get_material(surface_index) as BaseMaterial3D
			)
			if source_material == null or not GRASS_COLOR_PARAMS.has(source_material.resource_name):
				continue
			grass_material.set_shader_parameter(
				GRASS_COLOR_PARAMS[source_material.resource_name], source_material.albedo_color
			)
			mesh_instance.set_surface_override_material(surface_index, grass_material)
			grass_surface_count += 1
	if grass_surface_count < GRASS_COLOR_PARAMS.size():
		push_error("打擊畫面的球場：球場模型裡找不到亮草、暗草兩塊材質，草地沒有條紋")
