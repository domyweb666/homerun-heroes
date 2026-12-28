extends SceneTree
## 外野手的測試：外野三位都跟場上的投手同一個角色，13 位投手都一樣，只在亮投手卡時換人，換掉的不留在場上。
## 手上沒有球、手套還在，顏色壓暗不會連投手一起暗，貼圖跟投手共用同一份。
## 王牌借來的守備姿勢，手擺的方向要跟人類一樣、腳要踩在地上。
##
## 執行：Godot --headless --path . --script res://features/batting/fielder_test.gd
## 有任何一條沒過，結束碼是 1。

const BATTING_SCENE: PackedScene = preload("res://features/batting/batting.tscn")
const PITCHER_MODEL: PackedScene = preload("res://features/batting/pitcher_model.tscn")
const FIELDER_COUNT: int = 3
# 一輪 12 位，每一位都把抽王牌的骰子轉過一輪，終結者、六位外星人、六位王牌都會輪到。
const PITCHER_COUNT: int = 12
const BOSS_ROLL_COUNT: int = 5
const CHARACTER_COUNT: int = 13
const GLOVE_PART_COUNT: int = 3
const CHAMPION_NAME: String = "冠軍"
# 冠軍的模型比人類高，外野手也要一樣高，至少高這麼多倍。
const CHAMPION_MIN_RATIO: float = 1.15
# 蹲下來之後頭的高度是站直的幾成，跟人類蹲下的幾成差在這以內才算蹲得一樣。
const CROUCH_ERROR_RATIO: float = 0.05
const FLOOR_ERROR_M: float = 0.02
# 外星人的守備姿勢是照他們的身體調過的，手臂跟人類差到 15 度。
const ARM_ERROR_DEG: float = 20.0
const POSE_CHECK_COUNT: int = 8
const HEAD_BONE: String = "mixamorig_Head"
const TOE_BONES: Array[String] = ["mixamorig_LeftToeBase", "mixamorig_RightToeBase"]
const ARM_BONES: Array[String] = [
	"mixamorig_LeftShoulder",
	"mixamorig_LeftArm",
	"mixamorig_LeftForeArm",
	"mixamorig_RightShoulder",
	"mixamorig_RightArm",
	"mixamorig_RightForeArm",
]
const MAX_WAIT_FRAMES: int = 600
# 看完兩球：第一球的準備、投球、結果都經過。
const WATCHED_PITCH_COUNT: int = 2

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	await _test_who_plays()
	await _test_stays_while_pitching()
	print("外野手測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_failure_count += 1
	print("沒過：" + description)


func _open_batting_scene() -> Node:
	var scene := BATTING_SCENE.instantiate()
	root.add_child(scene)
	await physics_frame
	(scene.get_node("%StartScreen/%StartButton") as Button).pressed.emit()
	return scene


func _test_who_plays() -> void:
	var human := PITCHER_MODEL.instantiate() as Node3D
	root.add_child(human)
	var scene := await _open_batting_scene()
	var arena := scene.get_node("%Arena") as Arena
	var pitcher := scene.get_node("%Pitcher") as Node3D
	var fielders := scene.get_node("%Fielders") as Node3D
	var spots := _get_spots(fielders)
	_check_fielders(fielders, pitcher, "開場還沒亮卡")
	var node_counts: Dictionary[String, int] = {}
	var seen_fielders: Array = []
	var flow := GameFlow.new()
	# 每一位都輪兩次，第二次上場時場上的節點要跟第一次一樣多，換掉的才算真的收乾淨。
	for turn_index in PITCHER_COUNT * BOSS_ROLL_COUNT * 2:
		flow.pitcher_order = turn_index % PITCHER_COUNT
		flow.boss_roll = floori(float(turn_index) / PITCHER_COUNT) % BOSS_ROLL_COUNT
		arena.introduce(flow)
		# 遊戲裡不會同一格換兩次人，等一格再看。
		await process_frame
		for fielder in fielders.get_children():
			if fielder not in seen_fielders:
				seen_fielders.append(fielder)
		var character := Arena.get_pitcher_name(flow)
		var title := "第 %d 位%s上場" % [flow.pitcher_order + 1, character]
		var node_count := scene.find_children("*", "", true, false).size()
		var is_first_time := not node_counts.has(character)
		_check(node_counts.get_or_add(character, node_count) == node_count, title + "，沒有殘留")
		_check(_get_spots(fielders) == spots, title + "，三位站的位置沒變")
		if not is_first_time:
			continue
		_check_fielders(fielders, pitcher, title)
		_check_own_materials(fielders, pitcher, title)
		_check_pose(fielders, human, title)
		if character == CHAMPION_NAME:
			var champion := fielders.get_child(0) as Node3D
			var ratio := _calc_rest_height_m(champion) / _calc_rest_height_m(human)
			_check(ratio > CHAMPION_MIN_RATIO, "%s，是人類的 %.2f 倍高" % [title, ratio])
	_check(node_counts.size() == CHARACTER_COUNT, "%d 位投手都輪到" % node_counts.size())
	var left_count := seen_fielders.filter(is_instance_valid).size()
	_check(left_count == FIELDER_COUNT, "換下來的外野手都收掉了，還剩 %d 位" % left_count)
	scene.free()
	human.free()


# 露出來的每一塊都跟投手身上的同一塊用同一張貼圖，就是同一個角色。
func _check_fielders(fielders: Node3D, pitcher: Node3D, title: String) -> void:
	var shown_body := PitcherBody.get_shown_model(pitcher)
	var pitcher_parts := _get_shown_parts(shown_body)
	pitcher_parts.erase(BatterSwitch.HAND_BALL_NAME)
	_check(fielders.get_child_count() == FIELDER_COUNT, title + "，外野有三個人")
	for fielder: Node3D in fielders.get_children():
		var who := "%s的 %s" % [title, fielder.name]
		var parts := _get_shown_parts(fielder)
		_check(parts.keys() == pitcher_parts.keys(), "%s露出 %s" % [who, parts.keys()])
		var glove_count := 0
		for part_name: String in parts:
			var worn := parts[part_name].get_surface_override_material(0) as ShaderMaterial
			var pitcher_part := pitcher_parts.get(part_name) as MeshInstance3D
			if pitcher_part == null:
				continue
			var pitcher_worn := pitcher_part.get_surface_override_material(0) as ShaderMaterial
			_check(_get_texture(worn) != null, "%s的 %s 有貼圖" % [who, part_name])
			_check(
				_get_texture(worn) == _get_texture(pitcher_worn), "%s的 %s 跟投手一樣" % [who, part_name]
			)
			if part_name.begins_with(Arena.GLOVE_NAME):
				glove_count += 1
				continue
			_check(_get_color(worn) == BatterSwitch.FIELDER_SHADE, "%s的 %s 壓暗" % [who, part_name])
			_check(_get_color(pitcher_worn) == Color.WHITE, "%s，投手的 %s 沒變暗" % [title, part_name])
		_check(glove_count == GLOVE_PART_COUNT, who + "戴著手套")
		_check_only_ready(fielder, who)


# 投手投球時往旁邊跨、身體倒向一邊，外野手只有守備姿勢，不能跟著跨。
func _check_only_ready(fielder: Node3D, who: String) -> void:
	var player := FieldView.find_animation_player(fielder)
	_check(player.current_animation == FieldView.IDLE_ANIMATION, who + "在擺守備姿勢")
	_check(player.get_animation_list().size() == 1, who + "只會守備姿勢一個動作")
	var ready := player.get_animation(FieldView.IDLE_ANIMATION)
	var body_track := ready.find_track(
		NodePath(PitcherBody.PITCHER_BODY_NAME), Animation.TYPE_POSITION_3D
	)
	_check(body_track == -1, who + "沒有往旁邊跨")


# 材質要是共用，壓暗外野手會連投手一起暗，換一位的球衣另外兩位也跟著換。
func _check_own_materials(fielders: Node3D, pitcher: Node3D, title: String) -> void:
	var materials: Array[Material] = []
	for model: Node3D in [pitcher] + fielders.get_children():
		for mesh_node: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			for surface_index in mesh_node.get_surface_override_material_count():
				var material := mesh_node.get_surface_override_material(surface_index)
				_check(material not in materials, "%s，%s 的材質自己一份" % [title, mesh_node.name])
				materials.append(material)


# 真的投兩球：從亮卡結束到第二球出手，三位都不換人，也一直在擺守備姿勢。
func _test_stays_while_pitching() -> void:
	var scene := await _open_batting_scene()
	var fielders := scene.get_node("%Fielders") as Node3D
	var ball := scene.get_node("%Ball") as Node3D
	(scene.get_node("%Shop") as Shop).visible = false
	(scene.get_node("%Arena") as Arena).introduce(GameFlow.start_new_game())
	var team := fielders.get_children()
	var thrown_balls: Array[int] = []
	ball.visibility_changed.connect(
		func() -> void:
			if ball.visible:
				thrown_balls.append(Engine.get_physics_frames())
	)
	var is_same_team := true
	var is_always_ready := true
	for _frame in MAX_WAIT_FRAMES:
		if thrown_balls.size() >= WATCHED_PITCH_COUNT:
			break
		await physics_frame
		is_same_team = is_same_team and fielders.get_children() == team
		for fielder: Node3D in fielders.get_children():
			var player := FieldView.find_animation_player(fielder)
			is_always_ready = (
				is_always_ready and player.current_animation == FieldView.IDLE_ANIMATION
			)
	_check(thrown_balls.size() == WATCHED_PITCH_COUNT, "看完 %d 球" % thrown_balls.size())
	_check(is_same_team, "投球中外野手沒換人")
	_check(is_always_ready, "投球中外野手一直擺守備姿勢")
	scene.free()


# 沒有畫面時量不到網格，所以量骨頭：蹲多低、手臂往哪指都跟人類比，腳跟自己站直時比。
func _check_pose(fielders: Node3D, human: Node3D, title: String) -> void:
	var fielder := fielders.get_child(0) as Node3D
	var player := FieldView.find_animation_player(fielder)
	var human_player := FieldView.find_animation_player(human)
	human_player.play(BatterSwitch.FIELDER_READY_ANIMATION)
	var length_sec := human_player.current_animation_length
	for check_index in POSE_CHECK_COUNT:
		var moment_sec := length_sec * check_index / POSE_CHECK_COUNT
		player.seek(moment_sec, true)
		human_player.seek(moment_sec, true)
		var when := "%s第 %.1f 秒" % [title, moment_sec]
		var crouch := _calc_bone_m(fielder, HEAD_BONE).y / _calc_rest_height_m(fielder)
		var human_crouch := _calc_bone_m(human, HEAD_BONE).y / _calc_rest_height_m(human)
		_check(absf(crouch - human_crouch) < CROUCH_ERROR_RATIO, "%s蹲到 %.2f" % [when, crouch])
		for toe_bone in TOE_BONES:
			var skeleton := _get_skeleton(fielder)
			var rest_m := skeleton.get_bone_global_rest(skeleton.find_bone(toe_bone)).origin.y
			var gap_m := _calc_bone_m(fielder, toe_bone).y - rest_m
			_check(absf(gap_m) < FLOOR_ERROR_M, "%s的腳離地 %.3f 公尺" % [when, gap_m])
		for arm_bone in ARM_BONES:
			var turn := _calc_turn(fielder, arm_bone)
			var error_deg := rad_to_deg(turn.angle_to(_calc_turn(human, arm_bone)))
			_check(error_deg < ARM_ERROR_DEG, "%s的 %s 歪 %.0f 度" % [when, arm_bone, error_deg])


func _get_skeleton(model: Node3D) -> Skeleton3D:
	return model.get_node(BatterSwitch.SKELETON_PATH) as Skeleton3D


func _calc_rest_height_m(model: Node3D) -> float:
	var skeleton := _get_skeleton(model)
	return skeleton.get_bone_global_rest(skeleton.find_bone(HEAD_BONE)).origin.y


func _calc_bone_m(model: Node3D, bone_name: String) -> Vector3:
	var skeleton := _get_skeleton(model)
	return skeleton.get_bone_global_pose(skeleton.find_bone(bone_name)).origin


# 骨頭從 T 字站姿轉了多少。每副骨架的骨頭自己轉的角度不一樣，這樣比才看得出網格有沒有扭到。
func _calc_turn(model: Node3D, bone_name: String) -> Quaternion:
	var skeleton := _get_skeleton(model)
	var bone := skeleton.find_bone(bone_name)
	var rest := skeleton.get_bone_global_rest(bone).basis.get_rotation_quaternion()
	var pose := skeleton.get_bone_global_pose(bone).basis.get_rotation_quaternion()
	return pose * rest.inverse()


func _get_spots(fielders: Node3D) -> Dictionary[String, Transform3D]:
	var spots: Dictionary[String, Transform3D] = {}
	for fielder: Node3D in fielders.get_children():
		spots[String(fielder.name)] = fielder.transform
	return spots


# 只看這副身體自己的骨架底下，投手身上掛著的別副身體不算。
func _get_shown_parts(model: Node3D) -> Dictionary[String, MeshInstance3D]:
	var parts: Dictionary[String, MeshInstance3D] = {}
	for part: MeshInstance3D in _get_skeleton(model).find_children("*", "MeshInstance3D"):
		if part.is_visible_in_tree():
			parts[String(part.name)] = part
	return parts


func _get_texture(material: ShaderMaterial) -> Texture2D:
	return material.get_shader_parameter(FieldView.TOON_TEXTURE_PARAM)


func _get_color(material: ShaderMaterial) -> Color:
	return material.get_shader_parameter(FieldView.TOON_COLOR_PARAM)
