extends SceneTree
## PitchBrain 的測試：真的一球一球投很多輪，數每種球各投了幾成。單獨看每條規則的在 pitch_brain_test.gd。不開視窗就能跑。
##
## 執行：Godot --headless --path . --script res://features/batting/pitch_brain_sample_test.gd
## 有任何一條沒過，結束碼是 1。

const ROUND_COUNT: int = 400
const PITCHES_PER_PITCHER: int = 10
const TYPE_COUNT: int = 14
const FIRST_SPECIAL: int = 4
# 第一局照舊丟骰子，三到五成是第二局起的規矩。
const FIRST_SMART_ORDER: int = 3
# 測的是一輪十二位，加無盡的前六位。
const PITCHER_COUNT: int = 18
const CHAMPION_ORDER: int = 11
const SIGNATURE_MIN_SHARE: float = 0.3
const SIGNATURE_MAX_SHARE: float = 0.5
const OTHER_MAX_SHARE: float = 0.4
const HIT: TimingJudge.SwingResult = TimingJudge.SwingResult.SINGLE
const MISS: TimingJudge.SwingResult = TimingJudge.SwingResult.TOO_LATE
const FOUL: TimingJudge.SwingResult = TimingJudge.SwingResult.FOUL
# 三種打者：每球都打中、每球都漏、一半一半。
const HIT_RATES: Dictionary[String, float] = {"都打中": 1.0, "都漏掉": 0.0, "一半一半": 0.5}
const BOSSES: Array[BossRules.Boss] = [
	BossRules.Boss.IRON_WALL,
	BossRules.Boss.QUICK,
	BossRules.Boss.MAGICIAN,
	BossRules.Boss.SEALER,
	BossRules.Boss.PICKOFF,
]

var _pass_count: int = 0
var _failure_count: int = 0
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _longest_repeat: int = 0


