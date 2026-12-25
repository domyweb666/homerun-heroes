class_name PitcherTag
extends Panel
## 投手小名牌：錢的下面那一格。一般投手擺大頭像和招牌球，王牌換成紅底寫規則。
## 只管畫。誰上場、招牌球是什麼、現在照哪條規則，都由 Arena 傳進來。

const PITCHER_STYLE: StringName = &"NavyPanel"
const BOSS_STYLE: StringName = &"RedPanel"
# 牌子窄，自動換行會剩一個字單獨一行，所以自己斷。字跟 BossRules.EFFECTS 是同一套，pitcher_tag_test.gd 會對。
const RULE_LINES: Dictionary[BossRules.Boss, String] = {
	BossRules.Boss.IRON_WALL: "一壘安打\n不算",
	BossRules.Boss.QUICK: "只投 7 球",
	BossRules.Boss.MAGICIAN: "每一球都是\n特殊球",
	BossRules.Boss.SEALER: "輪流封住你\n一張卡",
	BossRules.Boss.CHAMPION: "每 3 球\n換一種規則",
	BossRules.Boss.PICKOFF: "每 2 球牽制掉\n最前面的跑者",
}

@onready var _signature_box: Control = %SignatureBox
@onready var _tag_face: TextureRect = %TagFace
@onready var _tag_signature_label: Label = %TagSignatureLabel
@onready var _tag_rule_label: Label = %TagRuleLabel


func is_scene_complete() -> bool:
	var required_nodes: Array[Node] = [_signature_box, _tag_face]
	required_nodes.append_array([_tag_signature_label, _tag_rule_label])
	if required_nodes.has(null):
		push_error("投手小名牌：場景裡少了節點（null 的那個）：%s" % [required_nodes])
		return false
	return true


# 換投手時叫一次。第一位上場前沒有東西可以寫，整塊先藏著。
func show_pitcher(face: Texture2D, face_color: Color, signature_name: String) -> void:
	_tag_face.texture = face
	_tag_face.modulate = face_color
	_tag_signature_label.text = signature_name
	visible = true


# 每一球都會叫，冠軍的規則會中途換。沒有規則就露出大頭像和招牌球。
func show_rule(rule: BossRules.Boss) -> void:
	var has_rule := rule != BossRules.Boss.NONE
	theme_type_variation = BOSS_STYLE if has_rule else PITCHER_STYLE
	_signature_box.visible = not has_rule
	_tag_rule_label.visible = has_rule
	_tag_rule_label.text = RULE_LINES[rule] if has_rule else ""
