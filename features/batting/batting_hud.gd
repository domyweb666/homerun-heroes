class_name BattingHud
extends Control
## 打擊畫面上的字和提示：左上角的獎金、分數、壘包小圖、結果大字、距離、球種球速。這一輪結束時打開結算頁。
## 只管顯示。幾元、出哪一種結果、幾分都由打擊畫面傳進來，這裡不記帳、不判定。
## 跳分擺在好球帶底下的紅土上：全壘打定格、連轟大字、看板都不會跑到那裡，也不擋球路。
## 牌子貼齊螢幕上緣；結果字、距離、球速跟 3D 球場一樣以畫面正中間為準，長螢幕上才不會跟球場錯開。

signal retry_pressed
signal endless_pressed
# 打擊音樂要在這時候淡掉，不然會跟結算頁的音樂疊在一起。
signal round_over_opened

const NO_SWING_TEXT: String = "好球"
const RESULT_TEXTS: Dictionary[TimingJudge.SwingResult, String] = {
	TimingJudge.SwingResult.HOME_RUN: "全壘打！",
	TimingJudge.SwingResult.DOUBLE: "二壘安打！",
	TimingJudge.SwingResult.SINGLE: "一壘安打！",
	TimingJudge.SwingResult.FOUL: "界外球",
	TimingJudge.SwingResult.TOO_EARLY: "太早",
	TimingJudge.SwingResult.TOO_LATE: "太晚",
	TimingJudge.SwingResult.NO_SWING: NO_SWING_TEXT,
}
# 打得越好字越大、顏色越搶眼，沒打好的用灰色。單支全壘打有一級裝飾，再上去是連轟（ComboShow）的事。
const RESULT_COLORS: Dictionary[TimingJudge.SwingResult, Color] = {
	TimingJudge.SwingResult.HOME_RUN: Color("ffd91a"),
	TimingJudge.SwingResult.DOUBLE: Color("2ee6e0"),
	TimingJudge.SwingResult.SINGLE: Color("58b0ff"),
}
const RESULT_FONT_SIZES_PX: Dictionary[TimingJudge.SwingResult, int] = {
	TimingJudge.SwingResult.HOME_RUN: 186,
	TimingJudge.SwingResult.DOUBLE: 160,
	TimingJudge.SwingResult.SINGLE: 150,
	TimingJudge.SwingResult.FOUL: 126,
}
const MISS_COLOR: Color = Color("a0a2c0")
const MISS_FONT_SIZE_PX: int = 118
const HOME_RUN_LEVEL: int = 1
const CHANGEUP_TEXT: String = "變速球"
const PITCH_TYPE_TEXTS: Dictionary[PitchPath.PitchType, String] = {
	PitchPath.PitchType.FASTBALL: "快速球",
	PitchPath.PitchType.CURVEBALL: "曲球",
	PitchPath.PitchType.CHANGEUP: CHANGEUP_TEXT,
	PitchPath.PitchType.SLIDER: "滑球",
	PitchPath.PitchType.KNUCKLEBALL: "蝴蝶球",
	PitchPath.PitchType.SPIRAL_BALL: "螺旋球",
	PitchPath.PitchType.CLONE_BALL: "分身球",
	PitchPath.PitchType.STOP_BALL: "急停球",
	PitchPath.PitchType.HIDDEN_BALL: "隱身球",
	PitchPath.PitchType.ROCKET_BALL: "火箭球",
	PitchPath.PitchType.BOUNCE_BALL: "彈跳球",
	PitchPath.PitchType.LOB_BALL: "高吊球",
	PitchPath.PitchType.LIGHTNING_BALL: "閃電球",
	PitchPath.PitchType.BOOMERANG_BALL: "回馬槍",
}
const DISTANCE_FORMAT: String = "飛 %d 公尺"
const PITCH_INFO_FORMAT: String = "%d km/h\n%s"
const MONEY_FORMAT: String = "%d 元"
const SCORE_POP_FORMAT: String = "+%d 分"
# 錢牌、分數牌、跳分的字最大多大。放不下就由 fit_text 縮小。
const MONEY_SIZE_PX: int = 54
const SCORE_SIZE_PX: int = 74
const SCORE_POP_SIZE_PX: int = 116
# 結果大字是砸進來的：從這麼大摔回原本的大小，落地時彈一下。斜幾度寫在場景的 ResultWord 上。
const RESULT_SLAM_START_SCALE: float = 2.6
const RESULT_SLAM_SEC: float = 0.14
const SCORE_POP_START_SCALE: float = 0.3
const SCORE_POP_SEC: float = 0.2
const SCORE_POP_HOLD_SEC: float = 0.9
# 牌子上緣離畫面頂多遠，跟場景裡 MoneyPanel、ScorePanel、BasePanel 的 offset_top 一樣。
const TOP_BOARD_MARGIN_PX: float = 60.0

var _score_pop_tween: Tween = null

