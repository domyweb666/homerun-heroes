class_name Celebration
extends Node3D
## 外野大看板和慶祝動畫：看板平常顯示這一輪的分數，上面一行小字輪流換；安打、全壘打時閃大字、噴彩帶、觀眾跳起來，全壘打再加煙火（Fireworks）。
## 只管演。打出什麼、幾分、最高分都由外面傳進來，這裡不判定、不記帳。

# 全壘打連起來的那一刻發出去，大字、升級音效接這個。
signal combo_hit(combo_count: int, streak_score: int)

# 從球飛出去那一刻算起的秒數。安打的慶祝要在投手動之前演完，所以要比 batting.gd 的 PREPARE_SEC 短。
# 全壘打原本 2.1 秒，多米 2026-12-21：「節奏還是很拖」，縮到這麼短。
const HIT_SEC: float = 0.4
const HOME_RUN_SEC: float = 1.25
# 看板閃大字的時間佔整段慶祝的幾成，剩下的時間換回分數、跳一下。
const MESSAGE_SHARE: float = 0.75
# 牽制出局的大字停這麼久。
const ANNOUNCE_SEC: float = 0.6
# 沒列在這裡的結果（界外球、漏球）不慶祝。
const BOARD_MESSAGES: Dictionary[TimingJudge.SwingResult, String] = {
	TimingJudge.SwingResult.SINGLE: "安打！",
	TimingJudge.SwingResult.DOUBLE: "二壘安打！",
	TimingJudge.SwingResult.HOME_RUN: "全壘打！",
}
# 全壘打連發時看板改閃這一句，數字是連到第幾支。
const COMBO_FORMAT: String = "%d 連轟！"
# 牽制王抓到人時改閃這一句。往上抬幾個像素，才不會被畫面中間的「好球」「一壘安打」蓋住。
const PICKOFF_TEXT: String = "牽制出局"
const PICKOFF_RAISE_PX: float = 190.0
# 分數上面那行小字，場景裡的 NoteTimer 每 2 秒換下一則。
const NOTE_COMBO_FORMAT: String = "連轟 %d"
const NOTE_BEST_FORMAT: String = "最高分 %d"
const NOTE_BREAK_BEST_FORMAT: String = "還差 %d 分"
const NOTE_PITCH_FORMAT: String = "第 %d 球"
# 看板寬 24 公尺，框再吃掉一點，看板上的字最寬到這裡，字多的照比例縮小。
const BOARD_TEXT_MAX_WIDTH_M: float = 21.5
const MESSAGE_MAX_PIXEL_SIZE: float = 0.021
const SCORE_MAX_PIXEL_SIZE: float = 0.0275
const NOTE_MAX_PIXEL_SIZE: float = 0.03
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
const POP_SEC: float = 0.1
const MESSAGE_POP_START_SCALE: float = 0.4
const SCORE_POP_START_SCALE: float = 1.4
# 兩邊的彩帶飛多久。安打的跟著 HIT_SEC 縮短，不然投手一動就整把憑空消失。
const HOME_RUN_CONFETTI_SEC: float = 0.82
const CROWD_SHADER: Shader = preload("res://features/batting/crowd.gdshader")
const CROWD_MATERIAL_NAME: String = "crowd"
const CROWD_TEXTURE_PARAM: StringName = &"crowd_texture"
const HOP_ROWS_PARAM: StringName = &"hop_rows"
const HOP_COUNT_PARAM: StringName = &"hop_count"
# 補間要用屬性路徑才找得到著色器的參數。
const SHADER_PARAM_PATH: String = "shader_parameter/%s"

var _tween: Tween = null
# 大字和換回分數自己一條：牽制出局要蓋過去時，彩帶照演。
var _board_tween: Tween = null
var _blink_tween: Tween = null
var _crowd_material: ShaderMaterial = null
# 上一球有沒有讓分數變多，決定看板換回分數時要不要跳一下。下面的第幾球是正要投的，0 是不顯示。
var _is_score_raised: bool = false
var _shown_score: int = 0
var _best_score: int = 0
var _pitch_number: int = 0
var _combo_count: int = 0
var _note_index: int = 0

@onready var _score_label: Label3D = %BoardScore
@onready var _note_label: Label3D = %BoardNote
@onready var _message_label: Label3D = %BoardMessage
@onready var _board_flash: MeshInstance3D = %BoardFlash
@onready var _confetti_left: CPUParticles3D = %ConfettiLeft
@onready var _confetti_right: CPUParticles3D = %ConfettiRight
@onready var _fireworks: Fireworks = %Fireworks
@onready var _sound: BattingSound = %Sound


