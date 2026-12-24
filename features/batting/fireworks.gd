class_name Fireworks
extends Node3D
## 全壘打的煙火：細火星拖著光尾炸開，受重力往下垂，最後閃一閃熄掉。連轟越多支，同一拍放得越多、越大。
## 只管演。連到第幾支由慶祝動畫傳進來，這裡不判定、不記帳。
## 全部放在看台後面，低的地方會被看台和看板擋住，球飛在它前面。
## 球場的燈也在這裡：全壘打時燈塔亮暗兩下、觀眾亮手機燈。每一局換一種夜色也在這裡換。

# 該響一聲的那一發炸開時發出去。
signal boomed

# 一拍放一發，一共九拍。連轟加放的插在同一拍裡，節奏不變。
const BEAT_COUNT: int = 9
const INTERVAL_SEC: float = 0.08
# 早放的可以慢慢垂下來，晚放的要趕在慶祝結束前熄掉，最後一拍剩這麼久。
const MAX_LIFE_SEC: float = 1.0
const MIN_LIFE_SEC: float = 0.6
# 炸開之前從看台後面竄上來的時間。第一拍跟球同時出去，沒有時間升空，直接炸。
const RISE_SEC: float = 0.24
# 每幾拍響一聲，全響會糊成一片。
const SOUND_EVERY: int = 3
# 一發幾顆火星，要跟著色器的 spark_count 一樣，多的兩片是閃光和升空的尾巴。
const SPARK_COUNT: int = 96
const HELPER_COUNT: int = 2
# 第 2 支到最高一級：同時多放幾發、放大幾倍。
const EXTRA_COUNTS: Vector2 = Vector2(2.0, 12.0)
const SIZE_SCALES: Vector2 = Vector2(1.0, 1.3)
# 加放的先排單數拍再排雙數拍，才不會全擠在開頭。
const EXTRA_BEAT_STEP: int = 2
# 沒連轟時照順序輪流用這幾對顏色（調色盤 A）：外圈、內圈和尾巴。
const COLOR_PAIRS: Array[PackedColorArray] = [
	[Color("ffd91a"), Color("ff5c4d")],
	[Color("2ee6e0"), Color("58b0ff")],
	[Color("ff5ac8"), Color("9a5cff")],
	[Color("fff3a6"), Color("ff9412")],
	[Color("ff5c4d"), Color("ffd91a")],
	[Color("9a5cff"), Color("2ee6e0")],
]
# 連轟時每三發有一發是金色，其他跟著大字的顏色。
const GOLD_EVERY: int = 3
const GOLD_COLOR: Color = Color("ffd91a")
const RAINBOW_SATURATION: float = 0.75
const RAINBOW_HUE_STEP: float = 0.13
const AGE_PATH: String = "instance_shader_parameters/age_sec"
# 燈塔柔柔地亮暗幾下、總共多久。一秒不能超過兩下，再快會刺眼。
const TOWER_SWELL_COUNT: int = 2
const TOWER_SEC: float = 1.15
const TOWER_PEAK_ENERGY: float = 1.8
const TOWER_GLOW_COLOR: Color = Color(1.0, 0.82, 0.45)
const TOWERS_NAME: String = "Towers"
const TOWER_MATERIAL_NAME: String = "light_panel"
# 觀眾的手機燈：淡入、停一下、淡出，跟燈塔同時收完。
const PHONE_FADE_IN_SEC: float = 0.3
const PHONE_FADE_OUT_SEC: float = 0.35
# 看台每九個座位一塊、一塊最多亮一個，這是幾成的塊有亮：沒連轟、連到最高一級。
const PHONE_SHARES: Vector2 = Vector2(0.3, 0.85)
const PHONE_LIGHT_PARAM: StringName = &"phone_light"
const PHONE_SHARE_PARAM: StringName = &"phone_share"
const PHONE_LIGHT_PATH: String = "shader_parameter/phone_light"
# 一局一種夜色，四局輪完從頭來。第一局是場景裡原本的深藍，所以這裡只列第二、三、四局：
# 紫、青綠、冠軍戰的暗紅。
const NIGHT_COUNT: int = 4
const NIGHT_TOP_COLORS: Array[Color] = [Color("180a33"), Color("03222b"), Color("1e0312")]
const NIGHT_HORIZON_COLORS: Array[Color] = [Color("6c2894"), Color("0c6f74"), Color("8a1836")]
# 城市、行星、月亮染成這個顏色。
const NIGHT_SCENERY_COLORS: Array[Color] = [Color("b45cff"), Color("2ce0d4"), Color("ff4a6a")]
const NIGHT_MIX_PARAM: StringName = &"night_mix"
const NIGHT_TOP_PARAM: StringName = &"night_top_color"
const NIGHT_HORIZON_PARAM: StringName = &"night_horizon_color"
const NIGHT_SCENERY_PARAM: StringName = &"night_scenery_color"
# 月亮、行星、城市的材質。打擊場景用的是同一份檔案，在這裡改就等於改場景裡的。
const BACKDROP_MATERIAL: ShaderMaterial = preload("res://features/batting/night_backdrop.tres")