func _initialize() -> void:
	_random.seed = 20261224
	for batter_name in HIT_RATES:
		_test_batter(batter_name, HIT_RATES[batter_name])
	_test_magician()
	_test_champion()
	_test_studied_batter()
	print("配球腦抽樣測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_failure_count += 1
	print("沒過：" + description)


# 一位投手從第一球投到最後一球，把每種球投了幾次加進 type_counts。hit_rates 沒寫的球種照 -1 那個。
func _play_pitcher(
	brain: PitchBrain,
	boss: BossRules.Boss,
	order: int,
	hit_rates: Dictionary[int, float],
	type_counts: Array[int]
) -> void:
	var repeat_count := 0
	var last_type := -1
	for thrown_count in PITCHES_PER_PITCHER:
		var rule := BossRules.calc_rule(boss, thrown_count)
		var is_clutch := thrown_count >= PITCHES_PER_PITCHER - 3
		var pitch_type := brain.pick_pitch_type(rule, order, is_clutch, _random.randi())
		var hit_rate: float = hit_rates.get(pitch_type, hit_rates[-1])
		var result := HIT if _random.randf() < hit_rate else MISS
		brain.record_ball(order, pitch_type, FOUL if _random.randf() < 0.1 else result)
		type_counts[pitch_type] += 1
		repeat_count = repeat_count + 1 if pitch_type == last_type else 1
		_longest_repeat = maxi(_longest_repeat, repeat_count)
		last_type = pitch_type


# 一輪一輪打，每位投手各自數。王牌輪流換人。
func _test_batter(batter_name: String, hit_rate: float) -> void:
	var counts_by_order: Array[Array] = []
	for order in PITCHER_COUNT:
		var type_counts: Array[int] = []
		type_counts.resize(TYPE_COUNT)
		counts_by_order.append(type_counts)
	_longest_repeat = 0
	for round_index in ROUND_COUNT:
		var brain := PitchBrain.new()
		for order in PITCHER_COUNT:
			_play_pitcher(brain, _get_boss(order), order, {-1: hit_rate}, counts_by_order[order])
	_check(_longest_repeat == 2, "%s：同一種球最多連投兩球（%d）" % [batter_name, _longest_repeat])
	for order in PITCHER_COUNT:
		_check_shares("%s，第 %d 位" % [batter_name, order + 1], order, counts_by_order[order])


# 王牌固定一位一位排，抽樣才不會混在一起。
func _get_boss(order: int) -> BossRules.Boss:
	if not BossRules.is_boss_order(order):
		return BossRules.Boss.NONE
	if BossRules.is_champion_order(order):
		return BossRules.Boss.CHAMPION
	return BOSSES[BossRules.calc_inning(order) % BOSSES.size()]


func _check_shares(title: String, order: int, type_counts: Array) -> void:
	var boss := _get_boss(order)
	var signature_type := -1
	if BossRules.has_signature(boss, order):
		signature_type = BossRules.get_signature_type(boss, order)
	var total_count := float(ROUND_COUNT * PITCHES_PER_PITCHER)
	for pitch_type in BossRules.find_known_types(boss, order):
		var share: float = type_counts[pitch_type] / total_count
		_check(share > 0.0, "%s：球種 %d 有出現過" % [title, pitch_type])
		if pitch_type != signature_type:
			_check(share <= OTHER_MAX_SHARE, "%s：球種 %d 投了 %.3f" % [title, pitch_type, share])
		elif order >= FIRST_SMART_ORDER:
			var is_right := share >= SIGNATURE_MIN_SHARE and share <= SIGNATURE_MAX_SHARE
			_check(is_right, "%s：招牌球投了 %.3f" % [title, share])


# 魔術師只在特殊球裡面挑，第一局不拿新的五種。
func _test_magician() -> void:
	for order: int in [2, 5, 8, 14]:
		var type_counts: Array[int] = []
		type_counts.resize(TYPE_COUNT)
		for _round in ROUND_COUNT:
			_play_pitcher(PitchBrain.new(), BossRules.Boss.MAGICIAN, order, {-1: 0.5}, type_counts)
		var normal_count := type_counts.slice(0, FIRST_SPECIAL).max() as int
		_check(normal_count == 0, "第 %d 位魔術師沒投普通球" % (order + 1))
		var end_type := 9 if order == 2 else TYPE_COUNT
		var special_counts := type_counts.slice(FIRST_SPECIAL, end_type)
		_check(special_counts.min() > 0, "第 %d 位魔術師的特殊球都投過" % (order + 1))
		_check(end_type == TYPE_COUNT or type_counts.slice(end_type).max() == 0, "第一局的魔術師不投新的五種")


# 冠軍第 4 到 6 球是魔術師的規則，只投特殊球，別的時候什麼都投。沒有哪一種是招牌球。
func _test_champion() -> void:
	var normal_counts: Array[int] = [0, 0, 0, 0]
	for _round in ROUND_COUNT:
		var brain := PitchBrain.new()
		for thrown_count in PITCHES_PER_PITCHER:
			var rule := BossRules.calc_rule(BossRules.Boss.CHAMPION, thrown_count)
			var pitch_type := brain.pick_pitch_type(rule, CHAMPION_ORDER, false, _random.randi())
			brain.record_ball(CHAMPION_ORDER, pitch_type, HIT)
			var rule_turn := floori(thrown_count / 3.0)
			normal_counts[rule_turn] += int(pitch_type < FIRST_SPECIAL)
	_check(normal_counts[1] == 0, "冠軍輪到魔術師的規則，只投特殊球")
	_check(normal_counts[0] > 0 and normal_counts[2] > 0, "冠軍其他時候也投普通球")


# 只會打曲球、不會打滑球的人：第一局照舊，第二局起曲球變少、滑球變多，越後面差越多。
func _test_studied_batter() -> void:
	var gaps: Array[float] = []
	for orders: Array in [[0, 1], [3, 4], [6, 7], [9, 10]]:
		var type_counts: Array[int] = []
		type_counts.resize(TYPE_COUNT)
		for _round in ROUND_COUNT:
			var brain := PitchBrain.new()
			for order in orders[1] + 1:
				var unused_counts: Array[int] = []
				unused_counts.resize(TYPE_COUNT)
				_play_pitcher(
					brain,
					_get_boss(order),
					order,
					{-1: 0.5, PitchPath.PitchType.CURVEBALL: 1.0, PitchPath.PitchType.SLIDER: 0.0},
					type_counts if order in orders else unused_counts
				)
		var curve_count := type_counts[PitchPath.PitchType.CURVEBALL]
		gaps.append(float(type_counts[PitchPath.PitchType.SLIDER]) / curve_count)
	_check(absf(gaps[0] - 1.0) < 0.1, "第一局滑球跟曲球一樣多：%s" % [gaps])
	_check(gaps[1] > 1.2, "第二局滑球比曲球多：%s" % [gaps])
	_check(gaps[2] > gaps[1] and gaps[3] > gaps[1], "後面差更多：%s" % [gaps])
