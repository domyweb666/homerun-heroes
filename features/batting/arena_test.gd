extends SceneTree
## 擂台畫面的測試：標題、投手和王牌的名字、顏色表齊不齊，還有換投手時模型、頭像、出手點有沒有一起換。
## 過關和錢的規則在 game_flow_test.gd，商店在 shop_test.gd。
##
## 執行：Godot --headless --path . --script res://features/batting/arena_test.gd
## 有任何一條沒過，結束碼是 1。

const BOSS_NAMES: Array[String] = ["鐵壁", "快手", "魔術師", "封印師", "冠軍", "牽制王"]
const BOSS_SIGNATURES: Dictionary[String, String] = {
	"鐵壁": "高吊球", "快手": "火箭球", "魔術師": "閃電球", "封印師": "回馬槍", "牽制王": "彈跳球"
}
const BOSS_INTRO_ORDERS: Array[int] = [2, 5, 11]
# 五張卡的名字要排得進一行。
const CARD_NAME_LENGTH_MAX: int = 3
# 卡面的紙放得下幾行。
const EFFECT_LINE_MAX: int = 3
const BATTING_SCRIPT: GDScript = preload("res://features/batting/batting.gd")
# 球離手那一刻離手上的標記最多差這麼多。
const HAND_GAP_MAX_M: float = 0.01
# 兩副身體不一樣，出手點至少差這麼多，才看得出真的重量過。
const RELEASE_SHIFT_MIN_M: float = 0.03
# 前 12 位加無盡前 6 位，王牌寫空字串（是哪一位王牌看當輪抽到的）。
const EXPECTED_NAMES: Array[String] = [
	"終結者",
	"慢郎中",
	"",
	"飄飄",
	"陀螺",
	"",
	"雙胞胎",
	"急煞",
	"",
	"影子",
	"飄飄",
	"",
	"陀螺",
	"雙胞胎",
	"",
	"急煞",
	"影子",
	"",
]
# 第幾位投手要露出哪一顆頭，照名單寫死來對。空字串是人類：王牌、終結者，還有還沒建模的影子（第 10 位）。
# 前後各排一次人類和外星人，換過去、換回來、外星人直接換外星人都走得到。
const SHOWN_HEADS: Array[Array] = [
	[0, ""],
	[1, "Head"],
	[2, ""],
	[3, "HeadJelly"],
	[4, "HeadShell"],
	[5, ""],
	[6, "HeadTwin"],
	[7, "HeadBeetle"],
	[8, ""],
	[9, ""],
	[10, "HeadJelly"],
	[11, ""],
	[0, ""],
	[1, "Head"],
	[1, "Head"],
	[7, "HeadBeetle"],
]
const TERMINATOR_ORDER: int = 0
const SHADOW_ORDER: int = 9
# 亮卡上招牌球那一行。
const SIGNATURE_TEXTS: Dictionary[int, String] = {
	0: "招牌球：普通球",
	1: "招牌球：變速球",
	3: "招牌球：蝴蝶球",
	4: "招牌球：螺旋球",
	6: "招牌球：分身球",
	7: "招牌球：急停球",
	9: "招牌球：隱身球",
	10: "招牌球：蝴蝶球",
}
# 換人前讓上一位先站一下。剛播待機就換人的話，量出手點時混到待機的錯會測不到。
const IDLE_BEFORE_SWAP_FRAMES: int = 20

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	_test_ending_text()
	_test_pitcher_names()
	_test_tables()
	_test_card_faces()
	await _test_pitcher_swap()
	print("投手擂台測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_failure_count += 1
	print("沒過：" + description)


func _test_ending_text() -> void:
	var flow := GameFlow.new()
	flow.pitcher_order = 3
	flow.round_step = GameFlow.RoundStep.ROUND_OVER
	_check(Arena.get_reached_text(flow) == "打到第 4 位投手", "結算頁寫打到第幾位")
	_check(Arena.get_ending_text(flow) == "沒過關", "球投完沒達標的標題")
	flow.pitcher_order = 12
	_check(Arena.get_ending_text(flow) == "無盡結束", "通關過才倒下的標題")
	flow.pitcher_order = 11
	flow.round_step = GameFlow.RoundStep.CLEARED
	_check(Arena.get_ending_text(flow) == "通關！", "打贏最後一位的標題")


func _test_pitcher_names() -> void:
	var flow := GameFlow.new()
	for pitcher_order in EXPECTED_NAMES.size():
		flow.pitcher_order = pitcher_order
		var pitcher_name := Arena.get_pitcher_name(flow)
		var expected_name := EXPECTED_NAMES[pitcher_order]
		var is_right := pitcher_name == expected_name
		if expected_name.is_empty():
			is_right = BOSS_NAMES.has(pitcher_name)
		_check(is_right, "第 %d 位是「%s」（空的是王牌）" % [pitcher_order + 1, expected_name])


func _test_tables() -> void:
	_check(BossRules.PITCHER_NAMES.size() == Arena.PITCHER_TINTS.size(), "每位投手都有名字和顏色")
	_check(BossRules.PITCHER_NAMES.size() == BossRules.Pitcher.size(), "名單上每一位都有名字")
	var alien_count := BatterSwitch.ALIEN_HEAD_NAMES.size()
	_check(Arena.PITCHER_FACES.size() == alien_count, "每位外星人都有大頭像")
	_check(BatterSwitch.ALIEN_BODY_TEXTURES.size() == alien_count, "每位外星人都有球衣")
	for kind: CardDeck.Kind in CardDeck.Kind.values():
		_check(CardFace.KIND_COLORS.has(kind) and Shop.KIND_NAMES.has(kind), "第 %d 種卡有顏色和名字" % kind)
	for card: CardDeck.Card in CardDeck.Card.values():
		var card_name := CardText.NAMES[card]
		_check(card_name.length() <= CARD_NAME_LENGTH_MAX, "「%s」要在三個字以內" % card_name)


# 圖示照 Card 的順序排在圖集裡，加新卡就要補一格。海報字型是子集，新的名字用到沒收的字會變細體。
func _test_card_faces() -> void:
	var icon_count := CardFace.PATTERN_ROW * CardFace.ICON_COLUMNS
	_check(icon_count == CardDeck.Card.size(), "圖集剛好一張卡一格")
	var sheet_px := Vector2(CardFace.ICON_COLUMNS, CardFace.PATTERN_ROW + 1) * CardFace.CELL_PX
	_check(CardFace.ICONS.get_size() == sheet_px, "圖集的大小跟格數對得上")
	for card: CardDeck.Card in CardDeck.Card.values():
		_check(CardText.BADGES.has(card) != CardDeck.SCORE_BONUSES.has(card), "大字只有一種寫法")
		_check_poster_text(CardFace.get_badge_text(card))
		var line_count := CardText.EFFECTS[card].split("\n").size()
		_check(line_count <= EFFECT_LINE_MAX, "「%s」的效果最多三行" % CardText.NAMES[card])
		_check_poster_text(CardText.NAMES[card])
	var poster_texts: Array[String] = [CardFace.SEALED_TEXT, Arena.ENDLESS_OVER_TEXT, "繼續打"]
	poster_texts.append_array(BossRules.PITCHER_NAMES + BOSS_NAMES)
	poster_texts.append_array(BossRules.EFFECTS.values() + BattingHud.PITCH_TYPE_TEXTS.values())
	for poster_text in poster_texts:
		_check_poster_text(poster_text)


func _check_poster_text(poster_text: String) -> void:
	for letter in poster_text:
		var is_drawn := BigWord.FONT.has_char(letter.unicode_at(0))
		_check(is_drawn, "海報字型沒有收「%s」（%s）" % [letter, poster_text])


# 每位露出自己的頭和身體，王牌、終結者和影子是人類，再來一輪也對。換完人，球要從正在投的那個人手上出去。
func _test_pitcher_swap() -> void:
	var scene := await _open_batting_scene()
	var arena := scene.get_node("%Arena") as Arena
	var pitcher := scene.get_node("%Pitcher") as Node3D
	var animation_player := FieldView.find_animation_player(pitcher)
	var idle := FieldView.IDLE_ANIMATION
	var throw: StringName = BATTING_SCRIPT.THROW_ANIMATION
	var blend_sec := animation_player.get_blend_time(throw, idle)
	var flow := GameFlow.new()
	var release_positions_m: Dictionary[bool, Vector3] = {}
	var glove := pitcher.get_node(BatterSwitch.ALIEN_NAME).find_child("Glove") as MeshInstance3D
	var glove_color := _get_worn_color(glove)
	var shared_face := (arena.get_node("%PitcherFace") as TextureRect).texture
	for row in SHOWN_HEADS:
		flow.pitcher_order = row[0]
		var head_name: String = row[1]
		var is_alien := not head_name.is_empty()
		arena.introduce(flow)
		var title := "第 %d 位" % (flow.pitcher_order + 1)
		_check_shown_body(pitcher, head_name, title)
		var face := arena.get_node("%PitcherFace") as TextureRect
		var head_index := BatterSwitch.ALIEN_HEAD_NAMES.find(head_name)
		var right_face := Arena.PITCHER_FACES[head_index] if is_alien else shared_face
		_check(face.texture == right_face, title + "的大頭像對")
		var is_plain := is_alien or flow.pitcher_order == TERMINATOR_ORDER
		_check((face.modulate == Color.WHITE) == is_plain, title + "的大頭像該染才染")
		if SIGNATURE_TEXTS.has(flow.pitcher_order):
			var signature_label := arena.get_node("%SignatureLabel") as Label
			var right_text := SIGNATURE_TEXTS[flow.pitcher_order]
			_check(signature_label.text == right_text, title + "寫「%s」" % right_text)
		_check(animation_player.current_animation == idle, title + "亮卡時在播待機")
		_check(animation_player.get_blend_time(throw, idle) == blend_sec, title + "收勢混回站姿的時間還在")
		_check(animation_player.animation_get_next(throw) == idle, title + "投完會接待機")
		var release_m := await _check_ball_leaves_hand(scene, title)
		var first_m: Vector3 = release_positions_m.get_or_add(is_alien, release_m)
		_check(first_m.is_equal_approx(release_m), title + "的出手點跟同一副身體的第一次一樣")
		_check(_get_worn_color(glove) == glove_color, title + "上場時外星人的手套還是棕色")
	_check_boss_intros(arena, pitcher)
	_check(glove_color.r < 0.8, "外星人的手套是棕色")
	var shown_model := BatterSwitch.get_shown_model(pitcher)
	var body := shown_model.get_node(BatterSwitch.PITCHER_BODY_NAME) as Node3D
	animation_player.play(throw, 0.0)
	animation_player.seek(BATTING_SCRIPT.PITCHER_RELEASE_SEC + BatterSwitch.FALL_AWAY_SEC, true)
	_check(body.global_position.x < 0.0, "球離手後身體往左讓開球路")
	var shift_m := release_positions_m[true].distance_to(release_positions_m[false])
	_check(shift_m > RELEASE_SHIFT_MIN_M, "換人後出手點有重量（差 %.3f 公尺）" % shift_m)
	for fielder in scene.get_node("%Fielders").get_children():
		_check(not fielder.has_node(BatterSwitch.ALIEN_NAME), "%s 沒有多掛一副外星人" % fielder.name)
	scene.free()


# 第二局起的王牌在介紹卡上寫招牌球，第一局的和冠軍不寫。每位王牌的規則都要在，牽制王穿自己的顏色。
func _check_boss_intros(arena: Arena, pitcher: Node3D) -> void:
	var human := pitcher.get_node(BatterSwitch.PITCHER_BODY_NAME) as Node3D
	for pitcher_order: int in BOSS_INTRO_ORDERS:
		for boss_roll in 5:
			var flow := GameFlow.new()
			flow.pitcher_order = pitcher_order
			flow.boss_roll = boss_roll
			arena.introduce(flow)
			var boss_name := Arena.get_pitcher_name(flow)
			var right_text := "第 %d 位投手（王牌）" % (pitcher_order + 1)
			if pitcher_order == 5:
				right_text = "第 6 位 招牌球：%s" % BOSS_SIGNATURES[boss_name]
			var order_label := arena.get_node("%OrderLabel") as Label
			_check(order_label.text == right_text, "%s的介紹卡寫「%s」" % [boss_name, right_text])
			var rule_label := arena.get_node("%SignatureLabel") as Label
			_check(rule_label.text == BossRules.EFFECTS[flow.get_boss()], boss_name + "寫規則")
			var worn_color := _get_worn_color(human.find_child("Head") as MeshInstance3D)
			var is_red := worn_color.is_equal_approx(Arena.BOSS_TINT)
			_check(is_red == (boss_name != "牽制王"), boss_name + "的球衣顏色對")


# 只露出一副身體、一顆頭，身體的貼圖是他自己的。終結者是原色，影子照名單染，王牌染紅。
func _check_shown_body(pitcher: Node3D, head_name: String, title: String) -> void:
	var alien := pitcher.get_node(BatterSwitch.ALIEN_NAME) as Node3D
	var human := pitcher.get_node(BatterSwitch.PITCHER_BODY_NAME) as Node3D
	var is_alien := not head_name.is_empty()
	_check(alien.visible == is_alien and human.visible != is_alien, title + "只露出一副對的身體")
	if not is_alien:
		# 原本的投手整個人都在叫 Head 的那一塊裡。
		var human_color := _get_worn_color(human.find_child("Head") as MeshInstance3D)
		var right_color := Arena.BOSS_TINT
		if title == "第 %d 位" % (SHADOW_ORDER + 1):
			right_color = Arena.PITCHER_TINTS.back()
		if title == "第 %d 位" % (TERMINATOR_ORDER + 1):
			right_color = Color.WHITE
		_check(human_color.is_equal_approx(right_color), title + "人類染對顏色")
		return
	var shown_heads: Array[String] = []
	for mesh_node in alien.find_children("Head*", "MeshInstance3D"):
		if (mesh_node as MeshInstance3D).visible:
			shown_heads.append(String(mesh_node.name))
	_check(shown_heads == ([head_name] as Array[String]), title + "只露出自己的頭：%s" % [shown_heads])
	var body := alien.find_child(BatterSwitch.ALIEN_BODY_NAME) as MeshInstance3D
	var material := body.get_surface_override_material(0) as ShaderMaterial
	var head_index := BatterSwitch.ALIEN_HEAD_NAMES.find(head_name)
	var worn_texture: Texture2D = material.get_shader_parameter(FieldView.TOON_TEXTURE_PARAM)
	_check(worn_texture == BatterSwitch.ALIEN_BODY_TEXTURES[head_index], title + "穿自己的球衣")


func _get_worn_color(mesh_instance: MeshInstance3D) -> Color:
	var material := mesh_instance.get_surface_override_material(0) as ShaderMaterial
	return material.get_shader_parameter(FieldView.TOON_COLOR_PARAM)


func _open_batting_scene() -> Node:
	var scene := (load("res://features/batting/batting.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await physics_frame
	return scene


# 照真的投球那樣播到出手那一格，量球和露出來那隻手上的標記差多遠。回傳球的位置。
func _check_ball_leaves_hand(scene: Node, title: String) -> Vector3:
	var pitcher := scene.get_node("%Pitcher") as Node3D
	var animation_player := FieldView.find_animation_player(pitcher)
	animation_player.play(BATTING_SCRIPT.THROW_ANIMATION, 0.0)
	animation_player.seek(BATTING_SCRIPT.PITCHER_RELEASE_SEC, true)
	animation_player.pause()
	await process_frame
	await process_frame
	(scene.get_node("%FieldView") as FieldView).show_ball_at(0.0, PitchPath.PitchType.FASTBALL, 0)
	var ball_position_m := (scene.get_node("%Ball") as Node3D).global_position
	var shown_model := BatterSwitch.get_shown_model(pitcher)
	var marker := shown_model.find_child(FieldView.RELEASE_POINT_NAME, true, false) as Node3D
	var gap_m := ball_position_m.distance_to(marker.global_position)
	_check(gap_m < HAND_GAP_MAX_M, "%s的球從手上出去（差 %.3f 公尺）" % [title, gap_m])
	animation_player.play(FieldView.IDLE_ANIMATION)
	for _frame in IDLE_BEFORE_SWAP_FRAMES:
		await physics_frame
	return ball_position_m
