class_name PitchBrain
extends RefCounted
## 投手的配球腦：這一球投哪一種（規格在 .vibe/計畫覆誦-配球.md，多米 2026-12-24 同意）。
## 他記得這一輪每種球你打中幾次、漏掉幾次，越後面的投手越會用這份紀錄。誰會哪些球在 BossRules。
## 只做計算：骰子由畫面丟好傳進來，壘包、分數、球數問 GameFlow 再傳進來。同樣的紀錄、同樣的骰子，一定挑到同一種球。

# DICE 是第一局，照丟骰子。之後每一局多會一點，王牌比同一局的人聰明一級。
enum SmartLevel { DICE, LIGHT, HEAVY, SITUATION, CHAMPION }

# 第一、二、三局各多聰明，最後一個是第四局和無盡。
const INNING_LEVELS: Array[SmartLevel] = [
	SmartLevel.DICE, SmartLevel.LIGHT, SmartLevel.HEAVY, SmartLevel.SITUATION
]
# 打得好少投、打不好多投，差多少。0.6 是每次都打中的球只剩四成機會，每次都漏的變一點六倍。
# 第二局看得輕：他手上只有前三位的紀錄，看太重會被一兩球的手氣帶著走。不能到 1，不然有的球會完全不投。
const RECORD_STRENGTHS: Dictionary[SmartLevel, float] = {
	SmartLevel.DICE: 0.0,
	SmartLevel.LIGHT: 0.3,
	SmartLevel.HEAVY: 0.6,
	SmartLevel.SITUATION: 0.6,
	SmartLevel.CHAMPION: 0.75,
}
# 緊要關頭時，上面那個再加這麼多，招牌球也多投這麼多。
const CLUTCH_RECORD_STRENGTH: float = 0.2
const CLUTCH_SIGNATURE_SHARE: float = 0.05
# 他只剩這麼多球以內，就算緊要關頭。
const CLUTCH_PITCHES_LEFT: int = 3
# 一種球還沒看你打過幾次時，先當成打中一次、漏掉一次，才不會看一球就下結論。
const GUESSED_HIT_COUNT: int = 1
const GUESSED_MISS_COUNT: int = 1
# 跟上一球飛的時間每差一秒，機會多幾倍。變速球和快速球差 0.33 秒，所以接快速球的機會大約是一點八倍。
# 再高的話，慢球後面幾乎都是快球，玩家數拍子就猜得到。
const TEMPO_BONUS_PER_SEC: float = 2.5
# 招牌球佔幾成：你打得好靠近前面那個，打不好靠近後面那個。太少就認不出他是誰，太多會被摸清球路。
const SIGNATURE_MIN_SHARE: float = 0.3
const SIGNATURE_MAX_SHARE: float = 0.5
# 第一局照舊，一半是招牌球，另一半從會的球裡平均抽。
const DICE_SIGNATURE_SHARE: float = 0.5
# 招牌球以外，一種球最多四成。快速球最難打，沒有上限的話，他研究誰都會變成一直投快速球。
const OTHER_MAX_SHARE: float = 0.4
# 每種球都留一點機會，不然你打得好的球會從此消失。最多有十三種要分，再高就分不出輕重。
const OTHER_MIN_SHARE: float = 0.02
# 同一種球最多連投幾球。
const MAX_REPEAT_COUNT: int = 2
const NO_SIGNATURE: int = -1
const NO_PITCHER: int = -1
# 骰子切成這麼多格來對機會，一格是萬分之一。
const ROLL_STEP_COUNT: int = 10000

# 這一輪每種球你打中幾次、漏掉幾次。換投手不清掉，後面的人才學得到。
var _hit_counts: Dictionary[PitchPath.PitchType, int] = {}
var _miss_counts: Dictionary[PitchPath.PitchType, int] = {}
# 最近幾球投了什麼，和是第幾位投的。換人之後就不看了。
var _recent_types: Array[PitchPath.PitchType] = []
var _recent_pitcher_order: int = NO_PITCHER


static func calc_smart_level(pitcher_order: int) -> SmartLevel:
	var is_boss := BossRules.is_boss_order(pitcher_order)
	# is_champion_order 只看是不是第四局，要是王牌才是冠軍本人。
	if is_boss and BossRules.is_champion_order(pitcher_order):
		return SmartLevel.CHAMPION
	var level_index := mini(BossRules.calc_inning(pitcher_order), INNING_LEVELS.size() - 1)
	# 第一局的王牌照舊丟骰子，新手已經很難過了。
	if is_boss and level_index > 0:
		level_index = mini(level_index + 1, INNING_LEVELS.size() - 1)
	return INNING_LEVELS[level_index]


