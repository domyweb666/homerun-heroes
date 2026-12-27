class_name NextBoard
extends Panel
## 商店上面那塊牌子：這一局的王牌是誰、長怎樣、有什麼規則，下一位投手要幾分。

const BOSS_FORMAT: String = "第 %d 局的王牌：%s"
const TARGET_FORMAT: String = "第 %d 位投手要拿 %d 分"
const BOSS_TARGET_FORMAT: String = "下一位就是王牌！要拿 %d 分"
const TARGET_SIZE_PX: int = 50

@onready var _boss_face: TextureRect = %BossFace
@onready var _boss_label: Label = %BossLabel
@onready var _boss_rule_label: Label = %BossRuleLabel
@onready var _target_label: Label = %TargetLabel


func is_scene_complete() -> bool:
	return not [_boss_face, _boss_label, _boss_rule_label, _target_label].has(null)


func show_next_pitcher(next_order: int, boss: BossRules.Boss) -> void:
	_show_face(boss)
	_boss_label.text = BOSS_FORMAT % [BossRules.calc_inning(next_order) + 1, BossRules.NAMES[boss]]
	_boss_rule_label.text = BossRules.EFFECTS[boss]
	var target_score := PitcherTargets.calc_target_score(next_order)
	var target_text := TARGET_FORMAT % [next_order + 1, target_score]
	if BossRules.is_boss_order(next_order):
		target_text = BOSS_TARGET_FORMAT % target_score
	BattingHud.fit_text(_target_label, target_text, TARGET_SIZE_PX)


# 找不到就空著，不留上一位的臉。
func _show_face(boss: BossRules.Boss) -> void:
	_boss_face.texture = PitcherBody.get_own_face(boss, PitcherBody.NO_ALIEN_INDEX)
	if _boss_face.texture == null:
		push_error("商店：王牌 %d 沒有大頭像，那一格空著" % boss)
