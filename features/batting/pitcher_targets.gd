class_name PitcherTargets
extends RefCounted
## 打出什麼有幾分、推幾個壘、第幾位投手要拿幾分才過關、打贏領多少錢（規格在 .vibe/計畫覆誦-比分制.md，分數看第十段）。
## 從 GameFlow 拆出來的，只做計算。

# 每一支安打馬上有分，多米才看得懂（2026-12-24 從比分制改回來）。全部用加的，倍率只有卡片才有。連續安打不加成，對同一位投手連續全壘打才有（看下面的 STREAK_SCORE）。
const HIT_SCORES: Dictionary[TimingJudge.SwingResult, int] = {
	TimingJudge.SwingResult.SINGLE: 10,
	TimingJudge.SwingResult.DOUBLE: 20,
	TimingJudge.SwingResult.HOME_RUN: 40,
}
# 安打往前推幾個壘。四個壘就是繞一圈回本壘。
const HIT_BASE_COUNTS: Dictionary[TimingJudge.SwingResult, int] = {
	TimingJudge.SwingResult.SINGLE: 1,
	TimingJudge.SwingResult.DOUBLE: 2,
	TimingJudge.SwingResult.HOME_RUN: 4,
}
# 每跑回本壘一個人再加這麼多，全壘打的打者自己也算一個。
const RUN_SCORE: int = 15
# 對同一位投手連續全壘打，第 2 支起每支多給這麼多（多米 2026-12-28 說要有）。卡片的倍率不乘這一份，換投手就從頭算。
# 試過越連越多的 10、20、30 分，模擬的高手通關從 77% 跳到 93%，太簡單，所以每支都一樣。
const STREAK_SCORE: int = 10
# 每位投手要拿幾分才過關，照上場順序。每三位最後一位是王牌。
# 2026-12-24 晚用 art/arena/tools/score_rate.gd 重訂：會挑卡的一般玩家約一成通關、高手約七成五，
# 一般玩家打贏第 3 位不超過八成。第 1、2 位再低，一般玩家平均不到 5 球就過關。
# 第 3 位不排快手之後變好過，從 250 調到 270 才守得住那八成。
# 第 3 位比第 4 位高、冠軍一口氣跳上去，是故意讓王牌難過。
# 2026-12-25 第 6、9 位王牌調高、冠軍調低一點：原本第 4 到 11 位幾乎不會輸，到冠軍才一次卡死。
# 第 6 位再高的話，抽到只投 7 球的快手會太看手氣。
# 2026-12-28 大改造後用同一支模擬重訂：全壘打變多、有了倍率卡，照舊的分數高手每輪都通關、一般玩家四成通關。
# 第 1 位少 20 分：開局沒有商店，他那一關手上一定沒有卡，新手打贏他的比例才跟改造前一樣。
# 後面的不能太低，不然湊齊倍率卡一球就過關：第 5 位時代跑、留壘、機動隊、第四棒、趁勝追擊的第一球全壘打是 227 分，
# 第 7、8 位時代跑、得點圈、第四棒、趁勝追擊、背水戰是 233 分，目標都要比它高。
# 2026-12-29 第 7 到 11 位調高：多米一次就打到第九位，說難度突然下降很多，以前高手打他們大約 4 球就過。
# 同一天獎金改成分級，錢變少、卡變弱，第 6 位和冠軍因此低一點點，前五位沒動。
const TARGETS: Array[int] = [135, 175, 280, 215, 230, 240, 255, 275, 300, 310, 325, 545]
# 通關後的無盡：從這個分數開始，每多一位再多一點。沒有終點，打到過不了為止。
# 起點比冠軍低：冠軍是整輪最難的一關，從他再往上加，通關的高手大多下一位就倒。
# 2026-12-28 跟著上面一起重訂：模擬的高手通關後，中間是再打贏 5 位。照舊的 350 分、每位加 25 分會多打贏 13 位。
const ENDLESS_FIRST_TARGET: int = 440
const ENDLESS_TARGET_STEP: int = 30
# 每次過關固定領的。多米 2026-12-23 嫌錢太多，要守住每次進店平均只買得起一兩張。
const WIN_MONEY: int = 1
const BOSS_MONEY: int = 2
# 過關時剩幾球、對這位投手打了幾支全壘打，各自每 3 個算一級，一級 1 元：1 到 3 領 1 元、4 到 6 領 2 元，照這樣往上。
# 多米 2026-12-29 說要有這兩份獎金，但一球一元、一支一元會讓錢越滾越多，所以分級。被鐵壁擋掉的全壘打不算。
const BONUS_MONEY_STEP: int = 3
# 利息：過關那一刻手上每 5 元多領 1 元，讓人會想忍著不花（多米 2026-12-23 同意加）。
# 要有上限，不然不買卡一直存就變成唯一的打法。高手會存一堆，2026-12-24 上限從 2 元降成 1 元。
const INTEREST_STEP_MONEY: int = 5
const INTEREST_MAX: int = 1
# 商店花錢換一批卡：同一次進店可以一直換，第一次這麼多，之後每換一次再貴一點，下一次進店從頭算（多米 2026-12-28 同意）。
# 卡滿五張之後錢才有地方花。2026-12-28 跑過模擬，照起始值沒改：高手平均每兩次進店按一次，打完剩的錢從 30 元降到 5 元左右。
const REFRESH_MONEY: int = 2
const REFRESH_STEP_MONEY: int = 1


# 一球得幾分，卡片多給的另外加。漏球沒有底分，盜壘回來的人照算。
static func calc_swing_score(result: TimingJudge.SwingResult, home_runner_count: int) -> int:
	return HIT_SCORES.get(result, 0) + home_runner_count * RUN_SCORE


# home_run_streak 是對這位投手連續第幾支全壘打。第 1 支和沒打全壘打都是 0 分。
static func calc_streak_score(home_run_streak: int) -> int:
	return STREAK_SCORE if home_run_streak >= GameFlow.COMBO_START_STREAK else 0


static func calc_target_score(order: int) -> int:
	if not is_endless(order):
		return TARGETS[order]
	return ENDLESS_FIRST_TARGET + (order - TARGETS.size()) * ENDLESS_TARGET_STEP


# 通關之後的投手。
static func is_endless(order: int) -> bool:
	return order >= TARGETS.size()


static func calc_interest(held_money: int) -> int:
	return mini(floori(float(held_money) / INTEREST_STEP_MONEY), INTEREST_MAX)


# refresh_count 是這次進店已經換過幾次。
static func calc_refresh_money(refresh_count: int) -> int:
	return REFRESH_MONEY + refresh_count * REFRESH_STEP_MONEY


# 剩幾球、打了幾支全壘打都問這裡，換成多領幾元。
static func calc_bonus_money(earned_count: int) -> int:
	return ceili(float(earned_count) / BONUS_MONEY_STEP)


# held_money 是領錢之前手上有多少，home_run_count 是對這位投手打了幾支全壘打。
static func calc_win_money(
	pitches_left: int, order: int, held_money: int, home_run_count: int
) -> int:
	var win_money := WIN_MONEY + calc_bonus_money(pitches_left) + calc_bonus_money(home_run_count)
	win_money += calc_interest(held_money)
	return win_money + BOSS_MONEY if BossRules.is_boss_order(order) else win_money
