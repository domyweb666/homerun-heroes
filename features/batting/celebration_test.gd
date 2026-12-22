extends SceneTree
## 看板小字顯示哪幾則、慶祝排得進那段時間、連轟幾支對到哪一級、打中的定格和震動有沒有照價值分級的測試，不開視窗就能跑。
##
## 執行：Godot --headless --path . --script res://features/batting/celebration_test.gd
## 有任何一條沒過，結束碼是 1。

# [分數, 最高分, 第幾球, 連轟, 預期輪流出現的小字]
const NOTE_SCENARIOS: Array[Array] = [
	[0, 0, 1, 0, ["第 1 球"]],
	[0, 0, 0, 0, []],
	[0, 12, 1, 0, ["最高分 12", "再 13 分破紀錄", "第 1 球"]],
	[11, 12, 8, 0, ["最高分 12", "再 2 分破紀錄", "第 8 球"]],
	[12, 12, 9, 0, ["最高分 12", "再 1 分破紀錄", "第 9 球"]],
	[13, 12, 10, 0, ["最高分 13", "第 10 球"]],
	[13, 12, 0, 0, ["最高分 13"]],
	[6, 12, 4, 2, ["連轟 2"]],
	[99, 12, 40, 11, ["連轟 11"]],
]
# [連到第幾支, 預期哪一級, 預期的大字]，0 級不演。
const COMBO_SCENARIOS: Array[Array] = [
	[-1, 0, ""],
	[0, 0, ""],
	[1, 0, ""],
	[2, 2, "雙響砲！"],
	[3, 3, "三連轟！"],
	[4, 4, "四連轟！"],
	[5, 5, "五連轟！"],
	[6, 6, "擋不住了！"],
	[7, 7, "接管比賽！"],
	[8, 8, "全壘打之神！"],
	[9, 8, "全壘打之神！"],
	[50, 8, "全壘打之神！"],
]
const COMBO_MAX_CHECKED: int = 30

var _passed_count: int = 0
var _failed_count: int = 0


func _initialize() -> void:
	for scenario: Array in NOTE_SCENARIOS:
		var notes := Celebration.calc_notes(scenario[0], scenario[1], scenario[2], scenario[3])
		_check(Array(notes) == scenario[4], "小字 %s 算出 %s" % [scenario, notes])
	for scenario: Array in COMBO_SCENARIOS:
		var level := ComboShow.calc_level(scenario[0])
		var message: String = ComboShow.MESSAGES.get(level, "")
		_check(
			level == scenario[1] and message == scenario[2],
			"連轟 %s 算出 %d 級「%s」" % [scenario, level, message]
		)
	for level in range(GameFlow.COMBO_START_STREAK, ComboShow.MAX_COMBO + 1):
		var is_listed := ComboShow.COLORS.has(level) and ComboShow.FONT_SIZES_PX.has(level)
		_check(is_listed, "第 %d 級少了顏色或字級" % level)
	_test_times()
	_test_combo_grows()
	_test_hit_grades()
	print("慶祝測試：通過 %d 條，沒過 %d 條" % [_passed_count, _failed_count])
	quit(0 if _failed_count == 0 else 1)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_passed_count += 1
		return
	_failed_count += 1
	print("沒過：%s" % description)


func _test_times() -> void:
	for beat in range(Fireworks.BEAT_COUNT):
		var life_sec := Fireworks.calc_life_sec(beat)
		var end_sec := Fireworks.INTERVAL_SEC * beat + life_sec
		_check(end_sec <= Celebration.HOME_RUN_SEC, "第 %d 拍煙火演到 %.2f 秒" % [beat, end_sec])
		_check(life_sec >= Fireworks.MIN_LIFE_SEC, "第 %d 拍煙火只亮 %.2f 秒" % [beat, life_sec])
	var combo_sec := ComboShow.LEAVE_AT_SEC + ComboShow.LEAVE_SEC
	_check(combo_sec <= Celebration.HOME_RUN_SEC, "連轟大字演 %.2f 秒，超過慶祝" % combo_sec)
	_check(BattingCamera.MAX_SHAKE_SEC < Celebration.HOME_RUN_SEC, "鏡頭震得比慶祝久")


# 連越多支越盛大、不倒退，而且都有上限。
func _test_combo_grows() -> void:
	for combo_count in range(GameFlow.COMBO_START_STREAK, COMBO_MAX_CHECKED):
		var next_combo := combo_count + 1
		var shake_deg := BattingCamera.calc_shake_deg(next_combo)
		_check(
			(
				shake_deg >= BattingCamera.calc_shake_deg(combo_count)
				and shake_deg <= BattingCamera.MAX_SHAKE_DEG
			),
			"第 %d 支震 %.2f 度" % [next_combo, shake_deg]
		)
		var pitch_scale := BattingSound.calc_combo_pitch_scale(next_combo)
		_check(
			(
				pitch_scale >= BattingSound.calc_combo_pitch_scale(combo_count)
				and pitch_scale <= BattingSound.MAX_COMBO_PITCH_SCALE
			),
			"第 %d 支音高 %.2f" % [next_combo, pitch_scale]
		)
		var power := ComboShow.calc_power(next_combo)
		_check(
			power >= ComboShow.calc_power(combo_count) and power <= 1.0,
			"第 %d 支盛大程度 %.2f" % [next_combo, power]
		)
	_check(Fireworks.calc_extra_count(0) == 0, "沒連轟不該有加放的煙火")
	for level in range(GameFlow.COMBO_START_STREAK, ComboShow.MAX_COMBO):
		var extra_count := Fireworks.calc_extra_count(level)
		_check(
			extra_count > 0 and extra_count < Fireworks.calc_extra_count(level + 1),
			"第 %d 支加放 %d 發，下一支要更多" % [level, extra_count]
		)
	_check(BattingSound.calc_combo_pitch_scale(2) == 1.0, "第 2 支的音高要是原本的")


# 一壘安打、二壘安打、全壘打：定格越來越久，打中那一下震得越來越大、越來越久。
func _test_hit_grades() -> void:
	var grades: Array[TimingJudge.SwingResult] = [
		TimingJudge.SwingResult.SINGLE,
		TimingJudge.SwingResult.DOUBLE,
		TimingJudge.SwingResult.HOME_RUN,
	]
	for grade_index in range(grades.size() - 1):
		var low := grades[grade_index]
		var high := grades[grade_index + 1]
		_check(
			(
				HitEffects.get_stop_sec(low) > 0.0
				and HitEffects.get_stop_sec(low) < HitEffects.get_stop_sec(high)
			),
			"定格：結果 %d 要比結果 %d 短" % [low, high]
		)
		_check(
			BattingCamera.SHAKE_SCALES[low] < BattingCamera.SHAKE_SCALES[high],
			"震動幅度：結果 %d 要比結果 %d 小" % [low, high]
		)
		_check(
			BattingCamera.SHAKE_STEP_SECS[low] < BattingCamera.SHAKE_STEP_SECS[high],
			"震動時間：結果 %d 要比結果 %d 短" % [low, high]
		)
	var squeeze_sec := HitEffects.get_stop_sec(grades[2]) - BattingCamera.CONTACT_ZOOM_SEC
	_check(squeeze_sec > 0.0, "全壘打定格要比鏡頭第一段推近久，第二段才有時間擠")
