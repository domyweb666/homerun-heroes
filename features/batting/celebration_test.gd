extends SceneTree
## 看板小字顯示哪幾則、慶祝排得進那段時間、連轟幾支對到哪一級、打中的定格和震動有沒有照價值分級、牽制王抓到人看板閃不閃字、全壘打的燈和每局的天色的測試，不開視窗就能跑。
##
## 執行：Godot --headless --path . --script res://features/batting/celebration_test.gd
## 有任何一條沒過，結束碼是 1。

# [分數, 最高分, 第幾球, 連轟, 預期輪流出現的小字]
const NOTE_SCENARIOS: Array[Array] = [
	[0, 0, 1, 0, ["第 1 球"]],
	[0, 0, 0, 0, []],
	[0, 12, 1, 0, ["最高分 12", "還差 13 分", "第 1 球"]],
	[11, 12, 8, 0, ["最高分 12", "還差 2 分", "第 8 球"]],
	[12, 12, 9, 0, ["最高分 12", "還差 1 分", "第 9 球"]],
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
const CELEBRATION_SCENE: PackedScene = preload("res://features/batting/celebration.tscn")
const STADIUM_SCENE: PackedScene = preload("res://features/batting/stadium.glb")
const SKY_SHADER: Shader = preload("res://features/batting/night_sky.gdshader")
const MAX_SWELLS_PER_SEC: float = 2.0
const SWELL_STEP_COUNT: int = 200
# [第幾位投手，0 是第一位, 預期第幾種夜色]，無盡從第 13 位（12）開始。
const NIGHT_SCENARIOS: Array[Array] = [
	[0, 0],
	[2, 0],
	[3, 1],
	[5, 1],
	[6, 2],
	[8, 2],
	[9, 3],
	[11, 3],
	[12, 0],
	[15, 1],
	[23, 3],
	[24, 0]
]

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
	await _test_pickoff_board()
	_test_light_rules()
	await _test_lights_and_sky()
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


# 真的抓到人看板才閃「牽制出局」，安打的大字讓給它。之後照常閃的大字要回到原本的高度。
func _test_pickoff_board() -> void:
	var celebration := CELEBRATION_SCENE.instantiate() as Celebration
	root.add_child(celebration)
	await process_frame
	var message_label := celebration.get_node("%BoardMessage") as Label3D
	var flow := GameFlow.new()
	celebration.show_pickoff(flow)
	_check(not message_label.visible, "沒抓到人，看板不閃字")
	flow.has_picked_off = true
	for result: TimingJudge.SwingResult in [
		TimingJudge.SwingResult.NO_SWING, TimingJudge.SwingResult.SINGLE
	]:
		celebration.stop()
		celebration.play(result, 0)
		celebration.show_pickoff(flow)
		_check(message_label.visible, "結果 %d：抓到人，看板要閃字" % result)
		_check(message_label.text == "牽制出局", "結果 %d：看板寫「%s」" % [result, message_label.text])
		_check(message_label.offset.y > 0.0, "結果 %d：字要抬高，才不會被大字蓋住" % result)
	for word in "牽制出局":
		_check(message_label.font.has_char(word.unicode_at(0)), "海報字型沒有「%s」" % word)
	celebration.play(TimingJudge.SwingResult.SINGLE, 0)
	_check(message_label.text == "安打！", "下一支安打照常閃「安打！」")
	_check(is_zero_approx(message_label.offset.y), "平常的大字回到原本的高度")
	celebration.stop()
	_check(not message_label.visible, "收掉之後看板換回分數")
	celebration.queue_free()
	await process_frame


# 燈塔一秒最多亮暗兩下，頭尾跟平常一樣暗；手機燈越連越多、有上限；都趕在慶祝結束前收完。
func _test_light_rules() -> void:
	_check(Fireworks.TOWER_SEC <= Celebration.HOME_RUN_SEC, "燈演得比慶祝久")
	var phone_sec := Fireworks.PHONE_FADE_IN_SEC + Fireworks.PHONE_FADE_OUT_SEC
	_check(phone_sec < Fireworks.TOWER_SEC, "手機燈淡入淡出就用掉全部時間，沒有停一下")
	var swells_per_sec := Fireworks.TOWER_SWELL_COUNT / Fireworks.TOWER_SEC
	_check(swells_per_sec <= MAX_SWELLS_PER_SEC, "燈塔一秒亮暗 %.2f 下" % swells_per_sec)
	var peak_count := 0
	for step in range(1, SWELL_STEP_COUNT):
		var swell := Fireworks.calc_tower_swell(float(step) / SWELL_STEP_COUNT)
		var before := Fireworks.calc_tower_swell(float(step - 1) / SWELL_STEP_COUNT)
		var after := Fireworks.calc_tower_swell(float(step + 1) / SWELL_STEP_COUNT)
		if swell > before and swell >= after:
			peak_count += 1
	_check(peak_count == Fireworks.TOWER_SWELL_COUNT, "燈塔亮了 %d 下" % peak_count)
	for edge: float in [0.0, 1.0]:
		_check(is_zero_approx(Fireworks.calc_tower_swell(edge)), "燈塔在 %.0f 的時候要是平常的亮度" % edge)
	for level in range(GameFlow.COMBO_START_STREAK, ComboShow.MAX_COMBO):
		var is_more := Fireworks.calc_phone_share(level) < Fireworks.calc_phone_share(level + 1)
		_check(is_more, "連到第 %d 支，手機燈要比前一支多" % (level + 1))
	var max_share := Fireworks.calc_phone_share(ComboShow.MAX_COMBO)
	_check(max_share < 1.0, "手機燈最多 %.2f，不能全亮" % max_share)
	_check(Fireworks.calc_phone_share(COMBO_MAX_CHECKED) == max_share, "手機燈要有上限")


# 只有全壘打亮燈，stop() 馬上收乾淨；換局才換天色，新的一輪回到第一局的顏色。
func _test_lights_and_sky() -> void:
	var sky_material := ShaderMaterial.new()
	sky_material.shader = SKY_SHADER
	sky_material.set_shader_parameter(Fireworks.NIGHT_MIX_PARAM, 0.0)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.sky = Sky.new()
	world.environment.sky.sky_material = sky_material
	var celebration := CELEBRATION_SCENE.instantiate() as Celebration
	var stadium := STADIUM_SCENE.instantiate() as Node3D
	for node: Node in [world, stadium, celebration]:
		root.add_child(node)
	await process_frame
	celebration.take_over_crowd(stadium)
	var fireworks := celebration.get_node("%Fireworks") as Fireworks
	var glows := fireworks.get_node("%TowerGlows") as Node3D
	# 不開視窗時著色器沒有真的編譯，煙火的補間找不到起始值，先給一次。
	for shell in fireworks.find_children("*", "MultiMeshInstance3D", true, false):
		(shell as MultiMeshInstance3D).set_instance_shader_parameter("age_sec", 0.0)
	celebration.play(TimingJudge.SwingResult.DOUBLE, 0)
	await create_timer(Fireworks.INTERVAL_SEC, true, true).timeout
	_check(not glows.visible, "二壘安打不該亮燈塔")
	celebration.play(TimingJudge.SwingResult.HOME_RUN, 0)
	await create_timer(Fireworks.INTERVAL_SEC, true, true).timeout
	_check(glows.visible and _find_max_energy(stadium) > 1.0, "全壘打燈塔要亮")
	_check(_find_phone_light(stadium) > 0.0, "全壘打觀眾要亮手機燈")
	celebration.stop()
	_check(not glows.visible and _find_max_energy(stadium) == 1.0, "收掉之後燈塔要回原樣")
	_check(_find_phone_light(stadium) == 0.0, "收掉之後手機燈要全關")
	var flow := GameFlow.new()
	for scenario: Array in NIGHT_SCENARIOS:
		flow.pitcher_order = scenario[0]
		celebration.show_status(flow)
		_check_sky(sky_material, scenario[1], "第 %d 位投手" % (flow.pitcher_order + 1))
	flow.pitcher_order = BossRules.PITCHERS_PER_INNING
	celebration.show_status(flow)
	celebration.start_round(0)
	_check_sky(sky_material, 0, "新的一輪")
	for node: Node in [world, stadium, celebration]:
		node.queue_free()
	await process_frame


func _check_sky(sky_material: ShaderMaterial, night_index: int, description: String) -> void:
	var night_mix: float = sky_material.get_shader_parameter(Fireworks.NIGHT_MIX_PARAM)
	_check(
		night_mix == (0.0 if night_index == 0 else 1.0), "%s：夜色混了 %.1f" % [description, night_mix]
	)
	if night_index == 0:
		return
	var top_color: Color = sky_material.get_shader_parameter(Fireworks.NIGHT_TOP_PARAM)
	var is_right := top_color == Fireworks.NIGHT_TOP_COLORS[night_index - 1]
	_check(is_right, "%s：天空要是第 %d 種夜色" % [description, night_index])


# 燈塔那塊材質現在多亮。
func _find_max_energy(stadium: Node3D) -> float:
	var towers := stadium.get_node(Fireworks.TOWERS_NAME) as MeshInstance3D
	var energy := 0.0
	for surface_index in range(towers.mesh.get_surface_count()):
		var material := towers.get_surface_override_material(surface_index) as BaseMaterial3D
		if material != null:
			energy = maxf(energy, material.emission_energy_multiplier)
	return energy


func _find_phone_light(stadium: Node3D) -> float:
	for mesh_node in stadium.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mesh_node as MeshInstance3D
		for surface_index in range(mesh_instance.mesh.get_surface_count()):
			var material := (
				mesh_instance.get_surface_override_material(surface_index) as ShaderMaterial
			)
			if material != null and material.shader == Celebration.CROWD_SHADER:
				return material.get_shader_parameter(Fireworks.PHONE_LIGHT_PARAM)
	return -1.0
