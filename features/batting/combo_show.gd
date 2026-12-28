class_name ComboShow
extends Control
## 連轟演出：全壘打連到第 2 支開始，大字從很大砸下來，落地震一下、閃光、噴放射線，手機跟著震。
## 連越多字越大、越亮、光越多，顏色一級一級變，8 支以上是金色。字長什麼樣子在 BigWord。
## 只管演。連到第幾支、多拿幾分由慶祝動畫的 combo_hit 傳進來，這裡不判定、不記帳，也不吃點擊。
## 大字擺在手上的卡底下，位置在場景的 Spot。瀏海把卡往下推的手機，大字跟著往下。

# 這幾張表都照「連到第幾支」查，多米 2026-12-21 定的字。
const MESSAGES: Dictionary[int, String] = {
	2: "雙響砲！",
	3: "三連轟！",
	4: "四連轟！",
	5: "五連轟！",
	6: "擋不住了！",
	7: "接管比賽！",
	8: "全壘打之神！",
}
# 大字底下那一行，跟著大字一起來、一起走。
const STREAK_SCORE_FORMAT: String = "連轟 +%d 分"
# 最後一級，再多支也是這一句。
const MAX_COMBO: int = 8
const COLORS: Dictionary[int, Color] = {
	2: Color("ffd91a"),
	3: Color("ff9412"),
	4: Color("ff5c4d"),
	5: Color("e31b33"),
	6: Color("ff5ac8"),
	7: Color("9a5cff"),
	8: Color("ffd91a"),
}
# 字數多的 BigWord 會自己縮到畫面放得下，後面幾級靠顏色、裝飾、光線和震動撐場面。
const FONT_SIZES_PX: Dictionary[int, int] = {2: 230, 3: 244, 4: 258, 5: 272, 6: 260, 7: 260, 8: 260}
# 從第 2 支的樣子到最高一級，光線幾根、多長、多不透明，閃光多亮，字抖多大，手機震多久。
const RAY_COUNTS: Vector2 = Vector2(14.0, 26.0)
const RAY_LENGTHS_PX: Vector2 = Vector2(620.0, 1150.0)
const RAY_ALPHAS: Vector2 = Vector2(0.45, 0.8)
const FLASH_ALPHAS: Vector2 = Vector2(0.3, 0.6)
const SHAKES_PX: Vector2 = Vector2(16.0, 46.0)
const VIBRATIONS_MSEC: Vector2 = Vector2(60.0, 260.0)

# 整段要在 Celebration.HOME_RUN_SEC 之內演完，不留到下一球。
const SLAM_SEC: float = 0.13
const SETTLE_SEC: float = 0.16
const SHAKE_SEC: float = 0.3
const FLASH_FADE_SEC: float = 0.2
const LEAVE_AT_SEC: float = 0.95
const LEAVE_SEC: float = 0.2
const SLAM_START_SCALE: float = 4.5
# 落地那一下壓扁，再彈回來。
const SQUASH_SCALE: Vector2 = Vector2(1.16, 0.82)
const LEAVE_SCALE: Vector2 = Vector2(1.3, 1.3)
const SHAKE_WAVES_PER_SEC: Vector2 = Vector2(15.0, 11.0)
# 光線一長一短交錯。中間留空不畫，字後面才不會糊成一團亮。
const SHORT_RAY_SHARE: float = 0.62
const RAY_INNER_PX: float = 60.0
const RAY_WIDTH_SHARE: float = 0.42
const RAY_TURN_RAD: float = 0.35
const RAY_START_SCALE: float = 0.25
# 最高一級的光線一根金、一根橘。
const TOP_RAY_COLOR: Color = Color("ff9412")

var _tween: Tween = null
var _ray_count: int = 0
var _ray_length_px: float = 0.0
var _ray_color: Color = Color.WHITE
var _is_top: bool = false

@onready var _flash: ColorRect = %Flash
@onready var _spot: Control = %Spot
@onready var _center: Control = %Center
@onready var _rays: Node2D = %Rays
@onready var _word: BigWord = %Word
@onready var _streak_score_label: Label = %StreakScoreLabel


func _ready() -> void:
	_rays.draw.connect(_draw_rays)
	var safe_top_px := AdsPlayer.calc_safe_top_px(get_viewport_rect().size.x)
	_spot.position.y += BattingHud.calc_top_board_drop_px(safe_top_px)
	stop()


# 連幾支算哪一級。超過最後一級都算最後一級；還沒連起來回 0。
static func calc_level(combo_count: int) -> int:
	return 0 if combo_count < GameFlow.COMBO_START_STREAK else mini(combo_count, MAX_COMBO)


# 這一級有多盛大：剛連起來是 0，最後一級是 1。
static func calc_power(combo_count: int) -> float:
	var level := calc_level(combo_count)
	return clampf(inverse_lerp(GameFlow.COMBO_START_STREAK, MAX_COMBO, level), 0.0, 1.0)


