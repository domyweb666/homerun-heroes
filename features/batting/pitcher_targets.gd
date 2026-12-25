class_name PitcherTargets
extends RefCounted
## 打出什麼有幾分、推幾個壘、第幾位投手要拿幾分才過關、打贏領多少錢（規格在 .vibe/計畫覆誦-比分制.md，分數看第十段）。
## 從 GameFlow 拆出來的，只做計算。

# 每一支安打馬上有分，多米才看得懂（2026-12-24 從比分制改回來）。全部用加的，沒有倍率，連續安打也不加成。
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
# 每位投手要拿幾分才過關，照上場順序。每三位最後一位是王牌。
# 2026-12-24 晚用 art/arena/tools/score_rate.gd 重訂：會挑卡的一般玩家約一成通關、高手約七成五，
# 一般玩家打贏第 3 位不超過八成。第 1、2 位再低，一般玩家平均不到 5 球就過關。
# 第 3 位不排快手之後變好過，從 250 調到 270 才守得住那八成。
# 第 3 位比第 4 位高、冠軍一口氣跳上去，是故意讓王牌難過。
# 2026-12-25 第 6、9 位王牌調高、冠軍調低一點：原本第 4 到 11 位幾乎不會輸，到冠軍才一次卡死。
# 第 6 位再高的話，抽到只投 7 球的快手會太看手氣。
const TARGETS: Array[int] = [155, 175, 270, 190, 200, 240, 215, 215, 285, 240, 260, 450]
# 通關後的無盡：從這個分數開始，每多一位再多一點。沒有終點，打到過不了為止。
# 起點比冠軍低：冠軍是整輪最難的一關，從他再往上加，通關的高手大多下一位就倒。
# 模擬的高手通關後，中間是再打贏 5 位。
const ENDLESS_FIRST_TARGET: int = 350
const ENDLESS_TARGET_STEP: int = 25
# 過關時剩幾球就再領幾元，不設上限（多米 2026-12-24 選的），早點過關才有獎賞。
# 固定領的這份因此降成 1 元：多米 2026-12-23 嫌錢太多，要守住每次進店平均只買得起一兩張。
const WIN_MONEY: int = 1
const BOSS_MONEY: int = 2
# 利息：過關那一刻手上每 5 元多領 1 元，讓人會想忍著不花（多米 2026-12-23 同意加）。
# 要有上限，不然不買卡一直存就變成唯一的打法。剩球的錢不設上限之後高手會存一堆，上限從 2 元降成 1 元。
const INTEREST_STEP_MONEY: int = 5
const INTEREST_MAX: int = 1
# 商店花錢換一批卡的價錢。模擬裡會挑卡的一般玩家和高手，每四次進店大約換一次，有取捨，所以不動。
const REFRESH_MONEY: int = 2


# 一球得幾分，卡片多給的另外加。漏球沒有底分，盜壘回來的人照算。
static func calc_swing_score(result: TimingJudge.SwingResult, home_runner_count: int) -> int:
	return HIT_SCORES.get(result, 0) + home_runner_count * RUN_SCORE


static func calc_target_score(order: int) -> int:
	if not is_endless(order):
		return TARGETS[order]
	return ENDLESS_FIRST_TARGET + (order - TARGETS.size()) * ENDLESS_TARGET_STEP


# 通關之後的投手。
static func is_endless(order: int) -> bool:
	return order >= TARGETS.size()


static func calc_interest(held_money: int) -> int:
	return mini(floori(float(held_money) / INTEREST_STEP_MONEY), INTEREST_MAX)


# held_money 是領錢之前手上有多少。
static func calc_win_money(pitches_left: int, order: int, held_money: int) -> int:
	var win_money := WIN_MONEY + pitches_left
	win_money += calc_interest(held_money)
	return win_money + BOSS_MONEY if BossRules.is_boss_order(order) else win_money
