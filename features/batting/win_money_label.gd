class_name WinMoneyLabel
extends Label
## 商店標題下面那一行：這次領的錢是怎麼來的，幾支全壘打、剩幾球各多少。
## 以前只寫一個總數，看不出來剩越多球領越多（多米 2026-12-29）。

const WIN_MONEY_FORMAT: String = "全壘打 %d 支 +%d　剩 %d 球 +%d　其他 +%d"
const LINE_SIZE_PX: int = 44


# 沒打到也照寫 +0，玩家才知道下一位可以從哪裡多賺。接著上次打的那間店沒有剛領的錢，空著。
func show_win_money(game_flow: GameFlow) -> void:
	var earned_money := game_flow.last_earned_money
	if earned_money == 0:
		text = ""
		return
	var home_run_count := game_flow.pitcher_home_run_count
	var home_run_money := PitcherTargets.calc_bonus_money(home_run_count)
	var pitches_left := game_flow.get_pitches_left()
	var pitch_money := PitcherTargets.calc_bonus_money(pitches_left)
	# 其他是固定領的、利息、王牌和存錢筒。
	var other_money := earned_money - home_run_money - pitch_money
	var parts: Array[int] = [home_run_count, home_run_money, pitches_left, pitch_money, other_money]
	BattingHud.fit_text(self, WIN_MONEY_FORMAT % parts, LINE_SIZE_PX)
