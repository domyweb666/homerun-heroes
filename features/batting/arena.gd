class_name Arena
extends Control
## 投手擂台的畫面：上方的過關進度、投手上場亮一張卡、過關後三張卡選一張。
## 目標幾分、過關沒、卡片怎麼加分都由 GameFlow 決定，這裡只抽要亮哪三張、把玩家選的交回去。
## 蓋在點擊區上面，亮卡和選卡時手指點不到揮棒。

# 投手亮完卡，可以投球了。
signal pitcher_ready
signal card_taken
signal hunter_taken

const PITCHER_NAMES: Array[String] = ["慢郎中", "飄飄", "陀螺", "雙胞胎", "急煞", "影子"]
# 六位先用同一個模型，靠顏色分人。乘在原本的顏色上，第一位是原色。
const PITCHER_TINTS: Array[Color] = [
	Color("ffffff"),
	Color("8fd8ff"),
	Color("ffc46b"),
	Color("ff9ad5"),
	Color("9dff8a"),
	Color("a08cff"),
]
const CARD_NAMES: Dictionary[GameFlow.Card, String] = {
	GameFlow.Card.CHAIN: "串連",
	GameFlow.Card.CLEAR_BASES: "清壘",
	GameFlow.Card.SMALL_BALL: "小球",
	GameFlow.Card.LAST_STAND: "絕境",
	GameFlow.Card.NEMESIS: "剋星",
	GameFlow.Card.HUNTER: "獵人",
}
const CARD_EFFECTS: Dictionary[GameFlow.Card, String] = {
	GameFlow.Card.CHAIN: "安打不會\n打斷連轟",
	GameFlow.Card.CLEAR_BASES: "全壘打時\n壘上每個人\n多 1 分",
	GameFlow.Card.SMALL_BALL: "一壘、二壘\n安打各\n多 1 分",
	GameFlow.Card.LAST_STAND: "只剩一個\n好球時\n得分兩倍",
	GameFlow.Card.NEMESIS: "特殊球\n打成安打\n多 1 分",
	GameFlow.Card.HUNTER: "天上的東西\n變多\n分數兩倍",
}
const CARD_NAME_SEPARATOR: String = "　"
const PITCHER_FORMAT: String = "第 %d 位　%s"
const ORDER_FORMAT: String = "第 %d 位投手"
const SIGNATURE_FORMAT: String = "招牌球：%s"
const GOAL_FORMAT: String = "%d 球內拿 %d 分"
const GOAL_PROGRESS_FORMAT: String = "%d / %d 分"
const PITCHES_LEFT_FORMAT: String = "剩 %d 球"
const REACHED_FORMAT: String = "打到第 %d 位投手"
const STRUCK_OUT_TEXT: String = "三振出局"
const NOT_ENOUGH_TEXT: String = "沒過關"
const INTRO_SEC: float = 1.3
# 剛跳出來的這段時間點了沒反應：揮棒的手指常常還在連點，不會亂選到卡或把亮卡點掉。
const TAP_GUARD_SEC: float = 0.4
const POP_START_SCALE: float = 0.7
const POP_SEC: float = 0.2

var _game_flow: GameFlow = null
var _offered_cards: Array[GameFlow.Card] = []
var _is_guarding: bool = false
var _tween: Tween = null
var _pitcher: Node3D = null

@onready var _progress_board: Control = %ProgressBoard
@onready var _pitcher_label: Label = %PitcherLabel
@onready var _left_label: Label = %LeftLabel
@onready var _goal_bar: ProgressBar = %GoalBar
@onready var _goal_label: Label = %GoalLabel
@onready var _held_label: Label = %HeldLabel
@onready var _intro: Button = %Intro
@onready var _intro_card: Control = %IntroCard
@onready var _order_label: Label = %OrderLabel
@onready var _name_label: Label = %NameLabel
@onready var _signature_label: Label = %SignatureLabel
@onready var _target_label: Label = %TargetLabel
@onready var _picker: Control = %Picker
@onready var _cards: Control = %Cards


func _ready() -> void:
	if not is_scene_complete():
		return
	var board_drop_px := BattingHud.calc_top_board_drop_px(
		AdsPlayer.calc_safe_top_px(get_viewport_rect().size.x)
	)
	_progress_board.offset_top += board_drop_px
	_progress_board.offset_bottom += board_drop_px
	_intro.button_down.connect(_on_intro_pressed)
	for card_index in _cards.get_child_count():
		(_cards.get_child(card_index) as Button).pressed.connect(_on_card_pressed.bind(card_index))


func is_scene_complete() -> bool:
	var required_nodes: Array[Node] = [_progress_board, _pitcher_label, _left_label, _goal_bar]
	required_nodes.append_array([_goal_label, _held_label, _intro, _intro_card, _order_label])
	required_nodes.append_array([_name_label, _signature_label, _target_label, _picker, _cards])
	if required_nodes.any(func(node: Node) -> bool: return node == null):
		push_error("投手擂台：場景裡少了節點（null 的那個）：%s" % [required_nodes])
		return false
	return true


