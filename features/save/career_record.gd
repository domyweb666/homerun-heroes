class_name CareerRecord
extends RefCounted
## 生涯累計的數字：一共打了幾支全壘打、幾支安打、打贏幾位投手、打完幾輪。只管加和檢查，跟最高分存在同一個檔，讀寫都由 SaveStore 叫它。
## 通關後接著打無盡是同一輪，會結算兩次，而且那一輪的數字是從頭累計的。所以上一次結算算到哪裡也要記，第二次只加多出來的。
## 記在檔案裡而不是記在畫面上：通關後把遊戲關掉、隔天再打完無盡，也不會重複加。

enum Stat { HOME_RUNS, HITS, BEATEN_PITCHERS, ROUNDS }

# 每一項一輩子最多記到這裡，超過只可能是檔案被改過。
const COUNT_MAX: int = 1000000
# 存檔裡的名字，定了就不能改。2026-12-28 加的，更早的存檔沒有，當成 0。
const TOTAL_KEYS: Dictionary[Stat, String] = {
	Stat.HOME_RUNS: "career_home_runs",
	Stat.HITS: "career_hits",
	Stat.BEATEN_PITCHERS: "career_beaten_pitchers",
	Stat.ROUNDS: "career_rounds",
}
# 上一次結算時，那一輪的數字算到多少。
const LAST_ROUND_KEYS: Dictionary[Stat, String] = {
	Stat.HOME_RUNS: "last_round_home_runs",
	Stat.HITS: "last_round_hits",
	Stat.BEATEN_PITCHERS: "last_round_beaten_pitchers",
	Stat.ROUNDS: "last_round_rounds",
}

var _totals: Dictionary[Stat, int] = {}
var _last_round: Dictionary[Stat, int] = {}


# saved 是讀回來的整份存檔，要先過 is_valid。第一次玩就給空的。
func _init(saved: Dictionary = {}) -> void:
	for stat: Stat in TOTAL_KEYS:
		_totals[stat] = int(saved.get(TOTAL_KEYS[stat], 0.0))
		_last_round[stat] = int(saved.get(LAST_ROUND_KEYS[stat], 0.0))


# 沒有這些欄位是舊存檔，不算壞。有就要是合理的整數。
static func is_valid(saved: Dictionary) -> bool:
	for key: String in TOTAL_KEYS.values() + LAST_ROUND_KEYS.values():
		if saved.has(key) and not JsonFile.has_count(saved, key, COUNT_MAX):
			return false
	return true


func get_total(stat: Stat) -> int:
	return _totals[stat]


# 加上這一輪之後的樣子，自己不變。round_counts 是這一輪從頭到現在的數字，is_continued 是通關後接著打無盡。
func calc_after_round(round_counts: Dictionary[Stat, int], is_continued: bool) -> CareerRecord:
	var career := CareerRecord.new()
	for stat: Stat in TOTAL_KEYS:
		var round_count := clampi(round_counts[stat], 0, COUNT_MAX)
		var counted := _last_round[stat] if is_continued else 0
		career._last_round[stat] = round_count
		# 停在上限，不然寫出去的檔下次會被當成壞的。
		career._totals[stat] = mini(_totals[stat] + maxi(round_count - counted, 0), COUNT_MAX)
	return career


func pack() -> Dictionary[String, int]:
	var saved: Dictionary[String, int] = {}
	for stat: Stat in TOTAL_KEYS:
		saved[TOTAL_KEYS[stat]] = _totals[stat]
		saved[LAST_ROUND_KEYS[stat]] = _last_round[stat]
	return saved
