class_name Arena
extends Control
## 投手擂台的畫面：上方的過關進度、手上的卡，投手上場時亮一張卡。買卡在 Shop，招牌球和王牌規則那塊牌子在 PitcherTag。
## 目標幾分、過關沒、王牌是誰都由 GameFlow 決定，這裡只拿去顯示。
## 蓋在點擊區上面，亮卡時手指點不到揮棒。

# 投手亮完卡，可以投球了。
signal pitcher_ready
# 換了一位投手站上投手丘，出手點要重新量。
signal pitcher_set
signal pitcher_entered(entrance: StringName, pitcher: Node3D)

# 照 BossRules.Pitcher 的順序。人類投手共用一副身體，靠顏色分人。乘在原本的顏色上，第一位是原色。外星人不染。
const PITCHER_TINTS: Array[Color] = [
	Color("ffffff"),
	Color("e3f06b"),
	Color("8fd8ff"),
	Color("ffc46b"),
	Color("ff9ad5"),
	Color("9dff8a"),
	Color("a08cff"),
]
# 外星人亮卡的大頭像，從慢郎中排起。終結者和影子是人類，用原本共用的那張，影子染紫。
const PITCHER_FACES: Array[Texture2D] = [
	preload("res://features/batting/snail_face.png"),
	preload("res://features/batting/jelly_face.png"),
	preload("res://features/batting/shell_face.png"),
	preload("res://features/batting/twin_face.png"),
	preload("res://features/batting/beetle_face.png"),
]
# 王牌全身染紅，一眼看得出不一樣。牽制王自己一個顏色（多米 2026-12-24 同意）。
const BOSS_TINT: Color = Color("ff7a6b")
const PICKOFF_TINT: Color = Color("ffcc1f")
const GLOVE_NAME: String = "Glove"
const PITCHER_FORMAT: String = "第 %d 位 %s"
const ORDER_FORMAT: String = "第 %d 位投手"
const BOSS_ORDER_FORMAT: String = "第 %d 位投手（王牌）"
const SIGNATURE_FORMAT: String = "招牌球：%s"
# 終結者沒有招牌球，寫他投的是哪一類球。
const NO_SIGNATURE_TEXT: String = "普通球"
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
const SIGNATURE_SIZE_PX: int = 52
const BOARD_STYLE: StringName = &"NavyPanel"
const BOSS_BOARD_STYLE: StringName = &"RedPanel"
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
@onready var _pitcher_tag: PitcherTag = %PitcherTag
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
	_progress_board.position.y += board_drop_px
	_intro.button_down.connect(_on_intro_pressed)


func is_scene_complete() -> bool:
	var required_nodes: Array[Node] = [_progress_board, _pitcher_label, _left_label, _goal_bar]
	required_nodes.append_array([_goal_label, _card_row, _pitcher_tag, _intro, _intro_card])
	required_nodes.append_array([_order_label, _name_word, _signature_label, _target_label])
	required_nodes.append_array([_board_back, _boss_shade, _boss_stamp, _band_face, _band_rim])
	required_nodes.append_array([_band_floor_rim, _pitcher_face, _boss_face])
	if required_nodes.any(func(node: Node) -> bool: return node == null):
		push_error("投手擂台：場景裡少了節點（null 的那個）：%s" % [required_nodes])
		return false
	return _pitcher_tag.is_scene_complete()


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
	return BossRules.PITCHER_NAMES[BossRules.calc_roster_pitcher(game_flow.pitcher_order)]


# 第幾位外星人上場，從慢郎中數起。王牌、終結者和還沒建模的影子是人類。
static func get_alien_index(game_flow: GameFlow) -> int:
	var roster_pitcher := BossRules.calc_roster_pitcher(game_flow.pitcher_order)
	var is_boss := game_flow.get_boss() != BossRules.Boss.NONE
	if is_boss or roster_pitcher == BossRules.Pitcher.TERMINATOR:
		return BatterSwitch.HUMAN_INDEX
	var alien_index := roster_pitcher - BossRules.Pitcher.SLOWPOKE
	return alien_index if alien_index < PITCHER_FACES.size() else BatterSwitch.HUMAN_INDEX


func take_over_pitcher(pitcher: Node3D) -> void:
	_pitcher = pitcher


# 從商店出來叫一次。開局那次是第一位上場，不用換人。
func call_next_pitcher(game_flow: GameFlow) -> void:
	if game_flow.round_step == GameFlow.RoundStep.PITCHER_BEATEN:
		game_flow.start_next_pitcher()
	introduce(game_flow)
	if _pitcher != null:
		var entrance := BatterSwitch.play_entrance(_pitcher, game_flow)
		pitcher_entered.emit(entrance, _pitcher)


