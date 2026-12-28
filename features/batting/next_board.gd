class_name NextBoard
extends Panel
## 商店上面那塊牌子：下一位投手是誰、長怎樣、會什麼、要幾分，最下面一行提醒王牌。
## 臉一定是下一位上場的那個人。以前放的是三位之後才會碰到的王牌，跟上場的人對不起來（多米 2026-12-28）。

const TARGET_FORMAT: String = "第 %d 位 %s 要拿 %d 分"
const SIGNATURE_FORMAT: String = "招牌球：%s"
const RULE_FORMAT: String = "規則：%s"
const BOSS_NAME_FORMAT: String = "王牌%s"
const LATER_BOSS_FORMAT: String = "第 %d 位王牌：%s"
const BOSS_MONEY_FORMAT: String = "王牌有特別規則，打贏多領 %d 元"
# 跟打擊時的小名牌同一套：一般投手藍底，王牌紅底。
const PITCHER_STYLE: StringName = &"NavyPanel"
const BOSS_STYLE: StringName = &"RedPanel"
const TARGET_SIZE_PX: int = 50
const LINE_SIZE_PX: int = 42

@onready var _next_face: TextureRect = %NextFace
@onready var _target_label: Label = %TargetLabel
@onready var _skill_label: Label = %SkillLabel
@onready var _boss_hint_label: Label = %BossHintLabel


func is_scene_complete() -> bool:
	return not [_next_face, _target_label, _skill_label, _boss_hint_label].has(null)


# inning_boss 是接下來會碰到的那位王牌，可能就是下一位，也可能還要再打贏一兩位。
func show_next_pitcher(next_order: int, inning_boss: BossRules.Boss) -> void:
	var is_boss := BossRules.is_boss_order(next_order)
	var next_boss := inning_boss if is_boss else BossRules.Boss.NONE
	_show_face(next_boss, Arena.find_alien_index(next_boss, next_order))
	theme_type_variation = BOSS_STYLE if is_boss else PITCHER_STYLE
	var pitcher_name := Arena.find_pitcher_name(next_boss, next_order)
	var signature_type := BossRules.get_signature_type(next_boss, next_order)
	var skill_text := SIGNATURE_FORMAT % BattingHud.PITCH_TYPE_TEXTS[signature_type]
	var boss_number := (BossRules.calc_inning(next_order) + 1) * BossRules.PITCHERS_PER_INNING
	var boss_text := LATER_BOSS_FORMAT % [boss_number, BossRules.EFFECTS[inning_boss]]
	if is_boss:
		pitcher_name = BOSS_NAME_FORMAT % pitcher_name
		skill_text = RULE_FORMAT % BossRules.EFFECTS[next_boss]
		boss_text = BOSS_MONEY_FORMAT % PitcherTargets.BOSS_MONEY
	var target_score := PitcherTargets.calc_target_score(next_order)
	var target_text := TARGET_FORMAT % [next_order + 1, pitcher_name, target_score]
	BattingHud.fit_text(_target_label, target_text, TARGET_SIZE_PX)
	BattingHud.fit_text(_skill_label, skill_text, LINE_SIZE_PX)
	BattingHud.fit_text(_boss_hint_label, boss_text, LINE_SIZE_PX)


# 找不到就空著，不留上一位的臉。
func _show_face(boss: BossRules.Boss, alien_index: int) -> void:
	_next_face.texture = PitcherBody.get_own_face(boss, alien_index)
	if _next_face.texture == null:
		push_error("商店：下一位投手沒有大頭像，那一格空著（王牌 %d、外星人 %d）" % [boss, alien_index])
