class_name CardTable
extends RefCounted
## 每張戰術卡的數字：哪一種、多少錢、多幾分、乘幾倍、每位投手最多幾次、改幾球、推幾個壘。只有表，沒有規則。
## 從 CardDeck 拆出來的，什麼時候發動、怎麼算在那邊。改這裡的數字，CardText 的字要一起改，card_deck_test.gd 會對。

const CARD_KINDS: Dictionary[CardDeck.Card, CardDeck.Kind] = {
	CardDeck.Card.SOLO: CardDeck.Kind.SCORE,
	CardDeck.Card.GRAND_SLAM: CardDeck.Kind.SCORE,
	CardDeck.Card.LEADOFF: CardDeck.Kind.SCORE,
	CardDeck.Card.NEMESIS: CardDeck.Kind.SCORE,
	CardDeck.Card.COUNTER: CardDeck.Kind.SCORE,
	CardDeck.Card.EXTRA_BASE: CardDeck.Kind.SCORE,
	CardDeck.Card.FAST_LEGS: CardDeck.Kind.RUNNER,
	CardDeck.Card.TRIPLE: CardDeck.Kind.RUNNER,
	CardDeck.Card.PINCH_RUNNER: CardDeck.Kind.RUNNER,
	CardDeck.Card.OVERTIME: CardDeck.Kind.PITCH,
	CardDeck.Card.GOOD_EYE: CardDeck.Kind.PITCH,
	CardDeck.Card.PIGGY_BANK: CardDeck.Kind.MONEY,
	CardDeck.Card.VETERAN: CardDeck.Kind.SCORE,
	CardDeck.Card.BATTERY: CardDeck.Kind.SCORE,
	CardDeck.Card.SCORING_POSITION: CardDeck.Kind.RUNNER,
	CardDeck.Card.KEEP_RUNNERS: CardDeck.Kind.RUNNER,
	CardDeck.Card.STREAK: CardDeck.Kind.SCORE,
	CardDeck.Card.STEAL: CardDeck.Kind.RUNNER,
	CardDeck.Card.GAMBLE: CardDeck.Kind.PITCH,
	CardDeck.Card.FINALE: CardDeck.Kind.SCORE,
	CardDeck.Card.MOBILE_SQUAD: CardDeck.Kind.RUNNER,
	CardDeck.Card.FULL_HAND: CardDeck.Kind.PITCH,
	CardDeck.Card.CLEANUP: CardDeck.Kind.MULTIPLIER,
	CardDeck.Card.BIG_RALLY: CardDeck.Kind.MULTIPLIER,
	CardDeck.Card.LAST_STAND: CardDeck.Kind.MULTIPLIER,
}
# 用 art/arena/tools/score_rate.gd 調的（2026-12-24 晚，分數制）：剩幾球領幾元之後錢變多，價錢跟著漲，守住平均買得起一兩張。
# 快腿、三壘手、盜壘幫得少，便宜才有人買。最低 2 元，賣掉才拿得回 1 元。
# 2026-12-28 加了最後五張，用同一支模擬重訂：第四棒 12 元、全到齊 6 元時，高手大約九成都抱著它們，
# 漲到現在的價錢，錢不夠全買，才要選。加班跟全到齊一樣多 1 球，一起漲。
# 好眼力、反擊降到 8 元：一般玩家靠這兩張追，高手用得少。
const CARD_PRICES: Dictionary[CardDeck.Card, int] = {
	CardDeck.Card.SOLO: 7,
	CardDeck.Card.GRAND_SLAM: 3,
	CardDeck.Card.LEADOFF: 8,
	CardDeck.Card.NEMESIS: 9,
	CardDeck.Card.COUNTER: 8,
	CardDeck.Card.EXTRA_BASE: 8,
	CardDeck.Card.FAST_LEGS: 2,
	CardDeck.Card.TRIPLE: 2,
	CardDeck.Card.PINCH_RUNNER: 8,
	CardDeck.Card.OVERTIME: 20,
	CardDeck.Card.GOOD_EYE: 8,
	CardDeck.Card.PIGGY_BANK: 6,
	CardDeck.Card.VETERAN: 9,
	CardDeck.Card.BATTERY: 7,
	CardDeck.Card.SCORING_POSITION: 8,
	CardDeck.Card.KEEP_RUNNERS: 4,
	CardDeck.Card.STREAK: 8,
	CardDeck.Card.STEAL: 2,
	CardDeck.Card.GAMBLE: 4,
	CardDeck.Card.FINALE: 7,
	CardDeck.Card.MOBILE_SQUAD: 6,
	CardDeck.Card.FULL_HAND: 18,
	CardDeck.Card.CLEANUP: 22,
	CardDeck.Card.BIG_RALLY: 10,
	CardDeck.Card.LAST_STAND: 10,
}
# 發動一次多幾分。大多是 15 分，跟跑回本壘一個人一樣多。老將是每打贏一位王牌多幾分，機動隊是手上每張跑壘卡多幾分。
# 下面三張是 2026-12-24 晚用模擬改的。反擊給 20 分，常漏球的人靠它追；2026-12-28 目標分變高，跟著給到 30 分。豪賭少投 2 球，要 20 分才補得回來。
# 滿貫很少遇得到，所以一次給很多，但超過 40 分，跟留壘、豪賭一起拿就有機會一球過關（守 1% 以下）。
const SCORE_BONUSES: Dictionary[CardDeck.Card, int] = {
	CardDeck.Card.SOLO: 15,
	CardDeck.Card.GRAND_SLAM: 40,
	CardDeck.Card.LEADOFF: 15,
	CardDeck.Card.NEMESIS: 15,
	CardDeck.Card.COUNTER: 30,
	CardDeck.Card.EXTRA_BASE: 15,
	CardDeck.Card.VETERAN: 15,
	CardDeck.Card.BATTERY: 15,
	CardDeck.Card.STREAK: 15,
	CardDeck.Card.GAMBLE: 20,
	CardDeck.Card.FINALE: 15,
	CardDeck.Card.MOBILE_SQUAD: 5,
}
# 倍率卡把這一球打出來的分乘成百分之幾，200 是兩倍。用整數，才不會有小數誤差。怎麼乘在 CardDeck.calc_bonus_score。
# 2026-12-28 跑過模擬，倍率和次數沒動，靠價錢和目標分壓。背水戰再高的話，五張湊齊會超過第 7、8 位的目標，變成一球過關。
const FULL_PERCENT: int = 100
const MULTIPLIER_PERCENTS: Dictionary[CardDeck.Card, int] = {
	CardDeck.Card.CLEANUP: 200,
	CardDeck.Card.BIG_RALLY: 150,
	CardDeck.Card.LAST_STAND: 125,
}
# 對同一位投手最多發動幾次。會多得分或有倍率的卡一定要列在這裡，不然高手會越疊越多；沒列的不限次數。
# 背水戰沒列：它拿球數來換，每位投手少投 2 球。
# 護欄：任何一張卡，高手打到最後還拿著的不超過八成（2026-12-28 起看這個；以前看疊滿多拿幾分，有倍率之後不準）。
# 老將和機動隊一開打就算完，老將這裡是最多算幾位王牌。得分的卡大多只給 1 次：給 2 次的話，高手約八成都抱著同樣那幾張。
const PITCHER_LIMITS: Dictionary[CardDeck.Card, int] = {
	CardDeck.Card.SOLO: 1,
	CardDeck.Card.GRAND_SLAM: 1,
	CardDeck.Card.LEADOFF: 1,
	CardDeck.Card.NEMESIS: 1,
	CardDeck.Card.COUNTER: 2,
	CardDeck.Card.EXTRA_BASE: 1,
	CardDeck.Card.GOOD_EYE: 2,
	CardDeck.Card.VETERAN: 1,
	CardDeck.Card.BATTERY: 1,
	CardDeck.Card.STREAK: 1,
	CardDeck.Card.STEAL: 4,
	CardDeck.Card.GAMBLE: 4,
	CardDeck.Card.FINALE: 1,
	CardDeck.Card.MOBILE_SQUAD: 1,
	CardDeck.Card.CLEANUP: 1,
	CardDeck.Card.BIG_RALLY: 2,
}
# 每位投手多投幾球，負的是少投。
const PITCH_BONUSES: Dictionary[CardDeck.Card, int] = {
	CardDeck.Card.OVERTIME: 1,
	CardDeck.Card.GAMBLE: -2,
	CardDeck.Card.FULL_HAND: 1,
	CardDeck.Card.LAST_STAND: -2,
}
# 發動時，壘上的人多跑幾個壘。
const RUNNER_STEPS: Dictionary[CardDeck.Card, int] = {
	CardDeck.Card.FAST_LEGS: 1,
	CardDeck.Card.TRIPLE: 1,
	CardDeck.Card.STEAL: 1,
}
# 每位投手開打時哪個壘有人，0 是一壘。
const OPENING_BASES: Dictionary[CardDeck.Card, int] = {
	CardDeck.Card.PINCH_RUNNER: 0,
	CardDeck.Card.SCORING_POSITION: 1,
}
