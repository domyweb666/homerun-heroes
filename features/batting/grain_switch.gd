class_name GrainSwitch
extends Control
## 暫時的比較開關：按一下在「原本、細顆粒、粗顆粒」之間換，讓多米邊打邊比（美術改版第 1 片）。
## 做法是請 Godot 把 3D 球場用比較少的格子畫，放大到螢幕時不抹平。牌子和字是 2D，不受影響。
## 只改怎麼畫，球在哪、判定、時間都不經過這裡。
## 多米選定之後，這個場景和腳本拆掉，選上的那個數字搬去專案設定。

enum Grain { ORIGINAL, FINE, CHUNKY }

const GRAIN_TEXTS: Dictionary[Grain, String] = {
	Grain.ORIGINAL: "顆粒：原本",
	Grain.FINE: "顆粒：細",
	Grain.CHUNKY: "顆粒：粗",
}
const NEXT_GRAINS: Dictionary[Grain, Grain] = {
	Grain.ORIGINAL: Grain.FINE,
	Grain.FINE: Grain.CHUNKY,
	Grain.CHUNKY: Grain.ORIGINAL,
}
# 球場橫向大約畫成幾格。實際格數每支手機差一點，見 calc_cell_px。
const TARGET_WIDTHS_PX: Dictionary[Grain, int] = {
	Grain.FINE: 270,
	Grain.CHUNKY: 180,
}

# static 才能撐過「再來一次」重載畫面。不存檔：遊戲關掉再開就回到原本的畫法。
static var current_grain: Grain = Grain.ORIGINAL

@onready var _switch_button: Button = %SwitchButton


func _ready() -> void:
	if _switch_button == null:
		push_error("顆粒開關：場景裡少了切換鈕，這一輪照原本的畫法")
		return
	# 跟著上方的牌子一起避開瀏海和動態島，不然鈕會疊在好球牌子上。
	var board_drop_px := BattingHud.calc_top_board_drop_px(
		AdsPlayer.calc_safe_top_px(get_viewport_rect().size.x)
	)
	_switch_button.offset_top += board_drop_px
	_switch_button.offset_bottom += board_drop_px
	_switch_button.pressed.connect(_on_switch_button_pressed)
	_show_current_grain()


## 一格佔螢幕上幾個點。取整數，每一格才一樣大；除不盡的話有的格子寬、有的窄，畫面一動就會閃。
static func calc_cell_px(grain: Grain, window_width_px: int) -> int:
	if grain == Grain.ORIGINAL:
		return 1
	if window_width_px <= 0:
		push_error("顆粒開關：螢幕寬度不合法（%d），照原本的畫法" % window_width_px)
		return 1
	return maxi(roundi(float(window_width_px) / TARGET_WIDTHS_PX[grain]), 1)


func _on_switch_button_pressed() -> void:
	current_grain = NEXT_GRAINS[current_grain]
	_show_current_grain()


func _show_current_grain() -> void:
	_switch_button.text = GRAIN_TEXTS[current_grain]
	var cell_px := calc_cell_px(current_grain, get_window().size.x)
	var viewport := get_viewport()
	# 一格一點就是原本的畫法，放大方式也還原成專案預設的，兩邊才真的一模一樣。
	var is_original := cell_px == 1
	viewport.scaling_3d_mode = (
		Viewport.SCALING_3D_MODE_BILINEAR if is_original else Viewport.SCALING_3D_MODE_NEAREST
	)
	viewport.scaling_3d_scale = 1.0 / cell_px
