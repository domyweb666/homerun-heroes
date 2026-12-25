class_name Shop
extends Panel
## 商店：開局和每次過關打開。上面寫這一局的王牌和下一位要幾分，中間三張卡點一下就買，下面是手上的卡，選了才能賣。
## 錢夠不夠、放不放得下、賣多少都由 GameFlow 決定，這裡只抽要擺哪三張、把玩家點的交回去。卡面由 CardFace 畫。
## 要動腦的事都在這裡，打擊的時候沒有別的東西要按（規格在 .vibe/玩法規劃-小丑牌式.md）。

# 按了「上場」。
signal closed
signal tapped  # 買、賣、上場都要有聲音。

const KIND_NAMES: Dictionary[CardDeck.Kind, String] = {
	CardDeck.Kind.SCORE: "得分",
	CardDeck.Kind.RUNNER: "跑壘",
	CardDeck.Kind.PITCH: "球數",
	CardDeck.Kind.MONEY: "錢",
}
const OPENING_TITLE: String = "先買張卡"
const BEATEN_FORMAT: String = "過關！領 %d 元"
const BOSS_FORMAT: String = "第 %d 局的王牌：%s"
const TARGET_FORMAT: String = "第 %d 位投手要拿 %d 分"
const BOSS_TARGET_FORMAT: String = "下一位就是王牌！要拿 %d 分"
const MONEY_FORMAT: String = "%d 元"
const MONEY_SIZE_PX: int = 58
const TARGET_SIZE_PX: int = 50
const TITLE_SIZE_PX: int = 92
const SELL_FORMAT: String = "賣 %d 元"
const REFRESH_FORMAT: String = "換一批 %d 元"
const BUY_HINT: String = "點卡片就買，錢可以留到下一次"
const FULL_HINT: String = "卡滿了，先賣一張才能買"
# 買之前就看得到花掉會少領多少利息。
const NO_INTEREST_FORMAT: String = "存到 %d 元，過關多領 1 元"
const INTEREST_FORMAT: String = "留 %d 元，過關多領 %d 元"
const FULL_INTEREST_FORMAT: String = "卡滿了要先賣，留 %d 元多領 %d 元"
const HINT_SIZE_PX: int = 40
const DETAIL_HINT: String = "點手上的卡看效果"
const NO_CARD_HINT: String = "買到的卡放在這裡"
const HELD_FORMAT: String = "手上 %d / %d"
const NO_SLOT: int = -1
const HINT_COLOR: Color = Color("ffffff")
const WARNING_COLOR: Color = Color("ffd91a")
# 買不起的卡整張變暗，價錢變紅。
const DIMMED_COLOR: Color = Color(0.5, 0.5, 0.58)
const PRICE_COLOR: Color = Color("ffd91a")
const TOO_EXPENSIVE_COLOR: Color = Color("ff5c4d")
# 選起來的手上的卡往上抬這麼多。
const PICKED_LIFT_PX: float = 8.0
const PRESSED_SCALE: float = 0.94
const NEW_CARD_START_SCALE: float = 1.3
# 剛打開的這段時間點了沒反應：揮棒的手指常常還在連點，不會亂買。
const TAP_GUARD_SEC: float = 0.4
const POP_START_SCALE: float = 0.9
const POP_SEC: float = 0.2

var _game_flow: GameFlow = null
var _locked_cards: Array[CardDeck.Card] = []
var _offered_cards: Array[CardDeck.Card] = []
var _picked_slot: int = NO_SLOT
var _is_guarding: bool = false
var _tween: Tween = null
var _new_card_tween: Tween = null

@onready var _content: Control = %Content
@onready var _title_label: Label = %TitleLabel
@onready var _boss_label: Label = %BossLabel
@onready var _boss_rule_label: Label = %BossRuleLabel
@onready var _target_label: Label = %TargetLabel
@onready var _money_label: Label = %MoneyLabel
@onready var _offers: Control = %Offers
@onready var _sold_marks: Control = %SoldMarks
@onready var _refresh_button: Button = %RefreshButton
@onready var _hint_label: Label = %HintLabel
@onready var _held_label: Label = %HeldLabel
@onready var _slots: Control = %Slots
@onready var _detail_name: Label = %DetailName
@onready var _detail_label: Label = %DetailLabel
@onready var _detail_hint: Label = %DetailHint
@onready var _sell_button: Button = %SellButton
@onready var _go_button: Button = %GoButton


func _ready() -> void:
	if not is_scene_complete():
		return
	for offer_index in _offers.get_child_count():
		(_offers.get_child(offer_index) as Button).pressed.connect(
			_on_offer_pressed.bind(offer_index)
		)
	for slot_index in _slots.get_child_count():
		(_slots.get_child(slot_index) as Button).pressed.connect(_on_slot_pressed.bind(slot_index))
	for card_button: Button in _offers.get_children() + _slots.get_children():
		card_button.button_down.connect(card_button.set_scale.bind(Vector2.ONE * PRESSED_SCALE))
		card_button.button_up.connect(card_button.set_scale.bind(Vector2.ONE))
	_refresh_button.pressed.connect(_on_refresh_pressed)
	_sell_button.pressed.connect(_on_sell_pressed)
	_go_button.pressed.connect(_on_go_pressed)


