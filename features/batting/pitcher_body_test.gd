extends SceneTree
## 投手身體的測試：PitcherBody.BOSS_BODIES 裡的每一位王牌，上場時只露出自己的身體，換來換去動作都找得回來，
## 球從他手上出去，大頭像是自己的。每位投手的身體都是原色，王牌的身體不見時不換人。照表跑，加一列就會測到。外星人的頭和球衣在 arena_test.gd。
##
## 執行：Godot --headless --path . --script res://features/batting/pitcher_body_test.gd
## 有任何一條沒過，結束碼是 1。

const BATTING_SCRIPT: GDScript = preload("res://features/batting/batting.gd")
const HAND_GAP_MAX_M: float = 0.02
# 畫面上出手點的左右位置跟人類投手差多少以內算對齊。
const RELEASE_ASIDE_MAX_M: float = 0.03
const PITCHER_COUNT: int = 24
const BOSS_ROLL_COUNT: int = 40
# 終結者是人類，慢郎中是外星人。
const HUMAN_ORDER: int = 0
const ALIEN_ORDER: int = 1
const SHARED_CLIPS: Array[StringName] = [&"idle", &"throw", &"smug", &"beaten_hold_head"]
const BODY_PARTS: Array[String] = ["Body", "Head", "Glove"]

var _passed_count: int = 0
var _failed_count: int = 0
var _human_release_m: Vector3 = Vector3.ZERO


