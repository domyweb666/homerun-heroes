class_name CardText
extends RefCounted
## 卡片上的字：名字和效果。數字跟 CardDeck 的規則是同一套，改一邊就兩邊一起改，card_deck_test.gd 會對。
## 會多得分的卡，一定要寫一位投手最多幾次。

const NAMES: Dictionary[CardDeck.Card, String] = {
	CardDeck.Card.SOLO: "陽春砲",
	CardDeck.Card.GRAND_SLAM: "滿貫",
	CardDeck.Card.LEADOFF: "開路",
	CardDeck.Card.NEMESIS: "剋星",
	CardDeck.Card.COUNTER: "反擊",
	CardDeck.Card.EXTRA_BASE: "長打",
	CardDeck.Card.FAST_LEGS: "快腿",
	CardDeck.Card.TRIPLE: "三壘手",
	CardDeck.Card.PINCH_RUNNER: "代跑",
	CardDeck.Card.OVERTIME: "加班",
	CardDeck.Card.GOOD_EYE: "好眼力",
	CardDeck.Card.PIGGY_BANK: "存錢筒",
	CardDeck.Card.VETERAN: "老將",
	CardDeck.Card.BATTERY: "砲台",
	CardDeck.Card.SCORING_POSITION: "得點圈",
	CardDeck.Card.KEEP_RUNNERS: "留壘",
	CardDeck.Card.STREAK: "連線",
	CardDeck.Card.STEAL: "盜壘",
	CardDeck.Card.GAMBLE: "豪賭",
	CardDeck.Card.FINALE: "壓軸",
}
const EFFECTS: Dictionary[CardDeck.Card, String] = {
	CardDeck.Card.SOLO: "壘上沒人的全壘打\n+15 分\n每位投手 1 次",
	CardDeck.Card.GRAND_SLAM: "滿壘的全壘打\n+40 分\n每位投手 1 次",
	CardDeck.Card.LEADOFF: "第一支安打\n+15 分\n每位投手 1 次",
	CardDeck.Card.NEMESIS: "特殊球打成安打\n+15 分\n每位投手 1 次",
	CardDeck.Card.COUNTER: "漏球後的下支安打\n+20 分\n每位投手 2 次",
	CardDeck.Card.EXTRA_BASE: "二壘安打\n+15 分\n每位投手 1 次",
	CardDeck.Card.FAST_LEGS: "一壘安打時\n壘上的人\n多跑一個壘",
	CardDeck.Card.TRIPLE: "二壘安打時\n打者上三壘\n壘上的人全部回來",
	CardDeck.Card.PINCH_RUNNER: "每位投手開打時\n一壘有人",
	CardDeck.Card.OVERTIME: "每位投手\n+1 球",
	CardDeck.Card.GOOD_EYE: "每位投手\n前 2 次漏球\n不算球數",
	CardDeck.Card.PIGGY_BANK: "過關領錢\n+1 元",
	CardDeck.Card.VETERAN: "打贏過王牌\n開打先 +15 分\n每位投手 1 次",
	CardDeck.Card.BATTERY: "這位投手第 3 轟起\n+15 分\n每位投手 1 次",
	CardDeck.Card.SCORING_POSITION: "每位投手開打時\n二壘有人",
	CardDeck.Card.KEEP_RUNNERS: "換投手時\n壘上的人留著",
	CardDeck.Card.STREAK: "連續第 3 支安打起\n+15 分\n每位投手 1 次",
	CardDeck.Card.STEAL: "漏球時壘上的人\n各前進一個壘\n每位投手 4 次",
	CardDeck.Card.GAMBLE: "每位投手少投 2 球\n全壘打 +20 分\n每位投手 4 次",
	CardDeck.Card.FINALE: "最後一球打成安打\n+15 分\n每位投手 1 次",
}
# 不會多得分的卡，卡面大字寫這張幫了什麼。會多得分的寫「+幾」，數字直接看 CardDeck.SCORE_BONUSES。
const BADGES: Dictionary[CardDeck.Card, String] = {
	CardDeck.Card.FAST_LEGS: "+1 壘",
	CardDeck.Card.TRIPLE: "上三壘",
	CardDeck.Card.PINCH_RUNNER: "一壘",
	CardDeck.Card.OVERTIME: "+1 球",
	CardDeck.Card.GOOD_EYE: "免 2 球",
	CardDeck.Card.PIGGY_BANK: "+1 元",
	CardDeck.Card.SCORING_POSITION: "二壘",
	CardDeck.Card.KEEP_RUNNERS: "留人",
	CardDeck.Card.STEAL: "+1 壘",
}
