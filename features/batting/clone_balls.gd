class_name CloneBalls
extends Node3D
## 分身球的兩顆假球：各有自己的球和尾巴，長得跟真球一模一樣，只差沒有影子。
## 影子是留給玩家認出真球的破綻（多米 2026-12-13：只有真球有影子）。
## 兩條尾巴在場景裡各有一份材質：跟真球共用的話，三條會一起畫到最後更新的那一條的位置，假球就露餡了。
## 只管畫。什麼時候看得到、飛了多遠、岔開幾格都問 PitchPath，換成球場上的位置由球場那一層傳函式進來。

@onready var _frames: Array[PitchedBall] = [%EarlyFrame, %LateFrame]
@onready var _tails: Array[BallTail] = [%EarlyTail, %LateTail]


func is_scene_complete() -> bool:
	var required_nodes: Array[Node] = []
	required_nodes.append_array(_frames + _tails)
	if required_nodes.any(func(node: Node) -> bool: return node == null):
		push_error("分身球：場景裡少了假球或尾巴")
		return false
	if _frames.size() != PitchPath.CLONE_COUNT:
		push_error("分身球：場景裡有 %d 顆假球，應該是 %d 顆" % [_frames.size(), PitchPath.CLONE_COUNT])
		return false
	return true


# 外觀直接拿真球的，真球換了樣子假球才不會露餡。要等真球換好卡通上色再呼叫。
func copy_look(ball: MeshInstance3D) -> void:
	for frame in _frames:
		frame.copy_look(ball)


# place_ball 給「飛了多遠、比直線偏開幾格」就回球場上的位置，跟真球用同一個，三顆球的遠近才會對。
func show_at(progress: float, pitch_type: PitchPath.PitchType, place_ball: Callable) -> void:
	var sweet_spot := TimingJudge.SWEET_SPOT_PROGRESS
	for clone_index in range(_frames.size()):
		if not PitchPath.is_clone_visible(progress, sweet_spot, pitch_type, clone_index):
			_hide_clone(clone_index)
			continue
		var travel_fraction := PitchPath.calc_clone_travel(progress, sweet_spot, clone_index)
		var offset_cells := PitchPath.calc_clone_offset(progress, sweet_spot, clone_index)
		var position_m: Vector3 = place_ball.call(travel_fraction, offset_cells)
		_frames[clone_index].fly_to(position_m, FieldView.calc_lane_fraction(travel_fraction))
		_frames[clone_index].visible = true
		_tails[clone_index].follow_ball(position_m, _frames[clone_index].get_radius_m())


# 打中或收球時跟真球一起收。
func hide_all() -> void:
	for clone_index in range(_frames.size()):
		_hide_clone(clone_index)


func _hide_clone(clone_index: int) -> void:
	_frames[clone_index].visible = false
	_tails[clone_index].clear()
