extends SceneTree
## PitchPath 落點的測試：只投好球帶九格。不開視窗就能跑。
##
## 執行：Godot --headless --path . --script res://features/batting/pitch_path_zone_test.gd
## 有任何一條沒過，結束碼是 1。

# 多米 2026-12-20 定：投手只投好球帶內。測試自己寫一份，不借用被測模組的常數來對答案。
const EXPECTED_CELL_COUNT: int = 9
const CELL_ROLL_SCAN_COUNT: int = 90

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	_test_cells()
	_test_chances()
	print("PitchPath 落點測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		print("通過：", description)
		return
	_failure_count += 1
	printerr("沒過：", description)


func _test_cells() -> void:
	_check(PitchPath.STRIKE_ZONE_CELL_COUNT == EXPECTED_CELL_COUNT, "落點是 3x3 共 9 格")
	_check(PitchPath.is_valid_cell(0), "0 是合法格子")
	_check(PitchPath.is_valid_cell(EXPECTED_CELL_COUNT - 1), "8 是合法格子")
	_check(not PitchPath.is_valid_cell(-1), "-1 不是合法格子")
	_check(not PitchPath.is_valid_cell(EXPECTED_CELL_COUNT), "9 不是合法格子")


func _test_chances() -> void:
	var cell_hit_counts: Array[int] = []
	cell_hit_counts.resize(EXPECTED_CELL_COUNT)
	cell_hit_counts.fill(0)
	var is_all_valid := true
	var is_same_every_time := true
	for cell_roll in range(-CELL_ROLL_SCAN_COUNT, CELL_ROLL_SCAN_COUNT):
		var cell := PitchPath.calc_target_cell(cell_roll)
		if cell != PitchPath.calc_target_cell(cell_roll):
			is_same_every_time = false
		if cell < 0 or cell >= EXPECTED_CELL_COUNT:
			is_all_valid = false
			continue
		cell_hit_counts[cell] += 1
	_check(is_all_valid, "負的、零、正的擲數都換到好球帶裡的格子")
	_check(is_same_every_time, "同樣的擲數問兩次，格子一模一樣")
	_check(
		cell_hit_counts.min() == cell_hit_counts.max() and cell_hit_counts.min() > 0, "九格都投得到，機會一樣"
	)
	_check(PitchPath.is_valid_cell(PitchPath.calc_target_cell(randi())), "Godot 亂數擲出來的大數字也換得到格子")
