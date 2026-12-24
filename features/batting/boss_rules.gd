class_name BossRules
extends RefCounted
## 王牌投手（規格在 .vibe/計畫覆誦-比分制.md 第三段）。
## 三位投手一局，第三位是王牌，各有一條特別規則。每四局的最後一位固定是冠軍，他會輪流換規則。
## 每一位投手是名單上的誰、會投哪些球也在這裡，因為王牌不佔名單的位置。這一球挑哪一種在 PitchBrain。
## 這裡只回答規則，亂數由畫面傳進來。

# 新的王牌加在最後面，舊的編號才不會變。
enum Boss { NONE, IRON_WALL, QUICK, MAGICIAN, SEALER, CHAMPION, PICKOFF }
# 王牌以外的投手，照上場順序。前兩位只在開場各出場一次，之後從飄飄到影子一直輪。
enum Pitcher { TERMINATOR, SLOWPOKE, FLOATER, SPINNER, TWINS, BRAKER, SHADOW }

const PITCHER_NAMES: Array[String] = ["終結者", "慢郎中", "飄飄", "陀螺", "雙胞胎", "急煞", "影子"]
const OPENING_PITCHER_COUNT: int = 2
# 照 Pitcher 的順序。終結者沒有招牌球，這裡放的是他固定的第一球。
const ROSTER_SIGNATURES: Array[PitchPath.PitchType] = [
	PitchPath.PitchType.FASTBALL,
	PitchPath.PitchType.CHANGEUP,
	PitchPath.PitchType.KNUCKLEBALL,
	PitchPath.PitchType.SPIRAL_BALL,
	PitchPath.PitchType.CLONE_BALL,
	PitchPath.PitchType.STOP_BALL,
	PitchPath.PitchType.HIDDEN_BALL,
]
const PITCHERS_PER_INNING: int = 3
# 冠軍以外輪流上場的王牌。位數要是質數，calc_inning_boss 才保證連著三局不重複。
const INNING_BOSSES: Array[Boss] = [
	Boss.IRON_WALL, Boss.QUICK, Boss.MAGICIAN, Boss.SEALER, Boss.PICKOFF
]
# 每位王牌的招牌球（多米 2026-12-24 同意），第二局起才投。冠軍沒有。
const BOSS_SIGNATURES: Dictionary[Boss, PitchPath.PitchType] = {
	Boss.IRON_WALL: PitchPath.PitchType.LOB_BALL,
	Boss.QUICK: PitchPath.PitchType.ROCKET_BALL,
	Boss.MAGICIAN: PitchPath.PitchType.LIGHTNING_BALL,
	Boss.SEALER: PitchPath.PitchType.BOOMERANG_BALL,
	Boss.PICKOFF: PitchPath.PitchType.BOUNCE_BALL,
}
const INNINGS_PER_CHAMPION: int = 4
const PITCH_LIMIT: int = 10
const QUICK_PITCH_LIMIT: int = 7
# 封印師隔這麼多球換一張封，冠軍隔這麼多球換一種規則。
const RULE_PITCH_COUNT: int = 3
# 牽制王隔這麼多球抓一個人。每 3 球抓不太到人，跟封印師、冠軍分開算（多米 2026-12-24 同意）。
const PICKOFF_PITCH_COUNT: int = 2
# 第一局不排快手：只有 7 球，一般玩家有一半過不了，太看手氣（多米 2026-12-24 同意）。
const FIRST_INNING_BANNED_BOSS: Boss = Boss.QUICK
# 快手改的是總球數，中途換不了，所以冠軍不用他的。
const CHAMPION_RULES: Array[Boss] = [Boss.IRON_WALL, Boss.MAGICIAN, Boss.SEALER]
const NAMES: Dictionary[Boss, String] = {
	Boss.IRON_WALL: "鐵壁",
	Boss.QUICK: "快手",
	Boss.MAGICIAN: "魔術師",
	Boss.SEALER: "封印師",
	Boss.CHAMPION: "冠軍",
	Boss.PICKOFF: "牽制王",
}
const EFFECTS: Dictionary[Boss, String] = {
	Boss.IRON_WALL: "一壘安打不算",
	Boss.QUICK: "只投 7 球",
	Boss.MAGICIAN: "每一球都是特殊球",
	Boss.SEALER: "輪流封住你一張卡",
	Boss.CHAMPION: "每 3 球換一種規則",
	Boss.PICKOFF: "每 2 球牽制掉最前面的跑者",
}


# 第幾局，0 是第一局。
static func calc_inning(pitcher_order: int) -> int:
	return floori(float(pitcher_order) / PITCHERS_PER_INNING)


static func is_boss_order(pitcher_order: int) -> bool:
	return pitcher_order % PITCHERS_PER_INNING == PITCHERS_PER_INNING - 1


static func is_champion_order(pitcher_order: int) -> bool:
	return calc_inning(pitcher_order) % INNINGS_PER_CHAMPION == INNINGS_PER_CHAMPION - 1