var _tween: Tween = null
var _tower_material: BaseMaterial3D = null
var _crowd_material: ShaderMaterial = null
# 現在是第幾種夜色。-1 是還沒設過：天空材質可能留著上一次的顏色，開場一定要設一次。
var _night_index: int = -1

@onready var _main_shells: Node3D = %MainShells
@onready var _extra_shells: Node3D = %ExtraShells
@onready var _tower_glows: Node3D = %TowerGlows
@onready var _glow_material := %LeftGlow.mesh.material as BaseMaterial3D


func _ready() -> void:
	var first_shell := _main_shells.get_child(0) as MultiMeshInstance3D
	# 所有煙火共用這一份。火星的位置都由著色器算，這裡只要每一片都擺在原點。
	var sparks := first_shell.multimesh
	sparks.instance_count = SPARK_COUNT + HELPER_COUNT
	for spark_index in range(sparks.instance_count):
		sparks.set_instance_transform(spark_index, Transform3D.IDENTITY)
	stop()


# 第幾拍的煙火從炸開到熄掉有多久。
static func calc_life_sec(beat: int) -> float:
	return minf(MAX_LIFE_SEC, MIN_LIFE_SEC + INTERVAL_SEC * (BEAT_COUNT - 1 - beat))


# 連轟時多放幾發，沒連起來是 0。
static func calc_extra_count(combo_count: int) -> int:
	if ComboShow.calc_level(combo_count) == 0:
		return 0
	return roundi(lerpf(EXTRA_COUNTS.x, EXTRA_COUNTS.y, ComboShow.calc_power(combo_count)))


# 幾成的塊亮手機燈，連越多支越多，到最高一級為止。
static func calc_phone_share(combo_count: int) -> float:
	return lerpf(PHONE_SHARES.x, PHONE_SHARES.y, ComboShow.calc_power(combo_count))


# 燈塔演到幾成的時候多亮，0 是平常的亮度、1 是最亮。頭尾都是 0。
static func calc_tower_swell(progress: float) -> float:
	return pow(sin(progress * PI * TOWER_SWELL_COUNT), 2.0)


# 這一局用第幾種夜色，0 是原本的深藍。
static func calc_night_index(inning: int) -> int:
	return posmod(inning, NIGHT_COUNT)


# 燈塔的燈換成自己的一份材質，才調得了亮度。找不到就只是不亮，不影響打球。
func take_over_lights(stadium: Node3D, crowd_material: ShaderMaterial) -> void:
	_crowd_material = crowd_material
	_crowd_material.set_shader_parameter(PHONE_LIGHT_PARAM, 0.0)
	var towers := stadium.get_node_or_null(TOWERS_NAME) as MeshInstance3D
	if towers == null or towers.mesh == null:
		push_error("煙火：球場模型裡找不到燈塔，全壘打時燈塔不會亮")
		return
	for surface_index in range(towers.mesh.get_surface_count()):
		var source := towers.mesh.surface_get_material(surface_index) as BaseMaterial3D
		if source != null and source.resource_name == TOWER_MATERIAL_NAME:
			_tower_material = source.duplicate() as BaseMaterial3D
			towers.set_surface_override_material(surface_index, _tower_material)
			return
	push_error("煙火：燈塔模型裡找不到燈的材質，全壘打時燈塔不會亮")


# 換成這一局的夜色。同一局再叫一次不會重畫天空。
func show_inning_sky(inning: int) -> void:
	var night_index := calc_night_index(inning)
	if night_index == _night_index:
		return
	var sky_material := _find_sky_material()
	if sky_material == null:
		push_error("煙火：找不到夜空的材質，天色不會換")
		return
	_night_index = night_index
	var night_mix := 0.0 if night_index == 0 else 1.0
	sky_material.set_shader_parameter(NIGHT_MIX_PARAM, night_mix)
	BACKDROP_MATERIAL.set_shader_parameter(NIGHT_MIX_PARAM, night_mix)
	if night_index == 0:
		return
	var color_index := night_index - 1
	sky_material.set_shader_parameter(NIGHT_TOP_PARAM, NIGHT_TOP_COLORS[color_index])
	sky_material.set_shader_parameter(NIGHT_HORIZON_PARAM, NIGHT_HORIZON_COLORS[color_index])
	BACKDROP_MATERIAL.set_shader_parameter(NIGHT_SCENERY_PARAM, NIGHT_SCENERY_COLORS[color_index])