# 二壘或三壘有人、一支全壘打就過關、他只剩幾球，三種都算緊要關頭。score_left 是還差幾分過關。
static func is_clutch(is_base_occupied: Array[bool], score_left: int, pitches_left: int) -> bool:
	var home_runner_count := is_base_occupied.count(true) + 1
	var home_run_score := PitcherTargets.calc_swing_score(
		TimingJudge.SwingResult.HOME_RUN, home_runner_count
	)
	var has_scoring_runner := is_base_occupied.slice(1).has(true)
	return has_scoring_runner or score_left <= home_run_score or pitches_left <= CLUTCH_PITCHES_LEFT


# 記一球。界外球不算好也不算壞，但是投過了，所以下一球不再當第一球。
# 被鐵壁擋掉的一壘安打算打中，所以看的是揮棒的結果，不看得幾分。
func record_ball(
	pitcher_order: int, pitch_type: PitchPath.PitchType, result: TimingJudge.SwingResult
) -> void:
	if not PitchPath.is_valid_pitch_type(pitch_type):
		push_error("PitchBrain.record_ball：不認得的球種（%d），這一球不記" % pitch_type)
		return
	if pitcher_order != _recent_pitcher_order:
		_recent_types.clear()
		_recent_pitcher_order = pitcher_order
	_recent_types.append(pitch_type)
	if result in GameFlow.STRIKE_RESULTS:
		_miss_counts[pitch_type] = _miss_counts.get(pitch_type, 0) + 1
	elif result != TimingJudge.SwingResult.FOUL:
		_hit_counts[pitch_type] = _hit_counts.get(pitch_type, 0) + 1


# 中途存檔用：依序是打中、漏掉的紀錄。最近投了哪幾球不用帶，換一位投手本來就重看。
func copy_records() -> Array[Dictionary]:
	return [_hit_counts.duplicate(), _miss_counts.duplicate()]


func restore_records(
	hit_counts: Dictionary[PitchPath.PitchType, int],
	miss_counts: Dictionary[PitchPath.PitchType, int]
) -> void:
	_hit_counts = hit_counts
	_miss_counts = miss_counts


func pick_pitch_type(
	rule: BossRules.Boss, pitcher_order: int, is_clutch_now: bool, pitch_roll: int
) -> PitchPath.PitchType:
	# 第一球亮招牌球，玩家才知道他會什麼。終結者沒有招牌球，第一球照舊是快速球。
	var is_first := pitcher_order != _recent_pitcher_order
	var is_boss := BossRules.is_boss_order(pitcher_order)
	if is_first and (not is_boss or BossRules.has_boss_signature(rule, pitcher_order)):
		return BossRules.get_signature_type(rule, pitcher_order)
	var signature_type := NO_SIGNATURE
	if BossRules.has_signature(rule, pitcher_order):
		signature_type = BossRules.get_signature_type(rule, pitcher_order)
	var known_types := BossRules.find_known_types(rule, pitcher_order)
	return _draw_type(
		calc_shares(known_types, signature_type, pitcher_order, is_clutch_now), pitch_roll
	)


# 第一球以外，每種球各有幾成機會，加起來是 1。這一球不能投的不在裡面。
func calc_shares(
	known_types: Array[PitchPath.PitchType],
	signature_type: int,
	pitcher_order: int,
	is_clutch_now: bool
) -> Dictionary[PitchPath.PitchType, float]:
	var recent_types := _get_recent_types(pitcher_order)
	var ready_types := _find_ready_types(known_types, recent_types)
	var level := calc_smart_level(pitcher_order)
	var is_careful := is_clutch_now and level >= SmartLevel.SITUATION
	var weights: Dictionary[PitchPath.PitchType, float] = {}
	for pitch_type in ready_types:
		if pitch_type != signature_type or level == SmartLevel.DICE:
			weights[pitch_type] = _calc_weight(pitch_type, recent_types, level, is_careful)
	if not ready_types.has(signature_type):
		return _split_share(weights, 1.0)
	var signature_share := _calc_signature_share(signature_type, level, is_careful)
	# 會的只剩招牌球時就投招牌球。
	if weights.is_empty():
		signature_share = 1.0
	var shares := _split_share(weights, 1.0 - signature_share)
	shares[signature_type] = shares.get(signature_type, 0.0) + signature_share
	return shares


