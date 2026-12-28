class_name StartScreen
extends Control
## 打開遊戲先看到的開始畫面：一張海報、遊戲名稱和一顆大按鈕（多米 2026-12-28 說按了才開始對決，海報選了剪影大軍那張）。
## 只在打開遊戲時出現一次，「再來一次」「繼續打」不回這裡。
## 蓋滿畫面、疊在點擊區上面，點按鈕以外的地方沒有反應。這一輪從哪裡開始由打擊畫面決定。

signal start_pressed

const TITLE_TOP_TEXT: String = "全壘打"
const TITLE_BOTTOM_TEXT: String = "英雄"
const NEW_ROUND_TEXT: String = "開始"
const RESUME_TEXT: String = "接著打"
# 按鈕慢慢變大再縮回來，手指才知道要按哪裡。
const PULSE_SCALE: float = 1.06
const PULSE_SEC: float = 0.7
# 螢幕比海報矮的時候，裁掉的部分有幾成從上面裁。上面留給標題，裁多了標題會壓到後排的眼睛。
const POSTER_TOP_CROP_RATIO: float = 0.25
# 按鈕的正中間落在海報由上往下的幾成：主角的小腿，下面露出整隻鞋（多米 2026-12-28 說往上移）。
const BUTTON_POSTER_RATIO: float = 0.834
# 短螢幕海報下面被裁掉，按鈕最低停在離底邊這麼遠，才不會掉出畫面。
const BUTTON_BOTTOM_GAP_PX: float = 100.0
const FADE_SEC: float = 0.35
# 球場先在海報後面畫這麼久才停，第一次畫的那一下頓（電腦上量到 0.1～0.2 秒）就不會落在按開始的時候。
const FIELD_WARM_UP_SEC: float = 1.0

var _covered_parts: Array[Node] = []
var _pulse_tween: Tween = null
var _field_tween: Tween = null
var _fade_tween: Tween = null

@onready var _poster: TextureRect = %StartPoster
@onready var _title_top: Label = %TitleTop
@onready var _title_bottom: Label = %TitleBottom
@onready var _start_button: Button = %StartButton


func _ready() -> void:
	if not is_scene_complete():
		return
	_start_button.pressed.connect(_on_start_button_pressed)
	resized.connect(_fit_poster)
	_fit_poster()


func is_scene_complete() -> bool:
	var parts: Array[Node] = [_poster, _title_top, _title_bottom, _start_button]
	if parts.has(null) or _poster.texture == null:
		push_error("開始畫面：場景裡少了海報、標題或 StartButton")
		return false
	return true


# covered_parts 是按下去之前不能露出來的東西，按了才還回去。
func open(can_resume: bool, covered_parts: Array[Node]) -> void:
	_covered_parts = covered_parts
	_show_covered_parts(false)
	_title_top.text = TITLE_TOP_TEXT
	_title_bottom.text = TITLE_BOTTOM_TEXT
	_start_button.text = RESUME_TEXT if can_resume else NEW_ROUND_TEXT
	visible = true
	_pulse_button()
	_field_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_field_tween.tween_interval(FIELD_WARM_UP_SEC)
	# 海報不透明、蓋滿畫面，後面的球場不用一直畫，手機比較不燙。
	_field_tween.tween_callback(func() -> void: get_viewport().disable_3d = true)


# 遊戲在按下的當下就開始，海報只是蓋在上面慢慢變透明。連點兩下時第二下已經在收了，不會開兩輪。
func _on_start_button_pressed() -> void:
	if not visible or _fade_tween != null:
		return
	_pulse_tween.kill()
	_field_tween.kill()
	# 先開回來再淡出，露出來的第一格才不會是黑的。
	get_viewport().disable_3d = false
	# 海報還沒淡完，底下的商店和球場也要按得到。
	mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	_fade_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_fade_tween.tween_property(self, "modulate:a", 0.0, FADE_SEC)
	_fade_tween.tween_callback(hide)
	_show_covered_parts(true)
	start_pressed.emit()


# 海報永遠蓋滿畫面，不露出後面的球場。
func _fit_poster() -> void:
	var poster_size := _poster.texture.get_size()
	var cover_scale := maxf(size.x / poster_size.x, size.y / poster_size.y)
	_poster.size = poster_size * cover_scale
	var extra_px := _poster.size - size
	_poster.position = -extra_px * Vector2(0.5, POSTER_TOP_CROP_RATIO)
	var button_height_px := _start_button.size.y
	var button_middle_px := _poster.position.y + _poster.size.y * BUTTON_POSTER_RATIO
	var lowest_top_px := size.y - BUTTON_BOTTOM_GAP_PX - button_height_px
	_start_button.position.y = minf(button_middle_px - button_height_px * 0.5, lowest_top_px)


# 平面的牌子和 3D 的人沒有共同的顯示開關，分開處理。
func _show_covered_parts(is_shown: bool) -> void:
	for part in _covered_parts:
		if part is CanvasItem:
			(part as CanvasItem).visible = is_shown
		elif part is Node3D:
			(part as Node3D).visible = is_shown
		else:
			push_error("開始畫面：%s 沒有顯示開關，藏不起來" % part)


func _pulse_button() -> void:
	_start_button.pivot_offset = _start_button.size * 0.5
	_pulse_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_loops()
	_pulse_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_pulse_tween.tween_property(_start_button, "scale", Vector2.ONE * PULSE_SCALE, PULSE_SEC)
	_pulse_tween.tween_property(_start_button, "scale", Vector2.ONE, PULSE_SEC)
