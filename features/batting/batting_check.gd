class_name BattingCheck
extends RefCounted
## 打擊畫面開場前的檢查：節點有沒有少、每一塊自己備齊沒有、投手和打者的動作在不在。
## 只回答齊不齊，不動任何東西。2026-12-28 從 batting.gd 拆出來的，那邊 300 行滿了。

const BATTING_SCRIPT: GDScript = preload("res://features/batting/batting.gd")


# parts 是打擊畫面自己抓好的節點，少了哪個就是 null。
static func has_all_nodes(parts: Array[Node]) -> bool:
	if parts.any(func(node: Node) -> bool: return node == null):
		push_error("打擊畫面：場景裡少了節點（null 的那個）：%s" % [parts])
		return false
	return parts.all(_is_part_complete)


# 每一塊的 is_scene_complete 沒有共同的型別，照型別一個一個問。
static func _is_part_complete(part: Node) -> bool:
	return (
		_is_show_complete(part)
		and (not part is BattingHud or (part as BattingHud).is_scene_complete())
		and (not part is FieldView or (part as FieldView).is_scene_complete())
		and (not part is Arena or (part as Arena).is_scene_complete())
		and (not part is Shop or (part as Shop).is_scene_complete())
	)


static func _is_show_complete(part: Node) -> bool:
	return (
		(not part is HitEffects or (part as HitEffects).is_scene_complete())
		and (not part is HitFlight or (part as HitFlight).is_scene_complete())
		and (not part is Celebration or (part as Celebration).is_scene_complete())
		and (not part is BattingSound or (part as BattingSound).is_scene_complete())
	)


# 投球動作要長到撐得到出手那一秒。
static func has_all_actions(
	pitcher_animation: AnimationPlayer, batter_animation: AnimationPlayer
) -> bool:
	var release_sec: float = BATTING_SCRIPT.PITCHER_RELEASE_SEC
	return (
		BatterSwitch.has_animation(pitcher_animation, FieldView.IDLE_ANIMATION)
		and BatterSwitch.has_animation(
			pitcher_animation, BATTING_SCRIPT.THROW_ANIMATION, release_sec
		)
		and BatterSwitch.has_reactions(pitcher_animation)
		and BatterSwitch.has_animation(batter_animation, BATTING_SCRIPT.READY_ANIMATION)
		and BatterSwitch.has_animation(batter_animation, BATTING_SCRIPT.LOAD_ANIMATION)
		and BatterSwitch.has_animation(batter_animation, BATTING_SCRIPT.SWING_ANIMATION)
		and BatterSwitch.has_animation(batter_animation, BATTING_SCRIPT.CHEER_ANIMATION)
	)
