class_name PitcherTargets
extends RefCounted
## 第幾位投手要拿幾分才過關、打贏領多少錢（規格在 .vibe/玩法規劃-小丑牌式.md）。從 GameFlow 拆出來的，只做計算。

# 每位投手要拿幾分才過關，照上場順序。每三位最後一位是王牌。
# 用正式規則模擬調的（art/arena/tools/shop_rate.py）：會挑卡的一般玩家大約一成通關，高手大約七成。
const TARGETS: Array[int] = [60, 120, 250, 400, 650, 1100, 1700, 2500, 3800, 5200, 7500, 12500]
# 通關後的無盡：每多一位，目標乘這麼多，尾數修成整數。沒有終點，打到過不了為止。
const ENDLESS_TARGET_GROWTH: float = 1.1
const ENDLESS_TARGET_STEP: int = 500
# 多米 2026-12-23 嫌錢太多。領 4 元加剩球 4 元時每次進店三張都買得起，砍半後平均只買得起一兩張，才要取捨。
const WIN_MONEY: int = 2
# 過關時每剩一球多 1 元，最多算這麼多球。
const SPARE_PITCH_MONEY_MAX: int = 2
const BOSS_MONEY: int = 2


static func calc_target_score(order: int) -> int:
	var extra_count := order - TARGETS.size() + 1
	if extra_count <= 0:
		return TARGETS[order]
	var target_score: float = TARGETS[-1] * pow(ENDLESS_TARGET_GROWTH, extra_count)
	return roundi(target_score / ENDLESS_TARGET_STEP) * ENDLESS_TARGET_STEP


# 通關之後的投手。
static func is_endless(order: int) -> bool:
	return order >= TARGETS.size()


static func calc_win_money(pitches_left: int, order: int) -> int:
	var win_money := WIN_MONEY + mini(pitches_left, SPARE_PITCH_MONEY_MAX)
	return win_money + BOSS_MONEY if BossRules.is_boss_order(order) else win_money