func is_scene_complete() -> bool:
	var board_nodes: Array[Node] = [_score_label, _note_label, _message_label, _board_flash]
	var show_nodes: Array[Node] = [_confetti_left, _confetti_right, _fireworks]
	var required_nodes := board_nodes + show_nodes + [_sound]
	if required_nodes.any(func(node: Node) -> bool: return node == null):
		push_error("慶祝動畫：場景裡少了節點（null 的那個）：%s" % [required_nodes])
		return false
	return true


# 把球場模型的觀眾席換成會跳的材質，貼圖照模型原本的。找不到就只是不跳，不影響打球。
func take_over_crowd(stadium: Node3D) -> void:
	for mesh_node in stadium.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mesh_node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface_index in range(mesh_instance.mesh.get_surface_count()):
			var source := mesh_instance.mesh.surface_get_material(surface_index) as BaseMaterial3D
			if source == null or source.resource_name != CROWD_MATERIAL_NAME:
				continue
			_crowd_material = ShaderMaterial.new()
			_crowd_material.shader = CROWD_SHADER
			_crowd_material.set_shader_parameter(CROWD_TEXTURE_PARAM, source.albedo_texture)
			# 先給一次值，補間才找得到這兩個參數。
			for hop_param: StringName in [HOP_ROWS_PARAM, HOP_COUNT_PARAM]:
				_crowd_material.set_shader_parameter(hop_param, 0.0)
			mesh_instance.set_surface_override_material(surface_index, _crowd_material)
			_fireworks.take_over_lights(stadium, _crowd_material)
			return
	push_error("慶祝動畫：球場模型裡找不到觀眾席的材質，觀眾不會跳")


# 小字輪流顯示哪幾則。連轟時只喊連轟，沒有意義的不出現。超過最高分之後，最高分就是現在這個分數。
static func calc_notes(score: int, best: int, pitch_number: int, combo: int) -> Array[String]:
	if combo > 0:
		return [NOTE_COMBO_FORMAT % combo]
	var notes: Array[String] = []
	if best > 0:
		notes.append(NOTE_BEST_FORMAT % maxi(score, best))
		if score <= best:
			notes.append(NOTE_BREAK_BEST_FORMAT % (best - score + 1))
	if pitch_number > 0:
		notes.append(NOTE_PITCH_FORMAT % pitch_number)
	return notes


# 新的一輪：看板歸零，記住這一輪要追的最高分（還沒有就傳 0）。
func start_round(best_score: int) -> void:
	_best_score = best_score
	_pitch_number = 1
	_combo_count = 0
	show_score(0)
	_fireworks.show_inning_sky(0)
	stop()


# 每一球的帳變了就呼叫。
func show_status(game_flow: GameFlow) -> void:
	var is_round_over := game_flow.round_step == GameFlow.RoundStep.ROUND_OVER
	_pitch_number = 0 if is_round_over else game_flow.pitch_count + 1
	_combo_count = game_flow.get_combo_count()
	show_score(game_flow.score)
	_fireworks.show_inning_sky(BossRules.calc_inning(game_flow.pitcher_order))


func show_score(score: int) -> void:
	_is_score_raised = score > _shown_score
	_shown_score = score
	_score_label.text = str(score)
	_fit_to_board(_score_label, SCORE_MAX_PIXEL_SIZE)
	_show_note()


func show_pickoff(game_flow: GameFlow) -> void:
	if game_flow.has_picked_off:
		_flash_board(PICKOFF_TEXT, ANNOUNCE_SEC, true)
		_message_label.offset.y = PICKOFF_RAISE_PX


# combo_count 是全壘打連到第幾支（GameFlow.get_combo_count），沒連起來是 0。streak_score 是這一支因為連轟多拿幾分。
func play(result: TimingJudge.SwingResult, combo_count: int, streak_score: int = 0) -> void:
	if not BOARD_MESSAGES.has(result):
		return
	stop()
	var is_home_run := result == TimingJudge.SwingResult.HOME_RUN
	var celebrate_sec := HOME_RUN_SEC if is_home_run else HIT_SEC
	_tween = _create_physics_tween().set_parallel()
	var message_text := COMBO_FORMAT % combo_count if combo_count > 0 else BOARD_MESSAGES[result]
	# 一壘安打只閃字，其他的連底色一起閃。
	var is_colored := result != TimingJudge.SwingResult.SINGLE
	_flash_board(message_text, celebrate_sec * MESSAGE_SHARE, is_colored)
	_sound.play_celebration(result, combo_count)
	_play_crowd(CROWD_HOP_ROWS[result], celebrate_sec)
	for confetti: CPUParticles3D in [_confetti_left, _confetti_right]:
		confetti.amount = CONFETTI_COUNTS[result]
		confetti.lifetime = HOME_RUN_CONFETTI_SEC if is_home_run else HIT_SEC
		_start_confetti(confetti)
	if not is_home_run:
		return
	_fireworks.play(combo_count)
	if combo_count >= GameFlow.COMBO_START_STREAK:
		combo_hit.emit(combo_count, streak_score)


