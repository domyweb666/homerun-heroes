class_name Arena
extends Control
## 投手擂台的畫面：上方的過關進度、手上的卡、王牌的規則，投手上場時亮一張卡。買卡在 Shop。
## 目標幾分、過關沒、王牌是誰都由 GameFlow 決定，這裡只拿去顯示。
## 蓋在點擊區上面，亮卡時手指點不到揮棒。

# 投手亮完卡，可以投球了。
signal pitcher_ready
# 換了一位投手站上投手丘，出手點要重新量。
signal pitcher_set

const PITCHER_NAMES: Array[String] = ["慢郎中", "飄飄", "陀螺", "雙胞胎", "急煞", "影子"]
# 平面投手六位共用一張圖，靠顏色分人。乘在原本的顏色上，第一位是原色。立體的外星人不染。
const PITCHER_TINTS: Array[Color] = [
	Color("ffffff"),
	Color("8fd8ff"),
	Color("ffc46b"),
	Color("ff9ad5"),
	Color("9dff8a"),
	Color("a08cff"),
]
# 亮卡的大頭像，照名單的順序。影子還沒換成外星人，用原本共用的那張染紫。
const PITCHER_FACES: Array[Texture2D] = [
	preload("res://features/batting/snail_face.png"),
	preload("res://features/batting/jelly_face.png"),
	preload("res://features/batting/shell_face.png"),
	preload("res://features/batting/twin_face.png"),
	preload("res://features/batting/beetle_face.png"),
]
# 王牌全身染紅，一眼看得出不一樣。
const BOSS_TINT: Color = Color("ff7a6b")
const KIND_COLORS: Dictionary[CardDeck.Kind, Color] = {
	CardDeck.Kind.POINTS: Color("3d8bff"),
	CardDeck.Kind.ADD: Color("ff9412"),
	CardDeck.Kind.GROW: Color("33c93a"),
	CardDeck.Kind.TIMES: Color("ff4fa3"),
}
const PITCHER_FORMAT: String = "第 %d 位 %s"
const ORDER_FORMAT: String = "第 %d 位投手"
const BOSS_ORDER_FORMAT: String = "第 %d 位投手（王牌）"
const BOSS_RULE_FORMAT: String = "王牌規則：%s"
const SIGNATURE_FORMAT: String = "招牌球：%s"
const GOAL_FORMAT: String = "%d 球內拿 %d 分"
const GOAL_PROGRESS_FORMAT: String = "%d / %d 分"
const PITCHES_LEFT_FORMAT: String = "剩 %d 球"
const REACHED_FORMAT: String = "打到第 %d 位投手"
const CLEARED_TEXT: String = "通關！"
const NOT_ENOUGH_TEXT: String = "沒過關"
const ENDLESS_OVER_TEXT: String = "無盡結束"
# 亮卡的橫條：一般投手是藍底金邊，王牌是黑紅底紅邊，名字也換大換紅。
const BAND_COLOR: Color = Color("1f5ce6")
const BAND_RIM_COLOR: Color = Color("ffd91a")
const BOSS_BAND_COLOR: Color = Color("3d0618")
const BOSS_BAND_RIM_COLOR: Color = Color("e31b33")
const NAME_COLOR: Color = Color("ffd91a")
const BOSS_NAME_COLOR: Color = Color("ff3b30")
const FACE_TINT_WASH: float = 0.45
const NAME_SIZE_PX: int = 160
const BOSS_NAME_SIZE_PX: int = 176
const TARGET_SIZE_PX: int = 62
const BOARD_STYLE: StringName = &"NavyPanel"
const BOSS_BOARD_STYLE: StringName = &"RedPanel"
const INTRO_SEC: float = 1.3
# 剛跳出來的這段時間點了沒反應：揮棒的手指常常還在連點，不會把亮卡點掉。
const TAP_GUARD_SEC: float = 0.4
const POP_START_SCALE: float = 0.7
# 王牌從很大砸下來。
const BOSS_POP_START_SCALE: float = 1.8
const POP_SEC: float = 0.2

var _is_guarding: bool = false
var _tween: Tween = null
var _pitcher: Node3D = null

@onready var _progress_board: Control = %ProgressBoard
@onready var _board_back: Panel = %BoardBack
@onready var _pitcher_label: Label = %PitcherLabel
@onready var _left_label: Label = %LeftLabel
@onready var _goal_bar: ProgressBar = %GoalBar
@onready var _goal_label: Label = %GoalLabel
@onready var _card_row: Control = %CardRow
@onready var _rule_label: Label = %RuleLabel
@onready var _intro: Button = %Intro
@onready var _intro_card: Control = %IntroCard
@onready var _order_label: Label = %OrderLabel
@onready var _name_word: BigWord = %NameWord
@onready var _signature_label: Label = %SignatureLabel
@onready var _target_label: Label = %TargetLabel
@onready var _boss_shade: ColorRect = %BossShade
@onready var _boss_stamp: Control = %BossStamp
@onready var _band_face: Polygon2D = %BandFace
@onready var _band_rim: Polygon2D = %BandRim
@onready var _band_floor_rim: Polygon2D = %BandFloorRim
@onready var _pitcher_face: TextureRect = %PitcherFace
@onready var _boss_face: TextureRect = %BossFace
@onready var _shared_face: Texture2D = _pitcher_face.texture


