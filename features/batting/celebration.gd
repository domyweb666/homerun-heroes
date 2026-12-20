class_name Celebration
extends Node3D
## 外野大看板和慶祝動畫：看板平常顯示這一輪的分數；安打、全壘打時閃大字、噴彩帶、觀眾跳起來，
## 全壘打再加連放的煙火和滿天彩帶。
## 只管演。打出什麼、幾分都由打擊畫面傳進來，這裡不判定、不記帳。

# 從球飛出去那一刻算起的秒數。安打的慶祝要在投手動之前演完（batting.gd 的 PREPARE_SEC 是 1 秒）。
const HIT_SEC: float = 0.9
# 全壘打改之前是球飛 0.9 秒就接下一球，現在多停 1.2 秒看煙火。
const HOME_RUN_SEC: float = 2.1
# 看板閃大字的時間佔整段慶祝的幾成，剩下的時間換回分數、跳一下。
const MESSAGE_SHARE: float = 0.7
# 沒列在這裡的結果（界外球、漏球）不慶祝。
const BOARD_MESSAGES: Dictionary[TimingJudge.SwingResult, String] = {
	TimingJudge.SwingResult.SINGLE: "安打！",
	TimingJudge.SwingResult.DOUBLE: "二壘安打！",
	TimingJudge.SwingResult.HOME_RUN: "全壘打！",
}
# 全壘打連發時看板改閃這一句，數字是連到第幾支。
const COMBO_FORMAT: String = "%d 連轟！"
# 一邊噴幾片彩帶。
const CONFETTI_COUNTS: Dictionary[TimingJudge.SwingResult, int] = {
	TimingJudge.SwingResult.SINGLE: 14,
	TimingJudge.SwingResult.DOUBLE: 26,
	TimingJudge.SwingResult.HOME_RUN: 30,
}
# 觀眾跳起來有幾排座位那麼高。
const CROWD_HOP_ROWS: Dictionary[TimingJudge.SwingResult, float] = {
	TimingJudge.SwingResult.SINGLE: 0.6,
	TimingJudge.SwingResult.DOUBLE: 1.1,
	TimingJudge.SwingResult.HOME_RUN: 2.2,
}
const CROWD_HOPS_PER_SEC: float = 3.0
# 觀眾從坐著到跳最高、最後坐回去，頭尾各佔整段的幾成。
const CROWD_EASE_SHARE: float = 0.2
# 大字每隔這麼久換一次顏色。一秒不到三個來回，再快會刺眼。
const BLINK_SEC: float = 0.18
const MESSAGE_COLOR: Color = Color(1.0, 0.92, 0.3)
const MESSAGE_BLINK_COLOR: Color = Color(1.0, 1.0, 1.0)
const POP_SEC: float = 0.2
const MESSAGE_POP_START_SCALE: float = 0.4
const SCORE_POP_START_SCALE: float = 1.4
# 每幾發煙火響一聲。九發全響會糊成一片。
const FIREWORK_SOUND_EVERY: int = 2
# 煙火一發接一發，每隔這麼久放一發，每一發炸這麼久。最後一發要在 HOME_RUN_SEC 之前炸完。
const FIREWORK_INTERVAL_SEC: float = 0.15
const FIREWORK_BURST_SEC: float = 0.8
const BURST_PARAM: String = "instance_shader_parameters/burst_progress"
const CROWD_SHADER: Shader = preload("res://features/batting/crowd.gdshader")
const CROWD_MATERIAL_NAME: String = "crowd"
const CROWD_TEXTURE_PARAM: StringName = &"crowd_texture"
const HOP_ROWS_PARAM: StringName = &"hop_rows"
const HOP_COUNT_PARAM: StringName = &"hop_count"
# 補間要用屬性路徑才找得到著色器的參數。
const SHADER_PARAM_PATH: String = "shader_parameter/%s"

