class_name MedalWall
extends Control
## 結算頁的成就牆：每個成就一張獎牌，拿到的亮、沒拿到的寫做到多少、最接近的那個加一圈。
## 場景裡的獎牌照 GoalTable.GOAL_TARGETS 的順序排，要做到什麼程度問 RoundGoals，拿過沒有問 SaveStore。

const GOLD_COLOR: Color = Color("ffd91a")
const DIM_TEXT_COLOR: Color = Color(0.8, 0.82, 0.88)
# 還沒拿到的圖示壓暗，一眼看得出是鎖著的。
const LOCKED_ICON_COLOR: Color = Color(0.6, 0.62, 0.84, 0.85)

var _game_flow: GameFlow = null
var _store: SaveStore = null


func is_scene_complete() -> bool:
	if get_child_count() == GoalTable.GOAL_TARGETS.size():
		return true
	push_error("成就牆：獎牌有 %d 個，成就有 %d 個" % [get_child_count(), GoalTable.GOAL_TARGETS.size()])
	return false


# 這一輪已經存好才叫。new_goals 是這一輪才拿到的，先不亮，等 light_new。
func show_round(
	game_flow: GameFlow, store: SaveStore, new_goals: Array[SaveStore.Achievement]
) -> void:
	_game_flow = game_flow
	_store = store
	var nearest_goal := find_nearest_goal()
	for achievement: SaveStore.Achievement in GoalTable.GOAL_TARGETS:
		var has_earned := store.has_achievement(achievement)
		var is_new := new_goals.has(achievement)
		_set_lit(achievement, has_earned and not is_new, is_new)
		_get_part(achievement, "NearRing").visible = achievement == nearest_goal and not has_earned
		var progress_bar := _get_part(achievement, "Locked/Bar") as ProgressBar
		progress_bar.value = RoundGoals.calc_goal_share(achievement, game_flow, store.get_career())


func light_new(achievement: SaveStore.Achievement) -> void:
	_set_lit(achievement, true, true)


func find_nearest_goal() -> SaveStore.Achievement:
	return RoundGoals.find_nearest_goal(_game_flow, _store.get_career(), _store.has_achievement)


func get_medal(achievement: SaveStore.Achievement) -> Control:
	return get_child(RoundGoals.get_wall_slot(achievement)) as Control


# 這一輪才拿到的等一下才亮，亮之前不寫「達成」，亮了掛上「新」。
func _set_lit(achievement: SaveStore.Achievement, is_lit: bool, is_new: bool) -> void:
	var medal_texts := RoundGoals.get_medal_texts(
		achievement, _game_flow, _store.get_career(), is_lit
	)
	for label_name in medal_texts:
		(_get_part(achievement, label_name) as Label).text = medal_texts[label_name]
	_get_part(achievement, "Lit").visible = is_lit
	_get_part(achievement, "Lit/NewCard").visible = is_lit and is_new
	_get_part(achievement, "NewTag").visible = is_lit and is_new
	_get_part(achievement, "Locked").visible = not is_lit
	_get_part(achievement, "Icon").modulate = Color.WHITE if is_lit else LOCKED_ICON_COLOR
	_get_part(achievement, "Name").modulate = Color.WHITE if is_lit else DIM_TEXT_COLOR
	var is_plain := is_new or not is_lit
	_get_part(achievement, "Progress").modulate = Color.WHITE if is_plain else GOLD_COLOR
	_get_part(achievement, "Progress").visible = is_lit or not is_new


func _get_part(achievement: SaveStore.Achievement, part_path: NodePath) -> Control:
	return get_medal(achievement).get_node(part_path) as Control
