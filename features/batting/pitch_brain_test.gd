extends SceneTree
## PitchBrain 的測試：六條規則、每一級差在哪、紀錄什麼時候清掉。大量抽樣的在 pitch_brain_sample_test.gd。不開視窗就能跑。
##
## 執行：Godot --headless --path . --script res://features/batting/pitch_brain_test.gd
## 有任何一條沒過，結束碼是 1。

const FAST: int = PitchPath.PitchType.FASTBALL
const CURVE: int = PitchPath.PitchType.CURVEBALL
const CHANGEUP: int = PitchPath.PitchType.CHANGEUP
const SLIDER: int = PitchPath.PitchType.SLIDER
const HIT: TimingJudge.SwingResult = TimingJudge.SwingResult.SINGLE
const FOUL: TimingJudge.SwingResult = TimingJudge.SwingResult.FOUL
const MISSES: Array[TimingJudge.SwingResult] = [
	TimingJudge.SwingResult.NO_SWING,
	TimingJudge.SwingResult.TOO_EARLY,
	TimingJudge.SwingResult.TOO_LATE,
]
# 每一級挑一位來看：第 1、4、7、10 位和冠軍。
const LEVEL_ORDERS: Array[int] = [0, 3, 6, 9, 11]
# 第 1 位起每一位多聰明，多米定的表抄一份。無盡的王牌跟第四局一樣，只有冠軍再高一級。
const SMART_LEVELS: Array[int] = [0, 0, 0, 1, 1, 2, 2, 2, 3, 3, 3, 4, 3, 3, 3, 3, 3, 3]
const NO_SIGNATURE: int = -1
# 不是王牌的投手。
const NONE: BossRules.Boss = BossRules.Boss.NONE
# [壘包, 還差幾分, 剩幾球, 是不是緊要關頭, 說明]
const CLUTCH_CASES: Array[Array] = [
	["000", 200, 10, false, "剛開打不算"],
	["100", 200, 10, false, "只有一壘有人不算"],
	["010", 200, 10, true, "二壘有人"],
	["001", 200, 10, true, "三壘有人"],
	["000", 55, 10, true, "壘上沒人，全壘打 55 分剛好過關"],
	["000", 56, 10, false, "差 56 分，全壘打也過不了"],
	["100", 70, 10, true, "一壘有人，全壘打 70 分剛好過關"],
	["000", 200, 4, false, "還有四球不算"],
	["000", 200, 3, true, "只剩三球"],
]

var _pass_count: int = 0
var _failure_count: int = 0


func _initialize() -> void:
	_test_levels()
	_test_first_pitch()
	_test_repeat_limit()
	_test_few_types()
	_test_tempo()
	_test_record()
	_test_level_strength()
	_test_clutch()
	_test_share_limits()
	_test_same_answer()
	_test_record_life()
	print("配球腦規則測試：通過 %d 條，沒過 %d 條" % [_pass_count, _failure_count])
	quit(1 if _failure_count > 0 else 0)


func _check(is_passed: bool, description: String) -> void:
	if is_passed:
		_pass_count += 1
		return
	_failure_count += 1
	print("沒過：" + description)


func _record(
	brain: PitchBrain, order: int, pitch_type: int, result: TimingJudge.SwingResult, times: int = 1
) -> void:
	for _time in times:
		brain.record_ball(order, pitch_type as PitchPath.PitchType, result)


# 只會四種普通球、沒有招牌球時，每種各有幾成機會。
func _get_shares(brain: PitchBrain, order: int, is_clutch: bool = false) -> Dictionary:
	return brain.calc_shares(_make_types([0, 1, 2, 3]), NO_SIGNATURE, order, is_clutch)


func _make_types(type_numbers: Array) -> Array[PitchPath.PitchType]:
	var known_types: Array[PitchPath.PitchType] = []
	known_types.assign(type_numbers)
	return known_types


