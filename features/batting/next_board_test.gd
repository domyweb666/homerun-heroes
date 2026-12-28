extends SceneTree
## 商店上面那塊牌子的測試：放的臉、名字，跟按了上場之後亮卡的是同一個人。還有王牌的規則和底色、字放得下。
##
## 執行：Godot --headless --path . --script res://features/batting/next_board_test.gd
## 有任何一條沒過，結束碼是 1。

const ROLL_COUNT: int = 40
# 打贏第 1 位才進商店，看到無盡的第二位王牌為止。
const FIRST_ORDER: int = 1
const LAST_ORDER: int = 17
const TEXT_PATHS: Array[String] = ["%TargetLabel", "%SkillLabel", "%BossHintLabel"]
const READABLE_SIZE_PX: int = 32

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	var scene := (load("res://features/batting/batting.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await physics_frame
	var shop := scene.get_node("%Shop") as Shop
	var arena := scene.get_node("%Arena") as Arena
	_test_every_pitcher(shop, arena)
	_test_missing_face(shop)
	print("商店下一位投手牌子測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_failure_count += 1
	print("沒過：" + description)


# 真的從商店打開，再真的叫他上場，兩邊對。換亂數讓六位王牌都輪到。
func _test_every_pitcher(shop: Shop, arena: Arena) -> void:
	var seen_names: Array[String] = []
	for next_order in range(FIRST_ORDER, LAST_ORDER + 1):
		for boss_roll in ROLL_COUNT:
			var flow := GameFlow.new()
			flow.boss_roll = boss_roll
			flow.pitcher_order = next_order - 1
			flow.round_step = GameFlow.RoundStep.PITCHER_BEATEN
			shop.open(flow, [])
			_check_next_pitcher(shop, arena, flow, seen_names)
	var name_count := BossRules.PITCHER_NAMES.size() + BossRules.NAMES.size()
	# 終結者只在開局第一位，不會出現在商店。
	_check(seen_names.size() == name_count - 1, "每位投手都看過（%d 位）" % seen_names.size())
	var face := shop.get_node("%NextFace") as TextureRect
	_check(face.modulate == Color.WHITE and face.self_modulate == Color.WHITE, "臉不染色")
	_check(face.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "臉不變形、不超出框")


func _check_next_pitcher(
	shop: Shop, arena: Arena, flow: GameFlow, seen_names: Array[String]
) -> void:
	var shop_face := (shop.get_node("%NextFace") as TextureRect).texture
	var target_text := (shop.get_node("%TargetLabel") as Label).text
	for text_path in TEXT_PATHS:
		var label := shop.get_node(text_path) as Label
		var size_px := label.get_theme_font_size("font_size")
		_check(size_px >= READABLE_SIZE_PX, "「%s」縮到 %d，看不清楚" % [label.text, size_px])
		for letter in label.text:
			_check(label.get_theme_font("font").has_char(letter.unicode_at(0)), "字型有收「%s」" % letter)
	arena.call_next_pitcher(flow)
	var pitcher_name := Arena.get_pitcher_name(flow)
	var title := "第 %d 位%s" % [flow.pitcher_order + 1, pitcher_name]
	_check(shop_face == (arena.get_node("%PitcherFace") as TextureRect).texture, title + "的臉對得上")
	_check(target_text.contains(pitcher_name), title + "的名字對得上：" + target_text)
	_check(target_text.contains(str(flow.get_target_score())), title + "的目標分對得上")
	var is_boss := flow.get_boss() != BossRules.Boss.NONE
	var board := shop.get_node("%NextBoard") as NextBoard
	var wanted_style := NextBoard.BOSS_STYLE if is_boss else NextBoard.PITCHER_STYLE
	_check(board.theme_type_variation == wanted_style, title + "的底色對")
	if pitcher_name not in seen_names:
		seen_names.append(pitcher_name)


func _test_missing_face(shop: Shop) -> void:
	print("（接下來 1 行 ERROR 是故意找不到臉，屬於預期）")
	var board := shop.get_node("%NextBoard") as NextBoard
	board._show_face(BossRules.Boss.NONE, PitcherBody.NO_ALIEN_INDEX)
	_check((shop.get_node("%NextFace") as TextureRect).texture == null, "找不到臉就空著")