func _ready() -> void:
	if not is_scene_complete():
		return
	var board_drop_px := BattingHud.calc_top_board_drop_px(
		AdsPlayer.calc_safe_top_px(get_viewport_rect().size.x)
	)
	for board: Control in [_progress_board, _intro_card]:
		board.offset_top += board_drop_px
		board.offset_bottom += board_drop_px
	_intro.button_down.connect(_on_intro_pressed)


func is_scene_complete() -> bool:
	var required_nodes: Array[Node] = [_progress_board, _pitcher_label, _left_label, _goal_bar]
	required_nodes.append_array(
		[_goal_label, _card_row, _rule_label, _intro, _intro_card, _order_label]
	)
	required_nodes.append_array([_name_word, _signature_label, _target_label, _board_back])
	required_nodes.append_array([_boss_shade, _boss_stamp, _band_face, _band_rim])
	required_nodes.append_array([_band_floor_rim, _pitcher_face, _boss_face])
	if required_nodes.any(func(node: Node) -> bool: return node == null):
		push_error("投手擂台：場景裡少了節點（null 的那個）：%s" % [required_nodes])
		return false
	return true


# 結算頁的標題：打贏第 12 位是通關，球投完分數不夠是沒過關。通關過才倒在無盡的，不說他沒過關。
static func get_ending_text(game_flow: GameFlow) -> String:
	if game_flow.round_step == GameFlow.RoundStep.CLEARED:
		return CLEARED_TEXT
	return (
		ENDLESS_OVER_TEXT if PitcherTargets.is_endless(game_flow.pitcher_order) else NOT_ENOUGH_TEXT
	)


static func get_reached_text(game_flow: GameFlow) -> String:
	return REACHED_FORMAT % (game_flow.pitcher_order + 1)


static func get_pitcher_name(game_flow: GameFlow) -> String:
	var boss := game_flow.get_boss()
	if boss != BossRules.Boss.NONE:
		return BossRules.NAMES[boss]
	return PITCHER_NAMES[PitchPath.calc_roster_index(game_flow.pitcher_order)]


# 名單第幾位外星人上場。王牌和還沒建模的影子是人類。
static func get_alien_index(game_flow: GameFlow) -> int:
	if game_flow.get_boss() != BossRules.Boss.NONE:
		return BatterSwitch.HUMAN_INDEX
	var roster_index := PitchPath.calc_roster_index(game_flow.pitcher_order)
	return roster_index if roster_index < PITCHER_FACES.size() else BatterSwitch.HUMAN_INDEX


func take_over_pitcher(pitcher: Node3D) -> void:
	_pitcher = pitcher


# 從商店出來叫一次。開局那次是第一位上場，不用換人。
func call_next_pitcher(game_flow: GameFlow) -> void:
	if game_flow.round_step == GameFlow.RoundStep.PITCHER_BEATEN:
		game_flow.start_next_pitcher()
	introduce(game_flow)


# 亮一下是誰、會什麼、要幾分，時間到或點一下就開打。王牌的重點是規則，招牌球讓位。
func introduce(game_flow: GameFlow) -> void:
	show_progress(game_flow)
	var pitcher_number := game_flow.pitcher_order + 1
	var boss := game_flow.get_boss()
	var signature_type := PitchPath.get_signature_type(game_flow.pitcher_order)
	_order_label.text = ORDER_FORMAT % pitcher_number
	_signature_label.text = SIGNATURE_FORMAT % BattingHud.PITCH_TYPE_TEXTS[signature_type]
	var tint := PITCHER_TINTS[PitchPath.calc_roster_index(game_flow.pitcher_order)]
	var alien_index := get_alien_index(game_flow)
	if boss != BossRules.Boss.NONE:
		_order_label.text = BOSS_ORDER_FORMAT % pitcher_number
		_signature_label.text = BossRules.EFFECTS[boss]
		tint = BOSS_TINT
	_dress_intro(boss != BossRules.Boss.NONE, get_pitcher_name(game_flow), tint)
	var goal_text := GOAL_FORMAT % [game_flow.get_pitches_left(), game_flow.get_target_score()]
	BattingHud.fit_text(_target_label, goal_text, TARGET_SIZE_PX)
	_dress_face(alien_index, tint)
	_change_pitcher(alien_index)
	_tint_pitcher(tint)
	_intro.visible = true
	_pop(_intro_card, POP_START_SCALE if boss == BossRules.Boss.NONE else BOSS_POP_START_SCALE)
	_tween.chain().tween_interval(INTRO_SEC - POP_SEC)
	_tween.chain().tween_callback(_finish_intro)


