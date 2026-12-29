extends SceneTree
## 商店畫面的測試：真的把場景打開、按按鈕，看買、賣、上場有沒有照 GameFlow 的帳走。不開視窗就能跑。
## 換一批的測試在 shop_refresh_test.gd。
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
	await _test_win_money_text()
	await _test_locked_cards()
	await _test_field_behind()
	print("商店測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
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


func _test_guard() -> void:
	var flow := _make_flow()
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
	var flow := _make_flow()
	flow.money = RICH_MONEY
	await _open(flow)
	for offer_index in 3:
		_press_child("%Offers", offer_index)
	var held_cards := flow.card_deck.held_cards
	_check(held_cards.size() == 3, "三張都買到，而且三張不一樣")
	var spent_money := 0
	for card in held_cards:
		spent_money += CardTable.CARD_PRICES[card]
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
	var flow := _make_flow()
	flow.money = 0
	await _open(flow)
	for offer in _shop.get_node("%Offers").get_children():
		_check((offer as Button).visible and (offer as Button).disabled, "沒錢時看得到卡、按不動")


func _test_interest_hint() -> void:
	var flow := _make_flow()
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
		var flow := _make_flow()
		flow.money = RICH_MONEY
		_shop.open(flow, locked_cards)
		await create_timer(GUARD_WAIT_SEC, true, true).timeout
		for offer_index in 3:
			_press_child("%Offers", offer_index)
		var held_cards := flow.card_deck.held_cards
		_check(held_cards.size() == 3 and held_cards.all(open_cards.has), "沒解鎖的卡不會擺出來")


func _test_next_pitcher_text() -> void:
	var flow := _make_flow()
	flow.pitcher_order = 1
	flow.last_earned_money = 6
	await _open(flow)
	var boss_name := BossRules.NAMES[BossRules.calc_inning_boss(2, flow.boss_roll)]
	_check(_get_text("%TitleLabel") == "過關！領 6 元", "標題寫領了多少")
	_check(_get_text("%TargetLabel").begins_with("第 3 位 王牌%s" % boss_name), "下一位是王牌要講")
	_check(_get_text("%SkillLabel").begins_with("規則："), "下一位是王牌，寫他的規則")
	_check(_get_text("%BossHintLabel").begins_with("王牌有特別規則"), "說王牌是什麼")
	var target_label := _shop.get_node("%TargetLabel") as Label
	_check(target_label.get_theme_font_size("font_size") == NextBoard.TARGET_SIZE_PX, "目標分不多時字不用縮")
	flow.pitcher_order = 20
	await _open(flow)
	var small_size_px := target_label.get_theme_font_size("font_size")
	_check(small_size_px > READABLE_SIZE_PX, "無盡的目標分位數多，字縮了還看得清楚（%d）" % small_size_px)
	flow.pitcher_order = 2
	await _open(flow)
	var boss_rule := BossRules.EFFECTS[BossRules.calc_inning_boss(3, flow.boss_roll)]
	_check(_get_text("%BossHintLabel") == "第 6 位王牌：%s" % boss_rule, "打贏王牌後，提醒下一位王牌")
	_check(_get_text("%TargetLabel").begins_with("第 4 位 飄飄"), "下一位是第幾位、是誰")


# 錢從哪裡來要寫清楚，三份加起來就是標題的總數。
func _test_win_money_text() -> void:
	var hit := TimingJudge.SwingOutcome.new()
	hit.result = TimingJudge.SwingResult.HOME_RUN
	var flow := GameFlow.new()
	for swing_index in 3:
		flow.record_swing(hit)
	await _open(flow)
	_check(_get_text("%TitleLabel") == "過關！領 6 元", "三支全壘打過關，一共領 6 元")
	_check(_get_text("%WinMoneyLabel") == "全壘打 3 支 +1　剩 7 球 +3　其他 +2", "寫出 6 元怎麼來的")
	var money_label := _shop.get_node("%WinMoneyLabel") as Label
	var size_px := money_label.get_theme_font_size("font_size")
	_check(size_px >= READABLE_SIZE_PX, "錢從哪裡來看得清楚（%d）" % size_px)
	await _open(_make_flow())
	_check(_get_text("%WinMoneyLabel") == "", "接著上次打，沒有剛領的錢就空著")


# 商店蓋滿畫面時不畫後面的球場，投手進場的第一格之前要開回來。
func _test_field_behind() -> void:
	var viewport := _shop.get_viewport()
	(_shop.get_node("%GoButton") as Button).pressed.emit()
	_check(not _shop.visible and not viewport.disable_3d, "上一次的商店先關好")
	_shop.open(_make_flow(), [])
	_check(not viewport.disable_3d, "商店還在彈，球場照畫")
	await create_timer(GUARD_WAIT_SEC, true, true).timeout
	_check(viewport.disable_3d, "彈完就不畫後面的球場")
	var states_when_closed: Array[bool] = []
	var note_state := func() -> void: states_when_closed.append(viewport.disable_3d)
	_shop.closed.connect(note_state)
	(_shop.get_node("%GoButton") as Button).pressed.emit()
	_shop.closed.disconnect(note_state)
	_check(states_when_closed == [false], "叫下一位投手之前，球場已經開回來")
	await create_timer(GUARD_WAIT_SEC, true, true).timeout
	_check(not viewport.disable_3d, "關店之後不會又被關掉")
