extends SceneTree
## 外野手的測試：三位外星人彼此不同、也不撞場上的投手，只在亮投手卡時換人。
## 藏起來的頭真的收掉、手上沒有球、手套還在，顏色壓暗不染到投手，王牌染紅也不染到他們。
##
## 執行：Godot --headless --path . --script res://features/batting/fielder_test.gd
## 有任何一條沒過，結束碼是 1。

const BATTING_SCENE: PackedScene = preload("res://features/batting/batting.tscn")
const PITCHER_MODEL: PackedScene = preload("res://features/batting/pitcher_model.tscn")
const FIELDER_COUNT: int = 3
# 終結者、五位外星人、三位王牌、影子都輪到。
const PITCHER_COUNT: int = 12
# 換人類投手上場時一律從第一位外星人挑起。
const HUMAN_PITCHER_HEADS: Array[String] = ["Head", "HeadJelly", "HeadShell"]
const GLOVE_PART_COUNT: int = 3
# 每位的頭型不一樣，跟原本的人類差一成以內算一樣高。
const HEIGHT_ERROR_RATIO: float = 0.1
const FLOOR_ERROR_M: float = 0.02
const HEAD_BONE: String = "mixamorig_Head"
const TOE_BONES: Array[String] = ["mixamorig_LeftToeBase", "mixamorig_RightToeBase"]
const MAX_WAIT_FRAMES: int = 600
# 看完兩球：第一球的準備、投球、結果都經過。
const WATCHED_PITCH_COUNT: int = 2

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	await _test_who_plays()
	await _test_stays_while_pitching()
	await _test_size()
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
	return scene


func _test_who_plays() -> void:
	var scene := await _open_batting_scene()
	var arena := scene.get_node("%Arena") as Arena
	var pitcher := scene.get_node("%Pitcher") as Node3D
	var fielders := scene.get_node("%Fielders") as Node3D
	_check(fielders.get_child_count() == FIELDER_COUNT, "外野有三個人")
	_check_fielders(fielders, "", "開場還沒亮卡")
	var flow := GameFlow.new()
	for pitcher_order in PITCHER_COUNT:
		flow.pitcher_order = pitcher_order
		arena.introduce(flow)
		var title := "第 %d 位%s上場" % [pitcher_order + 1, Arena.get_pitcher_name(flow)]
		var shown_model := BatterSwitch.get_shown_model(pitcher)
		var is_human := shown_model == pitcher
		var pitcher_head := "" if is_human else _get_shown_heads(shown_model)[0]
		_check_fielders(fielders, pitcher_head, title)
		_check_own_materials(fielders, pitcher, title)
		var team := _get_team(fielders)
		_check(not is_human or team == HUMAN_PITCHER_HEADS, title + "，人類投手配前三位")
		if not is_human:
			_check(_get_worn_color(shown_model, pitcher_head) == Color.WHITE, title + "，投手沒被壓暗")
		arena.introduce(flow)
		_check(_get_team(fielders) == team, title + "，再來一次還是同三位")
	scene.free()


