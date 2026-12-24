extends SceneTree
## 火箭球火焰的測試：只有火箭球有火、點火前是火苗點火後噴長、收球和換球種時火跟著收掉。
## 好不好看要用眼睛看，這裡不測。
##
## 執行：Godot --headless --path . --script res://features/batting/rocket_flame_test.gd
## 有任何一條沒過，結束碼是 1。

const BATTING_SCENE: PackedScene = preload("res://features/batting/batting.tscn")
const MIDDLE_CELL: int = 4
# 尾巴第一步只有一個點、不會顯示，所以每一球至少要走兩步。
const EARLY_PROGRESS: float = 0.1
const LATE_PROGRESS: float = 0.7

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	_test_burst_share()
	var batting := BATTING_SCENE.instantiate()
	root.add_child(batting)
	await process_frame
	var field_view := batting.get_node("%FieldView") as FieldView
	var flame := batting.get_node("%BallTail/RocketFlame") as RocketFlame
	for pitch_type: PitchPath.PitchType in PitchPath.PitchType.values():
		_test_pitch(field_view, flame, pitch_type)
	_test_switch_from_rocket(field_view, flame)
	batting.queue_free()
	await process_frame
	print("火箭球火焰測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		print("通過：", description)
		return
	_failure_count += 1
	printerr("沒過：", description)


func _test_burst_share() -> void:
	var ignition := TimingJudge.SWEET_SPOT_PROGRESS * PitchPath.ROCKET_KNOTS[1].x
	_check(is_zero_approx(RocketFlame.calc_burst_share(0.0)), "剛出手只有火苗")
	_check(is_zero_approx(RocketFlame.calc_burst_share(ignition)), "點火那一刻還是火苗")
	_check(
		is_equal_approx(RocketFlame.calc_burst_share(TimingJudge.SWEET_SPOT_PROGRESS), 1.0),
		"到最佳揮擊點之前火焰已經全噴"
	)


func _test_pitch(
	field_view: FieldView, flame: RocketFlame, pitch_type: PitchPath.PitchType
) -> void:
	var is_rocket := pitch_type == PitchPath.PitchType.ROCKET_BALL
	field_view.hide_ball()
	for progress: float in [0.0, EARLY_PROGRESS, LATE_PROGRESS]:
		_show_ball(field_view, pitch_type, progress)
	_check(
		flame.is_visible_in_tree() == is_rocket,
		"第 %d 種球%s" % [pitch_type, "有火焰" if is_rocket else "沒有火焰"]
	)
	field_view.hide_ball()
	_check(not flame.is_visible_in_tree(), "第 %d 種球收掉之後沒有留下火" % pitch_type)


# 上一球是火箭球，下一球換別種，第一步起就不能有火。
func _test_switch_from_rocket(field_view: FieldView, flame: RocketFlame) -> void:
	for progress: float in [0.0, LATE_PROGRESS]:
		_show_ball(field_view, PitchPath.PitchType.ROCKET_BALL, progress)
	_check(flame.is_visible_in_tree(), "換球種之前火箭球有火焰")
	field_view.hide_ball()
	for progress: float in [0.0, EARLY_PROGRESS]:
		_show_ball(field_view, PitchPath.PitchType.FASTBALL, progress)
		_check(not flame.is_visible_in_tree(), "火箭球之後的快速球，過了 %s 沒有火" % progress)


func _show_ball(field_view: FieldView, pitch_type: PitchPath.PitchType, progress: float) -> void:
	var elapsed_sec := PitchPath.calc_elapsed_sec(progress, pitch_type)
	field_view.show_ball_at(elapsed_sec, pitch_type, MIDDLE_CELL)
