extends SceneTree
## 商店上面那塊牌子的測試：每位王牌都放自己的臉，不染色、不變形、不超出框。
##
## 執行：Godot --headless --path . --script res://features/batting/next_board_test.gd
## 有任何一條沒過，結束碼是 1。

const ROLL_COUNT: int = 40
const CHAMPION_ORDER: int = 11

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	var shop := (load("res://features/batting/shop.tscn") as PackedScene).instantiate() as Shop
	root.add_child(shop)
	await physics_frame
	_test_every_boss(shop)
	_test_missing_face(shop)
	print("商店王牌牌子測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_failure_count += 1
	print("沒過：" + description)


# 真的從商店打開，換亂數讓六位王牌都輪到。
func _test_every_boss(shop: Shop) -> void:
	var face := shop.get_node("%BossFace") as TextureRect
	var seen_bosses: Array[BossRules.Boss] = []
	for next_order in [2, 5, CHAMPION_ORDER]:
		for boss_roll in ROLL_COUNT:
			var flow := GameFlow.new()
			flow.boss_roll = boss_roll
			flow.pitcher_order = next_order - 1
			flow.round_step = GameFlow.RoundStep.PITCHER_BEATEN
			shop.open(flow, [])
			var boss := BossRules.calc_inning_boss(next_order, boss_roll)
			if boss in seen_bosses:
				continue
			seen_bosses.append(boss)
			var boss_name := BossRules.NAMES[boss]
			var own_face: Texture2D = PitcherBody.BOSS_BODIES[boss]["face"]
			_check(face.texture == own_face, boss_name + "在商店那格是自己的臉")
	_check(seen_bosses.size() == BossRules.NAMES.size(), "六位王牌都看過")
	_check(face.modulate == Color.WHITE and face.self_modulate == Color.WHITE, "臉不染色")
	_check(face.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "臉不變形、不超出框")


func _test_missing_face(shop: Shop) -> void:
	print("（接下來 1 行 ERROR 是故意找不到臉，屬於預期）")
	(shop.get_node("%NextBoard") as NextBoard)._show_face(BossRules.Boss.NONE)
	_check((shop.get_node("%BossFace") as TextureRect).texture == null, "找不到臉就空著")