var _tween: Tween = null
var _blink_tween: Tween = null
var _crowd_material: ShaderMaterial = null
# 上一球有沒有讓分數變多，決定看板換回分數時要不要跳一下。
var _is_score_raised: bool = false
var _shown_score: int = 0

@onready var _score_label: Label3D = %BoardScore
@onready var _score_title: Label3D = %BoardTitle
@onready var _message_label: Label3D = %BoardMessage
@onready var _board_flash: MeshInstance3D = %BoardFlash
@onready var _confetti_left: CPUParticles3D = %ConfettiLeft
@onready var _confetti_right: CPUParticles3D = %ConfettiRight
@onready var _confetti_rain: CPUParticles3D = %ConfettiRain
@onready var _fireworks: Node3D = %Fireworks
@onready var _sound: BattingSound = %Sound


func is_scene_complete() -> bool:
	var required_nodes: Array[Node] = [
		_score_label,
		_score_title,
		_message_label,
		_board_flash,
		_confetti_left,
		_confetti_right,
		_confetti_rain,
		_fireworks,
		_sound,
	]
	if required_nodes.has(null):
		push_error("慶祝動畫：場景裡少了節點（第 %d 個必要節點找不到）" % required_nodes.find(null))
		return false
	return true


# 把球場模型的觀眾席換成會跳的材質，貼圖照模型原本的。找不到就只是不跳，不影響打球。
func take_over_crowd(stadium: Node3D) -> void:
	for mesh_node in stadium.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mesh_node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface_index in range(mesh_instance.mesh.get_surface_count()):
			var source_material := (
				mesh_instance.mesh.surface_get_material(surface_index) as BaseMaterial3D
			)
			if source_material == null or source_material.resource_name != CROWD_MATERIAL_NAME:
				continue
			_crowd_material = ShaderMaterial.new()
			_crowd_material.shader = CROWD_SHADER
			_crowd_material.set_shader_parameter(
				CROWD_TEXTURE_PARAM, source_material.albedo_texture
			)
			# 先給一次值，補間才找得到這兩個參數。
			for hop_param: StringName in [HOP_ROWS_PARAM, HOP_COUNT_PARAM]:
				_crowd_material.set_shader_parameter(hop_param, 0.0)
			mesh_instance.set_surface_override_material(surface_index, _crowd_material)
			return
	push_error("慶祝動畫：球場模型裡找不到觀眾席的材質，觀眾不會跳")


func show_score(score: int) -> void:
	_is_score_raised = score > _shown_score
	_shown_score = score
	_score_label.text = str(score)


# combo_count 是全壘打連到第幾支（GameFlow.get_combo_count），沒連起來是 0。
func play(result: TimingJudge.SwingResult, combo_count: int) -> void:
	if not BOARD_MESSAGES.has(result):
		return
	stop()
	var is_home_run := result == TimingJudge.SwingResult.HOME_RUN
	var celebrate_sec := HOME_RUN_SEC if is_home_run else HIT_SEC
	_tween = _create_physics_tween().set_parallel()
	_play_board(result, combo_count, celebrate_sec)
	_sound.play_celebration(result, combo_count)
	_play_crowd(CROWD_HOP_ROWS[result], celebrate_sec)
	for confetti: CPUParticles3D in [_confetti_left, _confetti_right]:
		confetti.amount = CONFETTI_COUNTS[result]
		_start_confetti(confetti)
	if is_home_run:
		_start_confetti(_confetti_rain)
		_play_fireworks()


# 全部停掉，看板換回分數。演完了再呼叫也沒關係。
func stop() -> void:
	for tween: Tween in [_tween, _blink_tween]:
		if tween != null:
			tween.kill()
	_show_message(false)
	_score_label.scale = Vector3.ONE
	for confetti: CPUParticles3D in [_confetti_left, _confetti_right, _confetti_rain]:
		confetti.emitting = false
		confetti.visible = false
	for firework: Node3D in _fireworks.get_children():
		firework.visible = false
	if _crowd_material != null:
		_crowd_material.set_shader_parameter(HOP_ROWS_PARAM, 0.0)