@onready var _result_word: BigWord = %ResultWord
@onready var _word_warm_up: BigWord = %WordWarmUp
@onready var _distance_label: Label = %DistanceLabel
@onready var _money_label: Label = %MoneyLabel
@onready var _score_label: Label = %ScoreLabel
@onready var _score_pop_label: Label = %ScorePopLabel
@onready var _base_lights: Node2D = %BaseLights
@onready var _pitch_type_label: Label = %PitchTypeLabel
@onready var _pitch_info_label: Label = %PitchInfoLabel
@onready var _center_board: Control = %CenterBoard
@onready var _top_board: Control = %TopBoard
@onready var _round_over: RoundOver = %RoundOver
@onready var _last_pitches: LastPitches = %LastPitches


func _ready() -> void:
	if not is_scene_complete():
		return
	_round_over.retry_pressed.connect(retry_pressed.emit)
	_round_over.endless_pressed.connect(endless_pressed.emit)
	# 場景裡擺的是 9:16 的位置。長螢幕的球場在畫面上比較低，結果字、距離、球速跟著往下，才不會壓到好球帶框和看板。
	var text_drop_px := BattingCamera.calc_extra_drop_px(get_viewport_rect().size)
	_center_board.offset_top += text_drop_px
	_center_board.offset_bottom += text_drop_px
	var board_drop_px := calc_top_board_drop_px(
		AdsPlayer.calc_safe_top_px(get_viewport_rect().size.x)
	)
	_top_board.offset_top += board_drop_px
	_top_board.offset_bottom += board_drop_px
	_warm_up_words()


# 牌子要往下移多少才不會被瀏海和動態島蓋到。本來就在安全區裡的手機不動。
static func calc_top_board_drop_px(safe_top_px: float) -> float:
	return maxf(safe_top_px - TOP_BOARD_MARGIN_PX, 0.0)


# 把字寫進框裡，太寬就縮小字級，邊框也算在寬度裡。位數會一直長的數字都用這個。
static func fit_text(label: Label, label_text: String, max_size_px: int) -> void:
	var font := label.get_theme_font("font")
	var outline_px := label.get_theme_constant("outline_size")
	var align := HORIZONTAL_ALIGNMENT_LEFT
	var width_px := font.get_string_size(label_text, align, -1.0, max_size_px).x
	var room_px := label.custom_minimum_size.x - outline_px
	var size_px := floori(max_size_px * minf(1.0, room_px / maxf(width_px, 1.0)))
	label.add_theme_font_size_override("font_size", size_px)
	label.text = label_text


func is_scene_complete() -> bool:
	var required_nodes: Array[Node] = [
		_result_word,
		_word_warm_up,
		_distance_label,
		_money_label,
		_score_label,
		_score_pop_label,
		_base_lights,
		_pitch_type_label,
		_pitch_info_label,
		_center_board,
		_top_board,
		_round_over,
		_last_pitches,
	]
	if required_nodes.any(func(node: Node) -> bool: return node == null):
		push_error("打擊畫面的字：場景裡少了節點（null 的那個）：%s" % [required_nodes])
		return false
	return _round_over.is_scene_complete()


# 錢、壘包、分數都是這一輪的帳的答案，這裡只拿去顯示。
func show_game_status(game_flow: GameFlow) -> void:
	fit_text(_money_label, MONEY_FORMAT % game_flow.money, MONEY_SIZE_PX)
	_show_bases(game_flow.is_base_occupied)
	fit_text(_score_label, str(game_flow.score), SCORE_SIZE_PX)


# 王牌擋掉的安打也跳「+0 分」，玩家才知道這一支沒算。
func pop_score(gained_score: int) -> void:
	if _score_pop_tween != null:
		_score_pop_tween.kill()
	fit_text(_score_pop_label, SCORE_POP_FORMAT % gained_score, SCORE_POP_SIZE_PX)
	_score_pop_label.show()
	_score_pop_tween = _create_physics_tween()
	var pop_tween := _score_pop_tween.tween_property(
		_score_pop_label, "scale", Vector2.ONE, SCORE_POP_SEC
	)
	pop_tween.from(Vector2.ONE * SCORE_POP_START_SCALE)
	pop_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_score_pop_tween.tween_interval(SCORE_POP_HOLD_SEC)
	_score_pop_tween.tween_callback(_score_pop_label.hide)


# 壘上有沒有人是比賽流程的答案，這裡只把有人的壘點亮。對不上壘數寧可不畫，免得亮錯壘。
func _show_bases(is_base_occupied: Array[bool]) -> void:
	if is_base_occupied.size() != _base_lights.get_child_count():
		push_error(
			(
				"打擊畫面的字：壘包有 %d 個，拿到 %d 個壘的答案，壘包小圖不動"
				% [_base_lights.get_child_count(), is_base_occupied.size()]
			)
		)
		return
	for base_index in range(_base_lights.get_child_count()):
		var base_light := _base_lights.get_child(base_index) as CanvasItem
		base_light.visible = is_base_occupied[base_index]