func _check_fielders(fielders: Node3D, pitcher_head: String, title: String) -> void:
	var seen_heads: Array[String] = [pitcher_head]
	for fielder: Node3D in fielders.get_children():
		var who := "%s的 %s" % [title, fielder.name]
		var heads := _get_shown_heads(fielder)
		_check(heads.size() == 1, "%s只露一顆頭：%s" % [who, heads])
		_check(heads[0] not in seen_heads, "%s跟別人重複：%s" % [who, heads[0]])
		seen_heads.append(heads[0])
		var body := fielder.find_child(BatterSwitch.ALIEN_BODY_NAME) as MeshInstance3D
		var material := body.get_surface_override_material(0) as ShaderMaterial
		var texture: Texture2D = material.get_shader_parameter(FieldView.TOON_TEXTURE_PARAM)
		var head_index := BatterSwitch.ALIEN_HEAD_NAMES.find(heads[0])
		_check(texture == BatterSwitch.ALIEN_BODY_TEXTURES[head_index], who + "穿自己的球衣")
		for part_name: String in [BatterSwitch.ALIEN_BODY_NAME, heads[0]]:
			var is_shaded := _get_worn_color(fielder, part_name) == BatterSwitch.FIELDER_SHADE
			_check(is_shaded, "%s的 %s 壓暗" % [who, part_name])
		var hand_ball := fielder.find_child(BatterSwitch.HAND_BALL_NAME) as MeshInstance3D
		_check(not hand_ball.is_visible_in_tree(), who + "手上沒有球")
		var gloves := fielder.find_children(Arena.GLOVE_NAME + "*", "MeshInstance3D")
		var is_glove_shown := gloves.all(
			func(glove: MeshInstance3D) -> bool: return glove.is_visible_in_tree()
		)
		_check(gloves.size() == GLOVE_PART_COUNT and is_glove_shown, who + "戴著手套")


# 材質要是共用，染王牌會連外野手一起紅，換一位的球衣另外兩位也跟著換。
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
	var team := _get_team(fielders)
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
		is_same_team = is_same_team and _get_team(fielders) == team
		for fielder: Node3D in fielders.get_children():
			var player := FieldView.find_animation_player(fielder)
			is_always_ready = (
				is_always_ready and player.current_animation == FieldView.IDLE_ANIMATION
			)
	_check(thrown_balls.size() == WATCHED_PITCH_COUNT, "看完 %d 球" % thrown_balls.size())
	_check(is_same_team, "投球中外野手沒換人")
	_check(is_always_ready, "投球中外野手一直擺守備姿勢")
	scene.free()


# 跟原本的人類外野手擺同一個姿勢，比頭和腳的骨頭離地多高。沒有畫面時量不到網格，所以量骨頭。
func _test_size() -> void:
	var human := PITCHER_MODEL.instantiate() as Node3D
	root.add_child(human)
	FieldView.find_animation_player(human).play(BatterSwitch.FIELDER_READY_ANIMATION)
	var scene := await _open_batting_scene()
	await process_frame
	await process_frame
	for fielder: Node3D in scene.get_node("%Fielders").get_children():
		var height_ratio := (
			_calc_bone_height_m(fielder, HEAD_BONE) / _calc_bone_height_m(human, HEAD_BONE)
		)
		_check(
			absf(height_ratio - 1.0) < HEIGHT_ERROR_RATIO,
			"%s 是人類的 %.2f 倍高" % [fielder.name, height_ratio]
		)
		for toe_bone in TOE_BONES:
			var gap_m := (
				_calc_bone_height_m(fielder, toe_bone) - _calc_bone_height_m(human, toe_bone)
			)
			_check(absf(gap_m) < FLOOR_ERROR_M, "%s 的腳比人類高 %.3f 公尺" % [fielder.name, gap_m])
	scene.free()
	human.free()


func _calc_bone_height_m(model: Node3D, bone_name: String) -> float:
	var skeleton := model.find_children("*", "Skeleton3D")[0] as Skeleton3D
	var bone_pose := skeleton.get_bone_global_pose(skeleton.find_bone(bone_name))
	return (skeleton.global_transform * bone_pose).origin.y


func _get_team(fielders: Node3D) -> Array[String]:
	var team: Array[String] = []
	for fielder: Node3D in fielders.get_children():
		team.append_array(_get_shown_heads(fielder))
	return team


func _get_shown_heads(model: Node3D) -> Array[String]:
	return BatterSwitch.ALIEN_HEAD_NAMES.filter(
		func(head_name: String) -> bool:
			return (model.find_child(head_name) as Node3D).is_visible_in_tree()
	)


func _get_worn_color(model: Node3D, part_name: String) -> Color:
	var part := model.find_child(part_name) as MeshInstance3D
	var material := part.get_surface_override_material(0) as ShaderMaterial
	return material.get_shader_parameter(FieldView.TOON_COLOR_PARAM)
