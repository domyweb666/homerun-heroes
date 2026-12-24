extends SceneTree
## BossRules 的測試：每位投手會哪些球、招牌球是什麼。挑哪一種在 pitch_brain_test.gd，抽王牌和牽制在 boss_pick_test.gd。
##
## 執行：Godot --headless --path . --script res://features/batting/boss_rules_test.gd
## 有任何一條沒過，結束碼是 1。

# 下面是多米定的規則，測試自己寫一份，不借用被測模組的常數來對答案。
const LATE_BOSS_ORDERS: Array[int] = [5, 8, 14, 17, 20, 26]
const CHAMPION_ORDERS: Array[int] = [11, 23]
const SIGNATURES: Dictionary[BossRules.Boss, PitchPath.PitchType] = {
	BossRules.Boss.IRON_WALL: PitchPath.PitchType.LOB_BALL,
	BossRules.Boss.QUICK: PitchPath.PitchType.ROCKET_BALL,
	BossRules.Boss.SEALER: PitchPath.PitchType.BOOMERANG_BALL,
	BossRules.Boss.MAGICIAN: PitchPath.PitchType.LIGHTNING_BALL,
	BossRules.Boss.PICKOFF: PitchPath.PitchType.BOUNCE_BALL,
}
const FIRST_SPECIAL: int = 4
const FIRST_NEW_BALL: int = 9
const ALL_TYPE_COUNT: int = 14
# 外星人的招牌球，從第 4 位起跳過王牌輪流。
const ALIEN_SIGNATURES: Array[int] = [4, 5, 6, 7, 8]

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	_test_first_inning_pitches()
	_test_signatures()
	_test_champion()
	_test_regular_pitchers()
	print("BossRules 測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_failure_count += 1
	print("沒過：" + description)


# 從第 from_type 種到第 to_type 種之前都會，不在裡面的招牌球排最後（-1 是沒有招牌球）。
func _make_types(from_type: int, to_type: int, signature: int = -1) -> Array:
	var expected: Array = range(from_type, to_type)
	if signature >= 0 and not expected.has(signature):
		expected.append(signature)
	return expected


func _is_known(rule: BossRules.Boss, pitcher_order: int, expected: Array) -> bool:
	return Array(BossRules.find_known_types(rule, pitcher_order)) == expected


# 前面出場過幾位外星人就會幾種特殊球。
func _calc_known_end(pitcher_order: int) -> int:
	return FIRST_SPECIAL + clampi(pitcher_order - floori(pitcher_order / 3.0) - 2, 0, 5)


# 第一局的王牌照舊：普通球，魔術師是原本的五種特殊球，一顆新球都沒有，也沒有招牌球。
func _test_first_inning_pitches() -> void:
	for boss: BossRules.Boss in SIGNATURES:
		var expected := _make_types(0, FIRST_SPECIAL)
		if boss == BossRules.Boss.MAGICIAN:
			expected = _make_types(FIRST_SPECIAL, FIRST_NEW_BALL)
		_check(_is_known(boss, 2, expected), "第一局的%s會的球照舊" % BossRules.NAMES[boss])
		_check(not BossRules.has_boss_signature(boss, 2), "第一局的%s不說招牌球" % BossRules.NAMES[boss])
		_check(not BossRules.has_signature(boss, 2), "第一局的%s沒有招牌球" % BossRules.NAMES[boss])


# 魔術師會的是十種特殊球，別人會的是普通球加前面出場過的，再加自己的招牌球。
func _test_signatures() -> void:
	for boss: BossRules.Boss in SIGNATURES:
		var signature := SIGNATURES[boss]
		for pitcher_order in LATE_BOSS_ORDERS:
			var title := "第 %d 位%s" % [pitcher_order + 1, BossRules.NAMES[boss]]
			_check(BossRules.has_boss_signature(boss, pitcher_order), title + "有招牌球")
			_check(BossRules.has_signature(boss, pitcher_order), title + "真的會投招牌球")
			var shown_type := BossRules.get_signature_type(boss, pitcher_order)
			_check(shown_type == signature, title + "介紹卡寫的招牌球對")
			var expected := _make_types(0, _calc_known_end(pitcher_order), signature)
			if boss == BossRules.Boss.MAGICIAN:
				expected = _make_types(FIRST_SPECIAL, ALL_TYPE_COUNT)
			_check(_is_known(boss, pitcher_order, expected), title + "會的球對")


# 冠軍輪到魔術師的規則會十種，輪到別人的規則照舊，誰的招牌球都沒有。
func _test_champion() -> void:
	for pitcher_order in CHAMPION_ORDERS:
		for thrown_count in 12:
			var rule := BossRules.calc_rule(BossRules.Boss.CHAMPION, thrown_count)
			var is_magician := rule == BossRules.Boss.MAGICIAN
			_check(is_magician == (thrown_count in [3, 4, 5]), "冠軍第 4 到 6 球是魔術師的規則")
			var expected := _make_types(0, _calc_known_end(pitcher_order))
			if is_magician:
				expected = _make_types(FIRST_SPECIAL, ALL_TYPE_COUNT)
			var is_right := _is_known(rule, pitcher_order, expected)
			_check(is_right, "冠軍第 %d 球會的球對" % (thrown_count + 1))
			_check(not BossRules.has_signature(rule, pitcher_order), "冠軍沒有招牌球")
		var boss := BossRules.Boss.CHAMPION
		_check(not BossRules.has_boss_signature(boss, pitcher_order), "冠軍不說招牌球")


# 終結者和外星人：會的球照原本的規則，終結者沒有招牌球。
func _test_regular_pitchers() -> void:
	for pitcher_order in 36:
		if pitcher_order % 3 == 2:
			continue
		var regular_count := pitcher_order - floori(pitcher_order / 3.0)
		var signature := PitchPath.PitchType.CHANGEUP as int
		if regular_count >= 2:
			signature = ALIEN_SIGNATURES[(regular_count - 2) % ALIEN_SIGNATURES.size()]
		var boss := BossRules.Boss.NONE
		var expected := _make_types(0, _calc_known_end(pitcher_order), signature)
		if pitcher_order == 0:
			expected = _make_types(0, FIRST_SPECIAL)
		var title := "第 %d 位" % (pitcher_order + 1)
		_check(_is_known(boss, pitcher_order, expected), title + "會的球照舊")
		var is_signed := BossRules.has_signature(boss, pitcher_order)
		_check(is_signed == (pitcher_order > 0), title + "有沒有招牌球照舊")