# 外星人的大頭像是自己的顏色。共用那張很大，照球場上的染法臉會發青，沖淡一點。
func _dress_face(alien_index: int, tint: Color) -> void:
	var is_alien := alien_index != BatterSwitch.HUMAN_INDEX
	_pitcher_face.texture = PITCHER_FACES[alien_index] if is_alien else _shared_face
	_pitcher_face.modulate = Color.WHITE if is_alien else tint.lerp(Color.WHITE, FACE_TINT_WASH)


func _dress_intro(is_boss: bool, pitcher_name: String, tint: Color) -> void:
	_boss_shade.visible = is_boss
	_boss_stamp.visible = is_boss
	_boss_face.visible = is_boss
	_pitcher_face.visible = not is_boss
	_boss_face.modulate = tint
	_band_face.color = BOSS_BAND_COLOR if is_boss else BAND_COLOR
	_band_rim.color = BOSS_BAND_RIM_COLOR if is_boss else BAND_RIM_COLOR
	_band_floor_rim.color = _band_rim.color
	var size_px := BOSS_NAME_SIZE_PX if is_boss else NAME_SIZE_PX
	_name_word.show_word(pitcher_name, size_px, BOSS_NAME_COLOR if is_boss else NAME_COLOR, 0)


# 每打一球叫一次。
func show_progress(game_flow: GameFlow) -> void:
	var target_score := game_flow.get_target_score()
	_pitcher_label.text = (
		PITCHER_FORMAT % [game_flow.pitcher_order + 1, get_pitcher_name(game_flow)]
	)
	_left_label.text = PITCHES_LEFT_FORMAT % game_flow.get_pitches_left()
	_goal_bar.max_value = target_score
	_goal_bar.value = game_flow.pitcher_score
	_goal_label.text = GOAL_PROGRESS_FORMAT % [game_flow.pitcher_score, target_score]
	var rule := game_flow.get_rule()
	_rule_label.visible = rule != BossRules.Boss.NONE
	_board_back.theme_type_variation = BOSS_BOARD_STYLE if _rule_label.visible else BOARD_STYLE
	if _rule_label.visible:
		_rule_label.text = BOSS_RULE_FORMAT % BossRules.EFFECTS[rule]
	_show_held_cards(game_flow.card_deck.held_cards, game_flow.get_sealed_slot())


func _show_held_cards(held_cards: Array[CardDeck.Card], sealed_slot: int) -> void:
	for slot_index in _card_row.get_child_count():
		var card_face := _card_row.get_child(slot_index) as CardFace
		card_face.visible = slot_index < held_cards.size()
		if card_face.visible:
			card_face.show_card(held_cards[slot_index])
			card_face.show_sealed(slot_index == sealed_slot)


func _on_intro_pressed() -> void:
	if not _is_guarding:
		_finish_intro()


func _finish_intro() -> void:
	if not _intro.visible:
		return
	_tween.kill()
	_intro.visible = false
	pitcher_ready.emit()


# 量出手點會把投手停在站姿，量完接著播待機，亮卡時人才不會僵著。
func _change_pitcher(alien_index: int) -> void:
	if _pitcher == null:
		push_error("投手擂台：沒有拿到投手，不換人")
		return
	var animation_player := FieldView.find_animation_player(_pitcher)
	# 先停掉上一位的待機，不然會混進出手那一格，量到的出手點不在手上。
	animation_player.stop()
	BatterSwitch.show_pitcher(_pitcher, alien_index)
	pitcher_set.emit()
	animation_player.play(FieldView.IDLE_ANIMATION)


# 平面投手是一張圖，立體投手是卡通著色器，兩種換顏色的地方不一樣。
# 外星人是自己的顏色，不染：手套沒有貼圖，染了棕色會被蓋掉變成白的。
func _tint_pitcher(tint: Color) -> void:
	if _pitcher == null:
		push_error("投手擂台：沒有拿到投手，不換顏色")
		return
	for sprite_node in _pitcher.find_children("*", "SpriteBase3D", true, false):
		(sprite_node as SpriteBase3D).modulate = tint
	var alien := _pitcher.get_node_or_null(BatterSwitch.ALIEN_NAME)
	for mesh_node in _pitcher.find_children("*", "MeshInstance3D", true, false):
		if alien != null and alien.is_ancestor_of(mesh_node):
			continue
		var mesh_instance := mesh_node as MeshInstance3D
		for surface_index in mesh_instance.get_surface_override_material_count():
			var material := mesh_instance.get_surface_override_material(surface_index)
			if material is ShaderMaterial:
				(material as ShaderMaterial).set_shader_parameter(FieldView.TOON_COLOR_PARAM, tint)


func _pop(control: Control, start_scale: float) -> void:
	if _tween != null:
		_tween.kill()
	_is_guarding = true
	_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_parallel()
	_tween.tween_callback(func() -> void: _is_guarding = false).set_delay(TAP_GUARD_SEC)
	var pop_tween := _tween.tween_property(control, "scale", Vector2.ONE, POP_SEC)
	pop_tween.from(Vector2.ONE * start_scale)
	pop_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