# 大字先跳出來閃，閃完換回分數；這一球有得分的話分數再跳一下。一壘安打只閃字，其他的連底色一起閃。
func _play_board(result: TimingJudge.SwingResult, combo_count: int, celebrate_sec: float) -> void:
	_message_label.text = BOARD_MESSAGES[result]
	if combo_count > 0:
		_message_label.text = COMBO_FORMAT % combo_count
	_show_message(true)
	_pop(_message_label, MESSAGE_POP_START_SCALE, 0.0)
	_blink_tween = _create_physics_tween().set_loops()
	_blink_tween.tween_callback(_message_label.set_modulate.bind(MESSAGE_COLOR))
	_blink_tween.tween_callback(_board_flash.hide)
	_blink_tween.tween_interval(BLINK_SEC)
	_blink_tween.tween_callback(_message_label.set_modulate.bind(MESSAGE_BLINK_COLOR))
	if result != TimingJudge.SwingResult.SINGLE:
		_blink_tween.tween_callback(_board_flash.show)
	_blink_tween.tween_interval(BLINK_SEC)
	var message_sec := celebrate_sec * MESSAGE_SHARE
	_tween.tween_callback(_show_message.bind(false)).set_delay(message_sec)
	if _is_score_raised:
		_pop(_score_label, SCORE_POP_START_SCALE, message_sec)


func _show_message(is_message: bool) -> void:
	if not is_message and _blink_tween != null:
		_blink_tween.kill()
	_message_label.visible = is_message
	_score_label.visible = not is_message
	_score_title.visible = not is_message
	_board_flash.visible = false


func _pop(label: Label3D, start_scale: float, delay_sec: float) -> void:
	(
		_tween
		. tween_property(label, "scale", Vector3.ONE, POP_SEC)
		. from(Vector3.ONE * start_scale)
		. set_trans(Tween.TRANS_BACK)
		. set_ease(Tween.EASE_OUT)
		. set_delay(delay_sec)
	)


func _play_crowd(hop_rows: float, celebrate_sec: float) -> void:
	if _crowd_material == null:
		return
	var ease_sec := celebrate_sec * CROWD_EASE_SHARE
	var hop_count := celebrate_sec * CROWD_HOPS_PER_SEC
	var rows_path := SHADER_PARAM_PATH % HOP_ROWS_PARAM
	var count_path := SHADER_PARAM_PATH % HOP_COUNT_PARAM
	_tween.tween_property(_crowd_material, count_path, hop_count, celebrate_sec).from(0.0)
	_tween.tween_property(_crowd_material, rows_path, hop_rows, ease_sec).from(0.0)
	_tween.tween_property(_crowd_material, rows_path, 0.0, ease_sec).set_delay(
		celebrate_sec - ease_sec
	)


func _start_confetti(confetti: CPUParticles3D) -> void:
	confetti.visible = true
	confetti.restart()


# 一發一發照場景裡的順序放，位置和顏色也擺在場景裡。
func _play_fireworks() -> void:
	for firework_index in range(_fireworks.get_child_count()):
		var firework := _fireworks.get_child(firework_index) as MeshInstance3D
		var delay_sec := FIREWORK_INTERVAL_SEC * firework_index
		_tween.tween_callback(firework.show).set_delay(delay_sec)
		if firework_index % FIREWORK_SOUND_EVERY == 0:
			var boom := _sound.play.bind(BattingSound.Cue.FIREWORK)
			_tween.tween_callback(boom).set_delay(delay_sec)
		_tween.tween_property(firework, BURST_PARAM, 1.0, FIREWORK_BURST_SEC).from(0.0).set_delay(
			delay_sec
		)
		_tween.tween_callback(firework.hide).set_delay(delay_sec + FIREWORK_BURST_SEC)


# 打擊的時間都在 physics 往前推，慶祝的補間也一樣，跟投下一球的計時器同一個步調。
func _create_physics_tween() -> Tween:
	return create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
