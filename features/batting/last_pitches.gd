class_name LastPitches
extends Control
## 剩五球的紅色大字，投球前砸在看板上方。每位投手只提醒這一次。
## 以前剩 4、3、2、1 球也各砸一次，多米 2026-12-28 說會打斷節奏，拿掉了。
## 只管顯示。還剩幾球由外面傳進來，要讓投手多等幾秒回傳給外面，這裡不停投手。
## 用紅色：黃色大字是全壘打，拿來倒數會像好消息。

const REMIND_COUNT: int = 5
const TEXT: String = "剩5球"
const WORD_COLOR: Color = Color("ff3b30")
const WORD_SIZE_PX: int = 184
# 投手多等這麼久。字停的時間要讓它在球出手之前收掉。
const WAIT_SEC: float = 1.5
const SLAM_START_SCALE: float = 2.6
const SLAM_SEC: float = 0.14

var _tween: Tween = null
# 界外球、好眼力不扣球數，球數停在同一個數字時不再砸第二次。
var _is_shown: bool = false

@onready var _word: BigWord = %Word
@onready var _sound: AudioStreamPlayer = %Sound


func _ready() -> void:
	visible = false
	if not is_scene_complete():
		return
	_warm_up()


func is_scene_complete() -> bool:
	if _word == null or _sound == null:
		push_error("最後五球：場景裡少了 Word 或 Sound")
		return false
	return true


# 換投手要重新數。
func reset() -> void:
	_is_shown = false


# 回傳投手要多等幾秒，不用提醒就是 0。delay_sec 是等上一球的結果字收掉。
func play(pitches_left: int, delay_sec: float) -> float:
	if _is_shown or pitches_left != REMIND_COUNT:
		return 0.0
	_is_shown = true
	if _tween != null:
		_tween.kill()
	visible = false
	_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_tween.tween_interval(delay_sec)
	_tween.tween_callback(_dress)
	_tween.tween_callback(show)
	var slam := _tween.tween_property(self, "scale", Vector2.ONE, SLAM_SEC)
	slam.from(Vector2.ONE * SLAM_START_SCALE)
	slam.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_callback(_sound.play)
	_tween.tween_interval(WAIT_SEC - SLAM_SEC)
	_tween.tween_callback(hide)
	return WAIT_SEC


func _dress() -> void:
	modulate.a = 1.0
	_word.show_word(TEXT, WORD_SIZE_PX, WORD_COLOR, 0)


# 第一次畫字手機會頓一下，開場先用看不見的字畫過一遍。留 0.01 的不透明度，全透明引擎會跳過。
func _warm_up() -> void:
	scale = Vector2.ONE * 0.01
	visible = true
	_dress()
	modulate.a = 0.01
	await get_tree().physics_frame
	visible = false