func play(combo_count: int, streak_score: int) -> void:
	stop()
	var level := calc_level(combo_count)
	if level == 0:
		return
	var power := calc_power(combo_count)
	_is_top = level == MAX_COMBO
	dress_word(_word, level)
	_streak_score_label.text = STREAK_SCORE_FORMAT % streak_score
	_ray_count = roundi(lerpf(RAY_COUNTS.x, RAY_COUNTS.y, power))
	_ray_length_px = lerpf(RAY_LENGTHS_PX.x, RAY_LENGTHS_PX.y, power)
	_ray_color = Color(COLORS[level], lerpf(RAY_ALPHAS.x, RAY_ALPHAS.y, power))
	_rays.queue_redraw()
	visible = true
	_tween = create_tween().set_parallel().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_slam_word(lerpf(SHAKES_PX.x, SHAKES_PX.y, power))
	_light_up(lerpf(FLASH_ALPHAS.x, FLASH_ALPHAS.y, power))
	var vibrate_msec := roundi(lerpf(VIBRATIONS_MSEC.x, VIBRATIONS_MSEC.y, power))
	_tween.tween_callback(Input.vibrate_handheld.bind(vibrate_msec)).set_delay(SLAM_SEC)
	_tween.tween_property(_center, "modulate:a", 0.0, LEAVE_SEC).set_delay(LEAVE_AT_SEC)
	_tween.tween_callback(stop).set_delay(LEAVE_AT_SEC + LEAVE_SEC)


# 馬上收乾淨。演完了再呼叫也沒關係。
func stop() -> void:
	if _tween != null:
		_tween.kill()
	visible = false
	_flash.color.a = 0.0
	_rays.visible = false
	_center.modulate.a = 1.0
	_word.scale = Vector2.ONE
	_shake_word(SHAKE_SEC, 0.0)


# 開場預先畫字也用這一份，字級和顏色才會跟真的演出一樣。
static func dress_word(word: BigWord, level: int) -> void:
	word.show_word(MESSAGES[level], FONT_SIZES_PX[level], COLORS[level], level)


# 字從很大摔到定位，落地壓扁彈回來、抖一陣子，最後往外散掉。
func _slam_word(shake_px: float) -> void:
	var slam := _tween.tween_property(_word, "scale", Vector2.ONE, SLAM_SEC)
	slam.from(Vector2.ONE * SLAM_START_SCALE).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var settle := _tween.tween_property(_word, "scale", Vector2.ONE, SETTLE_SEC)
	settle.from(SQUASH_SCALE).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	settle.set_delay(SLAM_SEC)
	_tween.tween_method(_shake_word.bind(shake_px), 0.0, SHAKE_SEC, SHAKE_SEC).set_delay(SLAM_SEC)
	var leave := _tween.tween_property(_word, "scale", LEAVE_SCALE, LEAVE_SEC)
	leave.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD).set_delay(LEAVE_AT_SEC)
	_tween.tween_method(_word.set_shine, 0.0, 1.0, LEAVE_AT_SEC - SLAM_SEC).set_delay(SLAM_SEC)


# 落地才亮。全畫面只閃這一次，連著閃會刺眼。
func _light_up(flash_alpha: float) -> void:
	_tween.tween_property(_flash, "color:a", 0.0, FLASH_FADE_SEC).from(flash_alpha).set_delay(
		SLAM_SEC
	)
	_tween.tween_callback(_rays.show).set_delay(SLAM_SEC)
	var grow := _tween.tween_property(_rays, "scale", Vector2.ONE, SETTLE_SEC)
	grow.from(Vector2.ONE * RAY_START_SCALE).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	grow.set_delay(SLAM_SEC)
	_tween.tween_property(_rays, "rotation", RAY_TURN_RAD, LEAVE_AT_SEC).from(0.0).set_delay(
		SLAM_SEC
	)


func _shake_word(elapsed_sec: float, shake_px: float) -> void:
	var remaining := 1.0 - elapsed_sec / SHAKE_SEC
	var wave_rad := SHAKE_WAVES_PER_SEC * TAU * elapsed_sec
	_center.position = Vector2(cos(wave_rad.x), cos(wave_rad.y)) * shake_px * remaining


# 一根光線是一個三角形，外面那一頭寬、而且淡到看不見。
func _draw_rays() -> void:
	var step_rad := TAU / maxi(_ray_count, 1)
	for ray_index in range(_ray_count):
		var ray_direction := Vector2.from_angle(step_rad * ray_index)
		var length_share := 1.0 if ray_index % 2 == 0 else SHORT_RAY_SHARE
		var tip := ray_direction * _ray_length_px * length_share
		var half_width := ray_direction.orthogonal() * step_rad * _ray_length_px * length_share
		half_width *= RAY_WIDTH_SHARE * 0.5
		var corners := PackedVector2Array(
			[ray_direction * RAY_INNER_PX, tip + half_width, tip - half_width]
		)
		var inner_color := _ray_color
		if _is_top and ray_index % 2 == 1:
			inner_color = Color(TOP_RAY_COLOR, _ray_color.a)
		var outer_color := Color(inner_color, 0.0)
		_rays.draw_polygon(corners, PackedColorArray([inner_color, outer_color, outer_color]))