func _test_levels() -> void:
	for order in SMART_LEVELS.size():
		var level := PitchBrain.calc_smart_level(order)
		_check(level == SMART_LEVELS[order], "第 %d 位是第 %d 級" % [order + 1, SMART_LEVELS[order]])
	_check(PitchBrain.calc_smart_level(23) == 4, "無盡的冠軍也是最聰明的")


# 第 1 條：第一球亮招牌球，打成界外之後就不再當第一球。
func _test_first_pitch() -> void:
	for order: int in [0, 1, 3, 4, 6, 7, 9, 10, 12]:
		var signature_type := BossRules.get_signature_type(NONE, order)
		var brain := PitchBrain.new()
		var is_always_signature := true
		for pitch_roll in range(0, 10000, 137):
			var pitch_type := brain.pick_pitch_type(NONE, order, false, pitch_roll)
			is_always_signature = is_always_signature and pitch_type == signature_type
		_check(is_always_signature, "第 %d 位的第一球是招牌球" % (order + 1))
		_record(brain, order, signature_type, FOUL)
		var seen_types: Dictionary[int, bool] = {}
		for pitch_roll in range(0, 10000, 137):
			seen_types[brain.pick_pitch_type(NONE, order, false, pitch_roll)] = true
		_check(seen_types.size() > 1, "第 %d 位第一球打成界外，下一球不再固定" % (order + 1))
	for boss: BossRules.Boss in BossRules.BOSS_SIGNATURES:
		var late_type := PitchBrain.new().pick_pitch_type(boss, 5, false, 9999)
		_check(late_type == BossRules.BOSS_SIGNATURES[boss], "第 6 位王牌的第一球是招牌球")
		var early_types: Dictionary[int, bool] = {}
		for pitch_roll in range(0, 10000, 137):
			early_types[PitchBrain.new().pick_pitch_type(boss, 2, false, pitch_roll)] = true
		_check(not early_types.has(BossRules.BOSS_SIGNATURES[boss]), "第一局的王牌不投招牌球")
		_check(early_types.size() >= 4, "第一局的王牌第一球就平均抽")


# 第 2 條：連投兩球之後換別的，界外的也算一球，每一級都一樣。
func _test_repeat_limit() -> void:
	for order in LEVEL_ORDERS:
		var brain := PitchBrain.new()
		_record(brain, order, FAST, FOUL)
		_check(_get_shares(brain, order).has(FAST), "第 %d 位投過一球還能再投" % (order + 1))
		_record(brain, order, FAST, MISSES[0])
		_check(not _get_shares(brain, order).has(FAST), "第 %d 位不連投第三球" % (order + 1))
		_record(brain, order, SLIDER, HIT)
		_check(_get_shares(brain, order).has(FAST), "第 %d 位中間換過就能再投" % (order + 1))
		_record(brain, order, SLIDER, HIT)
		_check(_get_shares(brain, order + 1).has(SLIDER), "換投手之後重新算連投")


# 會的球只有一兩種也挑得出來，招牌球也一樣。
func _test_few_types() -> void:
	for order in LEVEL_ORDERS:
		for signature_type: int in [NO_SIGNATURE, CURVE]:
			var brain := PitchBrain.new()
			_record(brain, order, CURVE, HIT, 2)
			var only_shares := brain.calc_shares(_make_types([CURVE]), signature_type, order, true)
			_check(only_shares.keys() == [CURVE], "只會一種球就照投")
			_check(is_equal_approx(only_shares[CURVE], 1.0), "只會一種球，機會是全部")
			var known_types := _make_types([CURVE, SLIDER])
			var two_shares := brain.calc_shares(known_types, signature_type, order, true)
			_check(two_shares.keys() == [SLIDER], "會兩種，連投兩球就換另一種")
			_check(is_equal_approx(two_shares[SLIDER], 1.0), "會兩種，剩下那種是全部")