func _get_recent_types(pitcher_order: int) -> Array[PitchPath.PitchType]:
	if pitcher_order != _recent_pitcher_order:
		return []
	return _recent_types


# 拿掉連投太多次的那種。只會一種球的話沒得換，就照投。
func _find_ready_types(
	known_types: Array[PitchPath.PitchType], recent_types: Array[PitchPath.PitchType]
) -> Array[PitchPath.PitchType]:
	var last_types := recent_types.slice(-MAX_REPEAT_COUNT)
	var ready_types := known_types.filter(
		func(pitch_type: PitchPath.PitchType) -> bool:
			return last_types.count(pitch_type) < MAX_REPEAT_COUNT
	)
	return known_types if ready_types.is_empty() else ready_types


# 0 是每次都打中，1 是每次都漏。
func _calc_miss_rate(pitch_type: PitchPath.PitchType) -> float:
	var hit_count: int = _hit_counts.get(pitch_type, 0) + GUESSED_HIT_COUNT
	var miss_count: int = _miss_counts.get(pitch_type, 0) + GUESSED_MISS_COUNT
	return float(miss_count) / (hit_count + miss_count)


func _calc_weight(
	pitch_type: PitchPath.PitchType,
	recent_types: Array[PitchPath.PitchType],
	level: SmartLevel,
	is_careful: bool
) -> float:
	if level == SmartLevel.DICE:
		return 1.0
	var record_strength := RECORD_STRENGTHS[level]
	if is_careful:
		record_strength += CLUTCH_RECORD_STRENGTH
	var weight := lerpf(1.0 - record_strength, 1.0 + record_strength, _calc_miss_rate(pitch_type))
	if recent_types.is_empty():
		return weight
	# 跟上一球快慢差越多越常投：慢的後面偏快，快的後面偏慢。
	var last_sec := PitchSpeed.get_duration_sec(recent_types[-1])
	var gap_sec := absf(PitchSpeed.get_duration_sec(pitch_type) - last_sec)
	return weight * (1.0 + gap_sec * TEMPO_BONUS_PER_SEC)


func _calc_signature_share(signature_type: int, level: SmartLevel, is_careful: bool) -> float:
	if level == SmartLevel.DICE:
		return DICE_SIGNATURE_SHARE
	var miss_rate := _calc_miss_rate(signature_type as PitchPath.PitchType)
	var share := lerpf(SIGNATURE_MIN_SHARE, SIGNATURE_MAX_SHARE, miss_rate)
	if is_careful:
		share += CLUTCH_SIGNATURE_SHARE
	return minf(share, SIGNATURE_MAX_SHARE)


# 把 total_share 照輕重分給每一種，每種都守住下限和上限。會的球太少、守不住上限時就平分。
static func _split_share(
	weights: Dictionary[PitchPath.PitchType, float], total_share: float
) -> Dictionary[PitchPath.PitchType, float]:
	var shares: Dictionary[PitchPath.PitchType, float] = {}
	var waiting_types := weights.keys()
	# 重的先分，分到頂的多出來的份才會留給後面的。
	waiting_types.sort_custom(
		func(left_type: int, right_type: int) -> bool:
			return weights[left_type] > weights[right_type]
	)
	var share_left := total_share
	var weight_left := 0.0
	for pitch_type: PitchPath.PitchType in waiting_types:
		weight_left += weights[pitch_type]
	for type_index in waiting_types.size():
		var pitch_type: PitchPath.PitchType = waiting_types[type_index]
		var type_count := waiting_types.size() - type_index
		var min_share := minf(OTHER_MIN_SHARE, share_left / type_count)
		var max_share := maxf(OTHER_MAX_SHARE, share_left / type_count)
		var free_share := share_left - min_share * type_count
		var share := minf(min_share + free_share * weights[pitch_type] / weight_left, max_share)
		shares[pitch_type] = share
		share_left -= share
		weight_left -= weights[pitch_type]
	return shares


static func _draw_type(
	shares: Dictionary[PitchPath.PitchType, float], pitch_roll: int
) -> PitchPath.PitchType:
	var share_left := float(posmod(pitch_roll, ROLL_STEP_COUNT)) / ROLL_STEP_COUNT
	for pitch_type in shares:
		share_left -= shares[pitch_type]
		if share_left < 0.0:
			return pitch_type
	return shares.keys()[-1]
