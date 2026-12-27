class_name FpsBadge
extends Label
## 測試版左下角的小字：現在幾幀、最近十秒最低幾幀、貼圖用了多少記憶體。拿手機玩的人把數字唸給我們聽。
## 只有測試版看得到。開關是 export_presets.cfg 的 custom_features，上架前把裡面的 fps_badge 刪掉就不會出現。
## 電腦上要看，跑遊戲時在最後面加 -- fps_badge。

const FEATURE_NAME: String = "fps_badge"
const BADGE_FORMAT: String = "%d 幀\n最低 %d\n貼圖 %d MB"
# 每次更新算一筆，留最近二十筆，剛好十秒（場景裡的 RefreshTimer 每 0.5 秒一次）。
const HISTORY_COUNT: int = 20
const USEC_PER_SEC: float = 1000000.0
const BYTES_PER_MB: float = 1048576.0

var _recent_fps: Array[int] = []
var _last_ticks_usec: int = 0
var _last_drawn_count: int = 0

@onready var _refresh_timer: Timer = %RefreshTimer


func _ready() -> void:
	visible = is_wanted()
	if not visible:
		return
	if _refresh_timer == null:
		push_error("幀率角標：場景裡少了 RefreshTimer，不顯示")
		visible = false
		return
	_refresh_timer.timeout.connect(_refresh)
	_refresh_timer.start()


static func is_wanted() -> bool:
	return OS.has_feature(FEATURE_NAME) or FEATURE_NAME in OS.get_cmdline_user_args()


# 自己數畫了幾格，不用 Performance 的幀率：那個一秒才更新一次，頓一下會被平均掉。
func _refresh() -> void:
	var ticks_usec := Time.get_ticks_usec()
	var drawn_count := Engine.get_frames_drawn()
	var elapsed_sec := (ticks_usec - _last_ticks_usec) / USEC_PER_SEC
	var fps := roundi((drawn_count - _last_drawn_count) / elapsed_sec)
	# 第一次只記起點：開場載入那段不算，不然最低會一直是載入的那個數字。
	var is_first := _last_ticks_usec == 0
	_last_ticks_usec = ticks_usec
	_last_drawn_count = drawn_count
	if is_first:
		return
	_recent_fps.append(fps)
	if _recent_fps.size() > HISTORY_COUNT:
		_recent_fps.pop_front()
	var texture_mb := Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / BYTES_PER_MB
	text = BADGE_FORMAT % [fps, _recent_fps.min(), roundi(texture_mb)]