func is_scene_complete() -> bool:
	var required_nodes: Array[Node] = [_content, _title_label, _boss_label, _boss_rule_label]
	required_nodes.append_array([_target_label, _money_label, _offers, _hint_label, _slots])
	required_nodes.append_array([_detail_label, _sell_button, _go_button, _refresh_button])
	required_nodes.append_array([_sold_marks, _held_label, _detail_name, _detail_hint])
	if required_nodes.any(func(node: Node) -> bool: return node == null):
		push_error("商店：場景裡少了節點（null 的那個）：%s" % [required_nodes])
		return false
	var sold_mark_count := _sold_marks.get_child_count()
	if _offers.get_child_count() != CardDeck.OFFER_COUNT or sold_mark_count != CardDeck.OFFER_COUNT:
		push_error("商店：場景裡要有 %d 張卡的位置" % CardDeck.OFFER_COUNT)
		return false
	if _slots.get_child_count() != CardDeck.SLOT_COUNT:
		push_error("商店：場景裡手上的格子要有 %d 個" % CardDeck.SLOT_COUNT)
		return false
	return true


# locked_cards 是還沒解鎖的卡，不會抽到。notice 是要先跟玩家說的話，有的話蓋掉標題。
func open(game_flow: GameFlow, locked_cards: Array[CardDeck.Card], notice: String = "") -> void:
	_game_flow = game_flow
	_picked_slot = NO_SLOT
	_locked_cards = locked_cards
	_draw_offers([])
	_show_next_pitcher(notice)
	_show_stock()
	visible = true
	_pop_in()


func _find_drawable_cards() -> Array[CardDeck.Card]:
	return _game_flow.card_deck.get_unheld_cards().filter(
		func(card: CardDeck.Card) -> bool: return not _locked_cards.has(card)
	)


func _draw_offers(old_offers: Array[CardDeck.Card]) -> void:
	var shuffled_cards := _find_drawable_cards()
	shuffled_cards.shuffle()
	_offered_cards = CardDeck.pick_offers(shuffled_cards, old_offers)


# 標題、這一局的王牌、下一位要幾分，開著的時候不會變。
func _show_next_pitcher(notice: String) -> void:
	var is_beaten := _game_flow.round_step == GameFlow.RoundStep.PITCHER_BEATEN
	var title := BEATEN_FORMAT % _game_flow.last_earned_money if is_beaten else OPENING_TITLE
	BattingHud.fit_text(_title_label, notice if notice else title, TITLE_SIZE_PX)
	var next_order := _game_flow.get_next_pitcher_order()
	var boss := BossRules.calc_inning_boss(next_order, _game_flow.boss_roll)
	_boss_label.text = BOSS_FORMAT % [BossRules.calc_inning(next_order) + 1, BossRules.NAMES[boss]]
	_boss_rule_label.text = BossRules.EFFECTS[boss]
	var target_score := PitcherTargets.calc_target_score(next_order)
	var target_text := TARGET_FORMAT % [next_order + 1, target_score]
	if BossRules.is_boss_order(next_order):
		target_text = BOSS_TARGET_FORMAT % target_score
	BattingHud.fit_text(_target_label, target_text, TARGET_SIZE_PX)


# 錢、架上的卡、手上的卡，每買賣一次重畫一次。
func _show_stock() -> void:
	var held_cards := _game_flow.card_deck.held_cards
	var is_full := held_cards.size() >= CardDeck.SLOT_COUNT
	BattingHud.fit_text(_money_label, MONEY_FORMAT % _game_flow.money, MONEY_SIZE_PX)
	_held_label.text = HELD_FORMAT % [held_cards.size(), CardDeck.SLOT_COUNT]
	BattingHud.fit_text(_hint_label, _get_hint_text(is_full), HINT_SIZE_PX)
	_hint_label.modulate = WARNING_COLOR if is_full else HINT_COLOR
	for offer_index in _offers.get_child_count():
		var offer := _offers.get_child(offer_index) as Button
		var sold_mark := _sold_marks.get_child(offer_index) as CanvasItem
		offer.visible = offer_index < _offered_cards.size()
		if offer.visible:
			_dress_offer(offer, _offered_cards[offer_index])
		sold_mark.visible = not offer.visible and offer_index < _offered_cards.size()
	var has_other_card := not _find_drawable_cards().all(_offered_cards.has)
	_refresh_button.text = REFRESH_FORMAT % PitcherTargets.REFRESH_MONEY
	_refresh_button.disabled = not (has_other_card and _game_flow.can_refresh_shop())
	for slot_index in _slots.get_child_count():
		_dress_slot(_slots.get_child(slot_index) as Button, slot_index)
	_show_detail()