# 亮一下是誰、會什麼、要幾分，時間到或點一下就開打。王牌的重點是規則，招牌球讓到上面那一行。
func introduce(game_flow: GameFlow) -> void:
	show_progress(game_flow)
	var pitcher_number := game_flow.pitcher_order + 1
	var boss := game_flow.get_boss()
	var roster_pitcher := BossRules.calc_roster_pitcher(game_flow.pitcher_order)
	var signature_type := BossRules.get_signature_type(boss, game_flow.pitcher_order)
	var signature_name := BattingHud.PITCH_TYPE_TEXTS[signature_type]
	if roster_pitcher == BossRules.Pitcher.TERMINATOR:
		signature_name = NO_SIGNATURE_TEXT
	var signature_text := SIGNATURE_FORMAT % signature_name
	_order_label.text = ORDER_FORMAT % pitcher_number
	var tint := PITCHER_TINTS[roster_pitcher]
	var alien_index := get_alien_index(game_flow)
	if boss != BossRules.Boss.NONE:
		_order_label.text = BOSS_ORDER_FORMAT % pitcher_number
		if BossRules.has_boss_signature(boss, game_flow.pitcher_order):
			_order_label.text = PITCHER_FORMAT % [pitcher_number, signature_text]
		signature_text = BossRules.EFFECTS[boss]
		tint = PICKOFF_TINT if boss == BossRules.Boss.PICKOFF else BOSS_TINT
	BattingHud.fit_text(_signature_label, signature_text, SIGNATURE_SIZE_PX)
	_dress_intro(boss != BossRules.Boss.NONE, get_pitcher_name(game_flow), tint)
	var goal_text := GOAL_FORMAT % [game_flow.get_pitches_left(), game_flow.get_target_score()]
	BattingHud.fit_text(_target_label, goal_text, TARGET_SIZE_PX)
	_dress_face(alien_index, tint)
	_pitcher_tag.show_pitcher(_pitcher_face.texture, _pitcher_face.modulate, signature_name)
	_change_pitcher(alien_index)
	_tint_pitcher(tint)
	_intro.visible = true
	var entry := EntranceShow.get_entry(BatterSwitch.get_entrance(game_flow))
	_schedule_intro(boss != BossRules.Boss.NONE, entry["card_sec"], entry["total_sec"])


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
func show_ball_result(game_flow: GameFlow) -> void:
	show_progress(game_flow)
	for card in game_flow.last_fired_cards:
		(_card_row.get_child(game_flow.card_deck.held_cards.find(card)) as CardFace).flash()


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
	var has_rule := rule != BossRules.Boss.NONE
	_board_back.theme_type_variation = BOSS_BOARD_STYLE if has_rule else BOARD_STYLE
	_pitcher_tag.show_rule(rule)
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


# 外星人和手套（三塊網格，都叫 Glove 開頭）是自己的顏色，不染。手上的球沒有貼圖，染了底色會被蓋掉，所以只染有貼圖的身體。
func _tint_pitcher(tint: Color) -> void:
	if _pitcher == null:
		push_error("投手擂台：沒有拿到投手，不換顏色")
		return
	var alien := _pitcher.get_node_or_null(BatterSwitch.ALIEN_NAME)
	for mesh_node: MeshInstance3D in _pitcher.find_children("*", "MeshInstance3D", true, false):
		var is_alien_part := alien != null and alien.is_ancestor_of(mesh_node)
		if is_alien_part or mesh_node.name.begins_with(GLOVE_NAME):
			continue
		for surface_index in mesh_node.get_surface_override_material_count():
			var material := mesh_node.get_surface_override_material(surface_index) as ShaderMaterial
			if material != null and material.get_shader_parameter(FieldView.TOON_TEXTURE_PARAM):
				material.set_shader_parameter(FieldView.TOON_COLOR_PARAM, tint)


func _schedule_intro(is_boss: bool, card_sec: float, total_sec: float) -> void:
	if _tween != null:
		_tween.kill()
	_is_guarding = true
	_intro_card.scale = Vector2.ZERO
	_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_parallel()
	_tween.tween_callback(func() -> void: _is_guarding = false).set_delay(TAP_GUARD_SEC)
	var pop_tween := _tween.tween_property(_intro_card, "scale", Vector2.ONE, POP_SEC)
	pop_tween.from(Vector2.ONE * (BOSS_POP_START_SCALE if is_boss else POP_START_SCALE))
	pop_tween.set_delay(card_sec).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_callback(_finish_intro).set_delay(total_sec)
