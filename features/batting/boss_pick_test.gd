extends SceneTree
## BossRules 和 GameFlow 的測試：每一局抽到哪一位王牌、牽制王什麼時候抓人、有沒有記下來給畫面看。不開視窗就能跑。
##
## 執行：Godot --headless --path . --script res://features/batting/boss_pick_test.gd
## 有任何一條沒過，結束碼是 1。

# 下面是多米定的規則，測試自己寫一份，不借用被測模組的常數來對答案。
const BOSS_ORDERS: Array[int] = [2, 5, 8]
const INNING_BOSSES: Array[BossRules.Boss] = [
	BossRules.Boss.IRON_WALL,
	BossRules.Boss.QUICK,
	BossRules.Boss.MAGICIAN,
	BossRules.Boss.SEALER,
	BossRules.Boss.PICKOFF,
]
# 抽法每這麼多個數字一輪。
const DRAW_CYCLE: int = 80
const RANDOM_DRAW_COUNT: int = 20000
# 隨機抽的時候，第 3 位四位王牌的次數跟平均最多差幾成。
const DRAW_TOLERANCE: float = 0.05
const SWING_RESULTS: Dictionary[String, TimingJudge.SwingResult] = {
	"漏": TimingJudge.SwingResult.TOO_LATE,
	"界": TimingJudge.SwingResult.FOUL,
	"一": TimingJudge.SwingResult.SINGLE,
	"二": TimingJudge.SwingResult.DOUBLE,
	"全": TimingJudge.SwingResult.HOME_RUN,
}
# [開打時的壘包, 劇本, 打完的壘包, 每一球有沒有記下抓到人, 說明]
const PICKOFF_CASES: Array[Array] = [
	["000", "漏 漏", "000", "00", "壘上沒人就沒事"],
	["100", "漏", "100", "0", "第 1 球還不牽制"],
	["100", "漏 漏", "000", "01", "第 2 球抓掉一壘的人"],
	["010", "漏 漏", "000", "01", "只有二壘有人就抓二壘"],
	["101", "漏 漏", "100", "01", "一三壘抓三壘"],
	["111", "漏 漏", "110", "01", "滿壘抓三壘"],
	["111", "漏 漏 漏", "110", "010", "第 3 球不抓，上一球記的要清掉"],
	["111", "漏 漏 漏 漏", "100", "0101", "第 4 球再抓一個"],
	["111", "漏 漏 漏 漏 漏 漏", "000", "010101", "第 6 球抓第三個"],
	["111", "漏 漏 漏 漏 漏 漏 漏 漏", "000", "01010100", "第 8 球沒人可抓了"],
	["111", "漏 界 界", "111", "000", "界外球不算球數，還沒輪到"],
	["111", "漏 漏 界 界", "110", "0100", "剛牽制完打界外，不會再抓一次"],
	["110", "漏 一", "110", "01", "先跑完壘再牽制：滿壘抓掉三壘"],
	["000", "一 一 一 一", "110", "0101", "一直打一安，每 2 球少一個人"],
	["000", "漏 一", "000", "01", "第 2 球打一安，上壘的打者就是最前面的"],
	["001", "漏 二", "000", "01", "三壘的人先回本壘得分，再抓二壘的打者"],
	["111", "漏 全", "000", "00", "全壘打清空壘包，沒人可抓"],
]

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	_test_boss_draw()
	_test_random_draw()
	for row in PICKOFF_CASES:
		_check_pickoff(row)
	_test_pickoff_accounts()
	_test_pickoff_ending()
	_test_pickoff_cards()
	_test_no_pickoff_for_others()
	_test_three_pitch_rules()
	print("王牌抽籤和牽制測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_failure_count += 1
	print("沒過：" + description)


# 把一輪抽法全部看過，再看負的和很大的數字。
func _test_boss_draw() -> void:
	var combinations: Dictionary[String, bool] = {}
	var inning_counts: Dictionary[String, int] = {}
	for boss_roll in DRAW_CYCLE:
		var names: Array[String] = []
		for inning in BOSS_ORDERS.size():
			var boss := BossRules.calc_inning_boss(BOSS_ORDERS[inning], boss_roll)
			names.append(BossRules.NAMES[boss])
			var count_key := "第 %d 局 %s" % [inning + 1, names[-1]]
			inning_counts[count_key] = inning_counts.get(count_key, 0) + 1
		names.sort()
		combinations["、".join(names)] = true
	_check(not inning_counts.has("第 1 局 快手"), "第一局抽不到快手")
	_check(inning_counts.size() == 14, "除了第一局的快手，五位王牌在前三局的每一局都抽得到")
	for boss_name: String in ["鐵壁", "魔術師", "封印師", "牽制王"]:
		_check(inning_counts["第 1 局 " + boss_name] == 20, "第一局四位機會都一樣（%s）" % boss_name)
	_check(combinations.size() == 10, "五位抽三位的十種組合都排得出來")
	for boss_roll in range(-DRAW_CYCLE, DRAW_CYCLE) + [4294967295, 4294967294, 2147483648]:
		_check(BossRules.calc_inning_boss(2, boss_roll) != BossRules.Boss.QUICK, "第 3 位不是快手")
		for first_order: int in [2, 14, 26]:
			var bosses: Array[BossRules.Boss] = []
			for offset: int in [0, 3, 6]:
				bosses.append(BossRules.calc_inning_boss(first_order + offset, boss_roll))
			var is_unique := bosses.all(func(boss: int) -> bool: return bosses.count(boss) == 1)
			var is_in_pool := bosses.all(func(boss: int) -> bool: return INNING_BOSSES.has(boss))
			_check(is_unique and is_in_pool, "抽法 %d 從第 %d 位起連三局不重複" % [boss_roll, first_order + 1])
			var last_boss := BossRules.calc_inning_boss(first_order + 9, boss_roll)
			_check(last_boss == BossRules.Boss.CHAMPION, "抽法 %d 每四局最後是冠軍" % boss_roll)


# 跟遊戲開局一樣用很大的亂數抽。種子固定，每次跑都一樣。
func _test_random_draw() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 20261224
	var first_counts: Dictionary[BossRules.Boss, int] = {}
	var quick_counts: Array[int] = [0, 0, 0]
	var repeat_count := 0
	for draw_index in RANDOM_DRAW_COUNT:
		var boss_roll := random.randi()
		var bosses: Array[BossRules.Boss] = []
		for inning in BOSS_ORDERS.size():
			bosses.append(BossRules.calc_inning_boss(BOSS_ORDERS[inning], boss_roll))
			quick_counts[inning] += int(bosses[-1] == BossRules.Boss.QUICK)
			repeat_count += int(bosses.count(bosses[-1]) > 1)
		first_counts[bosses[0]] = first_counts.get(bosses[0], 0) + 1
	_check(quick_counts[0] == 0, "第 3 位絕對不是快手")
	_check(quick_counts[1] > 0 and quick_counts[2] > 0, "第 6、9 位還會碰到快手：%s" % [quick_counts])
	_check(repeat_count == 0, "前三局不重複")
	var fair_count := RANDOM_DRAW_COUNT / 4.0
	_check(first_counts.size() == 4, "第 3 位有四位王牌會來")
	for boss in first_counts:
		var gap := absf(first_counts[boss] - fair_count) / fair_count
		var title := "第 3 位抽到%s %d 次" % [BossRules.NAMES[boss], first_counts[boss]]
		_check(gap <= DRAW_TOLERANCE, title + "，跟平均差不多")


# 快手不會在第一局，要他就抽第 6 位。
func _make_flow(boss: BossRules.Boss, bases: String = "000") -> GameFlow:
	var flow := GameFlow.new()
	flow.pitcher_order = 5 if boss == BossRules.Boss.QUICK else 2
	while flow.get_boss() != boss and flow.boss_roll < DRAW_CYCLE:
		flow.boss_roll += 1
	_check(flow.get_boss() == boss, "抽得到%s" % BossRules.NAMES[boss])
	for base_index in bases.length():
		flow.is_base_occupied[base_index] = bases[base_index] == "1"
	return flow


# 回傳每一球有沒有記下抓到人。
func _play(flow: GameFlow, play_text: String) -> String:
	var pickoffs := ""
	for token in play_text.split(" ", false):
		var outcome := TimingJudge.SwingOutcome.new()
		outcome.result = SWING_RESULTS[token]
		flow.record_swing(outcome)
		pickoffs += str(int(flow.has_picked_off))
	return pickoffs


func _get_bases(flow: GameFlow) -> String:
	return "".join(flow.is_base_occupied.map(func(is_on: bool) -> String: return str(int(is_on))))


func _check_pickoff(row: Array) -> void:
	var flow := _make_flow(BossRules.Boss.PICKOFF, row[0])
	var pickoffs := _play(flow, row[1])
	_check(_get_bases(flow) == row[2], "%s：應該是 %s，實際 %s" % [row[4], row[2], _get_bases(flow)])
	_check(pickoffs == row[3], "%s：抓到的記錄應該是 %s，實際 %s" % [row[4], row[3], pickoffs])


# 牽制那一球的分數、打點、安打跟沒有牽制的王牌一模一樣，只有壘包少一個人。
func _test_pickoff_accounts() -> void:
	for play_text: String in ["漏 漏", "一 二", "漏 全", "二 一"]:
		var pickoff_flow := _make_flow(BossRules.Boss.PICKOFF, "011")
		var plain_flow := _make_flow(BossRules.Boss.SEALER, "011")
		_play(pickoff_flow, play_text)
		_play(plain_flow, play_text)
		_check(_read_accounts(pickoff_flow) == _read_accounts(plain_flow), "%s：帳沒被動到" % play_text)
		var gap := (
			plain_flow.is_base_occupied.count(true) - pickoff_flow.is_base_occupied.count(true)
		)
		_check(gap == mini(plain_flow.is_base_occupied.count(true), 1), "%s：只少一個人" % play_text)


func _read_accounts(flow: GameFlow) -> Array[int]:
	var accounts: Array[int] = [flow.score, flow.pitcher_score, flow.run_count, flow.last_run_count]
	accounts.append_array(
		[flow.hit_count, flow.hit_streak, flow.miss_count, flow.get_pitches_left()]
	)
	accounts.append_array([flow.best_hit_score, flow.last_bonus_score, flow.money])
	return accounts


# 過關那一球、投完的那一球都不牽制，也不記。
func _test_pickoff_ending() -> void:
	var flow := _make_flow(BossRules.Boss.PICKOFF, "100")
	flow.pitcher_pitch_count = 1
	flow.pitcher_score = flow.get_target_score() - 1
	_check(_play(flow, "一") == "0", "過關那一球沒有記抓到人")
	_check(flow.round_step == GameFlow.RoundStep.PITCHER_BEATEN, "第 2 球剛好過關")
	_check(_get_bases(flow) == "110", "過關那一球不牽制")
	flow = _make_flow(BossRules.Boss.PICKOFF, "111")
	flow.pitcher_bonus_pitch_count = -2
	flow.pitcher_pitch_count = 7
	_check(_play(flow, "漏") == "0", "投完的那一球沒有記抓到人")
	_check(flow.round_step == GameFlow.RoundStep.ROUND_OVER, "少投兩球，第 8 球就投完")
	_check(_get_bases(flow) == "111", "投完的那一球不牽制")


# 代跑放上去的人會被抓。好眼力救回來的那一球不算球數，不會害人多被抓一次。
func _test_pickoff_cards() -> void:
	var flow := _make_flow(BossRules.Boss.PICKOFF)
	flow.pitcher_order = 1
	flow.pitch_count = 1
	flow.card_deck.held_cards = [CardDeck.Card.PINCH_RUNNER]
	flow.round_step = GameFlow.RoundStep.PITCHER_BEATEN
	flow.start_next_pitcher()
	_check(_get_bases(flow) == "100", "代跑先站上一壘")
	_play(flow, "漏 漏")
	_check(_get_bases(flow) == "000", "代跑被牽制")
	flow = _make_flow(BossRules.Boss.PICKOFF, "111")
	_play(flow, "漏 漏")
	flow.card_deck.held_cards = [CardDeck.Card.GOOD_EYE]
	_check(_play(flow, "漏") == "0", "好眼力那一球沒有記抓到人")
	_check(flow.pitcher_pitch_count == 2, "好眼力那一球不算球數")
	_check(_get_bases(flow) == "110", "好眼力那一球不會再牽制一次")


func _test_no_pickoff_for_others() -> void:
	for boss: BossRules.Boss in INNING_BOSSES:
		if boss != BossRules.Boss.PICKOFF:
			var flow := _make_flow(boss, "111")
			_check(_play(flow, "漏 漏 漏 漏 漏 漏") == "000000", "%s沒有記抓到人" % BossRules.NAMES[boss])
			_check(_get_bases(flow) == "111", "%s不牽制" % BossRules.NAMES[boss])
	var champion_flow := GameFlow.new()
	champion_flow.pitcher_order = 11
	champion_flow.is_base_occupied.fill(true)
	_check(_play(champion_flow, "漏 漏 漏 漏 漏 漏 漏 漏 漏") == "000000000", "冠軍沒有記抓到人")
	_check(_get_bases(champion_flow) == "111", "冠軍不牽制")


# 牽制王改成每 2 球，封印師和冠軍還是每 3 球換一次。
func _test_three_pitch_rules() -> void:
	var sealed_slots: Array[int] = []
	var champion_rules: Array[String] = []
	for thrown_count in 10:
		sealed_slots.append(BossRules.calc_sealed_slot(BossRules.Boss.SEALER, thrown_count, 2))
		var rule := BossRules.calc_rule(BossRules.Boss.CHAMPION, thrown_count)
		champion_rules.append(BossRules.NAMES[rule].left(1))
	_check(sealed_slots == [0, 0, 0, 1, 1, 1, 0, 0, 0, 1], "封印師每 3 球換一張：%s" % [sealed_slots])
	_check("".join(champion_rules) == "鐵鐵鐵魔魔魔封封封鐵", "冠軍每 3 球換一種：%s" % [champion_rules])
	_check(BossRules.EFFECTS[BossRules.Boss.PICKOFF].contains("每 2 球"), "牽制王的規則字寫每 2 球")
	_check(BossRules.EFFECTS[BossRules.Boss.CHAMPION].contains("每 3 球"), "冠軍的規則字寫每 3 球")