# 手上一張卡都沒有的人先教他怎麼買，之後才講利息。
func _get_hint_text(is_full: bool) -> String:
	var money := _game_flow.money
	var interest := PitcherTargets.calc_interest(money)
	if _game_flow.card_deck.held_cards.is_empty():
		return BUY_HINT
	if interest > 0:
		return (FULL_INTEREST_FORMAT if is_full else INTEREST_FORMAT) % [money, interest]
	return FULL_HINT if is_full else NO_INTEREST_FORMAT % PitcherTargets.INTEREST_STEP_MONEY


# 買走的位置空著，買不起或放不下的變暗。
func _dress_offer(offer: Button, card: CardDeck.Card) -> void:
	offer.visible = not _game_flow.card_deck.held_cards.has(card)
	offer.disabled = not _game_flow.can_buy(card)
	var face := offer.get_node("Face") as CardFace
	face.show_card(card)
	face.modulate = DIMMED_COLOR if offer.disabled else Color.WHITE
	var price := CardDeck.CARD_PRICES[card]
	var price_label := offer.get_node("PricePlate/Price") as Label
	price_label.text = MONEY_FORMAT % price
	price_label.modulate = PRICE_COLOR if price <= _game_flow.money else TOO_EXPENSIVE_COLOR


# 沒有卡的位置只剩虛線框。
func _dress_slot(slot: Button, slot_index: int) -> void:
	var held_cards := _game_flow.card_deck.held_cards
	var is_picked := slot_index == _picked_slot
	slot.disabled = slot_index >= held_cards.size()
	slot.set_pressed_no_signal(is_picked)
	var face := slot.get_node("Face") as CardFace
	face.visible = not slot.disabled
	face.position.y = -PICKED_LIFT_PX if is_picked else 0.0
	(face.get_node("Ring") as CanvasItem).visible = is_picked
	if not slot.disabled:
		face.show_card(held_cards[slot_index])


# 選了哪張就寫哪張的效果，旁邊才有賣掉的按鈕。
func _show_detail() -> void:
	var held_cards := _game_flow.card_deck.held_cards
	var is_picked := _picked_slot != NO_SLOT
	_sell_button.visible = is_picked
	_detail_name.visible = is_picked
	_detail_hint.visible = not is_picked
	_detail_hint.text = NO_CARD_HINT if held_cards.is_empty() else DETAIL_HINT
	_detail_label.text = ""
	if not is_picked:
		return
	var card := held_cards[_picked_slot]
	_detail_name.text = CardText.NAMES[card]
	_detail_name.modulate = CardFace.KIND_COLORS[CardDeck.CARD_KINDS[card]]
	_detail_label.text = CardText.EFFECTS[card]
	_sell_button.text = SELL_FORMAT % CardDeck.get_sell_price(card)


func _on_offer_pressed(offer_index: int) -> void:
	if _is_guarding:
		return
	_game_flow.buy_card(_offered_cards[offer_index])
	tapped.emit()
	_show_stock()
	_pop_new_card()


func _on_refresh_pressed() -> void:
	if _is_guarding or _refresh_button.disabled:
		return
	_game_flow.refresh_shop()
	_draw_offers(_offered_cards)
	tapped.emit()
	_show_stock()


# 再點一次同一張就取消。
func _on_slot_pressed(slot_index: int) -> void:
	if not _is_guarding:
		_picked_slot = NO_SLOT if _picked_slot == slot_index else slot_index
	_show_stock()


func _on_sell_pressed() -> void:
	if _is_guarding or _picked_slot == NO_SLOT:
		return
	_game_flow.sell_card(_game_flow.card_deck.held_cards[_picked_slot])
	_picked_slot = NO_SLOT
	tapped.emit()
	_show_stock()


func _on_go_pressed() -> void:
	if _is_guarding or not visible:
		return
	visible = false
	tapped.emit()
	closed.emit()


# 剛買到的卡從大縮回原本的大小，看得出它去了哪裡。
func _pop_new_card() -> void:
	var held_count := _game_flow.card_deck.held_cards.size()
	if held_count == 0:
		return
	if _new_card_tween != null:
		_new_card_tween.custom_step(POP_SEC)
	var slot := _slots.get_child(held_count - 1) as Button
	_new_card_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	var pop_tween := _new_card_tween.tween_property(slot, "scale", Vector2.ONE, POP_SEC)
	pop_tween.from(Vector2.ONE * NEW_CARD_START_SCALE)
	pop_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _pop_in() -> void:
	if _tween != null:
		_tween.kill()
	_is_guarding = true
	_content.pivot_offset = _content.size * 0.5
	_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_parallel()
	_tween.tween_callback(func() -> void: _is_guarding = false).set_delay(TAP_GUARD_SEC)
	var pop_tween := _tween.tween_property(_content, "scale", Vector2.ONE, POP_SEC)
	pop_tween.from(Vector2.ONE * POP_START_SCALE)
	pop_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
