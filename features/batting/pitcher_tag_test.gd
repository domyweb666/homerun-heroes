extends SceneTree
## 投手小名牌的測試：一般投手寫對招牌球和頭像，王牌換成規則，換回一般投手時規則要收掉，字不能超出牌子。
##
## 執行：Godot --headless --path . --script res://features/batting/pitcher_tag_test.gd
## 有任何一條沒過，結束碼是 1。

# 名單寫死來對，順序故意讓一般投手接在王牌後面。
const SIGNATURE_NAMES: Dictionary[int, String] = {
	0: "普通球",
	1: "變速球",
	3: "蝴蝶球",
	4: "螺旋球",
	6: "分身球",
	7: "急停球",
	9: "隱身球",
}
const BOSS_ORDERS: Array[int] = [2, 5, 8]
const BOSS_ROLL_COUNT: int = 20
const CHAMPION_ORDER: int = 11
# 冠軍投完這麼多球之後，牌子上該寫哪條規則。
const CHAMPION_RULES: Dictionary[int, String] = {
	0: "一壘安打不算",
	2: "一壘安打不算",
	3: "每一球都是特殊球",
	6: "輪流封住你一張卡",
	9: "一壘安打不算",
}

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	var scene := (load("res://features/batting/batting.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await physics_frame
	(scene.get_node("%StartScreen/%StartButton") as Button).pressed.emit()
	var arena := scene.get_node("%Arena") as Arena
	var tag := arena.get_node("%PitcherTag") as PitcherTag
	_test_pitchers(arena, tag)
	_test_champion(arena, tag)
	await _test_text_fits(tag)
	scene.free()
	print("投手小名牌測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_failure_count += 1
	print("沒過：" + description)


func _test_pitchers(arena: Arena, tag: PitcherTag) -> void:
	_check(tag.visible, "按了開始第一位就上場，小名牌亮著")
	var signature_label := tag.get_node("%TagSignatureLabel") as Label
	var signature_box := tag.get_node("%SignatureBox") as Control
	var rule_label := tag.get_node("%TagRuleLabel") as Label
	var tag_face := tag.get_node("%TagFace") as TextureRect
	var card_face := arena.get_node("%PitcherFace") as TextureRect
	for boss_order in BOSS_ORDERS:
		for boss_roll in BOSS_ROLL_COUNT:
			var flow := _make_flow(boss_order, boss_roll)
			arena.introduce(flow)
			var title := "第 %d 位的「%s」" % [boss_order + 1, Arena.get_pitcher_name(flow)]
			var right_rule := BossRules.EFFECTS[flow.get_boss()]
			_check(rule_label.visible and _read_rule(tag) == right_rule, title + "寫規則")
			_check(not signature_box.visible, title + "不擺頭像和招牌球")
			_check(tag.theme_type_variation == PitcherTag.BOSS_STYLE, title + "是紅底")
	for pitcher_order in SIGNATURE_NAMES:
		arena.introduce(_make_flow(pitcher_order, 0))
		var title := "第 %d 位" % (pitcher_order + 1)
		_check(tag.is_visible_in_tree() and signature_box.visible, title + "看得到招牌球")
		_check(signature_label.text == SIGNATURE_NAMES[pitcher_order], title + "的招牌球對")
		_check(not rule_label.visible, title + "沒有留著王牌的規則")
		_check(tag.theme_type_variation == PitcherTag.PITCHER_STYLE, title + "是藍底")
		_check(tag_face.texture == card_face.texture, title + "的頭像跟亮卡同一張")
		_check(tag_face.modulate == card_face.modulate, title + "的頭像跟亮卡同一個顏色")


func _test_champion(arena: Arena, tag: PitcherTag) -> void:
	var flow := _make_flow(CHAMPION_ORDER, 0)
	arena.introduce(flow)
	for thrown_count in CHAMPION_RULES:
		flow.pitcher_pitch_count = thrown_count
		arena.show_progress(flow)
		var right_rule := CHAMPION_RULES[thrown_count]
		_check(_read_rule(tag) == right_rule, "冠軍投完 %d 球寫「%s」" % [thrown_count, right_rule])


func _test_text_fits(tag: PitcherTag) -> void:
	var rule_label := tag.get_node("%TagRuleLabel") as Label
	var room_px := rule_label.size
	for rule: BossRules.Boss in BossRules.EFFECTS:
		tag.show_rule(rule)
		await process_frame
		_check(_read_rule(tag) == BossRules.EFFECTS[rule], "「%s」跟規則表一樣" % _read_rule(tag))
		var need_px := rule_label.get_minimum_size()
		var is_fitting := need_px.x <= room_px.x and need_px.y <= room_px.y
		_check(is_fitting, "「%s」放得進牌子（要 %s）" % [_read_rule(tag), need_px])
	var signature_label := tag.get_node("%TagSignatureLabel") as Label
	var font := signature_label.get_theme_font("font")
	var font_size_px := signature_label.get_theme_font_size("font_size")
	for type_text: String in BattingHud.PITCH_TYPE_TEXTS.values():
		var align := HORIZONTAL_ALIGNMENT_LEFT
		var width_px := font.get_string_size(type_text, align, -1.0, font_size_px).x
		_check(width_px <= signature_label.size.x, "「%s」放得進牌子" % type_text)
	for letter in (tag.get_node("SignatureBox/TagTitle") as Label).text:
		_check(BigWord.FONT.has_char(letter.unicode_at(0)), "海報字型有收「%s」" % letter)


# 斷行只是排版，拿掉再跟規則表對。
func _read_rule(tag: PitcherTag) -> String:
	return (tag.get_node("%TagRuleLabel") as Label).text.replace("\n", "")


func _make_flow(pitcher_order: int, boss_roll: int) -> GameFlow:
	var flow := GameFlow.new()
	flow.pitcher_order = pitcher_order
	flow.boss_roll = boss_roll
	return flow