# 全部停掉，看板換回分數。演完了再呼叫也沒關係。
func stop() -> void:
	for tween: Tween in [_tween, _board_tween, _blink_tween]:
		if tween != null:
			tween.kill()
	_show_message(false)
	_score_label.scale = Vector3.ONE
	for confetti: CPUParticles3D in [_confetti_left, _confetti_right]:
		confetti.emitting = false
		confetti.visible = false
	_fireworks.stop()
	if _crowd_material != null:
		_crowd_material.set_shader_parameter(HOP_ROWS_PARAM, 0.0)


func _show_next_note() -> void:
	_note_index += 1
	_show_note()


func _show_note() -> void:
	var notes := calc_notes(_shown_score, _best_score, _pitch_number, _combo_count)
	_note_label.text = "" if notes.is_empty() else notes[_note_index % notes.size()]
	_fit_to_board(_note_label, NOTE_MAX_PIXEL_SIZE)


# 粗體字很寬，四位數的分數照原本的大小會壓到看板的框。
func _fit_to_board(label: Label3D, max_pixel_size: float) -> void:
	if label.text.is_empty():
		return
	var width_px := label.font.get_string_size(label.text, 0, -1, label.font_size).x
	label.pixel_size = minf(max_pixel_size, BOARD_TEXT_MAX_WIDTH_M / width_px)


# 大字閃完換回分數，有得分的話分數再跳一下。
func _flash_board(message_text: String, message_sec: float, is_board_flashing: bool) -> void:
	if _board_tween != null:
		_board_tween.kill()
	_board_tween = _create_physics_tween().set_parallel()
	_message_label.text = message_text
	_message_label.offset.y = 0.0
	_fit_to_board(_message_label, MESSAGE_MAX_PIXEL_SIZE)
	_show_message(true)
	_pop(_message_label, MESSAGE_POP_START_SCALE, 0.0)
	_blink_tween = _create_physics_tween().set_loops()
	_blink_tween.tween_callback(_message_label.set_modulate.bind(MESSAGE_COLOR))
	_blink_tween.tween_callback(_board_flash.hide)
	_blink_tween.tween_interval(BLINK_SEC)
	_blink_tween.tween_callback(_message_label.set_modulate.bind(MESSAGE_BLINK_COLOR))
	if is_board_flashing:
		_blink_tween.tween_callback(_board_flash.show)
	_blink_tween.tween_interval(BLINK_SEC)
	_board_tween.tween_callback(_show_message.bind(false)).set_delay(message_sec)
	if _is_score_raised:
		_pop(_score_label, SCORE_POP_START_SCALE, message_sec)


func _show_message(is_message: bool) -> void:
	if _blink_tween != null:
		_blink_tween.kill()
	_message_label.visible = is_message
	_score_label.visible = not is_message
	_note_label.visible = not is_message
	_board_flash.visible = false


func _pop(label: Label3D, start_scale: float, delay_sec: float) -> void:
	var pop := _board_tween.tween_property(label, "scale", Vector3.ONE, POP_SEC)
	pop.from(Vector3.ONE * start_scale).set_delay(delay_sec)
	pop.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _play_crowd(hop_rows: float, celebrate_sec: float) -> void:
	if _crowd_material == null:
		return
	var ease_sec := celebrate_sec * CROWD_EASE_SHARE
	var hop_count := celebrate_sec * CROWD_HOPS_PER_SEC
	var rows_path := SHADER_PARAM_PATH % HOP_ROWS_PARAM
	var count_path := SHADER_PARAM_PATH % HOP_COUNT_PARAM
	_tween.tween_property(_crowd_material, count_path, hop_count, celebrate_sec).from(0.0)
	_tween.tween_property(_crowd_material, rows_path, hop_rows, ease_sec).from(0.0)
	var sit_down := _tween.tween_property(_crowd_material, rows_path, 0.0, ease_sec)
	sit_down.set_delay(celebrate_sec - ease_sec)


func _start_confetti(confetti: CPUParticles3D) -> void:
	confetti.visible = true
	confetti.restart()


# 煙火說這一發要響才響，不是每一發都響。
func _on_firework_boomed() -> void:
	_sound.play(BattingSound.Cue.FIREWORK)


# 打擊的時間都在 physics 往前推，慶祝的補間也一樣，跟投下一球的計時器同一個步調。
func _create_physics_tween() -> Tween:
	return create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
