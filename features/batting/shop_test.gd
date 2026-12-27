extends SceneTree
## 商店畫面的測試：真的把場景打開、按按鈕，看買、賣、上場有沒有照 GameFlow 的帳走。不開視窗就能跑。
##
## 執行：Godot --headless --path . --script res://features/batting/shop_test.gd
## 有任何一條沒過，結束碼是 1。

# 剛打開 0.4 秒內點了沒反應，等久一點再按。
const GUARD_WAIT_SEC: float = 0.6
const RICH_MONEY: int = 100
# 字縮到比這個小，手機上就看不清楚。
const READABLE_SIZE_PX: int = 36

var _pass_count: int = 0
var _failure_count: int = 0
var _closed_count: int = 0
var _shop: Shop = null


func _initialize() -> void:
	_shop = (load("res://features/batting/shop.tscn") as PackedScene).instantiate() as Shop
	_shop.closed.connect(func() -> void: _closed_count += 1)
	root.add_child(_shop)
	await physics_frame
	await _test_guard()
	await _test_buying_and_selling()
	await _test_no_money()
	await _test_interest_hint()
	await _test_next_pitcher_text()
	await _test_locked_cards()
	_test_refresh_money()
	await _test_refresh_button()
	await _test_refresh_draw()
	await _test_few_cards()
	print("商店測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_failure_count += 1
	print("沒過：" + description)


func _open(flow: GameFlow) -> void:
	_shop.open(flow, [])
	await create_timer(GUARD_WAIT_SEC, true, true).timeout


func _press_child(row_name: String, child_index: int) -> void:
	(_shop.get_node(row_name).get_child(child_index) as Button).pressed.emit()


func _get_text(label_name: String) -> String:
	return (_shop.get_node(label_name) as Label).text


func _test_guard() -> void:
	var flow := GameFlow.new()
	flow.money = RICH_MONEY
	_shop.open(flow, [])
	_press_child("%Offers", 0)
	(_shop.get_node("%GoButton") as Button).pressed.emit()
	_check(flow.card_deck.held_cards.is_empty() and _shop.visible, "剛打開就點，不會買到也不會上場")
	await create_timer(GUARD_WAIT_SEC, true, true).timeout
	(_shop.get_node("%GoButton") as Button).pressed.emit()
	(_shop.get_node("%GoButton") as Button).pressed.emit()
	_check(not _shop.visible and _closed_count == 1, "按上場就關店，連按兩下只算一次")


func _test_buying_and_selling() -> void:
	var flow := GameFlow.new()
	flow.money = RICH_MONEY
	await _open(flow)
	for offer_index in 3:
		_press_child("%Offers", offer_index)
	var held_cards := flow.card_deck.held_cards
	_check(held_cards.size() == 3, "三張都買到，而且三張不一樣")
	var spent_money := 0
	for card in held_cards:
		spent_money += CardDeck.CARD_PRICES[card]
	_check(_get_text("%MoneyLabel") == "%d 元" % (RICH_MONEY - spent_money), "錢照價錢扣，畫面跟著變")
	for offer in _shop.get_node("%Offers").get_children():
		_check(not (offer as Button).visible, "買走的卡不留在架上")
	await _open(flow)
	_press_child("%Offers", 0)
	_press_child("%Offers", 1)
	_check(held_cards.size() == 5, "第二次再買兩張，五格滿了")
	_check((_shop.get_node("%Offers").get_child(2) as Button).disabled, "滿了就不能再買")
	var sell_button := _shop.get_node("%SellButton") as Button
	_check(not sell_button.visible, "還沒選卡，沒有賣掉的按鈕")
	var sold_card := held_cards[1]
	var old_money := flow.money
	_press_child("%Slots", 1)
	_check(sell_button.visible and held_cards.size() == 5, "點手上的卡只是選起來，還沒賣")
	sell_button.pressed.emit()
	_check(held_cards.size() == 4 and not held_cards.has(sold_card), "按賣掉才賣，賣的是選的那張")
	_check(flow.money == old_money + CardDeck.get_sell_price(sold_card), "拿回半價")
	_check(not sell_button.visible, "賣完按鈕收起來，不會連賣")


func _test_no_money() -> void:
	var flow := GameFlow.new()
	flow.money = 0
	await _open(flow)
	for offer in _shop.get_node("%Offers").get_children():
		_check((offer as Button).visible and (offer as Button).disabled, "沒錢時看得到卡、按不動")


func _test_interest_hint() -> void:
	var flow := GameFlow.new()
	await _open(flow)
	_check(_get_text("%HintLabel").begins_with("點卡片就買"), "還沒有卡，先教怎麼買")
	flow.card_deck.held_cards = [CardDeck.Card.LEADOFF]
	for row: Array in [[4, "存到 5 元，過關多領 1 元"], [5, "留 5 元，過關多領 1 元"], [23, "留 23 元，過關多領 1 元"]]:
		flow.money = row[0]
		await _open(flow)
		_check(_get_text("%HintLabel") == row[1], "手上 %d 元的提示" % row[0])
	flow.card_deck.held_cards = [
		CardDeck.Card.LEADOFF,
		CardDeck.Card.SOLO,
		CardDeck.Card.COUNTER,
		CardDeck.Card.STREAK,
		CardDeck.Card.NEMESIS
	]
	await _open(flow)
	_check(_get_text("%HintLabel") == "卡滿了要先賣，留 23 元多領 1 元", "滿了也看得到利息")
	var hint_label := _shop.get_node("%HintLabel") as Label
	var size_px := hint_label.get_theme_font_size("font_size")
	_check(size_px >= READABLE_SIZE_PX, "最長的提示放得下（%d）" % size_px)
	flow.money = 0
	await _open(flow)
	_check(_get_text("%HintLabel").begins_with("卡滿了，先賣"), "滿了又沒錢，只說要先賣")


# 只留三張沒鎖，開很多次都只買得到這三張。
func _test_locked_cards() -> void:
	var open_cards: Array[CardDeck.Card] = [
		CardDeck.Card.LEADOFF, CardDeck.Card.OVERTIME, CardDeck.Card.FINALE
	]
	var locked_cards: Array[CardDeck.Card] = []
	for card: CardDeck.Card in CardDeck.Card.values():
		if not open_cards.has(card):
			locked_cards.append(card)
	for open_index in 5:
		var flow := GameFlow.new()
		flow.money = RICH_MONEY
		_shop.open(flow, locked_cards)
		await create_timer(GUARD_WAIT_SEC, true, true).timeout
		for offer_index in 3:
			_press_child("%Offers", offer_index)
		var held_cards := flow.card_deck.held_cards
		_check(held_cards.size() == 3 and held_cards.all(open_cards.has), "沒解鎖的卡不會擺出來")


# 只看帳：扣多少、什麼時候能換。不合法的那幾次會印 ERROR，屬於預期。
func _test_refresh_money() -> void:
	print("（接下來 3 行 ERROR 是不能換還硬換，屬於預期）")
	var flow := GameFlow.new()
	flow.money = 1
	flow.refresh_shop()
	_check(flow.money == 1 and not flow.is_shop_refreshed, "差 1 元換不了，不扣錢")
	flow.money = 2
	flow.refresh_shop()
	_check(flow.money == 0 and flow.is_shop_refreshed, "剛好 2 元換得了，扣 2 元")
	flow.money = 10
	flow.refresh_shop()
	_check(flow.money == 10 and not flow.can_refresh_shop(), "同一次進店第二次換不了，不扣錢")
	_beat_pitcher(flow)
	var old_money := flow.money
	_check(flow.can_refresh_shop(), "開局換過，打贏第一位之後又能換")
	flow.refresh_shop()
	_check(flow.money == old_money - 2 and not flow.can_refresh_shop(), "過關後也是扣 2 元、換一次")
	flow.start_next_pitcher()
	flow.refresh_shop()
	_check(flow.money == old_money - 2, "投手上場後換不了")
	flow = GameFlow.new()
	flow.pitcher_order = PitcherTargets.TARGETS.size() - 1
	flow.is_shop_refreshed = true
	_beat_pitcher(flow)
	flow.start_endless()
	_check(flow.can_refresh_shop(), "通關後選繼續打，進店也能換")


func _beat_pitcher(flow: GameFlow) -> void:
	flow.pitcher_score = flow.get_target_score() - 1
	var outcome := TimingJudge.SwingOutcome.new()
	outcome.result = TimingJudge.SwingResult.HOME_RUN
	flow.record_swing(outcome)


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
	var flow := GameFlow.new()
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
	var shown_cards := _find_shown_cards()
	_check(button.disabled, "換過就變灰")
	_press_refresh()
	_check(flow.money == 6 and _find_shown_cards() == shown_cards, "變灰了再按，不扣錢也不換")
	_beat_pitcher(flow)
	await _open(flow)
	_check(not button.disabled, "打贏投手再進店，又按得動")
	flow.money = 1
	await _open(flow)
	_check(button.disabled, "錢不夠是灰的")
	_press_refresh()
	_check(flow.money == 1, "錢不夠按了不扣錢")


# 抽很多次，新的三張都不能是手上的、沒解鎖的、剛換掉的。買走一張再換也一樣。
func _test_refresh_draw() -> void:
	var locked_cards: Array[CardDeck.Card] = [CardDeck.Card.SOLO, CardDeck.Card.STREAK]
	for draw_index in 10:
		var flow := GameFlow.new()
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
		var flow := GameFlow.new()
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


func _test_next_pitcher_text() -> void:
	var flow := GameFlow.new()
	flow.pitcher_order = 1
	flow.round_step = GameFlow.RoundStep.PITCHER_BEATEN
	flow.last_earned_money = 6
	await _open(flow)
	var boss_name := BossRules.NAMES[BossRules.calc_inning_boss(2, flow.boss_roll)]
	_check(_get_text("%TitleLabel") == "過關！領 6 元", "標題寫領了多少")
	_check(_get_text("%BossLabel") == "第 1 局的王牌：%s" % boss_name, "先說這一局的王牌是誰")
	_check(_get_text("%TargetLabel").begins_with("下一位就是王牌"), "下一位是王牌要講")
	var target_label := _shop.get_node("%TargetLabel") as Label
	_check(target_label.get_theme_font_size("font_size") == NextBoard.TARGET_SIZE_PX, "目標分不多時字不用縮")
	flow.pitcher_order = 20
	await _open(flow)
	var small_size_px := target_label.get_theme_font_size("font_size")
	_check(small_size_px > READABLE_SIZE_PX, "無盡的目標分位數多，字縮了還看得清楚（%d）" % small_size_px)
	flow.pitcher_order = 2
	await _open(flow)
	boss_name = BossRules.NAMES[BossRules.calc_inning_boss(3, flow.boss_roll)]
	_check(_get_text("%BossLabel") == "第 2 局的王牌：%s" % boss_name, "打贏王牌後，換成下一局的王牌")
	_check(_get_text("%TargetLabel").begins_with("第 4 位投手"), "下一位是第幾位")