# 第 3 條：慢的後面偏快，快的後面偏慢，但不是每次。第一局不管快慢。
func _test_tempo() -> void:
	for order: int in LEVEL_ORDERS.slice(1):
		var after_slow := PitchBrain.new()
		_record(after_slow, order, CHANGEUP, FOUL)
		var slow_shares := _get_shares(after_slow, order)
		var after_fast := PitchBrain.new()
		_record(after_fast, order, FAST, FOUL)
		var fast_shares := _get_shares(after_fast, order)
		_check(slow_shares[FAST] > slow_shares[SLIDER], "慢球後面，越快的越常來")
		_check(slow_shares[SLIDER] > slow_shares[CHANGEUP], "慢球後面，慢的少來")
		_check(fast_shares[CHANGEUP] > fast_shares[CURVE], "快球後面，越慢的越常來")
		_check(fast_shares[CURVE] > fast_shares[FAST], "快球後面，快的少來")
		_check(slow_shares[FAST] <= 0.4, "慢球後面不是每次都快球")
	var dice_brain := PitchBrain.new()
	_record(dice_brain, 0, CHANGEUP, FOUL)
	_check(_is_even(_get_shares(dice_brain, 0)), "第一局不管上一球快慢")


func _is_even(shares: Dictionary) -> bool:
	return shares.values().all(func(share: float) -> bool: return is_equal_approx(share, 0.25))


# 第 4 條：打成安打的少投，漏掉的多投，界外不算。前面投手記的，後面的人用得到。
func _test_record() -> void:
	for order: int in LEVEL_ORDERS.slice(1):
		var brain := PitchBrain.new()
		_check(_is_even(_get_shares(brain, order)), "沒有紀錄時每種機會一樣")
		_record(brain, 0, CURVE, FOUL, 5)
		_check(_is_even(_get_shares(brain, order)), "界外球不算好也不算壞")
		for hit_result: int in PitcherTargets.HIT_BASE_COUNTS:
			var hit_brain := PitchBrain.new()
			_record(hit_brain, 0, CURVE, hit_result as TimingJudge.SwingResult, 2)
			_check(_get_shares(hit_brain, order)[CURVE] < 0.25, "打成安打的球少投")
		for miss_result in MISSES:
			var miss_brain := PitchBrain.new()
			_record(miss_brain, 0, SLIDER, miss_result, 2)
			_check(_get_shares(miss_brain, order)[SLIDER] > 0.25, "漏掉的球多投")
	# 招牌球照第 6 條：打得好靠近三成，打不好靠近五成。
	var known_types := _make_types([0, 1, 2, 3, 4])
	var good_brain := PitchBrain.new()
	_record(good_brain, 0, 4, HIT, 30)
	var good_share := good_brain.calc_shares(known_types, 4, 3, false)[4]
	var bad_brain := PitchBrain.new()
	_record(bad_brain, 0, 4, MISSES[0], 30)
	var bad_share := bad_brain.calc_shares(known_types, 4, 3, false)[4]
	_check(good_share >= 0.3 and good_share < 0.32, "招牌球打得好，靠近三成：%.3f" % good_share)
	_check(bad_share > 0.48 and bad_share <= 0.5, "招牌球打不好，靠近五成：%.3f" % bad_share)


# 同一份紀錄，越後面的投手躲得越兇。第一局有紀錄也不用。
func _test_level_strength() -> void:
	var brain := PitchBrain.new()
	_record(brain, 1, CURVE, HIT, 3)
	_record(brain, 1, SLIDER, MISSES[0], 3)
	_check(_is_even(_get_shares(brain, 0)), "第一局不看紀錄")
	var gaps: Array[float] = []
	for order: int in LEVEL_ORDERS.slice(1):
		var shares := _get_shares(brain, order)
		gaps.append(shares[SLIDER] - shares[CURVE])
	_check(gaps[0] > 0.0 and gaps[1] > gaps[0], "第三局看得比第二局重：%s" % [gaps])
	_check(is_equal_approx(gaps[1], gaps[2]), "平常時第四局跟第三局一樣重")
	_check(gaps[3] > gaps[2], "冠軍看得最重：%s" % [gaps])


