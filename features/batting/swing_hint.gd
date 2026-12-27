class_name SwingHint
extends Label
## 新的一輪第一球之前，在好球帶下面的紅土上寫一句話，揮過第一棒就收掉。
## 沒打完過任何一輪的人看到的是怎麼打；上一局的存檔壞掉時先說那件事，開局沒有商店可以說了。
## 只管顯示。什麼時候開新的一輪、什麼時候準備投球、什麼時候揮棒都由打擊畫面說。
## 擺在跳分的位置：不擋球和圓圈，而且要揮了棒才會跳分，兩個不會疊在一起。

const HOW_TO_TEXT: String = "圓圈變綠就點"


func _ready() -> void:
	# 場景裡擺的是 9:16 的位置，長螢幕跟著球場往下，跟結果字同一個算法。
	var text_drop_px := BattingCamera.calc_extra_drop_px(get_viewport_rect().size)
	offset_top += text_drop_px
	offset_bottom += text_drop_px
	clear()


# 先記下這一輪要說什麼，等第一球準備好才亮，不會疊在投手亮卡上。notice 是空字串代表存檔沒事。
func set_up_round(best_score: int, notice: String) -> void:
	clear()
	if not notice.is_empty():
		text = notice
	elif best_score == 0:
		text = HOW_TO_TEXT


func show_before_pitch() -> void:
	visible = not text.is_empty()


func clear() -> void:
	text = ""
	visible = false
