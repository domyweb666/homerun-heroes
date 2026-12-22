extends SceneTree
## SkyTargets 純計算那幾個函式的測試，不開視窗就能跑。
##
## 執行：Godot --headless --path . --script res://features/batting/sky_targets_test.gd
## 有任何一條沒過，結束碼是 1。

# 下面是多米定的分數，測試自己寫一份，不借用被測腳本的常數來對答案。
const EXPECTED_SCORES: Dictionary[String, int] = {"小鳥": 2, "熱氣球": 3, "飛機": 5, "UFO": 10, "流星": 15}
const EYE_M: Vector3 = Vector3(0.0, 1.0, 5.0)
const PLANE_Z_M: float = -160.0

var _pass_count: int = 0
var _fail_count: int = 0


func _initialize() -> void:
	_test_tables()
	_test_seen_point()
	_test_touching()
	_test_rise()
	print("SkyTargets：通過 %d 條，沒過 %d 條" % [_pass_count, _fail_count])
	quit(1 if _fail_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_fail_count += 1
	print("沒過：%s" % description)


func _test_tables() -> void:
	var kind_count := SkyTargets.TargetKind.size()
	_check(kind_count == EXPECTED_SCORES.size(), "一共五種")
	var tables: Array[Array] = [
		SkyTargets.TARGET_NAMES,
		SkyTargets.BONUS_SCORES,
		SkyTargets.APPEAR_WEIGHTS,
		SkyTargets.CROSS_SECS,
		SkyTargets.CLIMB_SLOPES,
		SkyTargets.BOB_HEIGHTS_M,
		SkyTargets.LEAN_DEGS,
		SkyTargets.POSES_PER_SEC,
		SkyTargets.HIT_CENTERS_PX,
		SkyTargets.HIT_HALF_SIZES_PX,
		SkyTargets.DEBRIS_COLORS,
	]
	for table_index in range(tables.size()):
		_check(tables[table_index].size() == kind_count, "第 %d 張表要有五格" % table_index)
	for kind in range(kind_count):
		var target_name := SkyTargets.TARGET_NAMES[kind]
		_check(
			SkyTargets.BONUS_SCORES[kind] == EXPECTED_SCORES.get(target_name, 0),
			"%s 的分數" % target_name
		)
		_check(absf(SkyTargets.CROSS_SECS[kind] - 1.0) <= 0.2, "%s 大約 1 秒飛過畫面" % target_name)
	var bird_weight := SkyTargets.APPEAR_WEIGHTS[SkyTargets.TargetKind.BIRD]
	for rare_kind: SkyTargets.TargetKind in [
		SkyTargets.TargetKind.UFO, SkyTargets.TargetKind.METEOR
	]:
		_check(
			SkyTargets.APPEAR_WEIGHTS[rare_kind] * 5.0 < bird_weight,
			"%s 比小鳥少見很多" % SkyTargets.TARGET_NAMES[rare_kind]
		)


func _test_seen_point() -> void:
	var halfway_m := EYE_M.lerp(Vector3(20.0, 35.0, PLANE_Z_M), 0.5)
	var seen_m := SkyTargets.calc_seen_point_m(EYE_M, halfway_m, PLANE_Z_M)
	_check(seen_m.is_equal_approx(Vector3(20.0, 35.0, PLANE_Z_M)), "球在半路，順著視線投到平面上")
	var on_plane_m := Vector3(-7.0, 30.0, PLANE_Z_M)
	seen_m = SkyTargets.calc_seen_point_m(EYE_M, on_plane_m, PLANE_Z_M)
	_check(seen_m.is_equal_approx(on_plane_m), "球已經在平面上，位置不變")
	for ball_z_m: float in [EYE_M.z, EYE_M.z + 1.0]:
		seen_m = SkyTargets.calc_seen_point_m(EYE_M, Vector3(0.0, 1.0, ball_z_m), PLANE_Z_M)
		_check(not seen_m.is_finite(), "球不在鏡頭前面（z = %.0f）沒有這一點" % ball_z_m)


func _test_touching() -> void:
	for kind_index in range(SkyTargets.TargetKind.size()):
		var kind := kind_index as SkyTargets.TargetKind
		var target_name := SkyTargets.TARGET_NAMES[kind]
		var center_px := SkyTargets.HIT_CENTERS_PX[kind]
		var half_size_px := SkyTargets.HIT_HALF_SIZES_PX[kind]
		_check(SkyTargets.is_touching(kind, center_px), "%s：正中間算碰到" % target_name)
		for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			var edge_px := half_size_px * direction
			_check(
				SkyTargets.is_touching(kind, center_px + edge_px * 0.95), "%s：邊緣內算" % target_name
			)
			_check(
				not SkyTargets.is_touching(kind, center_px + edge_px * 1.05),
				"%s：邊緣外不算" % target_name
			)
		_check(
			not SkyTargets.is_touching(kind, center_px + half_size_px * 0.8),
			"%s：範圍是橢圓，角落不算" % target_name
		)
		_check(not SkyTargets.is_touching(kind, Vector2(INF, 0.0)), "%s：沒有位置不算碰到" % target_name)


func _test_rise() -> void:
	for kind_index in range(SkyTargets.TargetKind.size()):
		var kind := kind_index as SkyTargets.TargetKind
		_check(
			is_zero_approx(SkyTargets.calc_rise_m(kind, 0.0, 0.0)),
			"%s：飛到正中間就是中心高度" % SkyTargets.TARGET_NAMES[kind]
		)
	var meteor := SkyTargets.TargetKind.METEOR
	_check(
		(
			SkyTargets.calc_rise_m(meteor, -20.0, 0.3) > 0.0
			and SkyTargets.calc_rise_m(meteor, 20.0, 0.7) < 0.0
		),
		"流星從高處往下掉"
	)
