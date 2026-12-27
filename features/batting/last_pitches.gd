class_name LastPitches
extends Control
## 最後五球的紅色倒數大字，投球前砸在看板上方。頭尾兩次字大、停久一點，中間三次小一號、停短一點，才不會每球都被打斷。
## 只管顯示。還剩幾球由外面傳進來，要讓投手多等幾秒回傳給外面，這裡不停投手。
## 用紅色：黃色大字是全壘打，拿來倒數會像好消息。

const TEXTS: Dictionary[int, String] = {
	5: "剩5球",
	4: "剩4球",
	3: "剩3球",
	2: "剩2球",
	1: "最後一球",
}
const BIG_COUNTS: Array[int] = [5, 1]
const WORD_COLOR: Color = Color("ff3b30")
const BIG_SIZE_PX: int = 184
const SMALL_SIZE_PX: int = 124
# 投手多等這麼久。字停的時間要讓它在球出手之前收掉。
const BIG_WAIT_SEC: float = 1.5
const SMALL_WAIT_SEC: float = 1.0
const SLAM_START_SCALE: float = 2.6
const SLAM_SEC: float = 0.14

var _tween: Tween = null
# 界外球、好眼力不扣球數，同一個數字不再砸第二次。
var _shown_count: int = 0

@onready var _word: BigWord = %Word
@onready var _big_sound: AudioStreamPlayer = %BigSound
@onready var _small_sound: AudioStreamPlayer = %SmallSound


func _ready() -> void:
	visible = false
	if not is_scene_complete():
		return
	_warm_up()


func is_scene_complete() -> bool:
	if _word == null or _big_sound == null or _small_sound == null:
		push_error("最後五球：場景裡少了 Word、BigSound 或 SmallSound")
		return false
	return true


# 換投手要重新數。
func reset() -> void:
	_shown_count = 0


# 回傳投手要多等幾秒，不用提醒就是 0。delay_sec 是等上一球的結果字收掉。
func play(pitches_left: int, delay_sec: float) -> float:
	if pitches_left == _shown_count or not TEXTS.has(pitches_left):
		return 0.0
	_shown_count = pitches_left
	if _tween != null:
		_tween.kill()
	visible = false
	var is_big := pitches_left in BIG_COUNTS
	var wait_sec := BIG_WAIT_SEC if is_big else SMALL_WAIT_SEC
	var sound := _big_sound if is_big else _small_sound
	_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_tween.tween_interval(delay_sec)
	_tween.tween_callback(_dress.bind(pitches_left))
	_tween.tween_callback(show)
	var slam := _tween.tween_property(self, "scale", Vector2.ONE, SLAM_SEC)
	slam.from(Vector2.ONE * SLAM_START_SCALE)
	slam.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_callback(sound.play)
	_tween.tween_interval(wait_sec - SLAM_SEC)
	_tween.tween_callback(hide)
	return wait_sec


func _dress(pitches_left: int) -> void:
	modulate.a = 1.0
	var size_px := BIG_SIZE_PX if pitches_left in BIG_COUNTS else SMALL_SIZE_PX
	_word.show_word(TEXTS[pitches_left], size_px, WORD_COLOR, 0)


# 第一次畫字手機會頓一下，開場先用看不見的字畫過一遍。留 0.01 的不透明度，全透明引擎會跳過。
func _warm_up() -> void:
	scale = Vector2.ONE * 0.01
	visible = true
	for pitches_left: int in TEXTS:
		_dress(pitches_left)
		modulate.a = 0.01
		await get_tree().physics_frame
	visible = false