# 投手動之前就先說是哪一種球。上一球的結果字還在的話先讓位，等它收掉再出來。
func show_pitch_type(pitch_type: PitchPath.PitchType) -> void:
	_pitch_type_label.text = _get_pitch_type_text(pitch_type)
	_pitch_type_label.visible = not _result_word.visible


# 球速是球路模組的答案，這裡只排成字。
func show_pitch_speed(pitch_type: PitchPath.PitchType, speed_scale: float) -> void:
	var speed_kmh := PitchSpeed.get_speed_kmh(pitch_type, speed_scale)
	_pitch_info_label.text = PITCH_INFO_FORMAT % [speed_kmh, _get_pitch_type_text(pitch_type)]
	_pitch_info_label.visible = true


# 距離是判定模組的答案，這裡只排成字。
func show_result(outcome: TimingJudge.SwingOutcome, gained_score: int) -> void:
	_pitch_type_label.visible = false
	_distance_label.visible = outcome.distance_m > 0
	_distance_label.text = DISTANCE_FORMAT % outcome.distance_m
	_dress_result(_result_word, outcome.result)
	_slam_result_word()
	# 漏球時有人盜壘回來也要跳。
	if gained_score > 0 or PitcherTargets.HIT_BASE_COUNTS.has(outcome.result):
		pop_score(gained_score)


func hide_result() -> void:
	hide_result_text()
	_pitch_info_label.visible = false
	_pitch_type_label.visible = true


# 全壘打的球飛出去之後換外野看板閃大字，畫面中間的大字和距離要先讓開，不然會疊在看板上。
func hide_result_text() -> void:
	_result_word.visible = false
	_distance_label.visible = false


# 回傳投手要多等幾秒。結果字還在就等它收掉才砸。
func count_last_pitches(game_flow: GameFlow, clear_sec: float) -> float:
	return _last_pitches.play(game_flow.get_pitches_left(), clear_sec * int(_result_word.visible))


# 下一位投手亮卡：壘包和分數換成他開打時的，上一位最後那球的球種收掉。
func show_new_pitcher(game_flow: GameFlow) -> void:
	show_game_status(game_flow)
	_last_pitches.reset()
	_pitch_type_label.visible = false


# 看板要寫離最高分還差多少。
func get_best_score() -> int:
	return _round_over.get_store().get_best_score()


# 還沒解鎖的卡，商店不擺。
func get_locked_cards() -> Array[CardDeck.Card]:
	return RoundGoals.find_locked_cards(_round_over.get_store().has_achievement)


func show_round_over(game_flow: GameFlow) -> void:
	_pitch_type_label.visible = false
	_round_over.open(game_flow)
	round_over_opened.emit()


func hide_round_over() -> void:
	_round_over.close()


# 一個字第一次畫要先算字形，手機會頓一下。開場先用看不見的字把每一句畫過一遍，一格一句，打的時候就不用算。
# 場景裡的 WordWarmUp 留 0.01 的不透明度：全透明的東西引擎會跳過，等於沒畫。再縮成一個點，疊起來才看不到。
func _warm_up_words() -> void:
	_word_warm_up.visible = true
	for result: TimingJudge.SwingResult in RESULT_TEXTS:
		_dress_result(_word_warm_up, result)
		await get_tree().physics_frame
	for level: int in ComboShow.MESSAGES:
		ComboShow.dress_word(_word_warm_up, level)
		await get_tree().physics_frame
	_word_warm_up.visible = false


func _dress_result(word: BigWord, result: TimingJudge.SwingResult) -> void:
	var font_size_px: int = RESULT_FONT_SIZES_PX.get(result, MISS_FONT_SIZE_PX)
	var word_color: Color = RESULT_COLORS.get(result, MISS_COLOR)
	var level := HOME_RUN_LEVEL if result == TimingJudge.SwingResult.HOME_RUN else 0
	word.show_word(_get_result_text(result), font_size_px, word_color, level)


func _slam_result_word() -> void:
	_result_word.visible = true
	_result_word.scale = Vector2.ONE * RESULT_SLAM_START_SCALE
	var slam_tween := _create_physics_tween()
	(
		slam_tween
		. tween_property(_result_word, "scale", Vector2.ONE, RESULT_SLAM_SEC)
		. set_trans(Tween.TRANS_BACK)
		. set_ease(Tween.EASE_OUT)
	)


# 打擊的時間都在 physics 往前推，字的補間也一樣，跟投下一球的計時器同一個步調。
func _create_physics_tween() -> Tween:
	return create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)


func _get_pitch_type_text(pitch_type: PitchPath.PitchType) -> String:
	if not PITCH_TYPE_TEXTS.has(pitch_type):
		push_error("打擊畫面的字：不認得的球種（%d），當成變速球顯示" % pitch_type)
		return CHANGEUP_TEXT
	return PITCH_TYPE_TEXTS[pitch_type]


func _get_result_text(result: TimingJudge.SwingResult) -> String:
	if not RESULT_TEXTS.has(result):
		push_error("打擊畫面的字：不認得的判定結果（%d），當成好球顯示" % result)
		return NO_SWING_TEXT
	return RESULT_TEXTS[result]