# 結算頁的標題：漏三球是三振，球投完分數不夠是沒過關。
static func get_ending_text(game_flow: GameFlow) -> String:
	return STRUCK_OUT_TEXT if game_flow.is_struck_out() else NOT_ENOUGH_TEXT


static func get_reached_text(game_flow: GameFlow) -> String:
	return REACHED_FORMAT % (game_flow.pitcher_order + 1)


func take_over_pitcher(pitcher: Node3D) -> void:
	_pitcher = pitcher


# 亮一下是誰、會什麼、要幾分，時間到或點一下就開打。
func introduce(game_flow: GameFlow) -> void:
	_game_flow = game_flow
	show_progress(game_flow)
	var roster_index := PitchPath.calc_roster_index(game_flow.pitcher_order)
	var signature_type := PitchPath.get_signature_type(game_flow.pitcher_order)
	_order_label.text = ORDER_FORMAT % (game_flow.pitcher_order + 1)
	_name_label.text = PITCHER_NAMES[roster_index]
	_signature_label.text = SIGNATURE_FORMAT % BattingHud.PITCH_TYPE_TEXTS[signature_type]
	_target_label.text = (
		GOAL_FORMAT % [GameFlow.PITCHES_PER_PITCHER, game_flow.get_target_score()]
	)
	_tint_pitcher(PITCHER_TINTS[roster_index])
	_picker.visible = false
	_intro.visible = true
	_pop(_intro_card)
	_tween.chain().tween_interval(INTRO_SEC - POP_SEC)
	_tween.chain().tween_callback(_finish_intro)


func show_progress(game_flow: GameFlow) -> void:
	var target_score := game_flow.get_target_score()
	var pitcher_name := PITCHER_NAMES[PitchPath.calc_roster_index(game_flow.pitcher_order)]
	_pitcher_label.text = PITCHER_FORMAT % [game_flow.pitcher_order + 1, pitcher_name]
	_left_label.text = PITCHES_LEFT_FORMAT % game_flow.get_pitches_left()
	_goal_bar.max_value = target_score
	_goal_bar.value = game_flow.pitcher_score
	_goal_label.text = GOAL_PROGRESS_FORMAT % [game_flow.pitcher_score, target_score]
	var held_names: Array[String] = []
	for card in game_flow.held_cards:
		held_names.append(CARD_NAMES[card])
	_held_label.text = CARD_NAME_SEPARATOR.join(held_names)


# 六張都拿過就沒得選，直接換下一位。
func open_cards(game_flow: GameFlow) -> void:
	_game_flow = game_flow
	_offered_cards = game_flow.get_unheld_cards()
	if _offered_cards.is_empty():
		_call_next_pitcher()
		return
	_offered_cards.shuffle()
	for card_index in _cards.get_child_count():
		var card_button := _cards.get_child(card_index) as Button
		card_button.visible = card_index < _offered_cards.size()
		if not card_button.visible:
			continue
		var card := _offered_cards[card_index]
		(card_button.get_node("Name") as Label).text = CARD_NAMES[card]
		(card_button.get_node("Effect") as Label).text = CARD_EFFECTS[card]
	_picker.visible = true
	_pop(_cards)


func _on_card_pressed(card_index: int) -> void:
	if _is_guarding or not _picker.visible:
		return
	_picker.visible = false
	var card := _offered_cards[card_index]
	_game_flow.take_card(card)
	card_taken.emit()
	if card == GameFlow.Card.HUNTER:
		hunter_taken.emit()
	_call_next_pitcher()


func _call_next_pitcher() -> void:
	_game_flow.start_next_pitcher()
	introduce(_game_flow)


func _on_intro_pressed() -> void:
	if not _is_guarding:
		_finish_intro()


func _finish_intro() -> void:
	if not _intro.visible:
		return
	_tween.kill()
	_intro.visible = false
	pitcher_ready.emit()


# 平面投手是一張圖，立體投手是卡通著色器，兩種換顏色的地方不一樣。
func _tint_pitcher(tint: Color) -> void:
	if _pitcher == null:
		push_error("投手擂台：沒有拿到投手，不換顏色")
		return
	for sprite_node in _pitcher.find_children("*", "SpriteBase3D", true, false):
		(sprite_node as SpriteBase3D).modulate = tint
	for mesh_node in _pitcher.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mesh_node as MeshInstance3D
		for surface_index in mesh_instance.get_surface_override_material_count():
			var material := mesh_instance.get_surface_override_material(surface_index)
			if material is ShaderMaterial:
				(material as ShaderMaterial).set_shader_parameter(FieldView.TOON_COLOR_PARAM, tint)


func _pop(control: Control) -> void:
	if _tween != null:
		_tween.kill()
	_is_guarding = true
	_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_parallel()
	_tween.tween_callback(func() -> void: _is_guarding = false).set_delay(TAP_GUARD_SEC)
	var pop_tween := _tween.tween_property(control, "scale", Vector2.ONE, POP_SEC)
	pop_tween.from(Vector2.ONE * POP_START_SCALE)
	pop_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
