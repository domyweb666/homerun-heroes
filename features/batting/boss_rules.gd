class_name BossRules
extends RefCounted
## 王牌投手（規格在 .vibe/玩法規劃-小丑牌式.md，多米 2026-12-23 同意試作）。
## 三位投手一局，第三位是王牌，各有一條特別規則。每四局的最後一位固定是冠軍，他會輪流換規則。
## 這裡只回答規則，亂數由畫面傳進來。

enum Boss { NONE, IRON_WALL, QUICK, MAGICIAN, SEALER, CHAMPION }

const PITCHERS_PER_INNING: int = 3
# 冠軍以外輪流上場的王牌有幾位。
const BOSS_COUNT: int = 4
const INNINGS_PER_CHAMPION: int = 4
const PITCH_LIMIT: int = 10
const QUICK_PITCH_LIMIT: int = 7
# 封印師隔這麼多球換一張封，冠軍隔這麼多球換一種規則。
const RULE_PITCH_COUNT: int = 3
# 快手改的是總球數，中途換不了，所以冠軍不用他的。
const CHAMPION_RULES: Array[Boss] = [Boss.IRON_WALL, Boss.MAGICIAN, Boss.SEALER]
const NAMES: Dictionary[Boss, String] = {
	Boss.IRON_WALL: "鐵壁",
	Boss.QUICK: "快手",
	Boss.MAGICIAN: "魔術師",
	Boss.SEALER: "封印師",
	Boss.CHAMPION: "冠軍",
}
const EFFECTS: Dictionary[Boss, String] = {
	Boss.IRON_WALL: "一壘安打 0 分",
	Boss.QUICK: "只投 7 球",
	Boss.MAGICIAN: "每一球都是特殊球",
	Boss.SEALER: "輪流封住你一張卡",
	Boss.CHAMPION: "每 3 球換一種規則",
}


# 第幾局，0 是第一局。
static func calc_inning(pitcher_order: int) -> int:
	return floori(float(pitcher_order) / PITCHERS_PER_INNING)


static func is_boss_order(pitcher_order: int) -> bool:
	return pitcher_order % PITCHERS_PER_INNING == PITCHERS_PER_INNING - 1


# 這一局的王牌是誰。第四局固定是冠軍，前三局一定不重複。
static func calc_inning_boss(pitcher_order: int, boss_roll: int) -> Boss:
	var inning := calc_inning(pitcher_order)
	if inning % INNINGS_PER_CHAMPION == INNINGS_PER_CHAMPION - 1:
		return Boss.CHAMPION
	# 往前或往後輪，一步一位，四位裡面連著三局才不會碰到同一個。
	var step := 1 if posmod(boss_roll, BOSS_COUNT * 2) < BOSS_COUNT else BOSS_COUNT - 1
	var boss_index := posmod(boss_roll, BOSS_COUNT) + inning * step
	return (1 + boss_index % BOSS_COUNT) as Boss


static func get_pitch_limit(boss: Boss) -> int:
	return QUICK_PITCH_LIMIT if boss == Boss.QUICK else PITCH_LIMIT


# 這一球照哪一條規則。冠軍輪流換，別人從頭到尾一條。
static func calc_rule(boss: Boss, thrown_count: int) -> Boss:
	if boss != Boss.CHAMPION:
		return boss
	return CHAMPION_RULES[_calc_rule_turn(thrown_count) % CHAMPION_RULES.size()]


# 這一球手上第幾張卡被封住，從左邊輪到右邊。沒封就回 CardDeck.NO_SLOT。
static func calc_sealed_slot(rule: Boss, thrown_count: int, held_count: int) -> int:
	if rule != Boss.SEALER or held_count <= 0:
		return CardDeck.NO_SLOT
	return _calc_rule_turn(thrown_count) % held_count


static func is_hit_blocked(rule: Boss, result: TimingJudge.SwingResult) -> bool:
	return rule == Boss.IRON_WALL and result == TimingJudge.SwingResult.SINGLE


# 魔術師五種特殊球輪著抽，別人照平常的配球。球種還是 PitchPath 決定的。
static func calc_pitch_type(
	rule: Boss, pitch_roll: int, pitcher_order: int, is_first: bool
) -> PitchPath.PitchType:
	if rule == Boss.MAGICIAN:
		return PitchPath.get_signature_type(1 + posmod(pitch_roll, PitchPath.SPECIAL_TYPE_COUNT))
	return PitchPath.calc_pitch_type(pitch_roll, pitcher_order, is_first)


static func _calc_rule_turn(thrown_count: int) -> int:
	return floori(float(thrown_count) / RULE_PITCH_COUNT)
