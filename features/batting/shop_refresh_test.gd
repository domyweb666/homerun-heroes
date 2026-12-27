extends SceneTree
## 商店「換一批」的測試：扣多少錢、什麼時候按得動、換出來的是哪幾張。買賣和其他的字在 shop_test.gd。不開視窗就能跑。
##
## 執行：Godot --headless --path . --script res://features/batting/shop_refresh_test.gd
## 有任何一條沒過，結束碼是 1。

# 剛打開 0.4 秒內點了沒反應，等久一點再按。
const GUARD_WAIT_SEC: float = 0.6
const RICH_MONEY: int = 100

var _pass_count: int = 0
var _failure_count: int = 0
var _shop: Shop = null


func _initialize() -> void:
	_shop = (load("res://features/batting/shop.tscn") as PackedScene).instantiate() as Shop
	root.add_child(_shop)
	await physics_frame
	_test_refresh_money()
	await _test_refresh_button()
	await _test_refresh_draw()
	await _test_few_cards()
	print("商店換一批測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_failure_count += 1
	print("沒過：" + description)


# 商店只在打贏一位投手之後開。
func _make_flow() -> GameFlow:
	var flow := GameFlow.new()
	flow.round_step = GameFlow.RoundStep.PITCHER_BEATEN
	return flow


func _open(flow: GameFlow) -> void:
	_shop.open(flow, [])
	await create_timer(GUARD_WAIT_SEC, true, true).timeout


func _press_child(row_name: String, child_index: int) -> void:
	(_shop.get_node(row_name).get_child(child_index) as Button).pressed.emit()


func _get_text(label_name: String) -> String:
	return (_shop.get_node(label_name) as Label).text


# 只看帳：扣多少、什麼時候能換。不合法的那幾次會印 ERROR，屬於預期。
func _test_refresh_money() -> void:
	print("（接下來 3 行 ERROR 是不能換還硬換，屬於預期）")
	var flow := _make_flow()
	flow.money = 1
	flow.refresh_shop()
	_check(flow.money == 1 and flow.get_refresh_money() == 2, "差 1 元換不了，不扣錢也不漲價")
	flow.money = 2
	flow.refresh_shop()
	_check(flow.money == 0 and flow.get_refresh_money() == 3, "剛好 2 元換得了，扣 2 元，下一次 3 元")
	flow.refresh_shop()
	_check(flow.money == 0 and flow.get_refresh_money() == 3, "沒錢換不了，價錢不動")
	flow.money = 100
	for left_money: int in [97, 93, 88, 82]:
		flow.refresh_shop()
		_check(flow.money == left_money, "同一次進店一直換，一次貴 1 元，剩 %d 元" % left_money)
	flow.money = 6
	_check(not flow.can_refresh_shop(), "第六次要 7 元，6 元不夠")
	flow._beat_pitcher()
	var old_money := flow.money
	flow.refresh_shop()
	_check(flow.money == old_money - 2, "再打贏一位之後，又從 2 元算起")
	flow.start_next_pitcher()
	flow.refresh_shop()
	_check(flow.money == old_money - 2, "投手上場後換不了")
	flow = _make_flow()
	flow.pitcher_order = PitcherTargets.TARGETS.size() - 1
	flow.shop_refresh_count = 3
	flow.round_step = GameFlow.RoundStep.CLEARED
	flow.start_endless()
	_check(flow.can_refresh_shop() and flow.get_refresh_money() == 2, "通關後選繼續打，進店也從 2 元算起")


func _press_refresh() -> void:
	(_shop.get_node("%RefreshButton") as Button).pressed.emit()


# 架上亮著的卡，買走的、空著的不算。
func _find_shown_cards() -> Array[CardDeck.Card]:
	var shown_cards: Array[CardDeck.Card] = []
	for offer_index in 3:
		if (_shop.get_node("%Offers").get_child(offer_index) as Button).visible:
			shown_cards.append(_shop._offered_cards[offer_index])
	return shown_cards


func _test_refresh_button() -> void:
	var button := _shop.get_node("%RefreshButton") as Button
	var flow := _make_flow()
	flow.money = 8
	_shop.open(flow, [])
	_press_refresh()
	_check(flow.money == 8, "剛打開就點，不會換")
	flow.card_deck.held_cards = [CardDeck.Card.LEADOFF]
	await _open(flow)
	_check(button.text == "換一批 2 元" and not button.disabled, "按鈕寫價錢，按得動")
	_press_refresh()
	_check(flow.money == 6 and _get_text("%MoneyLabel") == "6 元", "扣 2 元，畫面跟著變")
	_check(_get_text("%HintLabel") == "留 6 元，過關多領 1 元", "利息提示跟著錢變")
	_check(button.text == "換一批 3 元" and not button.disabled, "換過還能換，按鈕寫新的價錢")
	_press_refresh()
	_check(flow.money == 3 and button.text == "換一批 4 元", "第二次扣 3 元，下一次 4 元")
	var shown_cards := _find_shown_cards()
	_check(button.disabled, "剩 3 元不夠 4 元，變灰")
	_press_refresh()
	_check(flow.money == 3 and _find_shown_cards() == shown_cards, "變灰了再按，不扣錢也不換")
	flow._beat_pitcher()
	await _open(flow)
	_check(button.text == "換一批 2 元" and not button.disabled, "打贏投手再進店，回到 2 元")
	flow.money = 1
	await _open(flow)
	_check(button.disabled, "錢不夠是灰的")
	_press_refresh()
	_check(flow.money == 1, "錢不夠按了不扣錢")


# 抽很多次，新的三張都不能是手上的、沒解鎖的、剛換掉的。買走一張再換也一樣。
func _test_refresh_draw() -> void:
	var locked_cards: Array[CardDeck.Card] = [CardDeck.Card.SOLO, CardDeck.Card.STREAK]
	for draw_index in 10:
		var flow := _make_flow()
		flow.money = RICH_MONEY
		_shop.open(flow, locked_cards)
		await create_timer(GUARD_WAIT_SEC, true, true).timeout
		var old_cards := _find_shown_cards()
		_press_child("%Offers", 0)
		_press_refresh()
		var new_cards := _find_shown_cards()
		_check(new_cards.size() == 3, "換完三個位置都有卡，買走的也補上")
		var banned_cards := old_cards + locked_cards + flow.card_deck.held_cards
		_check(not new_cards.any(banned_cards.has), "新的三張跟手上的、沒解鎖的、剛換掉的都不一樣")
		_press_child("%Offers", 0)
		_check(flow.card_deck.held_cards == [old_cards[0], new_cards[0]], "換完照樣買得到亮著的那張")


# 只開放前幾張卡，看不夠三張時怎麼擺。
func _test_few_cards() -> void:
	var button := _shop.get_node("%RefreshButton") as Button
	for open_count in [2, 3, 4, 6]:
		var locked_cards: Array[CardDeck.Card] = []
		for card: CardDeck.Card in CardDeck.Card.values():
			if card >= open_count:
				locked_cards.append(card)
		var flow := _make_flow()
		_shop.open(flow, locked_cards)
		await create_timer(GUARD_WAIT_SEC, true, true).timeout
		var old_cards := _find_shown_cards()
		_check(old_cards.size() == mini(open_count, 3), "只有 %d 張能抽，有幾張亮幾張" % open_count)
		_check(button.disabled == (open_count <= 3), "%d 張能抽，沒有別的卡就是灰的" % open_count)
		_press_refresh()
		var new_cards := _find_shown_cards()
		_check(flow.money == (12 if open_count <= 3 else 10), "%d 張能抽，沒換成就不扣錢" % open_count)
		_check(new_cards.size() == old_cards.size(), "%d 張能抽，換完張數一樣" % open_count)
		var fresh_count := (
			new_cards
			. filter(func(card: CardDeck.Card) -> bool: return not old_cards.has(card))
			. size()
		)
		_check(fresh_count == maxi(open_count - 3, 0), "%d 張能抽，新卡先擺，不夠才重複" % open_count)
	var sold_marks := _shop.get_node("%SoldMarks").get_children()
	_check(not sold_marks.any(func(mark: Panel) -> bool: return mark.visible), "沒買過就不寫買走了")