func play(combo_count: int) -> void:
	stop()
	_tween = create_tween().set_parallel().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	var size_scale := lerpf(SIZE_SCALES.x, SIZE_SCALES.y, ComboShow.calc_power(combo_count))
	for beat in range(BEAT_COUNT):
		var colors := _pick_colors(beat, combo_count)
		_launch(_main_shells.get_child(beat) as MultiMeshInstance3D, beat, colors, size_scale)
		if beat % SOUND_EVERY == 0:
			_tween.tween_callback(boomed.emit).set_delay(INTERVAL_SEC * beat)
	for extra_index in range(calc_extra_count(combo_count)):
		var colors := _pick_colors(BEAT_COUNT + extra_index, combo_count)
		var shell := _extra_shells.get_child(extra_index) as MultiMeshInstance3D
		_launch(shell, (1 + extra_index * EXTRA_BEAT_STEP) % BEAT_COUNT, colors, size_scale)
	_play_lights(combo_count)


# 馬上收乾淨。演完了再呼叫也沒關係。
func stop() -> void:
	if _tween != null:
		_tween.kill()
	for shell: Node3D in _main_shells.get_children() + _extra_shells.get_children():
		shell.visible = false
	_show_tower_light(0.0)
	if _crowd_material != null:
		_crowd_material.set_shader_parameter(PHONE_LIGHT_PARAM, 0.0)


# 天空歸場景管，這裡只跟目前這個 3D 世界要它的材質，不去抓別人的節點。
func _find_sky_material() -> ShaderMaterial:
	var environment := get_world_3d().environment
	if environment == null or environment.sky == null:
		return null
	return environment.sky.sky_material as ShaderMaterial


func _play_lights(combo_count: int) -> void:
	_tween.tween_method(_show_tower_light, 0.0, 1.0, TOWER_SEC)
	if _crowd_material == null:
		return
	_crowd_material.set_shader_parameter(PHONE_SHARE_PARAM, calc_phone_share(combo_count))
	_tween.tween_property(_crowd_material, PHONE_LIGHT_PATH, 1.0, PHONE_FADE_IN_SEC).from(0.0)
	var fade_out := _tween.tween_property(
		_crowd_material, PHONE_LIGHT_PATH, 0.0, PHONE_FADE_OUT_SEC
	)
	fade_out.set_delay(TOWER_SEC - PHONE_FADE_OUT_SEC)


func _show_tower_light(progress: float) -> void:
	var swell := calc_tower_swell(progress)
	_tower_glows.visible = swell > 0.0
	_glow_material.albedo_color = Color.BLACK.lerp(TOWER_GLOW_COLOR, swell)
	if _tower_material != null:
		_tower_material.emission_energy_multiplier = lerpf(1.0, TOWER_PEAK_ENERGY, swell)


func _pick_colors(shell_index: int, combo_count: int) -> PackedColorArray:
	var level := ComboShow.calc_level(combo_count)
	if level == 0:
		return COLOR_PAIRS[shell_index % COLOR_PAIRS.size()]
	if level == ComboShow.MAX_COMBO:
		var hue := fposmod(RAINBOW_HUE_STEP * shell_index, 1.0)
		var next_hue := fposmod(hue + RAINBOW_HUE_STEP, 1.0)
		return [
			Color.from_hsv(hue, RAINBOW_SATURATION, 1.0),
			Color.from_hsv(next_hue, RAINBOW_SATURATION, 1.0),
		]
	if shell_index % GOLD_EVERY == 0:
		return [GOLD_COLOR, ComboShow.COLORS[level]]
	return [ComboShow.COLORS[level], GOLD_COLOR]


# 這一拍的時間到才炸開，升空排在那之前。
func _launch(
	shell: MultiMeshInstance3D, beat: int, colors: PackedColorArray, size_scale: float
) -> void:
	var burst_at_sec := INTERVAL_SEC * beat
	var rise_sec := minf(RISE_SEC, burst_at_sec)
	var life_sec := calc_life_sec(beat)
	shell.set_instance_shader_parameter("outer_color", colors[0])
	shell.set_instance_shader_parameter("inner_color", colors[1])
	shell.set_instance_shader_parameter("life_sec", life_sec)
	shell.set_instance_shader_parameter("size_scale", size_scale)
	var delay_sec := burst_at_sec - rise_sec
	_tween.tween_callback(shell.show).set_delay(delay_sec)
	var burn := _tween.tween_property(shell, AGE_PATH, life_sec, rise_sec + life_sec)
	burn.from(-rise_sec).set_delay(delay_sec)
	_tween.tween_callback(shell.hide).set_delay(burst_at_sec + life_sec)