func _initialize() -> void:
	var scene := (load("res://features/batting/batting.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await physics_frame
	(scene.get_node("%StartScreen/%StartButton") as Button).pressed.emit()
	# 按了開始第一位就在演進場，先收掉：人還在放大縮小，出手點會量不準。
	(scene.get_node("%EntranceShow") as EntranceShow).stop_show()
	_test_every_order(scene)
	await _test_swap(scene)
	_test_missing_body(scene)
	scene.free()
	print("投手身體測試：通過 %d 條，沒過 %d 條" % [_passed_count, _failed_count])
	quit(1 if _failed_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_passed_count += 1
		return
	_failed_count += 1
	print("沒過：" + description)


# 兩輪十二位都走一遍，該露出自己身體的才露出。
func _test_every_order(scene: Node) -> void:
	for pitcher_order in PITCHER_COUNT:
		var flow := GameFlow.new()
		flow.pitcher_order = pitcher_order
		(scene.get_node("%Arena") as Arena).introduce(flow)
		var title := "第 %d 位%s" % [pitcher_order + 1, Arena.get_pitcher_name(flow)]
		_check_shown_body(scene, flow.get_boss(), title)


# 每位王牌都從人類、外星人、另一位王牌換過來，也換回去。
func _test_swap(scene: Node) -> void:
	_human_release_m = await _introduce(scene, _make_flow(HUMAN_ORDER, 0))
	var last_boss_flow := _find_boss_flow(BossRules.INNING_BOSSES.back())
	for boss: BossRules.Boss in BossRules.NAMES:
		var boss_flow := _find_boss_flow(boss)
		await _introduce(scene, last_boss_flow)
		await _introduce(scene, boss_flow)
		await _introduce(scene, _make_flow(ALIEN_ORDER, 0))
		await _introduce(scene, boss_flow)
		await _introduce(scene, _make_flow(HUMAN_ORDER, 0))
		await _introduce(scene, boss_flow)
		last_boss_flow = boss_flow


# 讓這一位上場，把看得到的都檢查一遍。回傳出手那一刻球在哪裡。
func _introduce(scene: Node, flow: GameFlow) -> Vector3:
	(scene.get_node("%Arena") as Arena).introduce(flow)
	var boss := flow.get_boss()
	var title := "換到%s" % Arena.get_pitcher_name(flow)
	_check_shown_body(scene, boss, title)
	var release_m := await _find_release(scene, title)
	if PitcherBody.BOSS_BODIES.has(boss):
		_check_own_look(scene, flow, title)
		var aside_m := absf(release_m.x - _human_release_m.x)
		_check(aside_m < RELEASE_ASIDE_MAX_M, title + "的出手左右位置沒跑掉（差 %.3f）" % aside_m)
	return release_m


func _check_shown_body(scene: Node, boss: BossRules.Boss, title: String) -> void:
	var pitcher := scene.get_node("%Pitcher") as Node3D
	var body_names: Array[String] = [PitcherBody.PITCHER_BODY_NAME, PitcherBody.ALIEN_NAME]
	for hung_boss in PitcherBody.BOSS_BODIES:
		var body_name := PitcherBody.get_boss_body_name(hung_boss)
		body_names.append(body_name)
		var is_shown := (pitcher.get_node(body_name) as Node3D).visible
		_check(is_shown == (hung_boss == boss), "%s，該露出 %s 才露出" % [title, body_name])
	var shown_names := body_names.filter(
		func(body_name: String) -> bool: return (pitcher.get_node(body_name) as Node3D).visible
	)
	_check(shown_names.size() == 1, "%s只露出一副身體：%s" % [title, shown_names])
	var arena := scene.get_node("%Arena")
	_check((arena.get_node("%PitcherFace") as TextureRect).visible, title + "露出大頭像")
	_check_plain_colors(PitcherBody.get_shown_model(pitcher), title)


# 有貼圖的都是原色。手套的咖啡色在 glove_test.gd，手上的球沒有貼圖。
func _check_plain_colors(shown_model: Node3D, title: String) -> void:
	var skeleton := shown_model.get_node(PitcherBody.PITCHER_BODY_NAME)
	for part: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", true, false):
		if part.name.begins_with(Arena.GLOVE_NAME):
			continue
		for surface_index in part.get_surface_override_material_count():
			var material := part.get_surface_override_material(surface_index) as ShaderMaterial
			if material.get_shader_parameter(FieldView.TOON_TEXTURE_PARAM) == null:
				continue
			var worn_color: Color = material.get_shader_parameter(FieldView.TOON_COLOR_PARAM)
			_check(worn_color == Color.WHITE, "%s的 %s 是原色" % [title, part.name])


# 把一位王牌的身體改名，當作沒掛上去。這一段會印一行紅字，是故意的。
func _test_missing_body(scene: Node) -> void:
	var arena := scene.get_node("%Arena") as Arena
	var pitcher := scene.get_node("%Pitcher") as Node3D
	arena.introduce(_make_flow(ALIEN_ORDER, 0))
	var old_model := PitcherBody.get_shown_model(pitcher)
	var lost_boss: BossRules.Boss = BossRules.INNING_BOSSES.front()
	pitcher.get_node(PitcherBody.get_boss_body_name(lost_boss)).name = "Lost"
	arena.introduce(_find_boss_flow(lost_boss))
	_check(PitcherBody.get_shown_model(pitcher) == old_model, "找不到王牌的身體就不換人")
	var human := pitcher.get_node(PitcherBody.PITCHER_BODY_NAME) as Node3D
	_check(not human.visible and old_model.visible, "找不到王牌的身體也不會露出人類")


func _check_own_look(scene: Node, flow: GameFlow, title: String) -> void:
	var boss := flow.get_boss()
	var pitcher_face := scene.get_node("%Arena").get_node("%PitcherFace") as TextureRect
	var own_face: Texture2D = PitcherBody.BOSS_BODIES[boss]["face"]
	_check(pitcher_face.texture == own_face, title + "用自己的大頭像")
	_check(pitcher_face.modulate == Color.WHITE, title + "的大頭像不染色")
	var pitcher := scene.get_node("%Pitcher") as Node3D
	var animation_player := FieldView.find_animation_player(pitcher)
	for clip: StringName in SHARED_CLIPS + [BatterSwitch.get_entrance(flow)]:
		_check(animation_player.has_animation(clip), "%s有動作 %s" % [title, clip])
	var body := pitcher.get_node(PitcherBody.get_boss_body_name(boss)) as Node3D
	for part_name in BODY_PARTS:
		var part := body.find_child(part_name) as MeshInstance3D
		var material := part.get_surface_override_material(0) as ShaderMaterial
		_check(material != null, "%s的 %s 有卡通上色" % [title, part_name])
		var texture: Texture2D = material.get_shader_parameter(FieldView.TOON_TEXTURE_PARAM)
		_check(texture != null, "%s的 %s 有貼圖" % [title, part_name])


# 照真的投球那樣播到出手那一格，順便量球離他手上的標記多遠。
func _find_release(scene: Node, title: String) -> Vector3:
	var pitcher := scene.get_node("%Pitcher") as Node3D
	var animation_player := FieldView.find_animation_player(pitcher)
	animation_player.play(BATTING_SCRIPT.THROW_ANIMATION, 0.0)
	animation_player.seek(BATTING_SCRIPT.PITCHER_RELEASE_SEC, true)
	animation_player.pause()
	await process_frame
	await process_frame
	(scene.get_node("%FieldView") as FieldView).show_ball_at(0.0, PitchPath.PitchType.FASTBALL, 0)
	var ball_position_m := (scene.get_node("%Ball") as Node3D).global_position
	var shown_model := PitcherBody.get_shown_model(pitcher)
	var marker := shown_model.find_child(FieldView.RELEASE_POINT_NAME, true, false) as Node3D
	var gap_m := ball_position_m.distance_to(marker.global_position)
	_check(gap_m < HAND_GAP_MAX_M, "%s的球從手上出去（差 %.3f 公尺）" % [title, gap_m])
	animation_player.play(FieldView.IDLE_ANIMATION)
	return ball_position_m


func _make_flow(pitcher_order: int, boss_roll: int) -> GameFlow:
	var flow := GameFlow.new()
	flow.pitcher_order = pitcher_order
	flow.boss_roll = boss_roll
	return flow


# 王牌是抽的，把每一種抽法走一遍，找一個輪到他的局面。
func _find_boss_flow(boss: BossRules.Boss) -> GameFlow:
	for pitcher_order in PITCHER_COUNT:
		for boss_roll in BOSS_ROLL_COUNT:
			var flow := _make_flow(pitcher_order, boss_roll)
			if flow.get_boss() == boss:
				return flow
	_check(false, "找不到%s上場的局面" % BossRules.NAMES[boss])
	return GameFlow.new()
