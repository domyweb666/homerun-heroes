extends SceneTree
## 手套的測試：每位投手和每位王牌上場，手套都是咖啡色、手上的球都是白的，外野手也一樣。
## 每副身體各帶一副手套，少接一張貼圖就會露出白色，所以單獨測。身體是不是原色在 pitcher_body_test.gd。
##
## 執行：Godot --headless --path . --script res://features/batting/glove_test.gd
## 有任何一條沒過，結束碼是 1。

const PITCHER_COUNT: int = 12
const BOSS_ROLL_COUNT: int = 5
# 手套是三塊網格：皮革、球檔、掌心。
const GLOVE_PART_COUNT: int = 3
# 手套沒上到咖啡色的話紅會頂到 1，白球三個顏色都在 0.8 以上，用這條線分開。
const BRIGHT_EDGE: float = 0.8

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	await _test_glove_colors()
	print("手套測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_failure_count += 1
	print("沒過：" + description)


func _test_glove_colors() -> void:
	var scene := (load("res://features/batting/batting.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await physics_frame
	(scene.get_node("%StartScreen/%StartButton") as Button).pressed.emit()
	var arena := scene.get_node("%Arena") as Arena
	var pitcher := scene.get_node("%Pitcher") as Node3D
	var flow := GameFlow.new()
	for pitcher_order in PITCHER_COUNT:
		flow.pitcher_order = pitcher_order
		for boss_roll in BOSS_ROLL_COUNT:
			flow.boss_roll = boss_roll
			arena.introduce(flow)
			var title := "第 %d 位%s" % [pitcher_order + 1, Arena.get_pitcher_name(flow)]
			_check_hands(PitcherBody.get_shown_model(pitcher), title)
	for fielder: Node3D in scene.get_node("%Fielders").get_children():
		_check_hands(fielder, String(fielder.name))
	scene.free()


func _check_hands(model: Node3D, title: String) -> void:
	var skeleton := model.get_node(PitcherBody.PITCHER_BODY_NAME)
	var glove_parts := skeleton.find_children(Arena.GLOVE_NAME + "*", "MeshInstance3D")
	_check(glove_parts.size() == GLOVE_PART_COUNT, title + "的手套三塊都在")
	for glove_part: MeshInstance3D in glove_parts:
		var material := glove_part.get_surface_override_material(0) as ShaderMaterial
		var color: Color = material.get_shader_parameter(FieldView.TOON_COLOR_PARAM)
		var is_brown := color.r < BRIGHT_EDGE and color.r > color.g and color.g > color.b
		_check(is_brown, "%s的 %s 是咖啡色" % [title, glove_part.name])
		var texture: Texture2D = material.get_shader_parameter(FieldView.TOON_TEXTURE_PARAM)
		_check(texture != null, "%s的 %s 有畫指縫的貼圖" % [title, glove_part.name])
	var ball := skeleton.find_child("HandBall") as MeshInstance3D
	var ball_material := ball.get_surface_override_material(0) as ShaderMaterial
	var ball_color: Color = ball_material.get_shader_parameter(FieldView.TOON_COLOR_PARAM)
	var is_white := minf(ball_color.r, minf(ball_color.g, ball_color.b)) > BRIGHT_EDGE
	_check(is_white, title + "手上的球是白的")
