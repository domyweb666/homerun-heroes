class_name Fireworks
extends Node3D
## 全壘打的煙火：細火星拖著光尾炸開，受重力往下垂，最後閃一閃熄掉。連轟越多支，同一拍放得越多、越大。
## 只管演。連到第幾支由慶祝動畫傳進來，這裡不判定、不記帳。
## 全部放在看台後面，低的地方會被看台和看板擋住，球和天上的彩蛋飛在它前面。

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

var _tween: Tween = null

@onready var _main_shells: Node3D = %MainShells
@onready var _extra_shells: Node3D = %ExtraShells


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


# 馬上收乾淨。演完了再呼叫也沒關係。
func stop() -> void:
	if _tween != null:
		_tween.kill()
	for shell: Node3D in _main_shells.get_children() + _extra_shells.get_children():
		shell.visible = false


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
