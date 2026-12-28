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

# 手套有三塊網格，名字都是這個開頭，測試靠它找手套。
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
@onready var _name_warm_up: BigWord = %NameWarmUp
@onready var _signature_label: Label = %SignatureLabel
@onready var _target_label: Label = %TargetLabel
@onready var _boss_shade: ColorRect = %BossShade
@onready var _boss_stamp: Control = %BossStamp
@onready var _band_face: Polygon2D = %BandFace
@onready var _band_rim: Polygon2D = %BandRim
@onready var _band_floor_rim: Polygon2D = %BandFloorRim
@onready var _pitcher_face: TextureRect = %PitcherFace
@onready var _shared_face: Texture2D = _pitcher_face.texture


func _ready() -> void:
	if not is_scene_complete():
		return
	var board_drop_px := BattingHud.calc_top_board_drop_px(
		AdsPlayer.calc_safe_top_px(get_viewport_rect().size.x)
	)
	_progress_board.position.y += board_drop_px
	_intro.button_down.connect(_on_intro_pressed)
	_warm_up_names()


func is_scene_complete() -> bool:
	var required_nodes: Array[Node] = [_progress_board, _pitcher_label, _left_label, _goal_bar]
	required_nodes.append_array([_goal_label, _card_row, _pitcher_tag, _intro, _intro_card])
	required_nodes.append_array([_order_label, _name_word, _signature_label, _target_label])
	required_nodes.append_array([_board_back, _boss_shade, _boss_stamp, _band_face, _band_rim])
	required_nodes.append_array([_band_floor_rim, _pitcher_face, _name_warm_up])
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
	return find_pitcher_name(game_flow.get_boss(), game_flow.pitcher_order)


# 商店要先說下一位是誰，那時他還沒上場，所以給的是第幾位，不是整本帳。
static func find_pitcher_name(boss: BossRules.Boss, pitcher_order: int) -> String:
	if boss != BossRules.Boss.NONE:
		return BossRules.NAMES[boss]
	return BossRules.PITCHER_NAMES[BossRules.calc_roster_pitcher(pitcher_order)]


# 第幾位外星人上場，從慢郎中數起。王牌和終結者不是外星人。
static func get_alien_index(game_flow: GameFlow) -> int:
	return find_alien_index(game_flow.get_boss(), game_flow.pitcher_order)


static func find_alien_index(boss: BossRules.Boss, pitcher_order: int) -> int:
	var roster_pitcher := BossRules.calc_roster_pitcher(pitcher_order)
	var is_boss := boss != BossRules.Boss.NONE
	if is_boss or roster_pitcher == BossRules.Pitcher.TERMINATOR:
		return PitcherBody.NO_ALIEN_INDEX
	var alien_index := roster_pitcher - BossRules.Pitcher.SLOWPOKE
	var is_modeled := alien_index < PitcherBody.ALIEN_HEAD_NAMES.size()
	return alien_index if is_modeled else PitcherBody.NO_ALIEN_INDEX


func take_over_pitcher(pitcher: Node3D) -> void:
	_pitcher = pitcher


# 開局直接叫一次，第一位上場，不用換人；之後每次從商店出來叫一次。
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
	var alien_index := get_alien_index(game_flow)
	if boss != BossRules.Boss.NONE:
		_order_label.text = BOSS_ORDER_FORMAT % pitcher_number
		if BossRules.has_boss_signature(boss, game_flow.pitcher_order):
			_order_label.text = PITCHER_FORMAT % [pitcher_number, signature_text]
		signature_text = BossRules.EFFECTS[boss]
	BattingHud.fit_text(_signature_label, signature_text, SIGNATURE_SIZE_PX)
	_dress_intro(boss != BossRules.Boss.NONE, get_pitcher_name(game_flow))
	var goal_text := GOAL_FORMAT % [game_flow.get_pitches_left(), game_flow.get_target_score()]
	BattingHud.fit_text(_target_label, goal_text, TARGET_SIZE_PX)
	var own_face := PitcherBody.get_own_face(boss, alien_index)
	_pitcher_face.texture = own_face if own_face else _shared_face
	_pitcher_tag.show_pitcher(_pitcher_face.texture, _pitcher_face.modulate, signature_name)
	_change_pitcher(boss, alien_index)
	_intro.visible = true
	var entry := EntranceShow.get_entry(BatterSwitch.get_entrance(game_flow))
	_schedule_intro(boss != BossRules.Boss.NONE, entry["card_sec"], entry["total_sec"])


func _dress_intro(is_boss: bool, pitcher_name: String) -> void:
	_boss_shade.visible = is_boss
	_boss_stamp.visible = is_boss
	_band_face.color = BOSS_BAND_COLOR if is_boss else BAND_COLOR
	_band_rim.color = BOSS_BAND_RIM_COLOR if is_boss else BAND_RIM_COLOR
	_band_floor_rim.color = _band_rim.color
	_dress_name(_name_word, is_boss, pitcher_name)


func _dress_name(word: BigWord, is_boss: bool, pitcher_name: String) -> void:
	var size_px := BOSS_NAME_SIZE_PX if is_boss else NAME_SIZE_PX
	word.show_word(pitcher_name, size_px, BOSS_NAME_COLOR if is_boss else NAME_COLOR, 0)


# 做法和原因同 BattingHud 的 _warm_up_words：開場先用看不見的字把每個名字畫過一遍，換投手時才不會頓一下。
func _warm_up_names() -> void:
	_name_warm_up.visible = true
	for pitcher_name in BossRules.PITCHER_NAMES:
		_dress_name(_name_warm_up, false, pitcher_name)
		await get_tree().physics_frame
	for boss in BossRules.NAMES:
		_dress_name(_name_warm_up, true, BossRules.NAMES[boss])
		await get_tree().physics_frame
	_name_warm_up.visible = false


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
func _change_pitcher(boss: BossRules.Boss, alien_index: int) -> void:
	if _pitcher == null:
		push_error("投手擂台：沒有拿到投手，不換人")
		return
	var animation_player := FieldView.find_animation_player(_pitcher)
	# 先停掉上一位的待機，不然會混進出手那一格，量到的出手點不在手上。
	animation_player.stop()
	PitcherBody.show_pitcher(_pitcher, boss, alien_index)
	pitcher_set.emit()
	animation_player.play(FieldView.IDLE_ANIMATION)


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