# 這一局的王牌是誰。第四局固定是冠軍，前三局一定不重複，第一局不會是快手。
static func calc_inning_boss(pitcher_order: int, boss_roll: int) -> Boss:
	if is_champion_order(pitcher_order):
		return Boss.CHAMPION
	# 亂數決定從第幾位開始、每局往後跳幾位。五是質數，跳一到四位，連著三局都碰不到同一個，
	# 而且五位抽三位的每一種組合都排得出來。
	var boss_count := INNING_BOSSES.size()
	var step := 1 + posmod(floori(float(boss_roll) / boss_count), boss_count - 1)
	var first_index := posmod(boss_roll, boss_count)
	# 起點就是第一局的王牌。抽到不排的那位，用亂數還沒用到的部分改抽另外四位，機會才一樣。
	if INNING_BOSSES[first_index] == FIRST_INNING_BANNED_BOSS:
		var other_roll := floori(float(boss_roll) / (boss_count * (boss_count - 1)))
		first_index += 1 + posmod(other_roll, boss_count - 1)
	var boss_index := first_index + calc_inning(pitcher_order) * step
	return INNING_BOSSES[boss_index % boss_count]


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


# 擋掉的安打打者不上壘、壘上的人不動，只扣一球。
static func is_hit_blocked(rule: Boss, result: TimingJudge.SwingResult) -> bool:
	return rule == Boss.IRON_WALL and result == TimingJudge.SwingResult.SINGLE


# 剛打完的這一球有沒有輪到牽制。給這一球前後的投球數：好眼力救回來的球不算球數，兩個一樣就不會抓第二次。
static func is_pickoff_due(rule: Boss, old_thrown_count: int, thrown_count: int) -> bool:
	var old_turn := floori(float(old_thrown_count) / PICKOFF_PITCH_COUNT)
	return rule == Boss.PICKOFF and floori(float(thrown_count) / PICKOFF_PITCH_COUNT) > old_turn


# 這一位是名單上的誰。王牌不在名單上，問到王牌的位置會拿到他後面那一位。
static func calc_roster_pitcher(pitcher_order: int) -> Pitcher:
	var regular_count := _calc_regular_count(pitcher_order)
	if regular_count < OPENING_PITCHER_COUNT:
		return regular_count as Pitcher
	var turn := (regular_count - OPENING_PITCHER_COUNT) % PitchPath.SPECIAL_TYPE_COUNT
	return (OPENING_PITCHER_COUNT + turn) as Pitcher


# 冠軍和第一局的王牌沒有招牌球，問了會拿到名單上後面那一位的，先問 has_boss_signature。
static func get_signature_type(boss: Boss, pitcher_order: int) -> PitchPath.PitchType:
	if has_boss_signature(boss, pitcher_order):
		return BOSS_SIGNATURES[boss]
	return ROSTER_SIGNATURES[calc_roster_pitcher(pitcher_order)]


# 第一局的王牌不投招牌球：新手第三位就碰到王牌，規則加怪球一次來會卡死（多米 2026-12-24 同意）。
# 冠軍輪到別人的規則時也不投那一位的招牌球。
static func has_boss_signature(boss: Boss, pitcher_order: int) -> bool:
	var is_late_boss := is_boss_order(pitcher_order) and calc_inning(pitcher_order) > 0
	return is_late_boss and not is_champion_order(pitcher_order) and BOSS_SIGNATURES.has(boss)


# 終結者、冠軍、第一局的王牌沒有招牌球。
static func has_signature(rule: Boss, pitcher_order: int) -> bool:
	if is_boss_order(pitcher_order):
		return has_boss_signature(rule, pitcher_order)
	return calc_roster_pitcher(pitcher_order) != Pitcher.TERMINATOR


# 這一位會投哪些球，招牌球也算。這一球挑哪一種在 PitchBrain。
static func find_known_types(rule: Boss, pitcher_order: int) -> Array[PitchPath.PitchType]:
	var first_type := 0
	var end_type := _calc_known_type_count(pitcher_order)
	if rule == Boss.MAGICIAN:
		# 魔術師會的是全部的特殊球，第一局先不拿新的五種出來。
		first_type = PitchPath.PitchType.KNUCKLEBALL
		end_type = PitchPath.PITCH_TYPE_COUNT
		if calc_inning(pitcher_order) == 0:
			end_type = first_type + PitchPath.SPECIAL_TYPE_COUNT
	var known_types: Array[PitchPath.PitchType] = []
	known_types.assign(range(first_type, end_type))
	if has_signature(rule, pitcher_order):
		var signature_type := get_signature_type(rule, pitcher_order)
		if not known_types.has(signature_type):
			known_types.append(signature_type)
	return known_types


# 這一位之前有幾位不是王牌的上過場。
static func _calc_regular_count(pitcher_order: int) -> int:
	return pitcher_order - calc_inning(pitcher_order)


# 四種普通球，加上前面出場過的招牌球。特殊球照名單的順序排在普通球後面，所以數到第幾種就夠了。
static func _calc_known_type_count(pitcher_order: int) -> int:
	var seen_count := _calc_regular_count(pitcher_order) - OPENING_PITCHER_COUNT
	return PitchPath.PitchType.KNUCKLEBALL + clampi(seen_count, 0, PitchPath.SPECIAL_TYPE_COUNT)


static func _calc_rule_turn(thrown_count: int) -> int:
	return floori(float(thrown_count) / RULE_PITCH_COUNT)