# 第 5 條：緊要關頭第 4 條加重、招牌球多一點，第四局起才會。
func _test_clutch() -> void:
	for row in CLUTCH_CASES:
		var bases: Array[bool] = []
		for base_index in 3:
			bases.append(row[0][base_index] == "1")
		_check(PitchBrain.is_clutch(bases, row[1], row[2]) == row[3], "緊要關頭：" + row[4])
	var brain := PitchBrain.new()
	_record(brain, 1, CURVE, HIT, 3)
	var known_types := _make_types([0, 1, 2, 3, 4])
	for order in LEVEL_ORDERS:
		var calm_shares := brain.calc_shares(known_types, 4, order, false)
		var clutch_shares := brain.calc_shares(known_types, 4, order, true)
		var is_late := order >= 9
		var title := "第 %d 位緊要關頭" % (order + 1)
		_check((clutch_shares[4] > calm_shares[4]) == is_late, title + "的招牌球")
		_check((clutch_shares[CURVE] < calm_shares[CURVE]) == is_late, title + "的曲球")


# 第 6 條：招牌球以外最多四成，每種都留一點，加起來剛好是全部。
func _test_share_limits() -> void:
	for order: int in LEVEL_ORDERS.slice(1):
		for signature_type: int in [NO_SIGNATURE, 4]:
			for known_count: int in [4, 9, 14]:
				var brain := PitchBrain.new()
				_record(brain, 0, FAST, MISSES[0], 50)
				for pitch_type in range(1, known_count):
					_record(brain, 0, pitch_type, HIT, 50)
				_record(brain, order, CHANGEUP, HIT)
				var known_types := _make_types(range(known_count))
				var shares := brain.calc_shares(known_types, signature_type, order, true)
				var total_share := 0.0
				for pitch_type in shares:
					total_share += shares[pitch_type]
					if pitch_type != signature_type:
						_check(shares[pitch_type] <= 0.4001, "一種球最多四成")
					_check(shares[pitch_type] >= 0.0199, "每種球都有機會")
				_check(shares.size() == known_types.size(), "會的球都在裡面")
				_check(is_equal_approx(total_share, 1.0), "機會加起來是全部")


func _test_same_answer() -> void:
	for order in 12:
		var types_by_brain: Array[Array] = [[], []]
		for picked_types in types_by_brain:
			var brain := PitchBrain.new()
			for pitch_index in 40:
				var pitch_roll := pitch_index * 7919
				var pitch_type := brain.pick_pitch_type(NONE, order, pitch_index > 20, pitch_roll)
				picked_types.append(pitch_type)
				_record(brain, order, pitch_type, HIT if pitch_index % 3 == 0 else MISSES[1])
		_check(types_by_brain[0] == types_by_brain[1], "同樣的紀錄和骰子，挑到同一種球")


# 換投手、打無盡都留著，開新的一輪才清掉。
func _test_record_life() -> void:
	var flow := GameFlow.start_new_game(1)
	_record(flow.pitch_brain, 0, CURVE, HIT, 4)
	flow.round_step = GameFlow.RoundStep.PITCHER_BEATEN
	flow.start_next_pitcher()
	_check(_get_shares(flow.pitch_brain, 3)[CURVE] < 0.25, "換投手還記得")
	flow.pitcher_order = 11
	flow.round_step = GameFlow.RoundStep.CLEARED
	_check(_get_shares(flow.start_endless().pitch_brain, 12)[CURVE] < 0.25, "打無盡還記得")
	var next_flow := GameFlow.start_new_game(1)
	_check(_is_even(_get_shares(next_flow.pitch_brain, 3)), "新的一輪清掉")
